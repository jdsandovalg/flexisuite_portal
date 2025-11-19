import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'package:flexisuite_portal/providers/i18n_provider.dart';
import 'package:flexisuite_portal/services/notification_service.dart';
import 'package:flexisuite_portal/screens/splash_screen.dart';
import 'package:flexisuite_portal/screens/login_screen.dart';
import 'package:flexisuite_portal/screens/main_screen.dart'; // Import MainScreen

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://webegmkgoelocauvwzzy.supabase.co', // reemplaza con tu URL de Supabase
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6IndlYmVnbWtnb2Vsb2NhdXZ3enp5Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTc1MzkzNTcsImV4cCI6MjA3MzExNTM1N30.lCXN5XkQJMZRmupvzF5X0Yr-eWt4KUcdBW_sfMIkoAM', // reemplaza con tu anon key
  );

  runApp(const FlexiSuiteApp());
}

class FlexiSuiteApp extends StatelessWidget {
  const FlexiSuiteApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (context) => I18nProvider()..init(),
      child: Consumer<I18nProvider>(
        builder: (context, i18n, child) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            title: 'FlexiSuite Portal',
            scaffoldMessengerKey: NotificationService.scaffoldMessengerKey,
            initialRoute: '/',
            routes: {
              '/': (context) => const SplashScreen(),
              '/login': (context) => const LoginScreen(),
              '/menu': (context) => const MainScreen(),
            },
          );
        },
      ),
    );
  }
}
