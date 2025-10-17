import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flexisuite_portal/models/app_state.dart';
import 'package:flexisuite_shared/flexisuite_shared.dart';
import 'package:flexisuite_portal/widgets/profile_photo_picker.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = true;
  Map<String, dynamic> _profileData = {};
  List<LocationNode> _locationTree = [];
  String? _selectedLocationId;
  final _locationPathController = TextEditingController();

  // Controllers for form fields
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _birthDateController = TextEditingController();
  final _bioController = TextEditingController();
  final _photoUrlController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _condoController = TextEditingController();
  final _floorController = TextEditingController();
  final _unitNumberController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isPrivate = false;
  bool _chatOptIn = false;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    // No usamos setState aquí para evitar reconstrucciones prematuras.
    // Los datos se cargarán en las variables de estado y luego se usarán.
    try {
      final profileFuture = _loadProfileData();
      final locationsFuture = _loadLocations();

      await Future.wait([profileFuture, locationsFuture]);

      // Solo después de que todo esté cargado, llamamos a setState.
      // Esto asegura que _profileData esté lleno antes de que _updateControllersWithProfileData se use.
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: SelectableText('Error al cargar datos iniciales: $error'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        // Ahora sí, actualizamos la UI una sola vez.
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadLocations() async {
    final result = await Supabase.instance.client.rpc(
      'get_locations_tree', // Corregido: nombre de la función en plural
      params: {
        'p_organization_id': AppState.currentUser!.organizationId,
      },
    );

    if (mounted) {
      final flatLocations = List<Map<String, dynamic>>.from(result ?? []);
      setState(() {
        _locationTree = buildLocationTree(flatLocations);
      });
    }
  }

  Future<void> _loadProfileData() async {
    final result = await Supabase.instance.client.rpc(
      'manage_user_profile',
      params: {
        'p_action': 'select',
        'p_user_id': AppState.currentUser!.id,
      },
    );

    if (mounted) {
      if (result is List && result.isNotEmpty) {
        _profileData = result[0] as Map<String, dynamic>;
      } else if (result is Map) {
        _profileData = result as Map<String, dynamic>;
      } else {
        throw Exception("Unexpected data format from server: $result");
      }
    }
  }

  void _updateControllersWithProfileData() {
      // Esta función ahora se llamará dentro del `build` si los datos están listos,
      // garantizando que se ejecuta después de que `_profileData` tiene contenido.

      _firstNameController.text = _profileData['first_name'] ?? '';
      _lastNameController.text = _profileData['last_name'] ?? '';
      _birthDateController.text = _profileData['birth_date'] ?? '';
      _bioController.text = _profileData['bio'] ?? '';
      _photoUrlController.text = _profileData['photo_url'] ?? '';
      _emailController.text = _profileData['email'] ?? '';
      _phoneController.text = _profileData['phone'] ?? '';
      _selectedLocationId = _profileData['location_id'];

      // Lógica para extraer el path_text del JSON.
      final locationPathData = _profileData['location_path']; // <-- CORRECCIÓN: El campo se llama 'location_path'
      if (locationPathData is Map<String, dynamic> && locationPathData.containsKey('path_text')) {
        _locationPathController.text = locationPathData['path_text'] as String? ?? '';
      }

      _condoController.text = _profileData['condo'] ?? '';
      _floorController.text = _profileData['floor'] ?? '';
      _unitNumberController.text = _profileData['unit_number'] ?? '';
      _isPrivate = _profileData['is_private'] ?? false;
      _chatOptIn = _profileData['chat_opt_in'] ?? false;

  }
  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      final paramsToSend = {
        'p_action': 'update',
        'p_user_id': AppState.currentUser!.id,
        'p_first_name': _firstNameController.text,
        'p_last_name': _lastNameController.text,
        'p_birth_date': _birthDateController.text.isNotEmpty ? _birthDateController.text : null,
        'p_bio': _bioController.text,
        'p_address': null, // <-- AÑADIMOS EL PARÁMETRO FALTANTE
        'p_email': _emailController.text,
        'p_phone': _phoneController.text,
        'p_location_id': _selectedLocationId,
        'p_condo': _condoController.text,
        'p_floor': _floorController.text,
        'p_unit_number': _unitNumberController.text,
        'p_password': _passwordController.text.isNotEmpty ? _passwordController.text : null,
        'p_is_private': _isPrivate,
        'p_chat_opt_in': _chatOptIn,
        'p_photo_url': _photoUrlController.text,
        'p_profile_picture': _photoUrlController.text.isNotEmpty
            ? _photoUrlController.text.split('/').last.split('?').first
            : null,
      };

      await Supabase.instance.client.rpc(
        'manage_user_profile',
        params: paramsToSend,
      );

      if (mounted) {
        // Actualizar el AppState para que el Drawer refleje la nueva foto
        final currentUser = AppState.currentUser;
        if (currentUser != null) {
          // Creamos un nuevo objeto UserModel con la información actualizada (nombre y foto)
          // y lo asignamos al estado global. Esto notificará a otros widgets, como el Drawer.
          AppState.currentUser = UserModel(id: currentUser.id, name: '${_firstNameController.text} ${_lastNameController.text}'.trim(), role: currentUser.role, organizationId: currentUser.organizationId, organizationName: currentUser.organizationName, photoUrl: _photoUrlController.text);
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perfil actualizado correctamente.'),
            backgroundColor: Colors.green,
          ),
        );

        // Después de guardar, volvemos a cargar los datos desde la base de datos
        // para asegurar que la pantalla refleje la información más reciente.
        await _loadProfileData();
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: SelectableText('Error al guardar el perfil: $error'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      // Esta sección se ejecuta siempre, tanto en éxito como en error.
      // Nos aseguramos de detener el indicador de carga.
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _uploadProfilePicture(Uint8List fileBytes, String fileName) async {
    setState(() {
      _isLoading = true;
    });

    // Implementación de subida segura a través de una Edge Function.
    // Esto evita exponer las políticas del bucket de Storage en el lado del cliente.
    try {
      final fileExt = fileName.split('.').last;
      final response = await Supabase.instance.client.functions.invoke(
        'upload-profile-picture', // Nombre de la Edge Function
        body: {
          'file_bytes': fileBytes,
          'file_ext': fileExt,
          // La Edge Function obtendrá el user_id del token de autenticación si se usa Supabase Auth,
          // o se puede pasar explícitamente si se usa un sistema propio.
          // Por ahora, asumimos que la función puede derivar el usuario.
        },
      );

      if (response.status != 200) {
        throw Exception('Error en la Edge Function: ${response.data}');
      }

      final imageUrl = response.data['public_url'] as String;

      if (mounted) {
        setState(() {
          _photoUrlController.text = imageUrl;
        });
        // Una vez que la URL está actualizada en el controlador, guardamos el perfil.
        await _saveProfile();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: SelectableText('Error al subir la foto: $error'),
            backgroundColor: Colors.red,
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
    final readOnlyColor = Colors.yellow.shade100;
    final inputDecoration = InputDecoration(
      border: const OutlineInputBorder(),
      filled: true,
      fillColor: readOnlyColor,
    );
    final editableInputDecoration = inputDecoration.copyWith(fillColor: Colors.transparent);

    // Llama a la actualización de los controladores aquí, dentro del build,
    // solo si no estamos cargando y ya tenemos datos. Esto asegura que los
    // campos se llenen correctamente después de la carga inicial.
    if (!_isLoading && _profileData.isNotEmpty) {
      _updateControllersWithProfileData();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Editar Perfil'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      children: [
                        ProfilePhotoPicker(
                          initialImageUrl: _photoUrlController.text,
                          onPhotoPicked: (fileBytes, fileName) {
                            _uploadProfilePicture(fileBytes, fileName);
                          },
                        ),
                        const SizedBox(height: 24),
                        Card(
                          elevation: 2,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Información Personal', style: Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _firstNameController,
                                  decoration: editableInputDecoration.copyWith(labelText: 'Nombre'),
                                  validator: (value) {
                                    if (value == null || value.isEmpty) {
                                      return 'Este campo es requerido';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _lastNameController,
                                  decoration: editableInputDecoration.copyWith(labelText: 'Apellido'),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _birthDateController,
                                  decoration: editableInputDecoration.copyWith(labelText: 'Fecha de Nacimiento'),
                                  onTap: () async {
                                    FocusScope.of(context).requestFocus(FocusNode());
                                    final date = await showDatePicker(
                                      context: context,
                                      initialDate: DateTime.now(),
                                      firstDate: DateTime(1900),
                                      lastDate: DateTime.now(),
                                    );
                                    if (date != null) {
                                      _birthDateController.text = date.toIso8601String().split('T').first;
                                    }
                                  },
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _bioController,
                                  decoration: editableInputDecoration.copyWith(labelText: 'Biografía'),
                                  maxLines: 3,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Card(
                          elevation: 2,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Contacto', style: Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _emailController,
                                  decoration: inputDecoration.copyWith(labelText: 'Correo Electrónico'),
                                  readOnly: true,
                                  validator: (value) {
                                    if (value == null || value.isEmpty || !value.contains('@')) {
                                      return 'Ingrese un correo válido';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _phoneController,
                                  decoration: inputDecoration.copyWith(labelText: 'Teléfono'),
                                  readOnly: true, // Hacemos que el teléfono sea de solo lectura
                                ),
                              ],
                            ),
                          ),
                        ),
                        Card(
                          elevation: 2,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Ubicación y Dirección', style: Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 16),
                                TextFormField(
                                    controller: _locationPathController,
                                    readOnly: true, // Campo protegido (solo lectura)
                                    decoration: inputDecoration.copyWith( // Usamos la decoración de solo lectura
                                      labelText: 'Ubicación Asignada',
                                    ),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _condoController,
                                  decoration: editableInputDecoration.copyWith(labelText: 'Condominio'),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _floorController,
                                  decoration: editableInputDecoration.copyWith(labelText: 'Piso'),
                                ),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _unitNumberController,
                                  decoration: editableInputDecoration.copyWith(labelText: 'Número de Unidad/Casa'),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Card(
                          elevation: 2,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(16.0),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Seguridad y Privacidad', style: Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 16),
                                TextFormField(
                                  controller: _passwordController,
                                  decoration: editableInputDecoration.copyWith(labelText: 'Nueva Contraseña'),
                                  obscureText: true,
                                  validator: (value) {
                                    if (value != null && value.isNotEmpty && value.length < 8) {
                                      return 'La contraseña debe tener al menos 8 caracteres';
                                    }
                                    return null;
                                  },
                                ),
                                const SizedBox(height: 16),
                                CheckboxListTile(
                                  title: const Text('Cuenta Privada'),
                                  value: _isPrivate,
                                  onChanged: (value) {
                                    setState(() {
                                      _isPrivate = value ?? false;
                                    });
                                  },
                                ),
                                CheckboxListTile(
                                  title: const Text('Recibir Notificaciones de Chat'),
                                  value: _chatOptIn,
                                  onChanged: (value) {
                                    setState(() {
                                      _chatOptIn = value ?? false;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(),
                              child: const Text('Cancelar'),
                            ),
                            const SizedBox(width: 10),
                            ElevatedButton(
                              onPressed: _isLoading ? null : _saveProfile,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                                textStyle: const TextStyle(fontSize: 16),
                              ),
                              child: _isLoading
                                  ? const CircularProgressIndicator(color: Colors.white)
                                  : const Text('Guardar Cambios'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}