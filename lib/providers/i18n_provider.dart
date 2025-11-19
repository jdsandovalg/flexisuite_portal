import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provider para internacionalización (i18n)
/// Gestiona las traducciones y el cambio de idioma en el Portal
class I18nProvider with ChangeNotifier {
  // Idioma actual
  String _locale = 'es';
  
  // Traducciones cargadas
  Map<String, dynamic> _translations = {};
  
  // Idiomas soportados
  List<Map<String, String>> _supportedLocales = [];

  String get locale => _locale;
  List<Map<String, String>> get supportedLocales => _supportedLocales;

  /// Inicializa el provider cargando el idioma guardado
  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    _locale = prefs.getString('language') ?? 'es';
    
    await _discoverLocales();
    await _loadTranslations(_locale);
    notifyListeners();
  }

  /// Cambia el idioma actual
  Future<void> setLocale(String newLocale) async {
    if (_locale != newLocale) {
      _locale = newLocale;
      await _loadTranslations(newLocale);
      
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('language', newLocale);
      
      notifyListeners();
    }
  }

  /// Carga las traducciones desde el archivo JSON
  Future<void> _loadTranslations(String langCode) async {
    try {
      final String jsonString = await rootBundle.loadString('assets/locales/$langCode.json');
      _translations = json.decode(jsonString);
    } catch (e) {
      debugPrint('Error loading translations for $langCode: $e');
      // Fallback a español si hay error
      if (langCode != 'es') {
        final String jsonString = await rootBundle.loadString('assets/locales/es.json');
        _translations = json.decode(jsonString);
      }
    }
  }

  /// Descubre los idiomas disponibles en assets/locales/
  Future<void> _discoverLocales() async {
    try {
      final manifestContent = await rootBundle.loadString('AssetManifest.json');
      final Map<String, dynamic> manifestMap = json.decode(manifestContent);
      
      final localePaths = manifestMap.keys
          .where((String key) => key.startsWith('assets/locales/') && key.endsWith('.json'))
          .toList();

      // Cargar metadatos de cada idioma
      for (final path in localePaths) {
        final langCode = path.split('/').last.replaceAll('.json', '');
        try {
          final content = await rootBundle.loadString(path);
          final Map<String, dynamic> data = json.decode(content);
          
          _supportedLocales.add({
            'code': langCode,
            'name': data['_meta']?['language']?['name'] ?? langCode.toUpperCase(),
            'nativeName': data['_meta']?['language']?['nativeName'] ?? langCode.toUpperCase(),
          });
        } catch (e) {
          debugPrint('Error loading metadata for $langCode: $e');
        }
      }
    } catch (e) {
      debugPrint('Error discovering locales: $e');
      // Fallback: solo español
      _supportedLocales = [
        {'code': 'es', 'name': 'Spanish', 'nativeName': 'Español'},
      ];
    }
  }

  /// Obtiene una traducción por su clave (dot notation)
  /// Ejemplo: t('login.button.submit') -> translations['login']['button']['submit']
  String t(String key, [Map<String, dynamic>? params]) {
    final keys = key.split('.');
    dynamic value = _translations;

    for (final k in keys) {
      if (value is Map && value.containsKey(k)) {
        value = value[k];
      } else {
        return key; // Retorna la clave si no encuentra traducción
      }
    }

    String result = value.toString();

    // Reemplazar parámetros si se proporcionan
    if (params != null) {
      params.forEach((paramKey, paramValue) {
        result = result.replaceAll('{$paramKey}', paramValue.toString());
      });
    }

    return result;
  }

  /// Alias corto para traducir
  String tr(String key, [Map<String, dynamic>? params]) => t(key, params);
}
