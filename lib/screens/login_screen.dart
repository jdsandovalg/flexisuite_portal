import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flexisuite_portal/screens/main_screen.dart'; // Changed import
import 'package:flexisuite_portal/models/app_state.dart'; // New import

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
        // The result from RPC is the JSON object itself.
        final data = result as Map<String, dynamic>? ?? {};

        if (data['success'] == true && data.containsKey('user') && data['user'] != null) {
          // Login successful, parse and store user data
            final user = UserModel.fromJson(data['user'] as Map<String, dynamic>);
            // --- DEBUG: Imprime la URL de la foto en la consola para validar ---
            print('>>>>>> DEBUG: URL de la foto desde el login: ${user.photoUrl}');
            AppState.currentUser = user;

            // 1. Cargar parámetros a memoria al iniciar sesión
            final paramsResponse = await Supabase.instance.client.rpc(
              'manage_org_parameters',
              params: {'p_action': 'list', 'p_org_id': user.organizationId},
            );
            if (paramsResponse is List) {
              AppState.parameters = List<Map<String, dynamic>>.from(paramsResponse);
            }
            if (mounted) {
            }

            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Bienvenido ${user.name}! Tu rol es ${user.role}.'),
              ),
            );
            // Navigate to MainScreen and remove previous routes
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(
                builder: (context) => const MainScreen(),
              ),
              (route) => false,
            );
        } else {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Error de inicio de sesión'),
              content: SelectableText(data['message']?.toString() ?? 'Error desconocido'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  autofocus: true, // <-- AQUÍ ESTÁ LA MAGIA
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
      }
    } catch (error) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Error inesperado'),
            content: SelectableText(error.toString()),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                autofocus: true, // <-- Y AQUÍ TAMBIÉN
                child: const Text('OK'),
              ),
            ],
          ),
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

  @override
  Widget build(BuildContext context) {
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
                  // Logo aquí
                  Image.asset(
                    'assets/logo.png',
                    height: 100, // Ajusta el tamaño según sea necesario
                  ),
                  const SizedBox(height: 20), // Espacio entre el logo y el campo de correo electrónico

                  TextFormField(
                    controller: _emailController,
                    decoration: const InputDecoration(labelText: 'Correo electrónico'),
                    validator: (value) {
                      if (value == null || value.isEmpty || !value.contains('@')) {
                        return 'Ingrese un correo válido';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _passwordController,
                    decoration: const InputDecoration(labelText: 'Contraseña'),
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
                          : const Text("Ingresar"),
                    ),
                  ),
                  const SizedBox(height: 20),
                  // Row(
                  //   mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  //   children: [
                  //     TextButton(
                  //       onPressed: () {
                  //         // Aquí iría navegación a pantalla Crear Usuario
                  //       },
                  //       child: const Text("Crear Usuario"),
                  //     ),
                  //     TextButton(
                  //       onPressed: () {
                  //         // Aquí iría navegación a pantalla Olvidé mi Contraseña
                  //       },
                  //       child: const Text("Olvidé mi Contraseña"),
                  //     ),
                  //   ],
                  // ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
