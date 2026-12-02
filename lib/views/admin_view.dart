import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config.dart';
import '../services/admin_service.dart';
import '../theme/app_theme.dart';

/// Route name of the secret admin console. On web open  http://localhost:<port>/#/nids-admin-console
/// On desktop/mobile, tap the shield logo on the login screen 7 times.
const String adminRoute = '/nids-admin-console';

const _roles = ['pending', 'analyst', 'admin'];

Color _roleColor(String r) {
  switch (r) {
    case 'admin':
      return AppColors.critical;
    case 'analyst':
      return AppColors.normal;
    default:
      return AppColors.medium;
  }
}

/// Secret page: admin signs in with the admin username/password, then manages Firebase users
/// (same operations as scripts\manage-users.bat, in a UI).
class AdminView extends StatefulWidget {
  const AdminView({super.key});
  @override
  State<AdminView> createState() => _AdminViewState();
}

class _AdminViewState extends State<AdminView> {
  final AdminService _svc = AdminService(apiBase);
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _search = TextEditingController();

  bool _loggingIn = false;
  bool _loading = false;
  bool _obscure = true;
  String? _loginError;
  List<AdminUser> _users = const [];
  String _filter = '';
  String _roleFilter = 'all';

  @override
  void dispose() {
    _user.dispose();
    _pass.dispose();
    _search.dispose();
    super.dispose();
  }

