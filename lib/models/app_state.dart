class UserModel {
  final String id;
  final String name;
  final String role;
  final String organizationId;
  final String organizationName; // New field
  final String? photoUrl; // New field for profile picture

  UserModel({required this.id, required this.name, required this.role, required this.organizationId, required this.organizationName, this.photoUrl});

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as String? ?? '',
      name: '${json['first_name'] as String? ?? ''} ${json['last_name'] as String? ?? ''}'.trim(),
      role: json['role'] as String? ?? 'Rol desconocido',
      organizationId: json['organization_id'] as String? ?? '',
      organizationName: json['organization_name'] as String? ?? '', // New field
      photoUrl: json['photo_url'] as String?, // Asegurarnos que lee el campo photo_url
    );
  }
}

class AppState {
  static UserModel? currentUser;
  // Otros estados globales que puedas necesitar
  static List<Map<String, dynamic>> parameters = [];
}