import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'providers/app_state.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/push.dart';
import 'services/services.dart';
import 'services/updater.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );

  await Notifier.init();
  await Push.init();

  runApp(const QueueZeroApp());

  // Asked after the first frame, so the dialog never covers a blank screen.
  await Notifier.requestPermission();
  await Updater.check();
  AppLifecycleListener(onResume: Updater.check);
}

class QueueZeroApp extends StatelessWidget {
  const QueueZeroApp({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;

    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (_, _) {
        // Read the saved session, so a user who is offline stays signed in.
        final user = auth.currentUser;

        final app = MaterialApp(
          key: ValueKey(user?.id),
          title: 'QueueZero',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            colorSchemeSeed: const Color(0xFF0B6E69),
          ),
          home: user == null ? const LoginScreen() : const HomeScreen(),
        );

        if (user == null) return app;

        return ChangeNotifierProvider(
          key: ValueKey(user.id),
          create: (_) => AppState(user.id)..start(),
          child: app,
        );
      },
    );
  }
}