  void _toast(String msg, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        backgroundColor: error ? AppColors.critical : AppColors.card,
      ));
  }

  void _handleError(Object e) {
    if (AdminService.isUnauthorized(e)) {
      _svc.logout();
      setState(() => _loginError = 'Session expired. Sign in again.');
      return;
    }
    _toast(AdminService.errorMessage(e), error: true);
  }

  Future<void> _login() async {
    setState(() {
      _loggingIn = true;
      _loginError = null;
    });
    try {
      await _svc.login(_user.text.trim(), _pass.text);
      _pass.clear();
      await _refresh();
    } catch (e) {
      _loginError = AdminService.errorMessage(e);
    } finally {
      if (mounted) setState(() => _loggingIn = false);
    }
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    try {
      final list = await _svc.listUsers();
      if (mounted) setState(() => _users = list);
    } catch (e) {
      _handleError(e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<void> Function() action, String okMessage) async {
    try {
      await action();
      _toast(okMessage);
      await _refresh();
    } catch (e) {
      _handleError(e);
    }
  }

  Future<bool> _confirm(String title, String body, {String action = 'Confirm', bool danger = false}) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: AppColors.critical) : null,
            onPressed: () => Navigator.pop(c, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return r ?? false;
  }

  Future<void> _addUserDialog() async {
    final email = TextEditingController();
    final name = TextEditingController();
    final org = TextEditingController();
    final pw = TextEditingController();
    String role = 'analyst';
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          backgroundColor: AppColors.card,
          title: const Text('Add user'),
          content: SizedBox(
            width: 380,
            child: Form(
              key: key,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Full name'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(labelText: 'Email'),
                    validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim()) ? null : 'Enter a valid email',
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: org,
                    decoration: const InputDecoration(labelText: 'Organization (optional)'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: pw,
                    decoration: const InputDecoration(labelText: 'Password (min 6 characters)'),
                    validator: (v) => (v == null || v.length < 6) ? 'At least 6 characters' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    value: role,
                    decoration: const InputDecoration(labelText: 'Role'),
                    items: [for (final r in _roles) DropdownMenuItem(value: r, child: Text(r))],
                    onChanged: (v) => setD(() => role = v ?? role),
                  ),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                if (key.currentState?.validate() ?? false) Navigator.pop(c, true);
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await _run(
        () => _svc.createUser(
            email: email.text.trim(), password: pw.text, name: name.text.trim(), organization: org.text.trim(), role: role),
        'Created ${email.text.trim()}',
      );
    }
    email.dispose();
    name.dispose();
    org.dispose();
    pw.dispose();
  }

  Future<void> _resetPasswordDialog(AdminUser u) async {
    final pw = TextEditingController();
    final key = GlobalKey<FormState>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppColors.card,
        title: Text('New password for ${u.email}'),
        content: SizedBox(
          width: 360,
          child: Form(
            key: key,
            child: TextFormField(
              controller: pw,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'New password (min 6 characters)'),
              validator: (v) => (v == null || v.length < 6) ? 'At least 6 characters' : null,
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              if (key.currentState?.validate() ?? false) Navigator.pop(c, true);
            },
            child: const Text('Set password'),
          ),
        ],
      ),
    );
    if (ok == true) await _run(() => _svc.setPassword(u.uid, pw.text), 'Password updated for ${u.email}');
    pw.dispose();
  }

  Future<void> _delete(AdminUser u) async {
    if (await _confirm('Delete ${u.email}?', 'This removes the account AND its profile permanently.',
        action: 'Delete', danger: true)) {
      await _run(() => _svc.deleteUser(u.uid), 'Deleted ${u.email}');
    }
  }

  void _signOut() {
    _svc.logout();
    setState(() {
      _users = const [];
      _loginError = null;
    });
  }

  @override
  Widget build(BuildContext context) => _svc.signedIn ? _buildConsole() : _buildLogin();

  // ------------------------------------------------------------------ sign in
  Widget _buildLogin() {
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: AutofillGroup(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Icon(Icons.admin_panel_settings_outlined, size: 48, color: AppColors.high),
                  const SizedBox(height: 12),
                  const Text('Admin console',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  const Text('User management', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _user,
                    autofillHints: const [AutofillHints.username],
                    decoration: const InputDecoration(labelText: 'Admin username', prefixIcon: Icon(Icons.person_outline)),
                    onSubmitted: (_) => _login(),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _pass,
                    obscureText: _obscure,
                    autofillHints: const [AutofillHints.password],
                    decoration: InputDecoration(
                      labelText: 'Admin password',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                    onSubmitted: (_) => _login(),
                  ),
                  if (_loginError != null) ...[
                    const SizedBox(height: 12),
                    Text(_loginError!, style: const TextStyle(color: AppColors.critical)),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _loggingIn ? null : _login,
                    child: _loggingIn
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Sign in'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    child: const Text('Back to app'),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------------ console
  List<AdminUser> get _visible {
    final q = _filter.toLowerCase();
    return _users.where((u) {
      if (_roleFilter != 'all' && u.role != _roleFilter) return false;
      if (q.isEmpty) return true;
      return u.email.toLowerCase().contains(q) ||
          u.displayName.toLowerCase().contains(q) ||
          u.organization.toLowerCase().contains(q);
    }).toList();
  }

  Widget _buildConsole() {
    final pending = _users.where((u) => u.role == 'pending').length;
    final rows = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin console · Users'),
        actions: [
          IconButton(tooltip: 'Refresh', onPressed: _loading ? null : _refresh, icon: const Icon(Icons.refresh)),
          IconButton(tooltip: 'Sign out', onPressed: _signOut, icon: const Icon(Icons.logout)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addUserDialog,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add user'),
      ),
      body: Column(children: [
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 320,
              child: TextField(
                controller: _search,
                decoration: const InputDecoration(
                    isDense: true, hintText: 'Search name, email, organization', prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => _filter = v.trim()),
              ),
            ),
            Wrap(spacing: 8, children: [
              for (final r in ['all', ..._roles])
                ChoiceChip(
                  label: Text(r == 'pending' && pending > 0 ? 'pending ($pending)' : r),
                  selected: _roleFilter == r,
                  onSelected: (_) => setState(() => _roleFilter = r),
                ),
            ]),
            Text('${rows.length} of ${_users.length} users', style: const TextStyle(color: AppColors.muted)),
          ]),
        ),
        Expanded(
          child: rows.isEmpty
              ? Center(
                  child: Text(_loading ? 'Loading…' : 'No users match.', style: const TextStyle(color: AppColors.muted)))
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  itemCount: rows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, i) => _userCard(rows[i]),
                ),
        ),
      ]),
    );
  }

  Widget _userCard(AdminUser u) {
    final fmt = DateFormat('yyyy-MM-dd HH:mm');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: u.role == 'pending' ? AppColors.medium.withOpacity(0.6) : AppColors.border),
      ),
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 300,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(u.displayName.isEmpty ? '(no name)' : u.displayName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              Text(u.email, style: const TextStyle(color: AppColors.muted)),
              if (u.organization.isNotEmpty)
                Text(u.organization, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              Text(
                'Joined ${u.createdAt == null ? '—' : fmt.format(u.createdAt!)}'
                '  ·  Last sign-in ${u.lastSignIn == null ? 'never' : fmt.format(u.lastSignIn!)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ]),
          ),
          SizedBox(
            width: 150,
            child: DropdownButtonFormField<String>(
              value: _roles.contains(u.role) ? u.role : 'pending',
              isDense: true,
              decoration: InputDecoration(
                labelText: 'Role',
                isDense: true,
                labelStyle: TextStyle(color: _roleColor(u.role)),
              ),
              items: [for (final r in _roles) DropdownMenuItem(value: r, child: Text(r))],
              onChanged: (v) {
                if (v != null && v != u.role) _run(() => _svc.setRole(u.uid, v), '${u.email} → $v');
              },
            ),
          ),
          if (u.disabled) const Chip(label: Text('disabled'), visualDensity: VisualDensity.compact),
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (u.role == 'pending')
              TextButton.icon(
                onPressed: () => _run(() => _svc.setRole(u.uid, 'analyst'), 'Approved ${u.email}'),
                icon: const Icon(Icons.check_circle_outline, color: AppColors.normal),
                label: const Text('Approve'),
              ),
            IconButton(
              tooltip: 'Set new password',
              onPressed: () => _resetPasswordDialog(u),
              icon: const Icon(Icons.key_outlined),
            ),
            IconButton(
              tooltip: u.disabled ? 'Enable account' : 'Disable account',
              onPressed: () => _run(() => _svc.setDisabled(u.uid, !u.disabled),
                  u.disabled ? 'Enabled ${u.email}' : 'Disabled ${u.email}'),
              icon: Icon(u.disabled ? Icons.lock_open_outlined : Icons.block_outlined),
            ),
            IconButton(
              tooltip: 'Delete user',
              onPressed: () => _delete(u),
              icon: const Icon(Icons.delete_outline, color: AppColors.critical),
            ),
          ]),
        ],
      ),
    );
  }
}
