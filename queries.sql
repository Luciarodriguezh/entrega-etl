-- Trabajo 2: Modelo dimensional y arquitectura Lakehouse
-- Lucía Rodríguez Huertas y Claudia Sabrina Torino Blanco
-- Consultas de negocio

USE CATALOG workspace;
USE SCHEMA etl_macro;

SET TIME ZONE 'UTC';


-- 1. DIFERENCIAS DE PRECIO ENTRE PAISES Y ESTABLECIMIENTOS

WITH base AS (

    SELECT
        p.code,
        p.product_name,
        d.anio,
        d.mes,
        e.country_code AS pais,
        e.id_establecimiento,
        e.name AS establecimiento,
        e.brand AS cadena,
        f.unidad_comparable,
        f.precio_normalizado

    FROM fact_precios f

    JOIN dim_producto p
        ON f.sk_producto = p.sk_producto

    JOIN dim_establecimiento e
        ON f.sk_establecimiento = e.sk_establecimiento

    JOIN dim_fecha d
        ON f.sk_fecha = d.sk_fecha

    JOIN dim_moneda m
        ON f.sk_moneda = m.sk_moneda

    WHERE f.tipo_observacion = 'PRODUCT'
        AND m.codigo_moneda = 'EUR'
        AND f.precio_normalizado IS NOT NULL
        AND e.country_code IS NOT NULL
        AND TRIM(e.country_code) <> ''

),

producto_comparable AS (

    SELECT
        code,
        anio,
        mes,
        unidad_comparable,
        COUNT(DISTINCT pais) AS paises,
        COUNT(DISTINCT id_establecimiento) AS establecimientos,
        COUNT(*) AS observaciones

    FROM base

    GROUP BY
        code, anio, mes, unidad_comparable

    HAVING COUNT(DISTINCT pais) >= 2

    ORDER BY
        paises DESC,
        establecimientos DESC,
        observaciones DESC,
        code,
        anio,
        mes,
        unidad_comparable

    LIMIT 1

)

SELECT
    b.code,
    MAX(b.product_name) AS producto,
    b.anio,
    b.mes,
    b.pais,
    b.id_establecimiento,
    b.establecimiento,
    b.cadena,
    b.unidad_comparable,
    COUNT(*) AS observaciones,
    ROUND(AVG(b.precio_normalizado), 2) AS precio_medio_eur,
    ROUND(MIN(b.precio_normalizado), 2) AS precio_minimo_eur,
    ROUND(MAX(b.precio_normalizado), 2) AS precio_maximo_eur

FROM base b

JOIN producto_comparable p
    ON b.code = p.code
    AND b.anio = p.anio
    AND b.mes = p.mes
    AND b.unidad_comparable = p.unidad_comparable

GROUP BY
    b.code,
    b.anio,
    b.mes,
    b.pais,
    b.id_establecimiento,
    b.establecimiento,
    b.cadena,
    b.unidad_comparable

ORDER BY precio_medio_eur DESC;


-- Resultados de referencia: 23/12/2026
-- Producto: Nutella 750 g.
-- Codigo: 3017620421006.
-- Periodo: febrero de 2025.
-- Paises: 3.
-- Establecimientos: 9.
-- Precio minimo: 6,52 EUR/kg.
-- Precio maximo: 9,85 EUR/kg.
-- Diferencia entre extremos: 51,07 %.
-- Se observan diferencias de precio para un mismo
-- producto sin mezclar monedas ni unidades de medida.


-- 2. RELACION ENTRE PRECIO Y NUTRI-SCORE

