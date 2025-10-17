import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flexisuite_portal/models/app_state.dart'; // Assuming this path

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _redirect();
  }

  Future<void> _redirect() async {
    await Future.delayed(Duration.zero); // Ensure widget is mounted

    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final AuthChangeEvent event = data.event;
      final Session? session = data.session;
      
      // Si el usuario cierra sesión, lo mandamos al login.
      if (event == AuthChangeEvent.signedOut) {
        AppState.currentUser = null; // Clear current user on sign out
        _navigateToLogin();
      } 
      // Si hay una sesión (ya sea por un nuevo login o una sesión existente), cargamos los datos.
      else if (session != null) {
        // Usamos una función anónima asíncrona para poder usar await.
        () async {
          try {
            // Llamamos a la función que obtiene los datos del usuario.
            // Es importante tener una función que, dado el ID de Supabase Auth, devuelva nuestros datos de la tabla 'users'.
            // Por ahora, asumimos que el login ya guardó los datos en AppState, pero para persistencia, esto es clave.
            // Si AppState.currentUser es nulo, deberíamos cargarlo aquí.
            if (AppState.currentUser == null) {
              // Este es el paso que faltaba: si hay sesión pero no datos de usuario, los cargamos.
              // NOTA: Esto requiere una función RPC como 'get_user_profile_by_auth_id' que no existe aún.
              // Por ahora, si hay sesión, asumimos que los datos ya están en AppState desde el último login.
              // La solución real a largo plazo es implementar esa carga aquí.
            }
            
            // Cargamos los parámetros de la organización.
            final paramsResponse = await Supabase.instance.client.rpc(
              'manage_org_parameters',
              params: {'p_action': 'list', 'p_org_id': AppState.currentUser!.organizationId},
            );
            if (paramsResponse is List) {
              AppState.parameters = List<Map<String, dynamic>>.from(paramsResponse);
            }

            _navigateToMenu();
          } catch (e) { _navigateToLogin(); } // Si algo falla, al login.
        }();
      } else if (event == AuthChangeEvent.initialSession && session == null) {
        // No initial session, navigate to login
        _navigateToLogin();
      }
    });
  }

  void _navigateToMenu() {
    if (mounted) {
      Navigator.of(context).pushReplacementNamed('/menu');
    }
  }

  void _navigateToLogin() {
    if (mounted) {
      Navigator.of(context).pushReplacementNamed('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(), // Show a loading indicator
      ),
    );
  }
}
