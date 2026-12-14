import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'core/router.dart';
import 'core/theme.dart';
import 'core/theme_controller.dart';
import 'firebase_options.dart';
import 'services/auth_service.dart';
import 'core/app_toast.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await AuthService().init(); // restores the saved login, if any
  await ThemeController.instance.load(); // restores light/dark
  runApp(const ScolioApp());
}

class ScolioApp extends StatelessWidget {
  const ScolioApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => MaterialApp.router(
        title: kIsWeb ? 'BckSnap Clinic Portal' : 'Scoliosis Screening',
        theme: appTheme,
        darkTheme: appDarkTheme, // <- your dark theme
        themeMode: ThemeController.instance.mode,
        routerConfig: appRouter,
        // Pop-ups in the lower-right corner, above every screen.
        builder: (context, child) =>
            ToastHost(child: child ?? const SizedBox.shrink()),
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
