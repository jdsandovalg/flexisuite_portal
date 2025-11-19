# 🗄️ BACKUP SQL - FlexiSuite Portal
# Fecha: 18 de Noviembre de 2025
# Propósito: Backup antes de implementar fix de timezone

---

## ⚠️ IMPORTANTE

Este archivo contiene el código SQL ORIGINAL de las funciones RPC antes del fix de timezone.
Úsalo para hacer rollback si algo sale mal.

---

## 📋 ÍNDICE

1. [create_token_1a1](#create_token_1a1) - Crear tokens de seguridad
2. [consume_token](#consume_token) - Consumir/validar tokens
3. [get_tokens_dashboard](#get_tokens_dashboard) - Dashboard de tokens activos

---

## 🔧 Rollback Rápido

Si necesitas volver atrás:

```sql
-- 1. Ve a Supabase Dashboard → SQL Editor
-- 2. Copia la función que quieres restaurar de abajo
-- 3. Ejecuta el CREATE OR REPLACE FUNCTION...
-- 4. Verifica con SELECT * FROM function_name(params);
```

---

## 📝 FUNCIONES ORIGINALES

### create_token_1a1

**Última actualización:** 18 Nov 2025 (antes del fix timezone)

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
    p_expires_at timestamp without time zone DEFAULT NULL::timestamp without time zone
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
    v_token_code text;
    v_token_id uuid;
BEGIN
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
            ELSE now() + (p_validity_hours || ' hours')::interval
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
        now()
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

### consume_token

**Última actualización:** 18 Nov 2025 (antes del fix timezone)

```sql
CREATE OR REPLACE FUNCTION public.consume_token(
    p_token_code text, 
    p_user_id uuid, 
    p_timezone text, 
    p_accesses_to_consume integer DEFAULT 1
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
    tk RECORD;
    v_new_used_accesses INTEGER;
    v_new_status TEXT;
    v_audit_notes TEXT;
    v_token_type_lower TEXT;
    v_last_used_on_update DATE;
    v_current_local_date DATE;
    v_current_local_time TIME;
BEGIN
    SELECT * INTO tk FROM tokens WHERE token_code = p_token_code AND user_id = p_user_id AND status = 'active' LIMIT 1;
    IF NOT FOUND THEN RETURN json_build_object('error', 'Token no encontrado o no activo.'); END IF;

    v_token_type_lower := LOWER(tk.token_type);
    v_last_used_on_update := tk.last_used_on;

    v_current_local_date := (now() AT TIME ZONE p_timezone)::date;
    v_current_local_time := (now() AT TIME ZONE p_timezone)::time;

    IF tk.is_recurring THEN
        IF NOT (v_current_local_date >= tk.recurring_start_date AND v_current_local_date <= tk.recurring_end_date AND v_current_local_time >= tk.daily_start AND v_current_local_time <= tk.daily_end) THEN
            RETURN json_build_object('error', 'Token recurrente fuera de su horario o rango de fechas.');
        END IF;
        IF tk.last_used_on = v_current_local_date THEN
            RETURN json_build_object('error', 'Este token recurrente ya fue utilizado el día de hoy.');
        END IF;
    ELSE
        IF tk.expires_at IS NULL OR tk.expires_at < now() THEN RETURN json_build_object('error', 'Token expirado.'); END IF;
    END IF;

    IF v_token_type_lower IN ('individual', 'servicios básicos') THEN
        IF p_accesses_to_consume != 1 THEN RETURN json_build_object('error', 'Tokens de uso único solo permiten 1 acceso.'); END IF;
        v_new_used_accesses := tk.used_accesses + 1;
        v_new_status := 'terminated';
        v_audit_notes := 'Token de uso único consumido.';
    ELSIF v_token_type_lower IN ('airbnb', 'recurrente') THEN
        IF p_accesses_to_consume != 1 THEN RETURN json_build_object('error', 'Tokens Airbnb/Recurrentes solo permiten 1 acceso.'); END IF;
        v_new_used_accesses := tk.used_accesses + 1;
        v_new_status := 'active';
        v_last_used_on_update := v_current_local_date;
        v_audit_notes := 'Token recurrente/Airbnb consumido.';
    ELSIF v_token_type_lower = 'eventos' THEN
        v_new_used_accesses := tk.used_accesses + p_accesses_to_consume;
        IF v_new_used_accesses > tk.max_accesses THEN RETURN json_build_object('error', 'Se excede el máximo de accesos.'); END IF;
        v_new_status := CASE WHEN v_new_used_accesses = tk.max_accesses THEN 'terminated' ELSE 'active' END;
        v_audit_notes := CONCAT('Ingresan ', p_accesses_to_consume, ' persona(s).');
    ELSE
        RETURN json_build_object('error', 'Tipo de token desconocido.');
    END IF;

    UPDATE tokens
    SET used_accesses = v_new_used_accesses,
        status = v_new_status,
        last_used_on = v_last_used_on_update
    WHERE id = tk.id;

    RETURN json_build_object('success', true, 'message', 'Token consumido exitosamente.');
END;
$function$;
```

---

### get_tokens_dashboard

**Última actualización:** 18 Nov 2025 (antes del fix timezone)

```sql
CREATE OR REPLACE FUNCTION public.get_tokens_dashboard(
    p_organization_id uuid, 
    p_timezone text
)
RETURNS json
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
DECLARE
    result JSON;
BEGIN
    SELECT json_agg(
        json_build_object(
            'token_code', t.token_code,
            'token_type', t.token_type,
            'status', t.status,
            'used_accesses', t.used_accesses,
            'max_accesses', t.max_accesses,
            'remaining', t.max_accesses - t.used_accesses,
            'expires_at', t.expires_at,
            'user_id', u.id,
            'first_name', u.first_name,
            'last_name', u.last_name,
            'full_location', public.get_location_path(l.id),
            'semaforo',
                CASE
                    WHEN t.is_recurring THEN
                        CASE
                            WHEN (now() AT TIME ZONE p_timezone)::date > t.recurring_end_date THEN 'rojo'
                            WHEN (now() AT TIME ZONE p_timezone)::date = t.recurring_end_date THEN 'amarillo'
                            ELSE 'verde'
                        END
                    ELSE
                        CASE
                            WHEN t.expires_at < now() THEN 'rojo'
                            WHEN t.expires_at < now() + (t.expires_at - now()) * 0.25 THEN 'rojo'
                            WHEN t.expires_at < now() + (t.expires_at - now()) * 0.75 THEN 'amarillo'
                            ELSE 'verde'
                        END
                END,
            'guest_list',
                CASE
                    WHEN t.token_type = 'evento' THEN
                        (SELECT json_agg(json_build_object('guest_id', g.guest_id, 'guest_name', g.guest_name, 'used', g.used))
                         FROM token_guests g
                         WHERE g.token_id = t.id)
                    ELSE json_build_object('guest_id', t.guest_id, 'guest_name', t.guest_name, 'used', CASE WHEN t.used_accesses > 0 THEN true ELSE false END)
                END
        )
        ORDER BY
            CASE
                WHEN t.is_recurring THEN
                    CASE
                        WHEN (now() AT TIME ZONE p_timezone)::date > t.recurring_end_date THEN 1
                        WHEN (now() AT TIME ZONE p_timezone)::date = t.recurring_end_date THEN 2
                        ELSE 3
                    END
                ELSE
                    CASE
                        WHEN t.expires_at < now() + (t.expires_at - now()) * 0.75 THEN 1
                        ELSE 3
                    END
            END,
            COALESCE(t.expires_at, (t.recurring_end_date + t.daily_end)::timestamp) ASC
    ) INTO result
    FROM tokens t
    JOIN users u ON u.id = t.user_id
    LEFT JOIN locations l ON l.id = u.location_id
    WHERE t.organization_id = p_organization_id
      AND t.status = 'active'
      AND (
        (t.is_recurring = FALSE AND t.expires_at > now())
        OR
        (
          t.is_recurring = TRUE AND
          (now() AT TIME ZONE p_timezone)::date >= t.recurring_start_date AND
          (now() AT TIME ZONE p_timezone)::date <= t.recurring_end_date AND
          (now() AT TIME ZONE p_timezone)::time >= t.daily_start AND
          (now() AT TIME ZONE p_timezone)::time <= t.daily_end AND
          (t.last_used_on IS NULL OR t.last_used_on != (now() AT TIME ZONE p_timezone)::date)
        )
      );

    RETURN COALESCE(result, '[]'::JSON);
END;
$function$;
```

---

## 📊 Metadata

**Proyecto:** FlexiSuite Portal  
**Base de datos:** Supabase PostgreSQL  
**Schema:** public  
**Autor:** FlexiSuite Team  
**Fecha backup:** 18 de Noviembre de 2025  

---

## 🔍 Cómo obtener el código de funciones en Supabase

```sql
-- Listar todas las funciones
SELECT 
    p.proname AS function_name,
    pg_get_functiondef(p.oid) AS definition
FROM pg_proc p
JOIN pg_namespace n ON p.pronamespace = n.oid
WHERE n.nspname = 'public'
ORDER BY p.proname;

-- O una función específica:
SELECT pg_get_functiondef(oid) 
FROM pg_proc 
WHERE proname = 'nombre_de_funcion' 
  AND pronamespace = 'public'::regnamespace;
```

---

## ✅ Checklist de Backup

- [ ] create_token_1a1 respaldado
- [ ] consume_token respaldado
- [ ] get_tokens_dashboard respaldado
- [ ] Backup probado (se puede ejecutar)
- [ ] Commit de este archivo a git

---

**Próximo paso:** Una vez completado este backup, proceder con la creación de la función `get_organization_timezone`
