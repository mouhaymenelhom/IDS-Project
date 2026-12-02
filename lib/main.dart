import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'controllers/auth_controller.dart';
import 'firebase_options.dart';
import 'theme/app_theme.dart';
import 'views/admin_view.dart';
import 'views/dashboard_view.dart';
import 'views/login_view.dart';
import 'views/pending_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? initError;
  try {
    final options = DefaultFirebaseOptions.currentPlatform;
    if (options.apiKey.startsWith('YOUR_')) {
      throw 'Firebase is not configured yet. Run "flutterfire configure" inside frontend/ (see README).';
    }
    await Firebase.initializeApp(options: options);
  } catch (e) {
    initError = e.toString();
  }
  runApp(ProviderScope(child: NidsApp(initError: initError)));
}

class NidsApp extends ConsumerWidget {
  const NidsApp({super.key, this.initError});

  final String? initError;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Widget home;
    if (initError != null) {
      home = _SetupError(message: initError!);
    } else {
      final auth = ref.watch(authControllerProvider);
      switch (auth.status) {
        case AuthStatus.unknown:
          home = const Scaffold(body: Center(child: CircularProgressIndicator()));
          break;
        case AuthStatus.authenticated:
          home = const DashboardView();
          break;
        case AuthStatus.pending:
          home = const PendingView();
          break;
        case AuthStatus.unauthenticated:
          home = const LoginView();
          break;
      }
    }
    return MaterialApp(
      title: 'NIDS SOC',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: home,
      // Secret admin console: on web open  /#/nids-admin-console
      onGenerateRoute: (settings) => settings.name == adminRoute
          ? MaterialPageRoute<void>(settings: settings, builder: (_) => const AdminView())
          : null,
    );
  }
}

class _SetupError extends StatelessWidget {
  const _SetupError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.cloud_off, size: 48, color: AppColors.high),
                const SizedBox(height: 12),
                const Text('Firebase setup needed', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
              ]),
            ),
          ),
        ),
      );
}
