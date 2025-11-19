# 🚀 SQL TIMEZONE FIX - Versión Final Optimizada
# Fecha: 18 de Noviembre de 2025
# Decisión Arquitectónica: organizations.location_id SIEMPRE apunta a país (level=0)

---

## 🎯 DECISIÓN DE DISEÑO

### ✅ Restricción en Frontend (Screen de Organizaciones)
```dart
// En el formulario de creación/edición de organizaciones
DropdownButtonFormField<String>(
  decoration: const InputDecoration(labelText: 'País'),
  items: _countries.map((country) {  // ← Solo countries (level=0)
    return DropdownMenuItem(
      value: country['id'],
      child: Text('${country['flag_icon']} ${country['name']}'),
    );
  }).toList(),
  onChanged: (countryId) {
    // Este countryId se guardará en organizations.location_id
  },
)

// Query para cargar países:
await Supabase.instance.client
  .from('locations')
  .select('id, name, flag_icon, timezone')
  .eq('level', 0)  // ← RESTRICCIÓN: Solo países
  .order('name');
```

### 🔒 Constraint en Base de Datos (Opcional pero recomendado)
```sql
-- Agregar constraint para garantizar que location_id siempre apunta a país
ALTER TABLE organizations
ADD CONSTRAINT fk_organization_location_country
FOREIGN KEY (location_id) 
REFERENCES locations(id)
CHECK (
  EXISTS (
    SELECT 1 FROM locations 
    WHERE id = location_id AND level = 0
  )
);
```

---

## 📝 PARTE 1: Función get_organization_timezone (SIMPLE)

**Ejecutar en Supabase SQL Editor:**

```sql
-- ============================================
-- Función: get_organization_timezone
-- Versión: OPTIMIZADA (JOIN directo)
-- Complejidad: O(1)
-- ============================================

CREATE OR REPLACE FUNCTION public.get_organization_timezone(
    p_organization_id UUID
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_timezone TEXT;
BEGIN
  -- ✅ JOIN directo: organization → país (level=0) → timezone
  SELECT l.timezone INTO v_timezone
  FROM public.organizations o
  INNER JOIN public.locations l ON o.location_id = l.id
  WHERE o.id = p_organization_id
    AND l.level = 0;  -- Validación adicional (redundante pero segura)
  
  -- Si por alguna razón no encontramos, usar UTC
  RETURN COALESCE(v_timezone, 'UTC');
END;
$$;

COMMENT ON FUNCTION public.get_organization_timezone IS 
'Obtiene el timezone de una organización mediante JOIN directo a locations (país).
Asume que organizations.location_id SIEMPRE apunta a una location con level=0 (país).';
```

---

## 📝 PARTE 2: Modificar create_token_1a1 (SIN parámetro p_timezone)

**La función determina el timezone automáticamente:**

```sql
-- ============================================
-- Función: create_token_1a1
-- Cambio: Eliminar p_timezone, calcularlo internamente
-- ============================================

CREATE OR REPLACE FUNCTION public.create_token_1a1(
  p_token text,
  p_resident_id uuid,
  p_organization_id uuid,
  p_created_by_user_id uuid,
  p_authorized_by_user_id uuid,
  p_token_type_id uuid,
  p_location_node_id uuid,
  p_visits_allowed integer,
  p_validity_days integer,
  p_validity_hours integer,
  p_single_entry boolean,
  p_valid_from timestamp,
  p_expires_at timestamp,
  p_can_be_renewed boolean,
  p_is_permanent boolean
  -- 🔥 NO hay p_timezone - se calcula automáticamente
) RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_token_id uuid;
  v_timezone text;
  v_current_time_in_tz timestamp;
BEGIN
  -- ✅ Obtener timezone de la organización automáticamente
  v_timezone := public.get_organization_timezone(p_organization_id);
  
  -- Calcular tiempo actual en el timezone de la organización
  v_current_time_in_tz := now() AT TIME ZONE v_timezone;

  -- Insertar token con tiempos correctos
  INSERT INTO public.tokens (
    token,
    resident_id,
    organization_id,
    created_by_user_id,
    authorized_by_user_id,
    token_type_id,
    location_node_id,
    visits_allowed,
    validity_days,
    validity_hours,
    single_entry,
    valid_from,
    expires_at,
    can_be_renewed,
    is_permanent,
    created_at,
    updated_at,
    status
  ) VALUES (
    p_token,
    p_resident_id,
    p_organization_id,
    p_created_by_user_id,
    p_authorized_by_user_id,
    p_token_type_id,
    p_location_node_id,
    p_visits_allowed,
    p_validity_days,
    p_validity_hours,
    p_single_entry,
    COALESCE(p_valid_from, v_current_time_in_tz),
    COALESCE(
      p_expires_at,
      v_current_time_in_tz + 
        INTERVAL '1 day' * COALESCE(p_validity_days, 0) +
        INTERVAL '1 hour' * COALESCE(p_validity_hours, 0)
    ),
    p_can_be_renewed,
    p_is_permanent,
    v_current_time_in_tz,  -- created_at en timezone correcto
    v_current_time_in_tz,  -- updated_at en timezone correcto
    'active'
  ) RETURNING id INTO v_token_id;

  RETURN v_token_id;
END;
$$;

COMMENT ON FUNCTION public.create_token_1a1 IS 
'Crea un token de seguridad. El timezone se determina automáticamente desde la organización.
No requiere pasar p_timezone como parámetro.';
```

