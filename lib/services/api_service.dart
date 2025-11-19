import 'package:supabase_flutter/supabase_flutter.dart';

class ApiService {
  final SupabaseClient _client;
  ApiService(this._client);

  Future<String> getLocationPathText(String? locationId) async {
    if (locationId == null) {
      return 'No asignada';
    }
    try {
      final result = await _client.rpc(
        'get_location_path',
        params: {'p_location_id': locationId},
      );
      final pathData = result as Map<String, dynamic>?;
      // Recorta el path para mostrar solo municipio y propiedad
      final pathText = pathData?['path_text'] ?? 'Ubicación no encontrada';
      // Recorta desde el segundo '/' en adelante
      final idx = pathText.indexOf('/');
      if (idx != -1) {
        final secondIdx = pathText.indexOf('/', idx + 1);
        if (secondIdx != -1 && secondIdx + 1 < pathText.length) {
          return pathText.substring(secondIdx + 1).trim();
        }
      }
      return pathText;
    } catch (e) {
      print('Error en ApiService.getLocationPathText: $e');
      return 'Error al obtener ubicación';
    }
  }
}
