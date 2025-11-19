import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import 'package:flutter_fancy_tree_view/flutter_fancy_tree_view.dart';
import 'package:flexisuite_shared/flexisuite_shared.dart';
import '../models/app_state.dart';
import '../providers/i18n_provider.dart';
import '../services/notification_service.dart';

class UserApprovalScreen extends StatefulWidget {
  const UserApprovalScreen({super.key});

  @override
  _UserApprovalScreenState createState() => _UserApprovalScreenState();
}

class _UserApprovalScreenState extends State<UserApprovalScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _pendingUsers = [];
  List<LocationNode> _locationTree = []; // Para el TreeView
  Map<String, dynamic>? _selectedUser;
  String? _selectedLocationId; // Para el valor del dropdown
  final _locationPathController = TextEditingController();
  final _codigoLegaController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      await Future.wait([
        _fetchPendingUsers(),
        _fetchLocations(),
      ]);
    } catch (e) {
      // El error ya se maneja en las funciones individuales
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _fetchPendingUsers() async {
    setState(() {
      _isLoading = true;
      _selectedUser = null;
    });
    try {
      final response = await Supabase.instance.client.rpc(
        'get_pending_users',
      );
      if (mounted) {
        setState(() {
          _pendingUsers = List<Map<String, dynamic>>.from(response ?? []);
        });
      }
    } catch (error) {
      if (mounted) {
        final i18n = Provider.of<I18nProvider>(context, listen: false);
        NotificationService.showError(i18n.t('userApproval.errors.loadFailed'));
      }
    }
  }

  Future<void> _fetchLocations() async {
    try {
      final response = await Supabase.instance.client.rpc(
        'get_locations_tree', // Corregido: nombre de la función en plural
        params: {'p_organization_id': AppState.currentUser!.organizationId},
      );
      if (mounted) {
        final flatLocations = List<Map<String, dynamic>>.from(response ?? []);
        setState(() {
          _locationTree = buildLocationTree(flatLocations);
        });
      }
    } catch (error) {
      // No mostramos un SnackBar aquí para no ser intrusivos, pero logueamos el error.
      print('Error al cargar ubicaciones: $error');
    }
  }

  void _selectUser(Map<String, dynamic> user) {
    setState(() {
      _selectedUser = user;
      // Reseteamos la ubicación seleccionada cada vez que se cambia de usuario.
      _locationPathController.clear();
      _codigoLegaController.clear();
      _selectedLocationId = null;
    });
  }

  Future<void> _approveUser() async {
    if (_selectedUser == null) return;

    final i18n = Provider.of<I18nProvider>(context, listen: false);

    setState(() => _isLoading = true);

    // Validación para asegurar que se ha seleccionado una ubicación.
    if (_selectedLocationId == null) {
      NotificationService.showWarning(i18n.t('userApproval.errors.noLocationSelected'));
      setState(() => _isLoading = false);
      return;
    }
    // Validación para el nuevo campo codigo_lega
    if (_codigoLegaController.text.isEmpty) {
      NotificationService.showWarning('Debe ingresar el Código Lega.'); // TODO: agregar a traducciones
      setState(() => _isLoading = false);
      return;
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'approve_user_for_organization',
        params: {
          'p_user_id': _selectedUser!['id'],
          'p_admin_org_id': AppState.currentUser!.organizationId,
          'p_location_id': _selectedLocationId,
          'p_codigo_lega': _codigoLegaController.text,
        },
      );

      if (mounted) {
        if (response['success'] == true) {
          NotificationService.showSuccess(i18n.t('userApproval.success.userApproved'));
        } else {
          NotificationService.showError(response['message'] ?? i18n.t('common.error'));
        }
        _loadInitialData(); // Recargar toda la data para que el usuario desaparezca de pendientes.
      }
    } catch (error) {
      if (mounted) {
        NotificationService.showError(i18n.t('userApproval.errors.approveFailed'));
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Aprobación de Usuarios'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),            
            onPressed: _loadInitialData,
            tooltip: 'Refrescar',
          ),
        ],
      ),
      body: _isLoading && _pendingUsers.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                // Panel Izquierdo: Lista de Usuarios Pendientes
                Expanded(
                  flex: 2,
                  child: _pendingUsers.isEmpty
                      ? const Center(child: Text('No hay usuarios pendientes de aprobación.'))
                      : ListView.builder(
                          itemCount: _pendingUsers.length,
                          itemBuilder: (context, index) {
                            final user = _pendingUsers[index];
                            final isSelected = _selectedUser != null && _selectedUser!['id'] == user['id'];
                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              color: isSelected ? Theme.of(context).colorScheme.primary.withOpacity(0.1) : null,
                              child: ListTile(
                                title: Text('${user['first_name']} ${user['last_name']}'),
                                subtitle: Text(user['email'] ?? 'Sin correo'),
                                onTap: () => _selectUser(user),
                              ),
                            );
                          },
                        ),
                ),
                const VerticalDivider(width: 1),
                // Panel Derecho: Detalle del Usuario
                Expanded(
                  flex: 3,
                  child: _selectedUser == null
                      ? const Center(child: Text('Seleccione un usuario para ver los detalles.'))
                      : Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Detalle del Usuario', style: Theme.of(context).textTheme.headlineSmall),
                              const SizedBox(height: 16),
                              _buildDetailRow('Nombre:', '${_selectedUser!['first_name']} ${_selectedUser!['last_name']}'),
                              _buildDetailRow('Correo:', _selectedUser!['email']),
                              _buildDetailRow('Teléfono:', _selectedUser!['phone']),
                              const Divider(height: 24),
                              Text('Ubicación Registrada', style: Theme.of(context).textTheme.titleMedium),
                              _buildDetailRow('Dirección:', _selectedUser!['address']),
                              _buildDetailRow('Condominio:', _selectedUser!['condo']),
                              _buildDetailRow('Piso:', _selectedUser!['floor']),
                              _buildDetailRow('Unidad/Casa:', _selectedUser!['unit_number']),
                              const SizedBox(height: 24),
                              TextFormField(
                                controller: _locationPathController,
                                readOnly: true,
                                decoration: const InputDecoration(
                                  labelText: 'Asignar a Ubicación',
                                  border: OutlineInputBorder(),
                                  suffixIcon: Icon(Icons.search),
                                ),
                                onTap: () async {
                                  final selectedLocation = await showDialog<Map<String, dynamic>>(
                                    context: context,
                                    // Usamos un diálogo más grande para el árbol
                                    builder: (_) => Dialog(
                                      child: LocationTreeSearchDialog(locationTree: _locationTree),
                                    ),
                                  );

                                  if (selectedLocation != null) {
                                    setState(() {
                                      _selectedLocationId = selectedLocation['id'];
                                      // Construir path_text desde el selectedLocation si no existe
                                      _locationPathController.text = selectedLocation['path_text'] ?? selectedLocation['name'] ?? 'N/A';
                                    });
                                  }
                                },
                              ),
                              const SizedBox(height: 16),
                              TextFormField(
                                controller: _codigoLegaController,
                                decoration: const InputDecoration(
                                  labelText: 'Código Legacy o Heredado (Obligatorio)',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const Spacer(),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton.icon(
                                  icon: const Icon(Icons.check_circle_outline),
                                  label: const Text('Aprobar y Asociar a esta Organización'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.green,
                                    padding: const EdgeInsets.symmetric(vertical: 16),
                                  ),
                                  onPressed: _isLoading ? null : _approveUser,
                                ),
                              ),
                              if (_isLoading && _selectedUser != null)
                                const Padding(
                                  padding: EdgeInsets.only(top: 8.0),
                                  child: Center(child: CircularProgressIndicator()),
                                ),
                            ],
                          ),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildDetailRow(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
          const SizedBox(width: 8),
          Expanded(child: SelectableText(value ?? 'N/A')),
        ],
      ),
    );
  }
}

