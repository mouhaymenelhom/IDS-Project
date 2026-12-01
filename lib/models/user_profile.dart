/// Personal data stored in Firestore at users/{uid}. The role is only ever written by an admin
/// (backend/manage_users.py); security rules stop users from changing it.
class UserProfile {
  const UserProfile({
    required this.uid,
    required this.email,
    required this.displayName,
    this.organization = '',
    this.role = 'pending',
  });

  final String uid;
  final String email;
  final String displayName;
  final String organization;
  final String role;

  /// Must match ALLOWED_ROLES on the backend.
  bool get isApproved => role == 'analyst' || role == 'admin';

  factory UserProfile.fromMap(String uid, Map<String, dynamic> m) => UserProfile(
        uid: uid,
        email: (m['email'] ?? '') as String,
        displayName: (m['displayName'] ?? '') as String,
        organization: (m['organization'] ?? '') as String,
        role: (m['role'] ?? 'pending') as String,
      );
}