SELECT
    d.anio,
    e.country_code AS pais,
    c.codigo_categoria,
    c.nombre_categoria AS categoria,
    f.unidad_comparable,

    COUNT(CASE
        WHEN p.nutriscore_grade IN ('A', 'B')
        THEN 1
    END) AS observaciones_ab,

    COUNT(CASE
        WHEN p.nutriscore_grade IN ('D', 'E')
        THEN 1
    END) AS observaciones_de,

    COUNT(DISTINCT CASE
        WHEN p.nutriscore_grade IN ('A', 'B')
        THEN p.code
    END) AS productos_ab,

    COUNT(DISTINCT CASE
        WHEN p.nutriscore_grade IN ('D', 'E')
        THEN p.code
    END) AS productos_de,

    ROUND(AVG(CASE
        WHEN p.nutriscore_grade IN ('A', 'B')
        THEN f.precio_normalizado
    END), 2) AS precio_medio_ab,

    ROUND(AVG(CASE
        WHEN p.nutriscore_grade IN ('D', 'E')
        THEN f.precio_normalizado
    END), 2) AS precio_medio_de,

    ROUND(PERCENTILE_APPROX(CASE
        WHEN p.nutriscore_grade IN ('A', 'B')
        THEN f.precio_normalizado
    END, 0.5), 2) AS mediana_ab,

    ROUND(PERCENTILE_APPROX(CASE
        WHEN p.nutriscore_grade IN ('D', 'E')
        THEN f.precio_normalizado
    END, 0.5), 2) AS mediana_de,

    ROUND(
        100 * (
            AVG(CASE
                WHEN p.nutriscore_grade IN ('A', 'B')
                THEN f.precio_normalizado
            END)
            /
            NULLIF(AVG(CASE
                WHEN p.nutriscore_grade IN ('D', 'E')
                THEN f.precio_normalizado
            END), 0)
            - 1
        ), 2
    ) AS diferencia_pct

FROM fact_precios f

JOIN dim_producto p
    ON f.sk_producto = p.sk_producto

JOIN dim_categoria c
    ON f.sk_categoria = c.sk_categoria

JOIN dim_moneda m
    ON f.sk_moneda = m.sk_moneda

JOIN dim_establecimiento e
    ON f.sk_establecimiento = e.sk_establecimiento

JOIN dim_fecha d
    ON f.sk_fecha = d.sk_fecha

WHERE f.tipo_observacion = 'PRODUCT'
    AND m.codigo_moneda = 'EUR'
    AND f.precio_normalizado IS NOT NULL
    AND f.unidad_comparable IN ('KG', 'L')
    AND c.sk_categoria <> -1
    AND e.country_code IS NOT NULL
    AND TRIM(e.country_code) <> ''
    AND p.nutriscore_grade IN ('A', 'B', 'D', 'E')
    AND p.nutricion_invalida = FALSE

GROUP BY
    d.anio,
    e.country_code,
    c.codigo_categoria,
    c.nombre_categoria,
    f.unidad_comparable

HAVING observaciones_ab >= 20
    AND observaciones_de >= 20
    AND productos_ab >= 2
    AND productos_de >= 2

ORDER BY
    observaciones_ab + observaciones_de DESC,
    d.anio,
    pais,
    c.codigo_categoria,
    f.unidad_comparable

LIMIT 20;


-- Resultados de referencia: 23/12/2026
-- Grupos comparables: 17.
-- Segun la media:
-- A-B mas caros: 6 grupos.
-- A-B mas baratos: 11 grupos.
-- Segun la mediana aproximada:
-- A-B mas caros: 6 grupos.
-- A-B mas baratos: 11 grupos.
-- Dos grupos cambian de sentido al utilizar la mediana.
-- No se observa una relacion uniforme entre una mejor
-- clasificacion nutricional y un mayor precio.



-- 3. OFERTAS Y DESCUENTOS POR CADENA

SELECT
    e.country_code AS pais,
    UPPER(TRIM(e.brand)) AS cadena,

    COUNT(DISTINCT e.sk_establecimiento)
        AS establecimientos,

    SUM(g.observaciones)
        AS observaciones,

    SUM(g.observaciones_evaluables)
        AS observaciones_evaluables,

    SUM(g.ofertas)
        AS ofertas,

    ROUND(
        100 * SUM(g.ofertas)
        / NULLIF(SUM(g.observaciones_evaluables), 0),
        2
    ) AS porcentaje_ofertas,

    SUM(g.descuentos_calculables)
        AS descuentos_calculables,

    ROUND(
        SUM(g.suma_pct_descuento)
        / NULLIF(SUM(g.descuentos_calculables), 0),
        2
    ) AS descuento_medio_pct

FROM gold_ofertas_mensuales_establecimiento g

