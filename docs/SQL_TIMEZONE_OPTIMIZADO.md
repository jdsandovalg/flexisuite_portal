# 🚀 SQL OPTIMIZADO - Timezone sin Recursividad
# Fecha: 18 de Noviembre de 2025
# Autor: FlexiSuite Team

---

## 📊 ANÁLISIS: ¿Qué contiene organizations.location_id?

### Escenario A: location_id SIEMPRE apunta al país (level 0)

**Si esto es cierto:**
```
organizations table:
├─ id: 002b5ab6-3cac-4c57-bacc-f3c1f391f609
├─ name: "Serena de Arrazola"
└─ location_id: 936d0ab8-... (Guatemala país, level=0) ✅
```

**Entonces la función es TRIVIAL:**

```sql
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
  -- ✅ JOIN DIRECTO: organization → país → timezone
  SELECT l.timezone INTO v_timezone
  FROM public.organizations o
  INNER JOIN public.locations l ON o.location_id = l.id
  WHERE o.id = p_organization_id
    AND l.level = 0;  -- Validar que es país
  
  RETURN COALESCE(v_timezone, 'UTC');
END;
$$;
```

**Ventajas:**
- ✅ O(1) - una sola query
- ✅ Sin loops ni recursividad
- ✅ Ultra rápido
- ✅ Imposible que falle por límite de iteraciones

---

### Escenario B: location_id puede apuntar a CUALQUIER nivel

**Si esto es cierto:**
```
organizations table:
├─ id: 002b5ab6-3cac-4c57-bacc-f3c1f391f609
├─ name: "Serena de Arrazola"
└─ location_id: abc123-... (Condominio, level=4) ⚠️
                   ↓ parent_id
               Ciudad (level=3)
                   ↓ parent_id
               Estado (level=2)
                   ↓ parent_id
               Guatemala (level=0) → timezone: 'America/Guatemala'
```

**Entonces necesitamos recursividad:**

```sql
CREATE OR REPLACE FUNCTION public.get_organization_timezone(
    p_organization_id UUID
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_location_id UUID;
  v_current_id UUID;
  v_parent_id UUID;
  v_timezone TEXT;
  v_level INTEGER;
  v_iterations INTEGER := 0;
BEGIN
  -- Obtener location_id de la organización
  SELECT location_id INTO v_location_id
  FROM public.organizations
  WHERE id = p_organization_id;
  
  IF v_location_id IS NULL THEN
    RETURN 'UTC';
  END IF;
  
  v_current_id := v_location_id;
  
  -- Subir por la jerarquía hasta encontrar timezone
  LOOP
    v_iterations := v_iterations + 1;
    
    IF v_iterations > 10 THEN
      RETURN 'UTC';  -- Fallback seguro
    END IF;
    
    SELECT parent_id, timezone, level
    INTO v_parent_id, v_timezone, v_level
    FROM public.locations
    WHERE id = v_current_id;
    
    -- Si encontramos timezone, retornar
    IF v_timezone IS NOT NULL THEN
      RETURN v_timezone;
    END IF;
    
    -- Si llegamos al tope sin timezone
    IF v_parent_id IS NULL THEN
      RETURN 'UTC';
    END IF;
    
    v_current_id := v_parent_id;
  END LOOP;
END;
$$;
```

---

## 🎯 ¿Cuál usar?

### Verifica tu estructura ejecutando:

```sql
-- Query de diagnóstico
SELECT 
  o.id as org_id,
  o.name as org_name,
  o.location_id,
  l.id as location_id_actual,
  l.name as location_name,
  l.level as location_level,
  l.type as location_type,
  l.timezone,
  l.parent_id
FROM organizations o
LEFT JOIN locations l ON o.location_id = l.id
LIMIT 5;
```

**Si ves:**
- `location_level = 0` en TODAS las organizaciones → Usar **Escenario A** (JOIN directo)
- `location_level = 3, 4, 5...` en algunas → Usar **Escenario B** (recursivo)

---

## 🔥 RECOMENDACIÓN: Escenario A con Validación

**Si location_id SIEMPRE es país, pero quieres estar seguro:**

