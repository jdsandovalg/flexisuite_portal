# Sistema de i18n y Notificaciones - FlexiSuite Portal

## Descripción General

Este documento describe la implementación del sistema de internacionalización (i18n) y el servicio de notificaciones para FlexiSuite Portal, replicando la arquitectura del App.

## Archivos Creados

### 1. `lib/providers/i18n_provider.dart`
**Propósito**: Provider para gestionar traducciones y cambio de idioma

**Características**:
- Usa Provider + ChangeNotifier pattern
- Carga traducciones desde archivos JSON en `assets/locales/`
- Persiste el idioma seleccionado con SharedPreferences
- Descubre automáticamente idiomas disponibles desde AssetManifest
- Método `t(String key)` con notación de puntos (e.g., `'login.button.submit'`)
- Soporte para parámetros dinámicos (e.g., `t('welcome', {'name': 'Juan'})`)

**Uso**:
```dart
// Obtener traducciones
final i18n = Provider.of<I18nProvider>(context, listen: false);
String mensaje = i18n.t('userApproval.success.userApproved');

// Con parámetros
String welcome = i18n.t('login.success.welcome', {'name': userName});

// Cambiar idioma
await i18n.setLocale('en');
```

### 2. `lib/services/notification_service.dart`
**Propósito**: Servicio centralizado para mostrar notificaciones en el Portal

**Diferencias con el App**:
- Usa SnackBar (nativo de Material) en lugar de Fluttertoast (móvil)
- Diseñado para funcionar en web con estilo consistente
- Usa GlobalKey<ScaffoldMessengerState> configurada en MaterialApp

**Métodos**:
- `showSuccess(String message)` - Notificación verde, 3 segundos
- `showError(String message)` - Notificación roja, 4 segundos
- `showWarning(String message)` - Notificación naranja, 4 segundos
- `showInfo(String message)` - Notificación azul, 3 segundos

**Uso**:
```dart
NotificationService.showSuccess(i18n.t('userApproval.success.userApproved'));
NotificationService.showError(i18n.t('userApproval.errors.loadFailed'));
NotificationService.showWarning(i18n.t('userApproval.errors.noLocationSelected'));
```

### 3. `assets/locales/es.json`
**Propósito**: Traducciones en español

**Estructura**:
```json
{
  "_meta": {
    "language": {
      "code": "es",
      "name": "Spanish",
      "nativeName": "Español"
    }
  },
  "common": { ... },
  "login": { ... },
  "dashboard": { ... },
  "userApproval": { ... },
  "navigation": { ... },
  "errors": { ... },
  "messages": { ... }
}
```

### 4. `assets/locales/en.json`
**Propósito**: Traducciones en inglés (estructura idéntica a español)

### 5. `lib/main.dart` (actualizado)
**Cambios**:
- Envuelve MaterialApp con `ChangeNotifierProvider<I18nProvider>`
- Inicializa I18nProvider con `..init()`
- Configura `scaffoldMessengerKey` para NotificationService

## Configuración de pubspec.yaml

Dependencias agregadas:
```yaml
dependencies:
  provider: ^6.1.2
  shared_preferences: ^2.2.3
  
flutter:
  assets:
    - assets/
    - assets/locales/
```

## Integración en Pantallas Existentes

### Ejemplo: user_approval_screen.dart

**Antes**:
```dart
ScaffoldMessenger.of(context).showSnackBar(
  SnackBar(content: Text('Error al cargar usuarios pendientes: $error'))
);
```

**Después**:
```dart
final i18n = Provider.of<I18nProvider>(context, listen: false);
NotificationService.showError(i18n.t('userApproval.errors.loadFailed'));
```

## Pasos para Integración Completa

1. **Ejecutar flutter pub get** ✅ (Ya ejecutado)

2. **Actualizar cada pantalla**:
   - Agregar import de `provider`, `i18n_provider` y `notification_service`
   - Reemplazar todos los `ScaffoldMessenger.of(context).showSnackBar(...)` con `NotificationService.showX(...)`
   - Reemplazar textos hardcodeados con `i18n.t('clave')`

3. **Agregar traducciones faltantes**:
   - Identificar todos los mensajes en el Portal
   - Agregarlos a ambos archivos JSON (es.json y en.json)

4. **Widget de cambio de idioma** (opcional):
   ```dart
   Consumer<I18nProvider>(
     builder: (context, i18n, child) {
       return DropdownButton<String>(
         value: i18n.locale,
         items: i18n.supportedLocales.map((locale) {
           return DropdownMenuItem(
             value: locale['code'],
             child: Text(locale['nativeName']!),
           );
         }).toList(),
         onChanged: (newLocale) {
           if (newLocale != null) {
             i18n.setLocale(newLocale);
           }
         },
       );
     },
   )
   ```

## Pantallas Pendientes de Actualizar

- [ ] `login_screen.dart`
- [ ] `dashboard_security_tokens.dart`
- [ ] `main_screen.dart`
- [ ] `splash_screen.dart`
- [ ] Todas las demás pantallas del portal

## Próximos Pasos

1. Reiniciar la aplicación web (hot reload completo)
2. Verificar que las traducciones carguen correctamente
3. Probar cambio de idioma
4. Reemplazar progresivamente todos los SnackBar y textos hardcodeados
5. Agregar claves faltantes a los archivos JSON

## Notas Técnicas

- **SharedPreferences** persiste el idioma entre sesiones
- **AssetManifest discovery** permite agregar idiomas sin modificar código
- **SnackBar floating** tiene mejor UX en web que toasts
- **Provider pattern** permite acceso global a traducciones
- **Notación de puntos** mantiene JSON organizado jerárquicamente

## Convenciones de Nombrado

**Claves de traducción**:
- `common.*` - Elementos comunes (botones, estados)
- `<pantalla>.*` - Elementos específicos de pantalla
- `<pantalla>.errors.*` - Mensajes de error
- `<pantalla>.success.*` - Mensajes de éxito
- `navigation.*` - Elementos de navegación
- `errors.validation.*` - Validaciones comunes

**Ejemplo**:
```
userApproval.title
userApproval.pendingUsers
userApproval.errors.loadFailed
userApproval.success.userApproved
```

---

**Fecha de implementación**: Enero 2025  
**Autor**: Sistema de i18n y Notificaciones  
**Basado en**: flexisuite_app/lib/providers/i18n_provider.dart
