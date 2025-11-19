# 🔧 NUEVAS FUNCIONES SQL - Fix Timezone
# Fecha: 18 de Noviembre de 2025
# Propósito: Implementar timezone dinámico por organización

---

## ⚡ INSTRUCCIONES DE EJECUCIÓN

**ORDEN DE EJECUCIÓN:**
1. Ejecutar Sección 1: `get_organization_timezone` (NUEVA)
2. Probar con tests de Sección 2
3. ✅ Si funciona → Ejecutar Sección 3: Modificar funciones existentes
4. ❌ Si falla → Ver rollback en SQL_BACKUP_ORIGINAL.md

---

## 📝 SECCIÓN 1: Nueva Función get_organization_timezone

**Ejecutar PRIMERO en Supabase SQL Editor:**

```sql
-- ============================================
-- Función: get_organization_timezone
-- Propósito: Obtener timezone de organización
--            subiendo por jerarquía de locations
-- ============================================

CREATE OR REPLACE FUNCTION public.get_organization_timezone(
    p_organization_id UUID
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $function$
DECLARE
  v_location_id UUID;
  v_current_location_id UUID;
  v_parent_id UUID;
  v_timezone TEXT;
  v_type TEXT;
  v_level INTEGER;
  v_iterations INTEGER := 0;
  v_max_iterations INTEGER := 10;
BEGIN
  -- Obtener location_id de la organización
  SELECT location_id INTO v_location_id
  FROM public.organizations
  WHERE id = p_organization_id;
  
  -- Validaciones
  IF NOT FOUND THEN
    RAISE WARNING 'Organization % not found', p_organization_id;
    RETURN NULL;
  END IF;
  
  IF v_location_id IS NULL THEN
    RAISE WARNING 'Organization % has no location_id', p_organization_id;
    RETURN NULL;
  END IF;
  
  -- Inicializar búsqueda
  v_current_location_id := v_location_id;
  
  -- Buscar timezone subiendo por la jerarquía
  LOOP
    v_iterations := v_iterations + 1;
    
    -- Seguridad: máximo 10 niveles
    IF v_iterations > v_max_iterations THEN
      RAISE WARNING 'Max iterations (%) reached for org %', v_max_iterations, p_organization_id;
      RETURN NULL;
    END IF;
    
    -- Obtener datos del location actual
    SELECT 
      parent_id, 
      timezone,
      type,
      level
    INTO 
      v_parent_id, 
      v_timezone,
      v_type,
      v_level
    FROM public.locations
    WHERE id = v_current_location_id;
    
    IF NOT FOUND THEN
      RAISE WARNING 'Location % not found in hierarchy', v_current_location_id;
      RETURN NULL;
    END IF;
    
    -- Si encontramos timezone, retornarlo
    IF v_timezone IS NOT NULL AND v_timezone != '' THEN
      RETURN v_timezone;
    END IF;
    
    -- Si no hay parent, llegamos al tope
    IF v_parent_id IS NULL THEN
      RAISE WARNING 'Reached top without finding timezone for org %', p_organization_id;
      EXIT;
    END IF;
    
    -- Subir al siguiente nivel
    v_current_location_id := v_parent_id;
  END LOOP;
  
  -- No encontramos timezone
  RETURN NULL;
END;
$function$;

-- Comentarios
COMMENT ON FUNCTION public.get_organization_timezone(UUID) IS 
'Obtiene el timezone de la organización subiendo por la jerarquía de locations hasta encontrar el país (level 0) que tiene timezone definido.';

-- Permisos
GRANT EXECUTE ON FUNCTION public.get_organization_timezone(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.get_organization_timezone(UUID) TO service_role;
GRANT EXECUTE ON FUNCTION public.get_organization_timezone(UUID) TO anon;
```

---

## ✅ SECCIÓN 2: Tests de la Nueva Función

**Ejecutar DESPUÉS de crear la función:**

```sql
-- Test 1: Serena de Arrazola (Guatemala)
SELECT get_organization_timezone('002b5ab6-3cac-4c57-bacc-f3c1f391f609'::UUID) AS timezone;
-- Expected: 'America/Guatemala'

-- Test 2: Residenciales Las Orquideas (Guatemala)
SELECT get_organization_timezone('c17071c1-e78f-45c4-899b-cb1262df70eb'::UUID) AS timezone;
-- Expected: 'America/Guatemala'

-- Test 3: FlexiSuite (sin location)
SELECT get_organization_timezone('00000000-0000-0000-0000-000000000001'::UUID) AS timezone;
-- Expected: NULL

-- Test 4: Todas las organizaciones
SELECT 
  o.id,
  o.name,
  o.org_type,
  o.location_id,
  get_organization_timezone(o.id) AS timezone_calculado
FROM public.organizations o
ORDER BY o.name;
```

