import 'package:dio/dio.dart';

class AdminUser {
  AdminUser({
    required this.uid,
    required this.email,
    required this.displayName,
    required this.organization,
    required this.role,
    required this.disabled,
    this.createdAt,
    this.lastSignIn,
  });

  final String uid;
  final String email;
  final String displayName;
  final String organization;
  final String role;
  final bool disabled;
  final DateTime? createdAt;
  final DateTime? lastSignIn;

  static DateTime? _ms(dynamic v) => v is num ? DateTime.fromMillisecondsSinceEpoch(v.toInt()) : null;

  factory AdminUser.fromJson(Map<String, dynamic> j) => AdminUser(
        uid: j['uid'] as String,
        email: (j['email'] ?? '') as String,
        displayName: (j['displayName'] ?? '') as String,
        organization: (j['organization'] ?? '') as String,
        role: (j['role'] ?? 'pending') as String,
        disabled: (j['disabled'] ?? false) as bool,
        createdAt: _ms(j['createdAt']),
        lastSignIn: _ms(j['lastSignIn']),
      );
}

/// HTTP client for the secret admin console API. Uses its own admin session token (kept in memory only),
/// completely separate from the Firebase sign-in used by the dashboard.
class AdminService {
  AdminService(String baseUrl)
      : _dio = Dio(BaseOptions(
          baseUrl: '$baseUrl/api/v1/admin',
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 25),
        ));

  final Dio _dio;
  String? _token;

  bool get signedIn => _token != null;

  Options get _auth => Options(headers: {'Authorization': 'Bearer $_token'});

  static String errorMessage(Object e) {
    if (e is DioException) {
      final d = e.response?.data;
      if (d is Map && d['detail'] != null) {
        final detail = d['detail'];
        if (detail is String) return detail;
        if (detail is List && detail.isNotEmpty && detail.first is Map) {
          return (detail.first['msg'] ?? 'Invalid input').toString();
        }
        return detail.toString();
      }
      if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
        return 'Cannot reach the backend. Is it running?';
      }
      return e.message ?? 'Request failed';
    }
    return e.toString();
  }

  /// True if the error means the admin session expired (the UI then returns to the sign-in form).
  static bool isUnauthorized(Object e) => e is DioException && e.response?.statusCode == 401;

  Future<void> login(String username, String password) async {
    final r = await _dio.post('/login', data: {'username': username, 'password': password});
    _token = r.data['token'] as String;
  }

  void logout() => _token = null;

  Future<List<AdminUser>> listUsers() async {
    final r = await _dio.get('/users', options: _auth);
    return (r.data['users'] as List).map((e) => AdminUser.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> createUser({
    required String email,
    required String password,
    required String name,
    String organization = '',
    String role = 'analyst',
  }) =>
      _dio.post('/users',
          data: {'email': email, 'password': password, 'name': name, 'organization': organization, 'role': role},
          options: _auth);

  Future<void> setRole(String uid, String role) => _dio.patch('/users/$uid/role', data: {'role': role}, options: _auth);

  Future<void> setPassword(String uid, String password) =>
      _dio.patch('/users/$uid/password', data: {'password': password}, options: _auth);

  Future<void> setDisabled(String uid, bool disabled) =>
      _dio.patch('/users/$uid/disabled', data: {'disabled': disabled}, options: _auth);

  Future<void> deleteUser(String uid) => _dio.delete('/users/$uid', options: _auth);
}
