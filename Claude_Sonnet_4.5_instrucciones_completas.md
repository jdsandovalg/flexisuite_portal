# Instrucciones completas para restaurar y terminar la pantalla de generación de cargos de cuotas en Flexisuite Portal

## Contexto General
- Este módulo es crítico para la gestión financiera de residentes en Flexisuite Portal.
- El usuario (tú) ha invertido tiempo en definir la lógica, los flujos y la experiencia de usuario, y no debe perderse ningún detalle ni consulta.
- El trabajo previo se dañó por problemas de mezcla de fragmentos y errores de compilación, por lo que se requiere una restauración total y fiel a lo acordado.

---

## Funcionalidades y Consultas SQL/SELECT

### 1. Panel de Asignaciones Activas
- **Propósito:** Mostrar todas las asignaciones de cuotas activas para la organización y el mes seleccionado.
- **Consulta principal:**
```dart
final response = await Supabase.instance.client
  .from('user_location_fees')
  .select('*')
  .eq('organization_id', user.organizationId)
  .eq('is_active', true)
  .order('created_at', ascending: false);
```
- **Datos relacionados:** IDs de usuario, ubicación y cuota extraídos para consultas adicionales.

### 2. Panel de Detalle de Asignación
- **Propósito:** Mostrar información detallada del usuario, ubicación y cuota asociada a la asignación seleccionada.
- **Consultas relacionadas:**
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
- **Datos mostrados:** Nombre completo, email, ubicación, nombre de cuota, monto, día de cargo, si es recurrente, vigencia (valid_from, valid_to).

### 3. Panel de Estado de Cargo Generado
- **Propósito:** Indicar si el cargo ya fue generado para la asignación en el mes seleccionado.
- **Consulta de cargos generados:**
```dart
final firstOfMonth = DateTime(_selectedDate.year, _selectedDate.month, 1);
final chargesResponse = await Supabase.instance.client
  .from('user_fee_charges')
  .select('user_fee_id, charge_date')
  .gte('charge_date', firstOfMonth.toIso8601String().split('T')[0])
  .lt('charge_date', DateTime(_selectedDate.year, _selectedDate.month + 1, 1).toIso8601String().split('T')[0]);
```
- **Visualización:** Icono y color si el cargo ya fue generado. Mensaje de estado en el panel de detalle.

### 4. Generación de Cargos
- **Propósito:** Generar los cargos del mes seleccionado para todas las asignaciones activas.
- **Llamada RPC Supabase:**
```dart
await Supabase.instance.client.rpc(
  'generate_monthly_fee_charges',
  params: {'p_run_date': _selectedDate.toIso8601String().split('T')[0]},
);
```
- **Mensajes:** Mostrar SnackBar de éxito o error.

### 5. Búsqueda y Filtrado
- **Propósito:** Permitir al usuario buscar por nombre, ubicación o cuota.
- **Lógica:** Filtra la lista de asignaciones usando el texto ingresado en el campo de búsqueda.

### 6. Refresco de Datos
- **Propósito:** Permitir al usuario actualizar la información en pantalla.
- **Acción:** Vuelve a ejecutar todas las consultas anteriores para actualizar asignaciones, usuarios, ubicaciones, cuotas y cargos generados.

---

## Lógica y Métodos Clave
- `_fetchLocationFees()`: Carga y mapea asignaciones.
- `_filterLocationFees()`: Filtra por búsqueda.
- `_selectLocationFee()`: Selecciona y muestra detalles.
- `_selectDate()`: Cambia el mes y actualiza datos.
- `_generateCharges()`: Genera cargos vía RPC.
- `_showSnackBar()`: Muestra mensajes.

---

## Experiencia de Usuario y Detalles Visuales
- La pantalla debe ser intuitiva, con paneles claros y acciones visibles.
- Los estados visuales deben ser evidentes (colores, iconos, mensajes).
- El usuario debe poder buscar, filtrar, refrescar y generar cargos fácilmente.
- El panel de detalle debe mostrar toda la información relevante de la asignación seleccionada.
- El botón flotante de generación debe estar siempre visible y deshabilitarse durante la operación.
- Los mensajes de error y éxito deben ser claros y oportunos.

---

## Recomendaciones para el Agente
- No omitir ningún SELECT ni consulta, toda la información es relevante y propiedad del usuario.
- Mantener la lógica de backend y frontend sincronizada.
- Validar que la pantalla compile y funcione correctamente.
- Si tienes dudas sobre la intención visual, prioriza la claridad y la experiencia del usuario.
- Si encuentras fragmentos rotos, elimínalos y restaura solo la versión funcional.
- Si el usuario agrega nuevas instrucciones, intégralas sin perder lo anterior.

---

## Notas Finales
- Este archivo es la referencia completa y definitiva para restaurar la pantalla.
- El usuario espera rapidez, fidelidad y atención al detalle.
- Si tienes dudas, pregunta antes de asumir.

---

**Con esta guía, cualquier agente (Claude Sonnet 4.5 o GPT-4.1) puede restaurar y terminar la pantalla sin perder nada del conocimiento ni la visión del usuario.**