JOIN dim_establecimiento e
    ON g.sk_establecimiento = e.sk_establecimiento

JOIN dim_moneda m
    ON g.sk_moneda = m.sk_moneda

WHERE e.brand IS NOT NULL
    AND TRIM(e.brand) <> ''
    AND e.country_code IS NOT NULL
    AND TRIM(e.country_code) <> ''
    AND m.codigo_moneda = 'EUR'

GROUP BY
    e.country_code,
    UPPER(TRIM(e.brand))

HAVING SUM(g.observaciones_evaluables) >= 100

ORDER BY ofertas DESC, pais, cadena

LIMIT 20;


-- Resultados de referencia: 23/12/2026
--
-- Cadena                       Ofertas    % ofertas
-- Centre Commercial E.Leclerc    1011          3,23
-- Carrefour                       567          4,74
-- Auchan                          508          2,62
-- Netto                           499         31,78
-- Edeka                           461         19,53
--
-- E.Leclerc presenta el mayor numero de ofertas
-- observadas entre los grupos mostrados.
-- Netto presenta una proporcion de ofertas superior
-- a E.Leclerc.
-- Los descuentos medios se calculan utilizando
-- exclusivamente los descuentos calculables.



-- 4. EVOLUCION TEMPORAL DE LOS PRECIOS

WITH precios_mensuales AS (

    SELECT
        g.sk_categoria,
        c.nombre_categoria AS categoria,
        g.anio,
        g.mes,
        SUM(g.observaciones) AS observaciones,
        SUM(g.suma_precios_normalizados) AS suma_precios

    FROM gold_precios_mensuales_categoria g

    JOIN dim_categoria c
        ON g.sk_categoria = c.sk_categoria

    JOIN dim_moneda m
        ON g.sk_moneda = m.sk_moneda

    WHERE m.codigo_moneda = 'EUR'
        AND g.unidad_comparable = 'KG'
        AND g.tipo_observacion = 'PRODUCT'
        AND c.sk_categoria <> -1

    GROUP BY
        g.sk_categoria,
        c.nombre_categoria,
        g.anio,
        g.mes

    HAVING SUM(g.observaciones) >= 10

),

categorias_principales AS (

    SELECT
        sk_categoria,
        COUNT(*) AS meses,
        SUM(observaciones) AS observaciones_totales

    FROM precios_mensuales

    GROUP BY sk_categoria

    HAVING COUNT(*) >= 6

    ORDER BY
        observaciones_totales DESC,
        sk_categoria

    LIMIT 3

)

SELECT
    p.sk_categoria,
    p.categoria,
    MAKE_DATE(p.anio, p.mes, 1) AS periodo,
    p.observaciones,

    ROUND(
        p.suma_precios
        / NULLIF(p.observaciones, 0),
        2
    ) AS precio_medio_eur_kg

FROM precios_mensuales p

JOIN categorias_principales c
    ON p.sk_categoria = c.sk_categoria

ORDER BY periodo, categoria, p.sk_categoria;


-- Resultados de referencia: 23/12/2026
-- Combinaciones de categoria y mes: 99.
-- Categorias seleccionadas:
-- groceries
-- cocoa and hazelnuts spreads
-- vegetables - prepared/processed (shelf stable)
--
-- Ejemplo: cremas de cacao y avellanas.
-- Febrero de 2025: 13,09 EUR/kg.
-- Febrero de 2026: 12,04 EUR/kg.
--
-- Las categorias presentan evoluciones diferentes.
-- Estos resultados no constituyen un indice de
-- inflacion porque la composicion de los productos
-- observados puede variar entre periodos.


-- 5. PRECIO Y GRADO DE PROCESAMIENTO

