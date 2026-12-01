import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config.dart';
import '../models/user_profile.dart';
import '../services/api_service.dart';
import '../services/ws_service.dart';

final apiServiceProvider = Provider<ApiService>((ref) => ApiService(apiBase));
final wsServiceProvider = Provider<WsService>((ref) {
  final ws = WsService(apiBase);
  ref.onDispose(ws.close);
  return ws;
});

/// unknown: waiting for Firebase · unauthenticated: show login · pending: signed in but not yet approved
/// by an admin · authenticated: signed in with an approved role (analyst/admin).
enum AuthStatus { unknown, unauthenticated, pending, authenticated }

class AuthState {
  const AuthState({this.status = AuthStatus.unknown, this.loading = false, this.error, this.info, this.profile});
  final AuthStatus status;
  final bool loading;
  final String? error;
  final String? info;
  final UserProfile? profile;
}

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._api) : super(const AuthState()) {
    // Firebase refreshes ID tokens automatically; always hand out a fresh one.
    _api.tokenProvider = () async => _auth.currentUser?.getIdToken();
    _api.onUnauthorized = () => logout();
    _authSub = _auth.authStateChanges().listen(_onAuthChanged);
  }

  final ApiService _api;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profileSub;
  bool _registering = false; // while true, register() writes the profile itself

  DocumentReference<Map<String, dynamic>> _doc(String uid) => _db.collection('users').doc(uid);

  void _onAuthChanged(User? user) {
    _profileSub?.cancel();
    _profileSub = null;
    if (user == null) {
      state = AuthState(status: AuthStatus.unauthenticated, error: state.error, info: state.info);
      return;
    }
    // Live profile: an admin approving the account switches the UI over without a restart.
    _profileSub = _doc(user.uid).snapshots().listen((snap) async {
      if (!snap.exists) {
        if (_registering) return; // register() is about to create it
        await _createPendingProfile(user);
        return;
      }
      final profile = UserProfile.fromMap(user.uid, snap.data()!);
      state = AuthState(
        status: profile.isApproved ? AuthStatus.authenticated : AuthStatus.pending,
        profile: profile,
      );
    }, onError: (Object e) {
      state = AuthState(status: AuthStatus.unauthenticated, error: 'Could not load your profile: $e');
      _auth.signOut();
    });
  }

  Future<void> _createPendingProfile(User user, {String? name, String organization = ''}) {
    return _doc(user.uid).set({
      'displayName': name ?? user.displayName ?? (user.email ?? '').split('@').first,
      'email': user.email ?? '',
      'organization': organization,
      'role': 'pending', // required by the security rules; only an admin can change it
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> login(String email, String password) async {
    state = const AuthState(status: AuthStatus.unauthenticated, loading: true);
    try {
      await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
      // authStateChanges -> _onAuthChanged takes it from here
    } on FirebaseAuthException catch (e) {
      state = AuthState(status: AuthStatus.unauthenticated, error: _message(e));
    } catch (e) {
      state = AuthState(status: AuthStatus.unauthenticated, error: e.toString());
    }
  }

  Future<void> register(String name, String email, String password, {String organization = ''}) async {
    state = const AuthState(status: AuthStatus.unauthenticated, loading: true);
    _registering = true;
    try {
      final cred = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
      final user = cred.user!;
      await user.updateDisplayName(name.trim());
      await _createPendingProfile(user, name: name.trim(), organization: organization.trim());
    } on FirebaseAuthException catch (e) {
      state = AuthState(status: AuthStatus.unauthenticated, error: _message(e));
    } catch (e) {
      state = AuthState(status: AuthStatus.unauthenticated, error: e.toString());
    } finally {
      _registering = false;
    }
  }

  Future<void> resetPassword(String email) async {
    final mail = email.trim();
    if (mail.isEmpty) {
      state = const AuthState(status: AuthStatus.unauthenticated, error: 'Enter your email first.');
      return;
    }
    try {
      await _auth.sendPasswordResetEmail(email: mail);
      state = const AuthState(status: AuthStatus.unauthenticated, info: 'If that account exists, a reset email was sent.');
    } on FirebaseAuthException catch (e) {
      state = AuthState(status: AuthStatus.unauthenticated, error: _message(e));
    }
  }

  Future<void> logout() async {
    await _auth.signOut();
  }

  static String _message(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'Invalid email or password';
      case 'invalid-email':
        return 'Enter a valid email';
      case 'email-already-in-use':
        return 'An account with this email already exists';
      case 'weak-password':
        return 'Password is too weak (use at least 6 characters)';
      case 'user-disabled':
        return 'This account has been disabled';
      case 'too-many-requests':
        return 'Too many attempts. Try again later.';
      case 'network-request-failed':
        return 'Network error. Check your connection.';
      default:
        return e.message ?? 'Authentication failed';
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _profileSub?.cancel();
    super.dispose();
  }
}

final authControllerProvider = StateNotifierProvider<AuthController, AuthState>(
  (ref) => AuthController(ref.read(apiServiceProvider)),
);
