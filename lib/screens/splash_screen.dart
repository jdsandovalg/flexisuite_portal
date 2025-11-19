import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flexisuite_portal/models/app_state.dart';
import 'package:flexisuite_portal/services/storage_service.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    await Future.delayed(const Duration(milliseconds: 500));

    // Verificar si hay una sesión guardada en localStorage
    if (StorageService.hasSession()) {
      try {
        // Restaurar datos del usuario desde localStorage
        final userData = StorageService.getUser();
        if (userData != null) {
          AppState.currentUser = UserModel.fromJson(userData);
          
          // Restaurar parámetros de la organización
          final parameters = StorageService.getParameters();
          if (parameters.isNotEmpty) {
            AppState.parameters = parameters;
          } else {
            // Si no hay parámetros guardados, cargarlos desde la BD
            await _loadOrganizationParameters();
          }
          
          _navigateToMenu();
          return;
        }
      } catch (e) {
        print('Error restoring session: $e');
        // Si hay error, limpiar localStorage y ir al login
        await StorageService.clearAll();
      }
    }
    
    // Si no hay sesión guardada, ir al login
    _navigateToLogin();
  }

  Future<void> _loadOrganizationParameters() async {
    try {
      final paramsResponse = await Supabase.instance.client.rpc(
        'manage_org_parameters',
        params: {
          'p_action': 'list',
          'p_org_id': AppState.currentUser!.organizationId
        },
      );
      if (paramsResponse is List) {
        AppState.parameters = List<Map<String, dynamic>>.from(paramsResponse);
        // Guardar en localStorage para próximas sesiones
        await StorageService.saveParameters(AppState.parameters);
      }
    } catch (e) {
      print('Error loading organization parameters: $e');
    }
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