```sql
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
  v_level INTEGER;
BEGIN
  -- JOIN directo con validación
  SELECT l.timezone, l.level 
  INTO v_timezone, v_level
  FROM public.organizations o
  INNER JOIN public.locations l ON o.location_id = l.id
  WHERE o.id = p_organization_id;
  
  -- ⚠️ Si level != 0, loggear warning (pero no fallar)
  IF v_level != 0 THEN
    RAISE WARNING 'Organization % has location_id pointing to level %, expected 0 (country)', 
      p_organization_id, v_level;
  END IF;
  
  -- Si el location no es país pero tiene timezone, usarlo
  IF v_timezone IS NOT NULL THEN
    RETURN v_timezone;
  END IF;
  
  -- Si no tiene timezone, buscar recursivamente el padre
  -- (fallback por si acaso)
  RETURN get_timezone_recursive(
    (SELECT location_id FROM organizations WHERE id = p_organization_id)
  );
END;
$$;

-- Función helper recursiva (solo se usa si falla el JOIN directo)
CREATE OR REPLACE FUNCTION get_timezone_recursive(p_location_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
AS $$
DECLARE
  v_timezone TEXT;
  v_parent_id UUID;
BEGIN
  SELECT timezone, parent_id INTO v_timezone, v_parent_id
  FROM locations
  WHERE id = p_location_id;
  
  IF v_timezone IS NOT NULL THEN
    RETURN v_timezone;
  END IF;
  
  IF v_parent_id IS NULL THEN
    RETURN 'UTC';
  END IF;
  
  RETURN get_timezone_recursive(v_parent_id);
END;
$$;
```

---

## ✅ SIGUIENTE PASO

**Ejecuta la query de diagnóstico** y dime qué ves en `location_level`. Según eso:

1. **Si TODOS son level=0** → Usamos JOIN directo (Escenario A)
2. **Si algunos son level > 0** → Usamos recursividad (Escenario B)
3. **Si no estás seguro** → Usamos híbrido (JOIN + fallback recursivo)

---

## 🎭 APLICAR A FUNCIONES DE NEGOCIO

Una vez definida la versión correcta de `get_organization_timezone()`, aplicar a:

### create_token_1a1

```sql
CREATE OR REPLACE FUNCTION create_token_1a1(
  p_organization_id uuid,
  ... -- otros parámetros
) RETURNS uuid
AS $$
DECLARE
  v_timezone text;
  v_current_time timestamp;
BEGIN
  -- ✅ Obtener timezone automáticamente
  v_timezone := get_organization_timezone(p_organization_id);
  v_current_time := now() AT TIME ZONE v_timezone;
  
  -- Usar v_current_time en lugar de now()
  INSERT INTO tokens (..., created_at, expires_at)
  VALUES (..., v_current_time, v_current_time + INTERVAL '...');
  
  RETURN ...;
END;
$$;
```

### consume_token

```sql
CREATE OR REPLACE FUNCTION consume_token(
  p_token text,
  p_organization_id uuid,
  p_consumed_by_user_id uuid
) RETURNS ...
AS $$
DECLARE
  v_timezone text;
BEGIN
  v_timezone := get_organization_timezone(p_organization_id);
  
  -- Usar v_timezone en lógica de validación
  ...
END;
$$;
```

### get_tokens_dashboard

```sql
CREATE OR REPLACE FUNCTION get_tokens_dashboard(
  p_organization_id uuid
) RETURNS SETOF ...
AS $$
DECLARE
  v_timezone text;
BEGIN
  v_timezone := get_organization_timezone(p_organization_id);
  
  -- Filtrar tokens activos según timezone
  RETURN QUERY
  SELECT * FROM tokens
  WHERE organization_id = p_organization_id
    AND (now() AT TIME ZONE v_timezone) BETWEEN valid_from AND expires_at;
END;
$$;
```

---

## 📝 BENEFICIOS DE ESTE ENFOQUE

1. ✅ **ZERO cambios en frontends** (portal + app móvil)
2. ✅ **Lógica centralizada** (solo SQL)
3. ✅ **Mantenible** (un solo lugar para cambios)
4. ✅ **Testeable** (tests en SQL)
5. ✅ **Escalable** (nuevos clientes funcionan automáticamente)
6. ✅ **Performance** (Si location_id es país → O(1), si no → O(log n))

---

## 🔍 TEST FINAL

```sql
-- Verificar que funciona
SELECT 
  o.name,
  get_organization_timezone(o.id) as timezone_result
FROM organizations o
LIMIT 10;

-- Debe retornar algo como:
-- "Serena de Arrazola" | "America/Guatemala"
-- "Condominio XYZ"     | "America/Costa_Rica"
```
