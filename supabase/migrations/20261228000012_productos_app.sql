-- =====================================================================
-- Alta y edición de productos desde la app, con los insumos que gasta cada uno.
--
-- El descuento al vender ya existe (recetas + triggers de la migración 001). Aquí solo
-- se agrega la función que guarda producto y receta en UNA transacción.
-- =====================================================================

-- {
--   "id": null,              // null = producto nuevo
--   "variante_id": null,     // al editar un tamaño ("5 piezas"): precio, activo y receta son suyos
--   "categoria": "Burgers",  // solo al crear
--   "nombre": "", "descripcion": "",   // si no vienen al editar, se quedan igual
--   "precio": 75, "activo": true,
--   "receta": [{"insumo_id": 1, "cantidad": 0.150}]   // reemplaza la anterior; si no viene, no se toca
-- }
CREATE FUNCTION guardar_producto(datos jsonb) RETURNS bigint
LANGUAGE plpgsql SET search_path = public AS $$
DECLARE
    p_id     bigint  := nullif(datos ->> 'id', '')::bigint;
    v_id     bigint  := nullif(datos ->> 'variante_id', '')::bigint;
    v_precio numeric := nullif(datos ->> 'precio', '')::numeric;
    v_activo boolean := coalesce((datos ->> 'activo')::boolean, true);
    v_nombre text    := nullif(trim(datos ->> 'nombre'), '');
    c_id     smallint;
BEGIN
    IF v_precio IS NULL OR v_precio <= 0 THEN
        RAISE EXCEPTION 'El precio debe ser mayor a 0';
    END IF;

    BEGIN
        IF p_id IS NULL THEN
            IF v_nombre IS NULL THEN
                RAISE EXCEPTION 'Escribe el nombre del producto';
            END IF;
            -- Los combos se arman con grupos y "Extras" es de precio libre: no se crean así.
            SELECT id INTO c_id FROM categorias_menu
             WHERE nombre = datos ->> 'categoria' AND nombre NOT IN ('Combos', 'Extras');
            IF c_id IS NULL THEN
                RAISE EXCEPTION 'No se pueden crear productos en la categoría "%"', datos ->> 'categoria';
            END IF;
            INSERT INTO productos (categoria_id, nombre, descripcion, precio, activo, orden)
            VALUES (c_id, v_nombre, nullif(trim(datos ->> 'descripcion'), ''), v_precio, v_activo,
                    (SELECT coalesce(max(orden), 0) + 1 FROM productos WHERE categoria_id = c_id))
            RETURNING id INTO p_id;
        ELSIF v_id IS NOT NULL THEN
            UPDATE variantes SET precio = v_precio, activo = v_activo
             WHERE id = v_id AND producto_id = p_id;
            IF NOT FOUND THEN
                RAISE EXCEPTION 'El tamaño % no existe en el producto %', v_id, p_id;
            END IF;
        ELSE
            IF EXISTS (SELECT 1 FROM variantes WHERE producto_id = p_id) THEN
                RAISE EXCEPTION 'El producto se vende por tamaño: edita cada tamaño';
            END IF;
            UPDATE productos
               SET precio = v_precio, activo = v_activo,
                   nombre = coalesce(v_nombre, nombre),
                   descripcion = CASE WHEN datos ? 'descripcion'
                                      THEN nullif(trim(datos ->> 'descripcion'), '')
                                      ELSE descripcion END
             WHERE id = p_id;
            IF NOT FOUND THEN
                RAISE EXCEPTION 'El producto % no existe', p_id;
            END IF;
        END IF;
    EXCEPTION WHEN unique_violation THEN
        RAISE EXCEPTION 'Ya existe un producto llamado "%" en esa categoría', v_nombre;
    END;

    IF jsonb_typeof(datos -> 'receta') = 'array' THEN
        -- Lo que era común a todos los tamaños pasa a cada uno, para poder cambiar solo este.
        IF v_id IS NOT NULL THEN
            INSERT INTO recetas (producto_id, variante_id, insumo_id, cantidad)
            SELECT r.producto_id, v.id, r.insumo_id, r.cantidad
              FROM recetas r JOIN variantes v ON v.producto_id = r.producto_id
             WHERE r.producto_id = p_id AND r.variante_id IS NULL
            ON CONFLICT (producto_id, variante_id, insumo_id)
            DO UPDATE SET cantidad = recetas.cantidad + excluded.cantidad;
            DELETE FROM recetas WHERE producto_id = p_id AND variante_id IS NULL;
        END IF;

        DELETE FROM recetas
         WHERE producto_id = p_id AND variante_id IS NOT DISTINCT FROM v_id
           AND insumo_id NOT IN (SELECT (x ->> 'insumo_id')::bigint
                                   FROM jsonb_array_elements(datos -> 'receta') x);
        INSERT INTO recetas (producto_id, variante_id, insumo_id, cantidad)
        SELECT p_id, v_id, (x ->> 'insumo_id')::bigint, sum((x ->> 'cantidad')::numeric)
          FROM jsonb_array_elements(datos -> 'receta') x
         GROUP BY 3
        ON CONFLICT (producto_id, variante_id, insumo_id)
        DO UPDATE SET cantidad = excluded.cantidad WHERE recetas.cantidad <> excluded.cantidad;
    END IF;

    RETURN p_id;
END $$;

REVOKE EXECUTE ON FUNCTION guardar_producto(jsonb) FROM public, anon;
GRANT EXECUTE ON FUNCTION guardar_producto(jsonb) TO authenticated;