---

## 📝 PARTE 3: Modificar consume_token (SIN parámetro p_timezone)

```sql
-- ============================================
-- Función: consume_token
-- Cambio: Eliminar p_timezone, calcularlo internamente
-- ============================================

CREATE OR REPLACE FUNCTION public.consume_token(
  p_token_code text,
  p_user_id uuid,
  p_accesses_to_consume integer DEFAULT 1
  -- 🔥 NO hay p_timezone
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_token_record record;
  v_timezone text;
  v_current_time timestamp;
  v_new_visits_used integer;
BEGIN
  -- Buscar el token
  SELECT * INTO v_token_record
  FROM public.tokens
  WHERE token = p_token_code
    AND status = 'active';

  IF NOT FOUND THEN
    RETURN jsonb_build_object(
      'success', false,
      'message', 'Token no encontrado o inactivo'
    );
  END IF;

  -- ✅ Obtener timezone de la organización del token
  v_timezone := public.get_organization_timezone(v_token_record.organization_id);
  v_current_time := now() AT TIME ZONE v_timezone;

  -- Validar que el token está vigente
  IF v_current_time < v_token_record.valid_from THEN
    RETURN jsonb_build_object(
      'success', false,
      'message', 'Token aún no es válido'
    );
  END IF;

  IF v_current_time > v_token_record.expires_at THEN
    RETURN jsonb_build_object(
      'success', false,
      'message', 'Token expirado'
    );
  END IF;

  -- Validar visitas restantes
  IF v_token_record.single_entry AND v_token_record.visits_used >= 1 THEN
    RETURN jsonb_build_object(
      'success', false,
      'message', 'Token de entrada única ya utilizado'
    );
  END IF;

  IF v_token_record.visits_allowed IS NOT NULL THEN
    IF v_token_record.visits_used + p_accesses_to_consume > v_token_record.visits_allowed THEN
      RETURN jsonb_build_object(
        'success', false,
        'message', 'No hay suficientes visitas disponibles'
      );
    END IF;
  END IF;

  -- Consumir el token
  v_new_visits_used := v_token_record.visits_used + p_accesses_to_consume;

  UPDATE public.tokens
  SET 
    visits_used = v_new_visits_used,
    last_used_at = v_current_time,
    updated_at = v_current_time
  WHERE id = v_token_record.id;

  -- Registrar en historial
  INSERT INTO public.token_usage_history (
    token_id,
    used_by_user_id,
    used_at,
    accesses_consumed
  ) VALUES (
    v_token_record.id,
    p_user_id,
    v_current_time,
    p_accesses_to_consume
  );

  RETURN jsonb_build_object(
    'success', true,
    'message', 'Token consumido exitosamente',
    'visits_used', v_new_visits_used,
    'visits_allowed', v_token_record.visits_allowed
  );
END;
$$;

COMMENT ON FUNCTION public.consume_token IS 
'Consume un token de seguridad. El timezone se determina automáticamente desde la organización.';
```