**⚠️ SOLO CONTINUAR si los tests retornan el timezone correcto**

---

## 🔄 SECCIÓN 3: Modificar Funciones Existentes

### ⚠️ IMPORTANTE: Solo ejecutar si los tests de Sección 2 pasaron

**NOTA:** Estas funciones YA usan `p_timezone` como parámetro, por lo que NO necesitan modificación SQL.  
El cambio está en **Flutter** que ahora obtendrá el timezone dinámicamente usando `get_organization_timezone`.

**Verificación - Las funciones actuales ya tienen `p_timezone`:**

```sql
-- Verificar que consume_token tiene p_timezone
SELECT proname, proargtypes, proargnames
FROM pg_proc
WHERE proname = 'consume_token';

-- Verificar que get_tokens_dashboard tiene p_timezone
SELECT proname, proargtypes, proargnames
FROM pg_proc
WHERE proname = 'get_tokens_dashboard';
```

**✅ Si ambas funciones YA tienen `p_timezone` en sus parámetros, NO ES NECESARIO modificarlas.**

El cambio está en **Flutter**, que pasará de:
```dart
// ❌ ANTES (hardcoded)
'p_timezone': 'America/Guatemala'

// ✅ DESPUÉS (dinámico)
'p_timezone': await locationService.getOrganizationTimezone(orgId)
```

---

## 📊 Resumen de Cambios SQL

| Función | Estado | Acción Requerida |
|---------|--------|------------------|
| `get_organization_timezone` | ⭐ NUEVA | ✅ Crear (Sección 1) |
| `consume_token` | ✅ Ya tiene `p_timezone` | ⏭️ Skip (no modificar) |
| `get_tokens_dashboard` | ✅ Ya tiene `p_timezone` | ⏭️ Skip (no modificar) |
| `create_token_1a1` | ⚠️ NO tiene `p_timezone` | ⏳ Ver abajo |

---

## 🔧 OPCIONAL: Modificar create_token_1a1

**SOLO si quieres que create_token_1a1 también use timezone dinámico:**

⚠️ **Problema:** La función actual NO recibe `p_timezone` y usa `now()` directamente.

**Solución:** Agregar parámetro `p_timezone`:

```sql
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
    p_timezone text DEFAULT 'UTC'  -- ✅ NUEVO parámetro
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

    LOOP
        v_token_code := LPAD((FLOOR(random() * 1000000)::int)::text, 6, '0');
        IF NOT EXISTS (SELECT 1 FROM tokens WHERE token_code = v_token_code) THEN
            EXIT;
        END IF;
    END LOOP;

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
        CASE 
            WHEN p_token_type = 'Eventos' THEN p_expires_at
            WHEN p_is_recurring THEN (p_recurring_end_date + p_daily_end)::timestamp
            ELSE v_current_time_in_tz + (p_validity_hours || ' hours')::interval  -- ✅ MODIFICADO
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
        v_current_time_in_tz  -- ✅ MODIFICADO
    )
    RETURNING id INTO v_token_id;

    IF p_token_type = 'Eventos' AND p_guests_json IS NOT NULL THEN
        INSERT INTO public.token_guests (token_id, guest_id, guest_name)
        SELECT
            v_token_id,
            (guest->>'Identificacion')::text,
            (guest->>'NombreCompleto')::text
        FROM jsonb_array_elements(p_guests_json) AS guest;
    END IF;

    RETURN v_token_code;
END;
$function$;
```

---

## 📋 Checklist de Ejecución

```
BACKEND:
☐ Ejecutar Sección 1 (get_organization_timezone)
☐ Ejecutar Tests de Sección 2
☐ Verificar que retorna 'America/Guatemala' para orgs de Guatemala
☐ (OPCIONAL) Ejecutar modificación de create_token_1a1
☐ Commit SQL a git/backup

SIGUIENTE PASO:
☐ Modificar Flutter (dashboard_security_tokens.dart)
```

---

**Última actualización:** 18 de Noviembre de 2025
**Estado:** Listo para ejecutar
