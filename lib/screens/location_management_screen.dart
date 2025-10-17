import 'package:flutter/material.dart';
import 'package:flutter_fancy_tree_view/flutter_fancy_tree_view.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_state.dart';
import 'package:flexisuite_shared/flexisuite_shared.dart'; // 1. Importamos el paquete compartido

class LocationManagementScreen extends StatefulWidget {
  const LocationManagementScreen({Key? key}) : super(key: key);

  @override
  State<LocationManagementScreen> createState() => _LocationManagementScreenState();
}

class _LocationManagementScreenState extends State<LocationManagementScreen> {
  bool _isLoading = true;
  List<LocationNode> _locationTree = [];
  List<Map<String, dynamic>> _flatLocations = []; // Lista plana para búsquedas
  final Map<String, LocationNode> _nodesMap = {}; // Mapa para acceso rápido a nodos
  List<Map<String, dynamic>> _globalFlatLocationsForSearch = []; // Lista para la búsqueda de padres globales
  LocationNode? _selectedNode;

  late final TreeController<LocationNode> _treeController;
  String _viewMode = 'org'; // 'org' o 'global'

  @override
  void initState() {
    super.initState();
    _treeController = TreeController<LocationNode>(
      roots: _locationTree,
      parentProvider: (node) => _nodesMap[node.parentId], // Usamos el mapa para una búsqueda instantánea
      childrenProvider: (node) => node.children,
    );
    _initialize();
  }

  Future<void> _initialize() async {
    await Future.wait([
      _fetchLocationTree(),
      _fetchGlobalLocationsForSearch(), // Precargamos las ubicaciones globales para la búsqueda
    ]);
  }

  @override
  void dispose() {
    _treeController.dispose();
    super.dispose();
  }

  LocationNode? _getParent(String? parentId) {
    if (parentId == null) return null;
    // La búsqueda ahora es mucho más eficiente usando el mapa.
    return _nodesMap[parentId];
  }

  String? _getGlobalOrgId() {
    try {
      // DEBUG: Imprime la lista completa de parámetros para verificar su contenido.
      print('>>>>>> DEBUG: Parámetros disponibles en AppState: ${AppState.parameters}');

      final param = AppState.parameters.firstWhere(
        // Hacemos la búsqueda insensible a mayúsculas/minúsculas.
        (p) => (p['parameter_id'] as String?)?.toLowerCase() == 'code_organization_owner',
        // Si no se encuentra, orElse debe devolver un mapa vacío para evitar errores.
        orElse: () => <String, dynamic>{},
      );

      if (param.isNotEmpty) {
        // Si value_text es nulo (por el error de datos), intentamos leer de description como fallback.
        return (param['value_text'] as String?) ?? (param['description'] as String?);
      }
      
      return null;
    } catch (e) {
      print('Error en _getGlobalOrgId: El parámetro "code_organization_owner" no fue encontrado en AppState.parameters. $e');
      return null;
    }
  }

