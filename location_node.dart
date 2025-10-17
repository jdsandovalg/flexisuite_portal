/// Modelo para representar un nodo en el árbol de ubicaciones.
class LocationNode {
  final Map<String, dynamic> data;
  final List<LocationNode> children;

  LocationNode({required this.data, this.children = const []});

  String get id => data['id'];
  String get name => data['name'] ?? 'Sin Nombre';
  int get level => data['level'] ?? -1;
  String? get parentId => data['parent_id'];
}
