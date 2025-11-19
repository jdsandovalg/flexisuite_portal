# 🔧 MODIFICACIÓN: create_token_1a1 con p_timezone

**Fecha:** 18 de Noviembre de 2025  
**Propósito:** Agregar parámetro `p_timezone` a `create_token_1a1` con backward compatibility

---

## ⚠️ IMPORTANTE: Backward Compatibility

Al agregar `p_timezone` con valor DEFAULT, las aplicaciones existentes (que no envían el parámetro) seguirán funcionando usando 'UTC' como fallback.

Esto permite:
- ✅ **Portal Web** ya modificado → pasará timezone dinámico
- ✅ **App Móvil** sin modificar → seguirá funcionando con UTC
- ✅ **App Móvil** después de modificar → pasará timezone dinámico

---

## 📝 Script SQL

**Ejecutar en Supabase Dashboard → SQL Editor:**

```sql
-- ============================================
-- MODIFICACIÓN: create_token_1a1
-- Fecha: 18 Nov 2025
-- Cambio: Agregar parámetro p_timezone con DEFAULT 'UTC'
-- ============================================

CREATE OR REPLACE FUNCTION public.create_token_1a1(
    p_organization_id uuid, 
    p_user_id uuid, 
    p_token_type text, 
    p_guest_id text, 
    p_guest_name text, 
    p_is_recurring boolean, 
    p_daily_start time without time zone, 
    p_daily_end time without time zone, 
    p_recurring_start_date date, 
    p_recurring_end_date date, 
    p_validity_hours integer, 
    p_max_accesses integer, 
    p_event_name text, 
    p_guests_json jsonb DEFAULT NULL::jsonb, 
    p_expires_at timestamp without time zone DEFAULT NULL::timestamp without time zone,
    p_timezone text DEFAULT 'UTC'  -- ✅ NUEVO parámetro con DEFAULT
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
    v_token_code text;
    v_token_id uuid;
    v_current_time_in_tz timestamp;  -- ✅ NUEVO
BEGIN
    -- ✅ NUEVO: Obtener tiempo actual en timezone
    v_current_time_in_tz := now() AT TIME ZONE p_timezone;

    -- Generar código único de 6 dígitos
    LOOP
        v_token_code := LPAD((FLOOR(random() * 1000000)::int)::text, 6, '0');
        IF NOT EXISTS (SELECT 1 FROM tokens WHERE token_code = v_token_code) THEN
            EXIT;
        END IF;
    END LOOP;

    -- Insertar el token "maestro"
    INSERT INTO tokens(
        organization_id, token_code, event_name, max_accesses, used_accesses,
        expires_at, status, token_type, guest_id, guest_name, user_id,
        is_recurring, daily_start, daily_end, recurring_start_date, recurring_end_date, created_at
    )
    VALUES (
        p_organization_id,
        v_token_code,
        p_event_name,
        CASE
            WHEN p_token_type = 'Eventos' THEN jsonb_array_length(p_guests_json)
            ELSE p_max_accesses
        END,
        0,
        -- ✅ MODIFICADO: Usar v_current_time_in_tz en lugar de now()
        CASE 
            WHEN p_token_type = 'Eventos' THEN p_expires_at
            WHEN p_is_recurring THEN (p_recurring_end_date + p_daily_end)::timestamp
            ELSE v_current_time_in_tz + (p_validity_hours || ' hours')::interval  -- ✅ AQUÍ
        END,
        'active',
        p_token_type,
        p_guest_id,
        p_guest_name,
        p_user_id,
        p_is_recurring,
        CASE WHEN p_is_recurring THEN p_daily_start ELSE NULL END,
        CASE WHEN p_is_recurring THEN p_daily_end ELSE NULL END,
        CASE WHEN p_is_recurring THEN p_recurring_start_date ELSE NULL END,
        CASE WHEN p_is_recurring THEN p_recurring_end_date ELSE NULL END,
        v_current_time_in_tz  -- ✅ AQUÍ también
    )
    RETURNING id INTO v_token_id;

    -- Lógica de inserción de invitados (sin cambios)
    IF p_token_type = 'Eventos' AND p_guests_json IS NOT NULL THEN
        INSERT INTO public.token_guests (token_id, guest_id, guest_name)
        SELECT
            v_token_id,
            (guest->>'Identificacion')::text,
            (guest->>'NombreCompleto')::text
        FROM jsonb_array_elements(p_guests_json) AS guest;
    END IF;

    -- Devolver token generado
    RETURN v_token_code;
END;
$function$;

-- Comentarios
COMMENT ON FUNCTION public.create_token_1a1 IS 
'Crea un token de seguridad 1-a-1. 
Versión 2.0 - Usa timezone dinámico con backward compatibility (DEFAULT UTC).';

-- Permisos (mantener los existentes)
GRANT EXECUTE ON FUNCTION public.create_token_1a1 TO authenticated;
GRANT EXECUTE ON FUNCTION public.create_token_1a1 TO service_role;
```

