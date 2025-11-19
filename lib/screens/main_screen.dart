import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flexisuite_portal/models/app_state.dart';
import 'package:flexisuite_portal/services/storage_service.dart';
import 'package:flexisuite_portal/screens/resident_list_screen.dart';
import 'package:flexisuite_portal/screens/profile_screen.dart';
import 'package:flexisuite_portal/screens/dashboard_security_tokens.dart';
import 'package:flexisuite_portal/screens/login_screen.dart';
import 'package:flexisuite_portal/screens/bank_validation_screen.dart';
import 'package:flexisuite_portal/screens/fee_charge_generation_screen.dart';
import 'package:flexisuite_portal/screens/parameter_management_screen.dart';
import 'package:flexisuite_portal/screens/ticket_management_screen.dart';
import 'package:flexisuite_portal/screens/location_management_screen.dart';
import 'package:flexisuite_portal/screens/user_approval_screen.dart';
import 'package:provider/provider.dart';
import 'package:flexisuite_portal/providers/i18n_provider.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override

  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  List<Map<String, dynamic>> _features = [];
  bool _isLoading = true;
  Widget _selectedScreen = Center(
    child: Opacity(
      opacity: 0.2,
      child: Image.asset(
        'assets/logo.png',
      ),
    ),
  );
  String _currentTitle = 'FlexiSuite';

  @override
  void initState() {
    super.initState();
    _fetchFeatures();
  }

  Future<void> _fetchFeatures() async {
    final user = AppState.currentUser;
    if (user == null) {
      _navigateToLogin();
      return;
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'get_user_plan_features',
        params: {'p_user_id': user.id},
      );

      if (mounted) {
        setState(() {
          _features = response != null ? List<Map<String, dynamic>>.from(response) : [];
          _isLoading = false;
        });
      }
    } catch (error) {
      print('Error fetching features: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar las características: $error')));
        setState(() => _isLoading = false);
      }
    }
  }

 void _navigateToLogin() {
    if (mounted) {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginScreen()),
        (route) => false,
      );
    }
  }

 void _onFeatureSelected(String featureCode, String featureName) {
    Widget screen;
    switch (featureCode) {
      
    // Códigos para rol Security
    case 'dashboard_security':
        screen = const DashboardSecurityTokens(); // Assuming dashboard is the token page
        break;
      case 'profile_security':
        screen = const ProfileScreen();
        break;
      case 'token_marcar_usado':
        screen = DashboardSecurityTokens(); // La misma página de tokens maneja esto
      break;
      case 'get_resident_list_security':
        screen = const ResidentListScreen();
        break;
    case 'profile_admin':
        screen = const ProfileScreen();
        break;
    // Códigos para rol Admin
    case 'cuota_validar': // Código de feature correcto para la validación de pagos
        screen = const BankValidationScreen();
        break;
    case 'cuota_generar_cargo': // Nuevo caso para la generación de cargos de cuotas
        screen = const FeeChargeGenerationScreen();
        break;
    case 'manage_parameters': // Assuming a feature code for parameter management
        screen = const ParameterManagementScreen();
        break;
    case 'owner_setup_organization': // Nuevo caso para la configuración de la organización
        screen = const ParameterManagementScreen();
        break;
    case 'ticket_comentar':
    case 'ticket_view_admin': // Código alternativo para la gestión de tickets
    // Agregamos 'canManageTickets' y 'ticket_view_admin' para que ambos abran la misma pantalla.
    case 'canManageTickets': // Nuevo caso para la gestión de tickets
        screen = const TicketManagementScreen();
        break;
    case 'manage_locations':
        screen = const LocationManagementScreen();
        break;
    case 'approve_users': // Nuevo caso para la aprobación de usuarios
        screen = const UserApprovalScreen();
        break;
    case 'user_abc_basico': // Tu nuevo código de feature para la aprobación
        screen = const UserApprovalScreen();
        break;
      default:
        screen = Center(child: Text('Módulo "$featureName" no implementado.'));
        break;
    }
   setState(() {
      _selectedScreen = screen;
      _currentTitle = featureName;
    });
    Navigator.of(context).pop(); // Cierra el Drawer
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_currentTitle),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        actions: [
          // Botón de depuración para ver los parámetros de la sesión
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Ver Parámetros de Sesión (Debug)',
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Parámetros de la Organización en Sesión'),
                  content: SingleChildScrollView(
                    child: ListBody(
                      children: <Widget>[
                        const Text('ID de Organización Actual:', style: TextStyle(fontWeight: FontWeight.bold)),
                        SelectableText(AppState.currentUser?.organizationId ?? 'No disponible'),
                        const Divider(height: 24),
                        const Text('Parámetros de la Organización:', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        if (AppState.parameters.isEmpty)
                          const Text('No hay parámetros cargados en la sesión.')
                        else
                          ...AppState.parameters.map((param) {
                            final value = param['value_boolean']?.toString() ??
                                          param['value_integer']?.toString() ??
                                          param['value_float']?.toString() ??
                                          param['value_text'] ??
                                          param['value_date']?.toString() ??
                                          param['value_json']?.toString() ??
                                          'No establecido';
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4.0),
                              child: RichText(
                                text: TextSpan(
                                  style: Theme.of(context).textTheme.bodyMedium,
                                  children: <TextSpan>[
                                    TextSpan(text: '${param['parameter_id'] ?? 'N/A'}: ', style: const TextStyle(fontWeight: FontWeight.bold)),
                                    TextSpan(text: value),
                                  ],
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cerrar'),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      // Se envuelve el Drawer en un StatefulBuilder.
      // Esto le da su propio estado y permite que se reconstruya para reflejar
      // cambios en AppState (como la foto de perfil actualizada) sin tener que
      // redibujar toda la pantalla principal.
      drawer: StatefulBuilder(
        builder: (context, setState) {
          // ¡ESTA ES LA CLAVE! Leemos AppState.currentUser directamente aquí.
          // Cada vez que el drawer se abre, obtiene la información más fresca.
          final updatedUser = AppState.currentUser;
          return Drawer(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      UserAccountsDrawerHeader(
                        accountName: Text(updatedUser?.name ?? 'Cargando...'),
                        accountEmail: Text(updatedUser?.organizationName ?? 'Organización'),
                        currentAccountPicture: (updatedUser?.photoUrl != null && updatedUser!.photoUrl!.isNotEmpty)
                            ? CircleAvatar(
                                // Aquí está la clave: usamos la URL de la foto del usuario actualizado.
                                backgroundImage: NetworkImage(updatedUser.photoUrl!),
                              )
                            : CircleAvatar(
                            backgroundColor: updatedUser?.role == 'security' ? Colors.blue.shade700 : null,
                            child: updatedUser?.role == 'security'
                                ? const Icon(
                                    Icons.shield,
                                    color: Colors.white,
                                  )
                                : Text(
                                    updatedUser?.name.isNotEmpty == true ? updatedUser!.name.substring(0, 1).toUpperCase() : 'U',
                                  ),
                          ),
                      ),
                      ..._features.where((feature) => feature['is_menu_item'] == true)
                      .map((feature) {
                    final i18n = Provider.of<I18nProvider>(context, listen: false);
                    // Validar si icon_code_point es nulo y usar un ícono por defecto si es así.
                    final description = (feature['description'] as String?) ?? (feature['feature_name'] as String?) ?? 'features.unknown';
                    final featureName = i18n.t(description);
                    final iconCodePoint = feature['icon_code_point'] as int?;
                    IconData icon;
                    if (iconCodePoint != null) {
                      icon = IconData(iconCodePoint, fontFamily: 'MaterialIcons');
                    } else {
                      // Fallback to an icon based on the feature name
                      final nameLower = featureName.toLowerCase();
                      if (nameLower.contains('residente')) {
                        icon = Icons.people_outline;
                      } else if (nameLower.contains('token') || nameLower.contains('seguridad')) {
                        icon = Icons.qr_code_scanner;
                      } else if (nameLower.contains('validar') || nameLower.contains('pago')) {
                        icon = Icons.account_balance_wallet;
                      } else if (nameLower.contains('ticket') || nameLower.contains('incidente')) {
                        icon = Icons.comment; // Ícono para comentar tickets
                      } else if (nameLower.contains('configuración') || nameLower.contains('parámetros') || nameLower.contains('inicialización')) {
                        icon = Icons.settings;
                      } else if (nameLower.contains('ubicaciones')) {
                        icon = Icons.public; // Ícono de globo terráqueo para ubicaciones
                      } else if (nameLower.contains('organiza')) {
                        icon = Icons.corporate_fare; // Ícono para organización
                      } else if (nameLower.contains('perfil')) {
                        icon = Icons.person_outline;
                      } else {
                        icon = Icons.chevron_right; // Default fallback
                      }
                    }

                    return Tooltip(
                      message: 'feature_code: ${feature['feature_code'] ?? 'NO_CODE'}',
                      child: ListTile(
                          leading: Icon(icon),
                          title: Text(featureName.isNotEmpty ? featureName : 'Opción sin nombre'),
                          onTap: () {
                            final code = feature['feature_code'] as String? ?? '';
                            _onFeatureSelected(code, featureName);
                          },
                      ),
                    );
                      }),
                      const Divider(),
                      Builder(
                        builder: (context) {
                          final i18n = Provider.of<I18nProvider>(context, listen: false);
                          return ListTile(
                            leading: const Icon(Icons.logout),
                            title: Text(i18n.t('navigation.logout')),
                            onTap: () async {
                              // Limpiar datos de localStorage
                              await StorageService.clearAll();
                              // Limpiar datos de memoria
                              AppState.currentUser = null;
                              AppState.parameters = [];
                              // Navegar al login
                              _navigateToLogin();
                            },
                          );
                        },
                      ),
                    ],
                  ),
          );
        },
      ),
      body: _selectedScreen,
    );
  }
}
