import 'dart:convert';
import 'dart:html' as html;

/// Servicio para persistir datos en localStorage del navegador
class StorageService {
  static const String _userKey = 'flexisuite_current_user';
  static const String _parametersKey = 'flexisuite_org_parameters';

  /// Guarda los datos del usuario en localStorage
  static Future<void> saveUser(Map<String, dynamic> userData) async {
    try {
      final jsonString = jsonEncode(userData);
      html.window.localStorage[_userKey] = jsonString;
    } catch (e) {
      print('Error saving user to localStorage: $e');
    }
  }

  /// Obtiene los datos del usuario desde localStorage
  static Map<String, dynamic>? getUser() {
    try {
      final jsonString = html.window.localStorage[_userKey];
      if (jsonString != null && jsonString.isNotEmpty) {
        return jsonDecode(jsonString) as Map<String, dynamic>;
      }
    } catch (e) {
      print('Error getting user from localStorage: $e');
    }
    return null;
  }

  /// Guarda los parámetros de la organización en localStorage
  static Future<void> saveParameters(List<Map<String, dynamic>> parameters) async {
    try {
      final jsonString = jsonEncode(parameters);
      html.window.localStorage[_parametersKey] = jsonString;
    } catch (e) {
      print('Error saving parameters to localStorage: $e');
    }
  }

  /// Obtiene los parámetros de la organización desde localStorage
  static List<Map<String, dynamic>> getParameters() {
    try {
      final jsonString = html.window.localStorage[_parametersKey];
      if (jsonString != null && jsonString.isNotEmpty) {
        final List<dynamic> decoded = jsonDecode(jsonString);
        return decoded.cast<Map<String, dynamic>>();
      }
    } catch (e) {
      print('Error getting parameters from localStorage: $e');
    }
    return [];
  }

  /// Limpia todos los datos almacenados (logout)
  static Future<void> clearAll() async {
    try {
      html.window.localStorage.remove(_userKey);
      html.window.localStorage.remove(_parametersKey);
    } catch (e) {
      print('Error clearing localStorage: $e');
    }
  }

  /// Verifica si hay una sesión guardada
  static bool hasSession() {
    final user = getUser();
    return user != null && user.isNotEmpty;
  }
}
