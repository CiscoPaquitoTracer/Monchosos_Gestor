-- =====================================================================
-- Monchosos · Bitácora de auditoría
--
-- Cada alta, cambio o baja en cualquier tabla de negocio queda registrada en
-- interno.bitacora: quién (usuario y correo de su sesión de Google), cuándo, en qué
-- tabla, sobre qué registro y qué datos había antes y después.
--
--   * La llenan triggers en la base de datos: la app no puede saltársela ni falsear
--     el autor (sale del token que verifica Supabase, no de lo que mande la app).
--   * Vive en el esquema "interno", que la API no expone: desde la app nadie la lee,
--     la edita ni la borra. Se consulta desde el panel de Supabase (SQL Editor).
--   * No se puede modificar ni borrar ni vaciar, ni siquiera desde el panel
--     (un trigger lo impide).
--   * origen = 'automatico' marca lo que hizo otro trigger (p. ej. el descuento de
--     inventario al vender); 'directo' es lo que pidió la persona.
--
-- Tablas nuevas: después de crearlas, ejecutar  SELECT interno.auditar('nombre_tabla');
-- =====================================================================

CREATE TABLE interno.bitacora (
    id           bigint      GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    ocurrido_en  timestamptz NOT NULL DEFAULT now(),
    -- Sin llave foránea a auth.users: si se borra el usuario, su rastro se queda.
    usuario_id   uuid,
    correo       text,
    rol          text        NOT NULL,
    origen       text        NOT NULL CHECK (origen IN ('directo', 'automatico')),
    tabla        text        NOT NULL,
    operacion    text        NOT NULL CHECK (operacion IN ('alta', 'cambio', 'baja')),
    registro_id  text,
    -- alta: solo "despues"; baja: solo "antes"; cambio: solo las columnas que cambiaron.
    antes        jsonb,
    despues      jsonb
);

CREATE INDEX bitacora_ocurrido_en ON interno.bitacora (ocurrido_en);
CREATE INDEX bitacora_tabla_registro ON interno.bitacora (tabla, registro_id);
CREATE INDEX bitacora_usuario ON interno.bitacora (usuario_id);

REVOKE ALL ON interno.bitacora FROM public, anon, authenticated;

-- ---------------------------------------------------------------------
-- Trigger que escribe en la bitácora.
-- SECURITY DEFINER: escribe aunque la sesión no tenga permiso sobre la tabla.
CREATE FUNCTION interno.fn_auditar() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
    v_antes   jsonb;
    v_despues jsonb;
    v_fila    jsonb;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_despues := to_jsonb(NEW);
        v_fila := v_despues;
    ELSIF TG_OP = 'DELETE' THEN
        v_antes := to_jsonb(OLD);
        v_fila := v_antes;
    ELSE
        v_fila := to_jsonb(NEW);
        SELECT jsonb_object_agg(o.key, o.value), jsonb_object_agg(o.key, n.value)
          INTO v_antes, v_despues
          FROM jsonb_each(to_jsonb(OLD)) o
          JOIN jsonb_each(v_fila) n USING (key)
         WHERE o.value IS DISTINCT FROM n.value
           AND o.key <> 'actualizado_en';
        IF v_antes IS NULL THEN
            RETURN NULL;   -- no cambió nada que importe
        END IF;
    END IF;

    INSERT INTO interno.bitacora
        (usuario_id, correo, rol, origen, tabla, operacion, registro_id, antes, despues)
    VALUES (
        auth.uid(),
        lower(nullif(auth.jwt() ->> 'email', '')),
        -- Desde la app: 'authenticated'. Desde el panel de Supabase: 'postgres'.
        coalesce(nullif(auth.jwt() ->> 'role', ''), session_user),
        CASE WHEN pg_trigger_depth() > 1 THEN 'automatico' ELSE 'directo' END,
        TG_TABLE_NAME,
        CASE TG_OP WHEN 'INSERT' THEN 'alta' WHEN 'UPDATE' THEN 'cambio' ELSE 'baja' END,
        coalesce(v_fila ->> 'id', v_fila ->> 'correo'),
        v_antes,
        v_despues
    );
    RETURN NULL;
END $$;

-- La bitácora no se toca: ni cambios, ni bajas, ni TRUNCATE.
CREATE FUNCTION interno.fn_bitacora_inmutable() RETURNS trigger
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
    RAISE EXCEPTION 'La bitácora de auditoría no se puede modificar ni borrar'
        USING ERRCODE = 'insufficient_privilege';
END $$;

CREATE TRIGGER inmutable BEFORE UPDATE OR DELETE ON interno.bitacora
    FOR EACH ROW EXECUTE FUNCTION interno.fn_bitacora_inmutable();
CREATE TRIGGER inmutable_truncate BEFORE TRUNCATE ON interno.bitacora
    FOR EACH STATEMENT EXECUTE FUNCTION interno.fn_bitacora_inmutable();

-- ---------------------------------------------------------------------
-- Activa la auditoría en una tabla (sirve también para tablas futuras).
CREATE FUNCTION interno.auditar(p_tabla regclass) RETURNS void
LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
    EXECUTE format('DROP TRIGGER IF EXISTS auditoria ON %s', p_tabla);
    EXECUTE format(
        'CREATE TRIGGER auditoria AFTER INSERT OR UPDATE OR DELETE ON %s
             FOR EACH ROW EXECUTE FUNCTION interno.fn_auditar()', p_tabla);
END $$;

-- Todas las tablas de negocio, incluida usuarios_permitidos (quién dio o quitó acceso).
DO $$
DECLARE t text;
BEGIN
    FOR t IN SELECT tablename FROM pg_tables WHERE schemaname = 'public' LOOP
        PERFORM interno.auditar(format('public.%I', t)::regclass);
    END LOOP;
END $$;

-- La app no llama a estas funciones; los triggers sí funcionan sin este permiso.
REVOKE EXECUTE ON FUNCTION interno.fn_auditar(), interno.fn_bitacora_inmutable(), interno.auditar(regclass)
    FROM public, anon, authenticated;