---

## 📝 PARTE 4: Modificar get_tokens_dashboard (SIN parámetro p_timezone)

```sql
-- ============================================
-- Función: get_tokens_dashboard
-- Cambio: Eliminar p_timezone, calcularlo internamente
-- ============================================

CREATE OR REPLACE FUNCTION public.get_tokens_dashboard(
  p_organization_id uuid,
  p_status text DEFAULT 'active'
  -- 🔥 NO hay p_timezone
) RETURNS TABLE (
  token_id uuid,
  token_code text,
  resident_name text,
  created_by_name text,
  valid_from timestamp,
  expires_at timestamp,
  visits_used integer,
  visits_allowed integer,
  is_active boolean,
  time_remaining text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_timezone text;
  v_current_time timestamp;
BEGIN
  -- ✅ Obtener timezone de la organización
  v_timezone := public.get_organization_timezone(p_organization_id);
  v_current_time := now() AT TIME ZONE v_timezone;

  RETURN QUERY
  SELECT 
    t.id as token_id,
    t.token as token_code,
    CONCAT(r.first_name, ' ', r.last_name) as resident_name,
    CONCAT(u.first_name, ' ', u.last_name) as created_by_name,
    t.valid_from,
    t.expires_at,
    t.visits_used,
    t.visits_allowed,
    (v_current_time BETWEEN t.valid_from AND t.expires_at) as is_active,
    CASE 
      WHEN t.expires_at < v_current_time THEN 'Expirado'
      WHEN t.valid_from > v_current_time THEN 'No vigente aún'
      ELSE to_char(t.expires_at - v_current_time, 'HH24h MIm')
    END as time_remaining
  FROM public.tokens t
  LEFT JOIN public.users r ON t.resident_id = r.id
  LEFT JOIN public.users u ON t.created_by_user_id = u.id
  WHERE t.organization_id = p_organization_id
    AND (p_status IS NULL OR t.status = p_status)
  ORDER BY t.created_at DESC;
END;
$$;

COMMENT ON FUNCTION public.get_tokens_dashboard IS 
'Obtiene tokens para el dashboard. El timezone se determina automáticamente desde la organización.';
```

---

## 🧪 TESTS

### Test 1: Verificar get_organization_timezone

```sql
-- Debe retornar timezone del país
SELECT 
  o.name as org_name,
  l.name as country_name,
  l.level as level,
  public.get_organization_timezone(o.id) as timezone
FROM organizations o
INNER JOIN locations l ON o.location_id = l.id
LIMIT 5;

-- Resultado esperado:
-- org_name              | country_name | level | timezone
-- "Serena de Arrazola"  | "Guatemala"  | 0     | "America/Guatemala"
```

### Test 2: Crear token SIN pasar timezone

```sql
-- La app móvil llama create_token_1a1 SIN cambios
SELECT create_token_1a1(
  p_token := '123456',
  p_resident_id := 'abc123-...',
  p_organization_id := '002b5ab6-3cac-4c57-bacc-f3c1f391f609',  -- Guatemala
  p_created_by_user_id := 'def456-...',
  p_authorized_by_user_id := 'def456-...',
  p_token_type_id := 'ghi789-...',
  p_location_node_id := 'jkl012-...',
  p_visits_allowed := 3,
  p_validity_days := 1,
  p_validity_hours := 0,
  p_single_entry := false,
  p_valid_from := NULL,  -- Usará tiempo actual en timezone de Guatemala
  p_expires_at := NULL,  -- Calculará expiración en timezone de Guatemala
  p_can_be_renewed := false,
  p_is_permanent := false
);

-- Verificar que created_at y expires_at están en timezone correcto
SELECT 
  token,
  created_at,
  expires_at,
  expires_at - created_at as duration
FROM tokens
WHERE token = '123456';
```

### Test 3: Consumir token SIN pasar timezone

```sql
-- El portal web llama consume_token SIN cambios
SELECT consume_token(
  p_token_code := '123456',
  p_user_id := 'mno345-...',
  p_accesses_to_consume := 1
);

-- Resultado esperado:
-- {"success": true, "message": "Token consumido exitosamente", ...}
```