  /// Carga el árbol de ubicaciones según el modo de vista seleccionado.
  Future<void> _fetchLocationTree() async {
    setState(() {
      _isLoading = true;
      _selectedNode = null;
    });

    String? orgIdToFetch;
    if (_viewMode == 'org') {
      orgIdToFetch = AppState.currentUser!.organizationId;
    } else {
      orgIdToFetch = _getGlobalOrgId();
    }

    if (orgIdToFetch == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('ID de organización no disponible.'), backgroundColor: Colors.red));
      setState(() => _isLoading = false);
      return;
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'get_locations_tree',
        params: {'p_organization_id': orgIdToFetch},
      );
      final List<dynamic> flatListFromResponse;
      if (response is List) {
        flatListFromResponse = response;
      } else { flatListFromResponse = []; }
      final List<Map<String, dynamic>> flatList = List<Map<String, dynamic>>.from(flatListFromResponse);

      // 2. Usamos la función centralizada para construir el árbol.
      final tree = buildLocationTree(flatList);

      // --- INICIO DE LA CORRECCIÓN ---
      // 3. Poblamos el mapa de nodos para que el TreeController pueda encontrar los padres.
      _nodesMap.clear();
      _populateNodesMap(tree);
      // --- FIN DE LA CORRECCIÓN ---

      if (mounted) {
        setState(() {
          _flatLocations = flatList;
          _locationTree = tree;
          _treeController.roots = _locationTree;
          _isLoading = false;
        });

        // --- INICIO DE LA MEJORA ---
        // Después de que el árbol se ha construido, si estamos en la vista de la organización,
        // expandimos automáticamente las ramas hasta los nodos de la organización.
        if (_viewMode == 'org') {
          _expandToOrganizationNodes();
        }
        // --- FIN DE LA MEJORA ---
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar el árbol de ubicaciones: $error')),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  /// Rellena el mapa `_nodesMap` para un acceso rápido a cada nodo por su ID.
  void _populateNodesMap(List<LocationNode> nodes) {
    for (final node in nodes) {
      _nodesMap[node.id] = node;
      if (node.children.isNotEmpty) {
        _populateNodesMap(node.children);
      }
    }
  }

  /// Expande el árbol para mostrar los nodos raíz de la organización del usuario.
  void _expandToOrganizationNodes() {
    final orgId = AppState.currentUser!.organizationId;

    // 1. Creamos un Set con los IDs de todos los nodos de la organización para una búsqueda rápida.
    final orgNodeIds = _flatLocations
        .where((loc) => loc['organization_id'] == orgId)
        .map((loc) => loc['id'] as String)
        .toSet();

    // 2. Encontramos los "puntos de entrada": nodos de la organización cuyo padre es un nodo global.
    final entryPointNodesData = _flatLocations.where((loc) {
      return loc['organization_id'] == orgId &&
             loc['parent_id'] != null &&
             !orgNodeIds.contains(loc['parent_id']);
    }).toList();

    // 3. Para cada punto de entrada, le pedimos al TreeController que expanda sus ancestros.
    for (final nodeData in entryPointNodesData) {
      final nodeToExpand = LocationNode(data: nodeData);
      _treeController.expandAncestors(nodeToExpand, (node) => _getParent(node.parentId));
    }
  }

  /// Carga la lista plana de ubicaciones globales para usar en el diálogo de búsqueda de padres.
  Future<void> _fetchGlobalLocationsForSearch() async {
    final globalOrgId = _getGlobalOrgId();
    if (globalOrgId == null) return; // Falla silenciosamente, el error se mostrará si se intenta usar.

    try {
      final response = await Supabase.instance.client.rpc(
        'get_locations_tree',
        params: {'p_organization_id': globalOrgId},
      );
      if (mounted && response is List) {
        setState(() {
          _globalFlatLocationsForSearch = List<Map<String, dynamic>>.from(response);
        });
      }
    } catch (error) {
      print('Error al precargar ubicaciones globales para búsqueda: $error');
    }
  }

  void _onNodeSelected(LocationNode node) {
    setState(() {
      _selectedNode = node;
    });
  }

  /// Muestra el formulario para crear o editar una ubicación.
  Future<void> _showLocationForm({LocationNode? parentNode, LocationNode? existingNode}) async {
    final isEditing = existingNode != null;
    final _formKey = GlobalKey<FormState>();

    // Controladores para los campos del formulario
    final nameController = TextEditingController(text: isEditing ? existingNode.data['name'] : '');
    final typeController = TextEditingController(text: isEditing ? existingNode.data['type'] : '');
    final orgIdController = TextEditingController(text: isEditing ? existingNode.data['organization_id'] : (parentNode?.data['organization_id'] ?? AppState.currentUser?.organizationId ?? ''));
    // Ajuste a los nuevos nombres de campo de la tabla
    final currencyCodeController = TextEditingController(text: isEditing ? existingNode.data['currency_code'] : (parentNode?.data['currency_code'] ?? ''));
    final currencySymbolController = TextEditingController(text: isEditing ? existingNode.data['currency_symbol'] : (parentNode?.data['currency_symbol'] ?? ''));
    final langCodeController = TextEditingController(text: isEditing ? existingNode.data['lang_code'] : (parentNode?.data['lang_code'] ?? ''));
    final timezoneController = TextEditingController(text: isEditing ? existingNode.data['timezone'] : (parentNode?.data['timezone'] ?? ''));
    final flagIconController = TextEditingController(text: isEditing ? existingNode.data['flag_icon'] : (parentNode?.data['flag_icon'] ?? ''));
    final isoCodeController = TextEditingController(text: isEditing ? existingNode.data['iso_code'] : (parentNode?.data['iso_code'] ?? ''));
    String? selectedParentId = isEditing ? existingNode.parentId : parentNode?.id;
    String selectedParentName = _flatLocations.firstWhere((loc) => loc['id'] == selectedParentId, orElse: () => {})['name'] ?? 'Raíz del Sistema';
    
    // Lógica de integridad: el nivel del nuevo nodo.
    final int newLevel = isEditing ? existingNode.level : (parentNode != null ? parentNode.level + 1 : 0);

    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isEditing ? 'Editar Ubicación' : (parentNode != null ? 'Agregar Hijo a ${parentNode.name}' : 'Agregar Ubicación')),
        content: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(controller: nameController, decoration: const InputDecoration(labelText: 'Nombre'), validator: (v) => v!.isEmpty ? 'Requerido' : null),
                TextFormField(controller: typeController, decoration: const InputDecoration(labelText: 'Tipo (ej. country, state, city)')),
                TextFormField(controller: orgIdController, decoration: const InputDecoration(labelText: 'ID Organización (Opcional)'), readOnly: true),
                
                // --- Lógica de Vinculación para Owner ---
                // Si estamos editando un nodo raíz (level 0) de la organización actual
                // y el usuario es 'owner', permitimos cambiar el padre buscando en el catálogo global.
                if (isEditing && existingNode.level == 0 && _viewMode == 'org' && AppState.currentUser?.role == 'owner')
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Vincular a Padre Global: $selectedParentName'),
                    subtitle: const Text('(Solo para rol Owner)'),
                    trailing: const Icon(Icons.search),
                    onTap: () async {
                      final newParent = await _showParentSearchDialog(context, existingNode, searchGlobal: true);
                      if (newParent != null) {
                        setState(() {
                          selectedParentId = newParent['id'];
                          selectedParentName = newParent['name'];
                        });
                      }
                    },
                  )
                // Para todos los demás casos, el padre es informativo.
                else if (isEditing)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Padre: $selectedParentName'),
                    subtitle: const Text('(No se puede cambiar)'),
                  )
                else // Al crear, el padre es fijo.
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Padre: $selectedParentName'),
                    subtitle: const Text('(No se puede cambiar al agregar un hijo)'),
                  ),

                if (newLevel == 0) ...[ // Campos específicos para el país
                  TextFormField(controller: isoCodeController, decoration: const InputDecoration(labelText: 'Código ISO (2 letras, ej. US)')),
                  TextFormField(controller: currencyCodeController, decoration: const InputDecoration(labelText: 'Código Moneda (3 letras, ej. USD)')),
                  TextFormField(controller: currencySymbolController, decoration: const InputDecoration(labelText: 'Símbolo Moneda (ej. \$)')),
                  TextFormField(controller: langCodeController, decoration: const InputDecoration(labelText: 'Código de Idioma (ej. en-US)')),
                  TextFormField(controller: timezoneController, decoration: const InputDecoration(labelText: 'Zona Horaria (ej. America/New_York)')),
                  TextFormField(controller: flagIconController, decoration: const InputDecoration(labelText: 'Ícono Bandera (ej. 🇺🇸)')),
                ],
                Text('Nivel: $newLevel', style: const TextStyle(fontWeight: FontWeight.bold)),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              if (_formKey.currentState!.validate()) {
                try {
                  if (isEditing) {
                    // Si se cambió el padre, usamos la acción 'reparent'
                    if (selectedParentId != existingNode.parentId) {
                      // Buscamos el nuevo padre en la lista correspondiente para obtener su nivel.
                      final searchList = _viewMode == 'org' ? _flatLocations : _globalFlatLocationsForSearch;
                      final newParentLevel = searchList.firstWhere((loc) => loc['id'] == selectedParentId, orElse: () => {})['level'] as int? ?? -1;
                      await Supabase.instance.client.rpc('manage_location', params: {
                        'p_action': 'reparent',
                        'p_id': existingNode.id,
                        'p_parent_id': selectedParentId,
                        'p_level': newParentLevel + 1, // Recalculamos el nivel
                      });
                    }

                    // Luego, actualizamos los demás datos con la acción 'update'
                    await Supabase.instance.client.rpc('manage_location', params: {
                      'p_action': 'update',
                      'p_id': existingNode.id,
                      'p_name': nameController.text,
                      'p_type': typeController.text,
                      'p_organization_id': orgIdController.text.isNotEmpty ? orgIdController.text : null,
                      'p_iso_code': isoCodeController.text.isNotEmpty ? isoCodeController.text : null,
                      'p_currency_code': currencyCodeController.text.isNotEmpty ? currencyCodeController.text : null,
                      'p_currency_symbol': currencySymbolController.text.isNotEmpty ? currencySymbolController.text : null,
                      'p_lang_code': langCodeController.text.isNotEmpty ? langCodeController.text : null,
                      'p_timezone': timezoneController.text.isNotEmpty ? timezoneController.text : null,
                    });
                  } else {
                    // Lógica para insertar un nuevo nodo hijo
                    final params = {
                      'p_action': 'insert',
                      'p_name': nameController.text,
                      'p_type': typeController.text,
                      'p_organization_id': orgIdController.text.isNotEmpty ? orgIdController.text : null,
                      'p_level': newLevel,
                      'p_parent_id': selectedParentId,
                      'p_iso_code': isoCodeController.text.isNotEmpty ? isoCodeController.text : null,
                      'p_currency_code': currencyCodeController.text.isNotEmpty ? currencyCodeController.text : null,
                      'p_currency_symbol': currencySymbolController.text.isNotEmpty ? currencySymbolController.text : null,
                      'p_lang_code': langCodeController.text.isNotEmpty ? langCodeController.text : null,
                      'p_timezone': timezoneController.text.isNotEmpty ? timezoneController.text : null,
                    };
                    print('DEBUG: Enviando para crear hijo: $params'); // DEBUG
                    await Supabase.instance.client.rpc('manage_location', params: params);
                  }

                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Ubicación ${isEditing ? 'actualizada' : 'creada'} con éxito.'), backgroundColor: Colors.green),
                    );
                    Navigator.of(context).pop();
                    await _fetchLocationTree(); // Recargar el árbol
                  }
                } catch (error) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: $error'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            child: Text(isEditing ? 'Guardar Cambios' : 'Crear Hijo'),
          ),
        ],
      ),
    );
  }

  /// Muestra un diálogo de búsqueda para seleccionar un padre.
  Future<Map<String, dynamic>?> _showParentSearchDialog(BuildContext context, LocationNode? currentNode, {bool searchGlobal = false}) async {
    final searchList = searchGlobal ? _globalFlatLocationsForSearch : _flatLocations;
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _ParentSearchDialog(
        allLocations: searchList,
        currentNodeId: currentNode?.id,
      ),
    );
  }

  /// Función auxiliar para verificar si `node` es descendiente de `ancestor`.
  bool _isDescendant(LocationNode ancestor, LocationNode node) {
    if (ancestor.children.isEmpty) return false;
    if (ancestor.children.any((child) => child.id == node.id)) return true;
    return ancestor.children.any((child) => _isDescendant(child, node));
  }

  /// Elimina una ubicación, con validación.
  Future<void> _deleteLocation(LocationNode node) async {
    // Lógica de integridad: no se puede borrar un nodo con hijos.
    if (node.children.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se puede eliminar una ubicación que tiene hijos.'), backgroundColor: Colors.orange),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirmar Eliminación'),
        content: Text('¿Estás seguro de que quieres eliminar "${node.name}"? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Eliminar'), style: TextButton.styleFrom(foregroundColor: Colors.red)),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await Supabase.instance.client.rpc('manage_location', params: {
          'p_action': 'delete', 'p_id': node.id
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Ubicación eliminada.'), backgroundColor: Colors.green),
          );
          _fetchLocationTree(); // Recargar el árbol
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error al eliminar: $error'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  /// Obtiene el ícono correspondiente al tipo de ubicación.
  IconData _getIconForNodeType(String? type) {
    switch (type?.toLowerCase()) {      
      case 'state': // Estado/Departamento
        return Icons.map;
      case 'region': // Región
        return Icons.travel_explore;
      case 'city': // Ciudad/Municipio
        return Icons.location_city;
      case 'residential': // Residencial
        return Icons.home_work;
      case 'condo': // Condominio
        return Icons.domain;
      case 'tower': // Torre
      case 'building': // Edificio
        return Icons.apartment;
      case 'floor': // Piso
        return Icons.layers;
      case 'common_area': // Área Social
      case 'salon': // Salón
        return Icons.celebration;
      default: // Ícono por defecto
        return Icons.place;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Administración de Ubicaciones'),
        actions: [
          IconButton(icon: const Icon(Icons.add), tooltip: 'Agregar País', onPressed: () => _showLocationForm()),
          IconButton(icon: const Icon(Icons.refresh), tooltip: 'Recargar', onPressed: _initialize),
        ],
      ),
      body: Column(
        children: [
          // Selector de Vista
          Padding(
            padding: const EdgeInsets.all(8.0),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'org', label: Text('Mis Ubicaciones'), icon: Icon(Icons.business)),
                ButtonSegment(value: 'global', label: Text('Catálogo Global'), icon: Icon(Icons.public)),
              ],
              selected: {_viewMode},
              onSelectionChanged: (newSelection) {
                setState(() {
                  _viewMode = newSelection.first;
                  _fetchLocationTree();
                });
              },
            ),
          ),
          const Divider(),
          // Contenido Principal
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : Row(
                    children: [
                      // Panel Izquierdo: Árbol Jerárquico
                      Expanded(
                        flex: 2,
                        child: TreeView<LocationNode>(
                          treeController: _treeController,
                          nodeBuilder: (context, entry) {
                            final node = entry.node;
                            final isSelected = _selectedNode?.id == node.id;
                            return TreeIndentation(
                              entry: entry,
                              child: InkWell(
                                onTap: () => _onNodeSelected(node),
                                child: Container(
                                  color: isSelected ? Theme.of(context).colorScheme.primary.withOpacity(0.2) : Colors.transparent,
                                  padding: const EdgeInsets.all(8.0),
                                  child: Row(
                                    children: [
                                      FolderButton(
                                        isOpen: entry.isExpanded,
                                        onPressed: entry.hasChildren ? () => _treeController.toggleExpansion(node) : null,
                                      ),
                                      if (node.data['type'] == 'country' && node.data['flag_icon'] != null)
                                        Text(node.data['flag_icon'], style: const TextStyle(fontSize: 18))
                                      else
                                        Icon(_getIconForNodeType(node.data['type']), size: 18),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(node.name)),
                                      Text('[L${node.level}]', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const VerticalDivider(width: 1),
                      // Panel Derecho: Detalle del Nodo
                      Expanded(
                        flex: 3,
                        child: _selectedNode == null
                            ? const Center(child: Text('Selecciona una ubicación para ver sus detalles.'))
                            : _buildDetailPanel(_selectedNode!),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// Construye el panel de detalles para el nodo seleccionado.
  Widget _buildDetailPanel(LocationNode node) {
    final data = node.data;
    final bool isOwner = AppState.currentUser?.role == 'owner';
    // Los nodos globales solo son editables por el owner.
    // Los nodos de la org son editables por el admin de esa org.
    final bool isReadOnly = (_viewMode == 'global' && !isOwner);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Detalles de: ${data['name']}', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDetailRow('ID:', data['id']),
                  _buildDetailRow('Nombre:', data['name']),
                  _buildDetailRow('Tipo:', data['type']),
                  _buildDetailRow('Nivel:', data['level']?.toString()),
                  _buildDetailRow('ID Padre:', data['parent_id']),
                  _buildDetailRow('ID Organización:', data['organization_id']),
                  const Divider(height: 24),
                  // Información heredada del país
                  Text('Datos Heredados', style: Theme.of(context).textTheme.titleMedium),
                  _buildDetailRow('Código ISO:', data['iso_code']),
                  _buildDetailRow('Moneda:', '${data['currency_code'] ?? ''} (${data['currency_symbol'] ?? ''})'),
                  _buildDetailRow('Idioma:', data['lang_code']),
                  _buildDetailRow('Zona Horaria:', data['timezone']),
                  _buildDetailRow('Ícono Bandera:', data['flag_icon']),
                ],
              ),
            ),
          ),
          if (node.children.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text('Ubicaciones Hijas', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Card(
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: node.children.length,
                itemBuilder: (context, index) {
                  final childNode = node.children[index];
                  return ListTile(
                    leading: Icon(_getIconForNodeType(childNode.data['type'] as String?)),
                    title: Text(childNode.name),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () {
                      // Navega al detalle del hijo seleccionado
                      _onNodeSelected(childNode);
                      // Opcional: expande el nodo en el árbol principal
                      _treeController.expandAncestors(childNode, (node) => _getParent(node.parentId));
                    },
                  );
                },
                separatorBuilder: (context, index) => const Divider(height: 1),
              ),
            ),
          ],
          const SizedBox(height: 24),
          // Acciones para el nodo seleccionado (solo si no es de solo lectura)
          if (!isReadOnly)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const Spacer(),
                ElevatedButton.icon(
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: const Text('Agregar Hijo'),
                  onPressed: () => _showLocationForm(parentNode: node),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.edit),
                  label: const Text('Editar'),
                  onPressed: () => _showLocationForm(existingNode: node),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.delete_forever),
                  label: const Text('Eliminar'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                  onPressed: () => _deleteLocation(node),
                ),
              ],
            )
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, dynamic value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
          const SizedBox(width: 8),
          Expanded(child: SelectableText(value?.toString() ?? 'N/A')),
        ],
      ),
    );
  }
}

/// Widget de diálogo para buscar y seleccionar un padre.
class _ParentSearchDialog extends StatefulWidget {
  final List<Map<String, dynamic>> allLocations;
  final String? currentNodeId;

  const _ParentSearchDialog({required this.allLocations, this.currentNodeId});

  @override
  State<_ParentSearchDialog> createState() => _ParentSearchDialogState();
}

class _ParentSearchDialogState extends State<_ParentSearchDialog> {
  late List<Map<String, dynamic>> _filteredLocations;
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Lógica de integridad: Filtra el nodo actual para que no pueda ser su propio padre.
    _filteredLocations = widget.allLocations
        .where((loc) => loc['id'] != widget.currentNodeId)
        .toList();
    _searchController.addListener(_filterList);
  }

  @override
  void dispose() {
    _searchController.removeListener(_filterList);
    _searchController.dispose();
    super.dispose();
  }

  void _filterList() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredLocations = widget.allLocations.where((loc) {
        final isCurrentNode = loc['id'] == widget.currentNodeId;
        if (isCurrentNode) return false; // Excluir siempre el nodo actual
        if (query.isEmpty) return true; // Si no hay búsqueda, mostrar todos (menos el actual)
        return (loc['name'] as String? ?? '').toLowerCase().contains(query);
      }).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Buscar y Seleccionar Padre'),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: Column(
          children: [
            TextField(
              controller: _searchController,
              decoration: const InputDecoration(labelText: 'Buscar por nombre...', prefixIcon: Icon(Icons.search)),
              autofocus: true,
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _filteredLocations.length,
                itemBuilder: (context, index) {
                  final location = _filteredLocations[index];
                  return ListTile(
                    title: Text(location['name'] ?? 'Sin Nombre'),
                    subtitle: Text('Tipo: ${location['type'] ?? 'N/A'}'),
                    onTap: () => Navigator.of(context).pop(location),
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
      ],
    );
  }
}