/// Un diálogo que muestra el árbol de ubicaciones para la selección.
class LocationTreeSearchDialog extends StatefulWidget {
  final List<LocationNode> locationTree;

  const LocationTreeSearchDialog({super.key, required this.locationTree});

  @override
  State<LocationTreeSearchDialog> createState() => _LocationTreeSearchDialogState();
}

class _LocationTreeSearchDialogState extends State<LocationTreeSearchDialog> {
  late final TreeController<LocationNode> _treeController;

  @override
  void initState() {
    super.initState();
    _treeController = TreeController<LocationNode>(
      roots: widget.locationTree,
      childrenProvider: (node) => node.children,
    );
  }

  @override
  void dispose() {
    _treeController.dispose();
    super.dispose();
  }

  // Helper para construir el path completo de una ubicación
  String _buildLocationPath(LocationNode node) {
    final List<String> pathParts = [];
    
    // Agregar el nombre del nodo actual
    pathParts.add(node.name);
    
    // Recorrer hacia arriba buscando los padres
    LocationNode? currentNode = node;
    while (currentNode?.parentId != null) {
      // Buscar el nodo padre en el árbol
      final parent = _findNodeById(widget.locationTree, currentNode!.parentId!);
      if (parent != null) {
        pathParts.insert(0, parent.name); // Insertar al inicio para mantener orden
        currentNode = parent;
      } else {
        break;
      }
    }
    
    return pathParts.join(' / ');
  }