---

## ✅ Testing

### Test 1: Sin parámetro timezone (backward compatibility)

```sql
-- Llamar SIN p_timezone (debe usar UTC por default)
SELECT create_token_1a1(
    '002b5ab6-3cac-4c57-bacc-f3c1f391f609'::UUID,  -- organization_id
    'tu-user-id'::UUID,                             -- user_id
    'Individual',                                   -- token_type
    NULL,                                           -- guest_id
    'Juan Pérez',                                   -- guest_name
    FALSE,                                          -- is_recurring
    NULL,                                           -- daily_start
    NULL,                                           -- daily_end
    NULL,                                           -- recurring_start_date
    NULL,                                           -- recurring_end_date
    6,                                              -- validity_hours
    1,                                              -- max_accesses
    NULL,                                           -- event_name
    NULL,                                           -- guests_json
    NULL                                            -- expires_at
    -- NO se pasa p_timezone, debe usar 'UTC' por default
);

-- Verificar el token creado
SELECT token_code, created_at, expires_at, timezone
FROM tokens
WHERE organization_id = '002b5ab6-3cac-4c57-bacc-f3c1f391f609'
ORDER BY created_at DESC
LIMIT 1;

-- created_at y expires_at deben estar en UTC
```

### Test 2: Con parámetro timezone (nuevo comportamiento)

```sql
-- Llamar CON p_timezone
SELECT create_token_1a1(
    '002b5ab6-3cac-4c57-bacc-f3c1f391f609'::UUID,
    'tu-user-id'::UUID,
    'Individual',
    NULL,
    'María García',
    FALSE,
    NULL,
    NULL,
    NULL,
    NULL,
    6,
    1,
    NULL,
    NULL,
    NULL,
    'America/Guatemala'  -- ✅ Pasando timezone explícitamente
);

-- Verificar el token creado
SELECT 
    token_code, 
    created_at,
    expires_at,
    timezone,
    expires_at - created_at AS duration
FROM tokens
WHERE organization_id = '002b5ab6-3cac-4c57-bacc-f3c1f391f609'
ORDER BY created_at DESC
LIMIT 1;

-- created_at y expires_at deben estar en America/Guatemala
-- duration debe ser exactamente 6 horas
```

### Test 3: Verificar firma de función

```sql
-- Ver los parámetros de la función
SELECT 
    p.proname AS function_name,
    pg_get_function_arguments(p.oid) AS arguments
FROM pg_proc p
WHERE p.proname = 'create_token_1a1';

-- Debe mostrar p_timezone text DEFAULT 'UTC'::text al final
```

---

## 🔄 Rollback

Si algo sale mal, restaurar desde backup:

```sql
-- Copiar función original de docs/SQL_BACKUP_ORIGINAL.md
-- Y ejecutar el CREATE OR REPLACE FUNCTION...
```

---

## 📱 Siguiente Paso: Modificar App Móvil

Una vez que esta función esté actualizada en Supabase:

### Para la App Móvil (Flutter):

1. Crear `LocationService` (igual que en portal)
2. Modificar llamada a `create_token_1a1`:

```dart
// ❌ ANTES
final tokenCode = await supabase.rpc('create_token_1a1', params: {
  'p_organization_id': orgId,
  'p_user_id': userId,
  'p_token_type': 'Individual',
  // ... otros params
});

// ✅ DESPUÉS
final timezone = await locationService.getOrganizationTimezone(orgId);
final tokenCode = await supabase.rpc('create_token_1a1', params: {
  'p_organization_id': orgId,
  'p_user_id': userId,
  'p_token_type': 'Individual',
  // ... otros params
  'p_timezone': timezone,  // ✅ NUEVO
});
```

---

## 📊 Beneficios del DEFAULT 'UTC'

| Escenario | Comportamiento |
|-----------|----------------|
| **App vieja** (no envía timezone) | Usa UTC - **sigue funcionando** |
| **Portal web** (modificado) | Usa timezone dinámico - **funciona correctamente** |
| **App nueva** (después de modificar) | Usa timezone dinámico - **funciona correctamente** |

✅ **Cero downtime** - puedes actualizar SQL ahora, modificar apps después.

---

**Última actualización:** 18 de Noviembre de 2025  
**Estado:** Listo para ejecutar en Supabase
