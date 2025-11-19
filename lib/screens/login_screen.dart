import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'package:flexisuite_portal/screens/main_screen.dart';
import 'package:flexisuite_portal/models/app_state.dart';
import 'package:flexisuite_portal/services/storage_service.dart';
import 'package:flexisuite_portal/providers/i18n_provider.dart';
import 'package:flexisuite_portal/services/notification_service.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  Future<void> _login() async {
    final i18n = Provider.of<I18nProvider>(context, listen: false);
    
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
    });

    final email = _emailController.text;
    final password = _passwordController.text;

    try {
      final result = await Supabase.instance.client.rpc(
        'validate_user_login',
        params: {
          'p_email': email,
          'p_password': password,
        },
      );

      if (mounted) {
        final data = result as Map<String, dynamic>? ?? {};

        if (data['success'] == true && data.containsKey('profiles')) {
          final profiles = List<Map<String, dynamic>>.from(data['profiles']);

          if (profiles.isEmpty) {
            NotificationService.showWarning(i18n.t('login.errors.noProfiles'));
          } else if (profiles.length == 1) {
            await _proceedToLogin(profiles.first);
          } else {
            final selectedProfile = await _showProfileSelectionDialog(profiles);
            if (selectedProfile != null) {
              await _proceedToLogin(selectedProfile);
            }
          }
        } else {
          NotificationService.showError(
            data['message']?.toString() ?? i18n.t('login.errors.invalidCredentials')
          );
        }
      }
   } catch (error) {
      if (mounted) {
        NotificationService.showError(
          '${i18n.t('common.error')}: ${error.toString()}'
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _proceedToLogin(Map<String, dynamic> profileData) async {
    final i18n = Provider.of<I18nProvider>(context, listen: false);
    
    try {
      final user = UserModel.fromJson(profileData);
      AppState.currentUser = user;

      await StorageService.saveUser(profileData);

      final paramsResponse = await Supabase.instance.client.rpc(
        'manage_org_parameters',
        params: {'p_action': 'list', 'p_org_id': user.organizationId},
      );
      if (paramsResponse is List) {
        AppState.parameters = List<Map<String, dynamic>>.from(paramsResponse);
        await StorageService.saveParameters(AppState.parameters);
      }

      if (!mounted) return;

      NotificationService.showSuccess(
        i18n.t('login.success.welcome', {'name': user.name})
      );

      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const MainScreen()),
        (route) => false,
      );
    } catch (e) {
      if (mounted) {
        NotificationService.showError(
          '${i18n.t('common.error')}: ${e.toString()}'
        );
      }
    }
  }

  Future<Map<String, dynamic>?> _showProfileSelectionDialog(List<Map<String, dynamic>> profiles) {
    final i18n = Provider.of<I18nProvider>(context, listen: false);
    
    return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text(i18n.t('login.selectProfile')),
          content: SizedBox(
            width: 400,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: profiles.length,
              itemBuilder: (context, index) {
                final profile = profiles[index];
                final role = profile['role'] ?? 'N/A';
                final orgName = profile['organization_name'] ?? i18n.t('login.organization');
                final roleBorderColor = _getRoleBorderColor(role.toString());                
                final roleCardColor = _getRoleCardColor(role.toString());

                return Card(
                  elevation: 2,
                  margin: const EdgeInsets.symmetric(vertical: 8.0),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                    side: BorderSide(color: roleBorderColor.withOpacity(0.5), width: 1.0),
                  ),                  
                  color: index.isEven ? roleCardColor : _getAlternateCardColor(role.toString()),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      Navigator.of(context).pop(profile);
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border(
                          left: BorderSide(
                            color: roleBorderColor,
                            width: 6.0,
                          ),
                        ),
                      ),
                      child: ListTile(
                        title: Text(
                          '${i18n.t('login.role')}: ${role.toString().toUpperCase()}',
                          style: const TextStyle(fontWeight: FontWeight.bold)
                        ),
                        subtitle: Text(orgName, style: TextStyle(color: Colors.grey.shade700)),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  Color _getAlternateCardColor(String role) {
    switch (role.toLowerCase()) {
      case 'resident':
        return Colors.orange.shade50;
      case 'security':
        return Colors.yellow.shade50;
      case 'admin':
        return Colors.purple.shade50;
      case 'owner':
        return Colors.blue.shade50;
      default:
        return Colors.grey.shade100;
    }
  }
  
  Color _getRoleBorderColor(String role) {
    switch (role.toLowerCase()) {
      case 'resident':
        return Colors.blue.shade700;
      case 'security':
        return Colors.green.shade700;
      case 'admin':
        return Colors.red.shade700;
      case 'owner':
        return Colors.purple.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  Color _getRoleCardColor(String role) {
    switch (role.toLowerCase()) {
      case 'resident':
        return Colors.blue.shade50;
      case 'security':
        return Colors.green.shade50;
      case 'admin':
        return Colors.red.shade50;
      case 'owner':
        return Colors.purple.shade50;
      default:
        return Colors.grey.shade50;
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = Provider.of<I18nProvider>(context);
    
    return Scaffold(
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    'assets/logo.png',
                    height: 100,
                  ),
                  const SizedBox(height: 20),

                  TextFormField(
                    controller: _emailController,
                    decoration: InputDecoration(
                      labelText: i18n.t('login.email'),
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty || !value.contains('@')) {
                        return i18n.t('errors.validation.email');
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _passwordController,
                    decoration: InputDecoration(
                      labelText: i18n.t('login.password'),
                      border: const OutlineInputBorder(),
                    ),
                    obscureText: true,
                    onEditingComplete: _isLoading ? null : _login,
                  ),
                  const SizedBox(height: 30),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        if (!_isLoading) {
                          _login();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      child: _isLoading
                          ? const CircularProgressIndicator(color: Colors.white)
                          : Text(i18n.t('login.button')),
                    ),
                  ),
                  const SizedBox(height: 20),
                  
                  // Language Selector Minimalista
                  if (i18n.supportedLocales.isNotEmpty)
                    InkWell(
                      onTap: () {
                        final currentIndex = i18n.supportedLocales.indexWhere(
                          (locale) => locale['code'] == i18n.locale
                        );
                        final nextIndex = (currentIndex + 1) % i18n.supportedLocales.length;
                        final nextLocale = i18n.supportedLocales[nextIndex]['code'];
                        if (nextLocale != null) {
                          i18n.setLocale(nextLocale);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.language, size: 18, color: Colors.grey),
                            const SizedBox(width: 8),
                            Text(
                              _getLanguageEmoji(i18n.locale) + ' ' + 
                              (i18n.supportedLocales.firstWhere(
                                (l) => l['code'] == i18n.locale,
                                orElse: () => {'nativeName': i18n.locale}
                              )['nativeName'] ?? i18n.locale),
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey.shade700,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
  
  String _getLanguageEmoji(String langCode) {
    switch (langCode) {
      case 'es':
        return '🇪🇸';
      case 'en':
        return '🇺🇸';
      case 'fr':
        return '🇫🇷';
      case 'pt':
        return '🇵🇹';
      case 'de':
        return '🇩🇪';
      default:
        return '🌐';
    }
  }
}