SELECT
    d.anio,
    e.country_code AS pais,
    c.codigo_categoria,
    c.nombre_categoria AS categoria,
    f.unidad_comparable,

    COUNT(CASE
        WHEN p.nova_group = 1 THEN 1
    END) AS observaciones_nova1,

    COUNT(CASE
        WHEN p.nova_group = 4 THEN 1
    END) AS observaciones_nova4,

    COUNT(DISTINCT CASE
        WHEN p.nova_group = 1 THEN p.code
    END) AS productos_nova1,

    COUNT(DISTINCT CASE
        WHEN p.nova_group = 4 THEN p.code
    END) AS productos_nova4,

    ROUND(AVG(CASE
        WHEN p.nova_group = 1
        THEN f.precio_normalizado
    END), 2) AS precio_medio_nova1,

    ROUND(AVG(CASE
        WHEN p.nova_group = 4
        THEN f.precio_normalizado
    END), 2) AS precio_medio_nova4,

    ROUND(PERCENTILE_APPROX(CASE
        WHEN p.nova_group = 1
        THEN f.precio_normalizado
    END, 0.5), 2) AS mediana_nova1,

    ROUND(PERCENTILE_APPROX(CASE
        WHEN p.nova_group = 4
        THEN f.precio_normalizado
    END, 0.5), 2) AS mediana_nova4,

    ROUND(
        100 * (
            AVG(CASE
                WHEN p.nova_group = 4
                THEN f.precio_normalizado
            END)
            /
            NULLIF(AVG(CASE
                WHEN p.nova_group = 1
                THEN f.precio_normalizado
            END), 0)
            - 1
        ), 2
    ) AS diferencia_pct

FROM fact_precios f

JOIN dim_producto p
    ON f.sk_producto = p.sk_producto

JOIN dim_categoria c
    ON f.sk_categoria = c.sk_categoria

JOIN dim_moneda m
    ON f.sk_moneda = m.sk_moneda

JOIN dim_establecimiento e
    ON f.sk_establecimiento = e.sk_establecimiento

JOIN dim_fecha d
    ON f.sk_fecha = d.sk_fecha

WHERE f.tipo_observacion = 'PRODUCT'
    AND m.codigo_moneda = 'EUR'
    AND f.precio_normalizado IS NOT NULL
    AND f.unidad_comparable IN ('KG', 'L')
    AND c.sk_categoria <> -1
    AND e.country_code IS NOT NULL
    AND TRIM(e.country_code) <> ''
    AND p.nova_group IN (1, 4)

GROUP BY
    d.anio,
    e.country_code,
    c.codigo_categoria,
    c.nombre_categoria,
    f.unidad_comparable

HAVING observaciones_nova1 >= 20
    AND observaciones_nova4 >= 20
    AND productos_nova1 >= 2
    AND productos_nova4 >= 2

ORDER BY
    observaciones_nova1 + observaciones_nova4 DESC,
    d.anio,
    pais,
    c.codigo_categoria,
    f.unidad_comparable

LIMIT 20;


-- Resultados de referencia: 23/12/2026
-- Grupos mostrados: 20.
--
-- Segun la media:
-- NOVA 4 mas caros: 14 grupos.
-- NOVA 4 mas baratos: 6 grupos.
--
-- Segun la mediana aproximada redondeada:
-- NOVA 4 mas caros: 10 grupos.
-- NOVA 4 mas baratos: 9 grupos.
-- Precios iguales: 1 grupo.
--
-- La comparacion entre medias y medianas muestra
-- que los resultados son sensibles a la distribucion
-- de los precios y a posibles valores extremos.



-- LIMITACIONES DEL ANALISIS

-- Los datos representan observaciones de precios,
-- no transacciones de venta.
--
-- Las comparaciones monetarias se limitan a euros.
--
-- La cobertura geografica y temporal es desigual.
-- Los grupos de las consultas nutricionales
-- corresponden a Francia.
--
-- La clasificacion nutricional anterior a la primera
-- captura del catalogo es retrospectiva.
--
-- Las denominaciones comerciales no se consolidan
-- por grupo empresarial.
--
-- Los resultados muestran asociaciones descriptivas,
-- no relaciones causales.
--
-- Para ejecutar este fichero se requiere haber
-- completado previamente los notebooks 00 a 06.
--
-- Si se utiliza otro catalogo o esquema, modificar
-- las instrucciones USE del inicio del fichero.
--
-- Los resultados completos se encuentran en:
-- notebooks/07_consultas_negocio.ipynb
--
-- Las cifras documentadas corresponden a la ejecucion
-- del 23/12/2026 y pueden variar al actualizar las fuentes.