  // Helper para buscar un nodo por ID en el árbol
  LocationNode? _findNodeById(List<LocationNode> nodes, String id) {
    for (var node in nodes) {
      if (node.id == id) {
        return node;
      }
      if (node.children.isNotEmpty) {
        final found = _findNodeById(node.children, id);
        if (found != null) return found;
      }
    }
    return null;
  }

  IconData _getIconForNodeType(String? type) {
    switch (type?.toLowerCase()) {
      case 'country': return Icons.public;
      case 'state': return Icons.map;
      case 'region': return Icons.travel_explore;
      case 'city': return Icons.location_city;
      case 'residential': return Icons.home_work;
      case 'condo': return Icons.domain;
      case 'tower': case 'building': return Icons.apartment;
      case 'floor': return Icons.layers;
      case 'common_area': case 'salon': return Icons.celebration;
      default: return Icons.place;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: MediaQuery.of(context).size.width * 0.5, // 50% del ancho de la pantalla
      height: MediaQuery.of(context).size.height * 0.7, // 70% de la altura
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Seleccionar Ubicación', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          const Text('Haz doble clic en una ubicación para seleccionarla.'),
          const Divider(),
          Expanded(
            child: TreeView<LocationNode>(
              treeController: _treeController,
              nodeBuilder: (context, entry) {
                final node = entry.node;
                return TreeIndentation(
                  entry: entry,
                  child: InkWell(
                    onDoubleTap: () {
                      // Al hacer doble clic, se selecciona y se cierra el diálogo.
                      // Agregar el path_text calculado al data
                      final dataWithPath = Map<String, dynamic>.from(node.data);
                      dataWithPath['path_text'] = _buildLocationPath(node);
                      Navigator.of(context).pop(dataWithPath);
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(4.0),
                      child: Row(
                        children: [
                          FolderButton(
                            isOpen: entry.isExpanded,
                            onPressed: entry.hasChildren ? () => _treeController.toggleExpansion(node) : null,
                          ),
                          Icon(_getIconForNodeType(node.data['type']), size: 18),
                          const SizedBox(width: 8),
                          Expanded(child: Text(node.name)),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Divider(),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancelar'),
              ),
            ],
          )
        ],
      ),
    );
  }
}