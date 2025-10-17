import '../models/location_node.dart';

/// Construye una estructura de árbol jerárquico a partir de una lista plana de ubicaciones.
/// También recalcula los niveles de cada nodo para asegurar la integridad de la jerarquía.
List<LocationNode> buildLocationTree(List<Map<String, dynamic>> flatLocations) {
  final nodes = <String, LocationNode>{};
  for (var item in flatLocations) {
    nodes[item['id']] = LocationNode(data: item, children: []);
  }

  final roots = <LocationNode>[];
  for (final node in nodes.values) {
    if (node.parentId != null && nodes.containsKey(node.parentId)) {
      nodes[node.parentId]!.children.add(node);
    } else {
      roots.add(node);
    }
  }

  // Recalcula los niveles de todos los nodos de forma recursiva.
  _recalculateLevels(roots, 0);

  return roots;
}

/// Recorre el árbol y asigna el nivel correcto a cada nodo.
void _recalculateLevels(List<LocationNode> nodes, int currentLevel) {
  for (final node in nodes) {
    // Actualiza el nivel en el mapa de datos del nodo.
    node.data['level'] = currentLevel;
    if (node.children.isNotEmpty) {
      _recalculateLevels(node.children, currentLevel + 1);
    }
  }
}
