# Instrucciones detalladas para restaurar y terminar la pantalla de generación de cargos de cuotas en Flutter

## Contexto
Esta pantalla es parte del sistema Flexisuite Portal y permite la gestión y generación de cargos de cuotas mensuales para residentes, usando Supabase como backend. El objetivo es restaurar la funcionalidad completa y asegurar que la pantalla sea intuitiva, funcional y libre de errores.

---

## Funcionalidades y Requisitos

### 1. Panel de Asignaciones Activas
- Mostrar todas las asignaciones de cuotas activas para la organización y el mes seleccionado.
- Permitir búsqueda y filtrado por nombre de usuario, ubicación o nombre de cuota.
- Cada asignación debe mostrar:
  - Nombre y apellido del residente.
  - Ubicación asignada.
  - Nombre de la cuota y monto.
  - Estado visual si el cargo ya fue generado (icono y color).

**Consulta principal:**
```dart
final response = await Supabase.instance.client
  .from('user_location_fees')
  .select('*')
  .eq('organization_id', user.organizationId)
  .eq('is_active', true)
  .order('created_at', ascending: false);
```

---

### 2. Panel de Detalle de Asignación
- Al seleccionar una asignación, mostrar:
  - Nombre completo y email del residente.
  - Ubicación.
  - Nombre de la cuota, monto, día de cargo, si es recurrente.
  - Vigencia (valid_from, valid_to).
  - Estado de cargo generado (mensaje y color).

**Consultas relacionadas:**
- Usuarios:
```dart
final users = await Supabase.instance.client
  .from('users')
  .select('id, first_name, last_name, email')
  .inFilter('id', userIds);
```
- Ubicaciones:
```dart
final locations = await Supabase.instance.client
  .from('locations')
  .select('id, name')
  .inFilter('id', locationIds);
```
- Cuotas:
```dart
final fees = await Supabase.instance.client
  .from('fees')
  .select('id, name, amount, default_day, is_recurring')
  .inFilter('id', feeIds);
```

---

### 3. Panel de Estado de Cargo Generado
- Indicar si el cargo ya fue generado para la asignación en el mes seleccionado.
- Mostrar icono, color y mensaje si el cargo existe.

**Consulta de cargos generados:**
```dart
final firstOfMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
final chargesResponse = await Supabase.instance.client
  .from('user_fee_charges')
  .select('user_fee_id, charge_date')
  .gte('charge_date', firstOfMonth.toIso8601String().split('T')[0])
  .lt('charge_date', DateTime(_selectedDate.year, _selectedDate.month + 1, 1).toIso8601String().split('T')[0]);
```

---

### 4. Generación de Cargos
- Botón flotante para generar los cargos del mes seleccionado.
- Llamar a la función RPC en Supabase para crear los cargos.
- Mostrar mensaje de éxito o error con SnackBar.

**Llamada RPC:**
```dart
await Supabase.instance.client.rpc(
  'generate_monthly_fee_charges',
  params: {'p_run_date': _selectedDate.toIso8601String().split('T')[0]},
);
```

---

### 5. Búsqueda y Filtrado
- Campo de búsqueda para filtrar asignaciones por nombre, ubicación o cuota.
- Filtrado en tiempo real sobre los datos ya consultados.

---

### 6. Refresco de Datos
- Botón para refrescar todas las asignaciones y cargos generados.
- Vuelve a ejecutar todas las consultas anteriores.

---

### 7. Mensajería y Notificaciones
- Uso de SnackBar para mostrar mensajes de error, éxito y advertencias.

---

## Lógica y Métodos Clave
- `_fetchLocationFees()`: Carga y mapea asignaciones.
- `_filterLocationFees()`: Filtra por búsqueda.
- `_selectLocationFee()`: Selecciona y muestra detalles.
- `_selectDate()`: Cambia el mes y actualiza datos.
- `_generateCharges()`: Genera cargos vía RPC.
- `_showSnackBar()`: Muestra mensajes.

---

## Requisitos de Experiencia de Usuario
- La pantalla debe ser intuitiva, con paneles claros y acciones visibles.
- Los estados visuales deben ser evidentes (colores, iconos, mensajes).
- El usuario debe poder buscar, filtrar, refrescar y generar cargos fácilmente.

---

## Notas Finales
- No omitir ningún SELECT ni consulta, toda la información es relevante.
- Mantener la lógica de backend y frontend sincronizada.
- Validar que la pantalla compile y funcione correctamente.

---

**Este archivo contiene todas las instrucciones y detalles funcionales para que Claude Sonnet 4.5 pueda restaurar y terminar la pantalla exactamente como fue acordado.**