### Test 4: Dashboard SIN pasar timezone

```sql
-- El portal web llama get_tokens_dashboard SIN cambios
SELECT * FROM get_tokens_dashboard(
  p_organization_id := '002b5ab6-3cac-4c57-bacc-f3c1f391f609',
  p_status := 'active'
);

-- Debe mostrar tokens activos según timezone de Guatemala
```

---

## 🎯 VENTAJAS DE ESTA SOLUCIÓN

| Aspecto | Antes (con p_timezone) | Después (timezone automático) |
|---------|------------------------|-------------------------------|
| **Cambios en App Móvil** | ❌ Requiere modificación | ✅ CERO cambios |
| **Cambios en Portal Web** | ❌ Requiere LocationService | ✅ CERO cambios |
| **Número de llamadas DB** | ❌ 2 (get_timezone + create_token) | ✅ 1 (create_token incluye timezone) |
| **Complejidad SQL** | ⚠️ Recursividad con LOOP | ✅ JOIN directo O(1) |
| **Mantenibilidad** | ❌ Lógica en múltiples lugares | ✅ Centralizada en SQL |
| **Testability** | ⚠️ Mockear timezone en cada test | ✅ Tests en SQL |
| **Riesgo de errores** | ❌ Frontend puede olvidar timezone | ✅ Imposible olvidar |
| **Performance** | ⚠️ O(n) con recursividad | ✅ O(1) con JOIN |
| **Escalabilidad** | ❌ Cada cliente debe implementar | ✅ Nuevos clientes funcionan automáticamente |

---

## 📋 ORDEN DE EJECUCIÓN

1. ✅ **Ejecutar get_organization_timezone** (Parte 1)
2. ✅ **Probar con Test 1**
3. ✅ **Ejecutar create_token_1a1** (Parte 2)
4. ✅ **Ejecutar consume_token** (Parte 3)
5. ✅ **Ejecutar get_tokens_dashboard** (Parte 4)
6. ✅ **Probar con Tests 2, 3, 4**
7. ✅ **Eliminar LocationService del portal** (ya no se necesita)
8. ✅ **Crear screen de gestión de organizaciones** con filtro `level=0`

---

## 🔄 ROLLBACK (Si algo falla)

Ver archivo: `SQL_BACKUP_ORIGINAL.md`

```sql
-- Restaurar funciones originales
-- (copiar desde SQL_BACKUP_ORIGINAL.md)
```

---

## ✅ RESULTADO FINAL

### Frontend (Flutter) - CERO cambios necesarios

```dart
// App Móvil - NO necesita cambios
await supabase.rpc('create_token_1a1', params: {
  'p_token': token,
  'p_resident_id': residentId,
  'p_organization_id': orgId,
  // ... otros parámetros
  // ✅ NO pasa p_timezone - la función lo calcula
});

// Portal Web - NO necesita cambios
await supabase.rpc('consume_token', params: {
  'p_token_code': token,
  'p_user_id': userId,
  'p_accesses_to_consume': 1,
  // ✅ NO pasa p_timezone - la función lo calcula
});

// Portal Web - NO necesita cambios
final tokens = await supabase.rpc('get_tokens_dashboard', params: {
  'p_organization_id': orgId,
  'p_status': 'active',
  // ✅ NO pasa p_timezone - la función lo calcula
});
```

### Backend (SQL) - Cambios centralizados

```sql
-- ✅ Una sola función helper
get_organization_timezone(p_organization_id) → 'America/Guatemala'

-- ✅ Tres funciones de negocio la usan automáticamente
create_token_1a1(...) → usa get_organization_timezone internamente
consume_token(...) → usa get_organization_timezone internamente
get_tokens_dashboard(...) → usa get_organization_timezone internamente
```

---

## 🎓 LECCIONES APRENDIDAS

1. ✅ **Restricción en Frontend** = SQL más simple y rápido
2. ✅ **Encapsulación en SQL** = Frontends más simples
3. ✅ **Centralizar lógica** = Más fácil de mantener
4. ✅ **JOIN > Recursividad** = Mejor performance
5. ✅ **Backward compatibility por defecto** = Deploy sin downtime

---

**¿Listo para ejecutar?** 🚀
