# Trabajo 1. Pipeline de ingesta y calidad del dato. Precios de alimentos
 
Integrantes: Lucía Rodríguez Huertas y Claudia Sabrina Torino Blanco
 
## 1. Dominio y preguntas
 
Open Food Facts y Open Prices son bases colaborativas y abiertas: cualquiera puede añadir un producto o un precio, de modo que los datos son abundantes pero heterogéneos. Las preguntas analíticas que responderemos en el Trabajo 2 son:
 
1. ¿Cómo varía el precio de un mismo producto entre países, tiendas y cadenas?
2. ¿Son más caros los productos con mejor Nutri-Score (A–B) que los de peor (D–E)?
3. ¿Qué cadenas tienen más precios en oferta y qué descuento medio aplican?
4. ¿Cómo evoluciona el precio por categoría de alimento a lo largo del tiempo?
5. ¿Qué peso tienen los ultraprocesados (NOVA 4) entre los productos más escaneados?
 
Las claves de cruce entre nuestras fuentes son: código de barras (`product_code` ↔ `code`), id de tienda (`location_id` ↔ `id`) y fecha.
 
## 2. Fuentes y licencias
 
| Fuente | Formato | Acceso | Volumen | Licencia | Carpeta en `raw/` | Tabla bronze |
|---|---|---|---|---|---|---|
| **Open Food Facts · productos** | TSV comprimido (`.csv.gz`), 211 columnas | https://static.openfoodfacts.org/data/en.openfoodfacts.org.products.csv.gz | 4.952.842 filas | ODbL 1.0 y DbCL 1.0 | `raw/productos/` | `bronze_productos` |
| **Open Prices · precios** | Parquet (80 columnas) | https://huggingface.co/datasets/openfoodfacts/open-prices | 353.734 filas | ODbL 1.0 | `raw/precios/` | `bronze_precios` |
| **Open Prices · tiendas** | JSON, **API REST** paginada, con respaldo JSONL | https://prices.openfoodfacts.org/api/v1/locations | 8.156 tiendas | ODbL 1.0 · © OpenStreetMap contributors | `raw/establecimientos/` | `bronze_establecimientos` |
 
Los datos de Open Food Facts y Open Prices se reutilizan bajo la licencia ODbL: se acredita a *Open Food Facts* y *Open Prices*, y los datos de tiendas incluyen información de © OpenStreetMap contributors. El repositorio no contiene datos pesados; en `muestras/` hay únicamente copias pequeñas para pruebas.
 
## 3. Arquitectura
 
```
flowchart LR
  A[Open Prices · Parquet] --> A1[raw/precios] --> B1[bronze_precios] --> C1[silver_precios]
  B1 --> Q[silver_precios_cuarentena]
  A2[Open Prices · API REST] --> A3[raw/establecimientos<br/>api_locations/*.json] --> B2[bronze_establecimientos] --> C2[silver_establecimientos]
  A4[Open Food Facts · TSV.gz] --> A5[raw/productos] --> B3[bronze_productos] --> C3[silver_productos]
  C1 & C2 & C3 & B1 & B2 & B3 --> M[calidad_metricas]
```
 
Todo el flujo vive en el esquema `workspace.etl_macro`; los ficheros originales, en los volúmenes `raw` (datos) y `ops` (auxiliares).
 
## 4. Estructura del repositorio
 
```
entrega-etl/
├── README.md
├── .gitignore
├── notebooks/
│   ├── 00_config.ipynb                  # catálogo, esquema, volúmenes y rutas
│   ├── 01_extraccion_bronze.ipynb       # 3 fuentes → bronze_* (API con reintentos y fallback)
│   ├── 02_perfilado.ipynb               # perfilado y diagnóstico de calidad
│   ├── 03_transformacion_silver.ipynb   # reglas, silver_*, cuarentena, restricciones Delta, comentarios y PII
│   └── 04_metricas_calidad.ipynb        # calidad_metricas (antes/después) y asserts
├── src/                                 # funciones reutilizables (opcional)
├── docs/                                # memoria, diagramas y exportaciones HTML de los notebooks con salidas
└── muestras/                            # muestras pequeñas (< 5 MB) y copia de respaldo de las tiendas
```
 
## 5. Cómo ejecutarlo
 
Será necesario tener una cuenta de Databricks (catálogo `workspace`) y acceso a Internet desde el notebook para consultar la API. No hay claves de API ni credenciales.
 
1. Importar el repositorio: *Workspace → Create → Git folder* con la URL de este repositorio. Trabajad desde una rama y fusionad en `main`.
2. Ejecutar `00_config`: crea el esquema `etl_macro`, los volúmenes `raw` y `ops` y las carpetas de cada fuente.
3. Subir los ficheros originales al volumen (*Catalog → workspace → etl_macro → raw → Upload to this volume*):
 
   | Fichero | Ruta en el volumen | De dónde sale |
   |---|---|---|
   | `en.openfoodfacts.org.products.csv.gz` (~1,5 GB) | `raw/productos/` | enlace de la sección 2 |
   | `prices.parquet` | `raw/precios/` | Parquet de Hugging Face, renombrado a `prices.parquet` |
   | `locations.jsonl.gz` | `raw/establecimientos/` | copia de respaldo incluida en `muestras/` |
 
4. Ejecutar en orden `01` → `02` → `03` → `04` (*Run all* en cada uno). Cada notebook es autónomo y comprueba al principio que existen las tablas del paso anterior.
 
La carga de productos lee 1,5 GB comprimidos en un solo fichero `.gz` (no se puede dividir entre ejecutores), así que el notebook 01 tarda varios minutos.
 
### Parámetros
 
| Parámetro | Dónde | Valor | Qué hace |
|---|---|---|---|
| `CATALOG`, `SCHEMA` | todos | `workspace`, `etl_macro` | Catálogo y esquema de trabajo |
| `USAR_API` | 01 | `True` | `False` fuerza el uso del fichero de respaldo |
| `URL_API`, `TAMANO_PAGINA` | 01 | `.../api/v1/locations`, `100` | Llamada paginada a la API |
| `reintentos`, `timeout` | 01 (`obtener_pagina`) | `3`, `30 s` | Resiliencia de la API |
 
## 6. Qué hace cada notebook
 
- **01 · Bronze.** Lee los tres formatos (TSV, Parquet, JSON) y añade `_source_file` (`_metadata.file_path`) e `_ingest_ts`. La API se llama con `timeout`, reintentos con backoff exponencial (respeta `Retry-After`), reintento solo ante 429/5xx, pausa de 1 s entre páginas y comprobación de total, páginas e ids únicos. Cada respuesta se guarda en bruto en `raw/establecimientos/api_locations/<fecha_hora>/pagina_XXXXX.json` antes de crear la tabla. Si la API falla se usa `locations.jsonl.gz` y la columna `_origen` lo registra (`api` o `fallback`). La carga es **idempotente** (`overwrite`) y hay una prueba con una tabla auxiliar.
- **02 · Perfilado.** Por tabla: filas, columnas, tipo, % de nulos y vacíos, valores distintos, más frecuentes, rangos y patrones de formato (`regexp_extract`). Resume los problemas por dimensión.
- **03 · Silver.** Catálogo de 18 reglas (R01–R18) con tipado, normalización, deduplicación (exacta y por `row_number`), integridad referencial y **cuarentena** (`silver_precios_cuarentena`, con las columnas originales y el `motivo`). Añade **restricciones CHECK** en `silver_precios` con una demostración de rechazo, comentarios de tablas y columnas y etiquetas (`capa`, `pii`).
- **04 · Métricas.** Calcula en bronze y en silver completitud, validez, consistencia, unicidad e integridad referencial, y guarda 25 métricas en `calidad_metricas` (`tabla, columna, dimension, metrica, valor_antes, valor_despues, fecha_calculo` y el nº de filas evaluadas e incumplidas). Los `assert` fallan si una métrica empeora, si queda una regla incumplida en silver o si no cuadran los recuentos.
 
## 7. Tablas generadas (`workspace.etl_macro`)
 
| Capa | Tablas |
|---|---|
| Bronze | `bronze_productos` (4.952.842) · `bronze_precios` (353.734) · `bronze_establecimientos` (8.156) |
| Silver | `silver_productos` (4.952.785) · `silver_precios` (315.995) · `silver_establecimientos` (8.156) |
| Cuarentena | `silver_precios_cuarentena` (37.739) |
| Calidad | `calidad_metricas` (25 métricas por ejecución) |
 
`calidad_metricas` conserva el histórico: cada ejecución del notebook 04 añade 25 filas con su `fecha_calculo`; el propio notebook consulta solo la ejecución actual.
 
## 8. Calidad del dato
 
El catálogo completo de reglas está en el notebook 03 y en el anexo de la memoria. Resultados de la limpieza:
 
- **Productos:** 57 registros excedentes por código eliminados; 21.602 con algún valor nutricional fuera de rango (se sustituye por `NULL` y se marca con `nutricion_invalida`).
- **Precios:** 37.739 observaciones a cuarentena (duplicados marcados por la fuente, moneda o fecha ausentes, tienda o producto sin correspondencia).
- **Establecimientos:** se conservan los 8.156 (8.007 `OSM` y 149 `ONLINE`).
 
Las métricas antes y después están en `calidad_metricas` y en el notebook 04. Un 100 % en silver significa que se cumplen las reglas evaluadas, no que los datos sean perfectos: exactitud y actualidad no se evalúan por falta de una referencia independiente y de un SLA.
 
## 9. Datos personales
 
Las fuentes incluyen identificadores de colaboradores (`owner`, `proof_owner`, `product_creator`). Las tablas silver no los incorporan; en la tabla de cuarentena, que conserva las columnas originales, quedan etiquetados con `pii = 'si'` en Unity Catalog.
 
## 10. Limitaciones
 
- Un precio sin producto en Open Food Facts va a cuarentena por integridad referencial; no es necesariamente erróneo en origen, y se revisa y reprocesa desde la tabla.
- Los umbrales (energía 0–1000 kcal, nutrientes 0–100 g por 100 g) son criterios operativos del proyecto.
- Las cantidades se normalizan solo en formatos simples (`1 kg`, `500 gr`, `1,5 l`); fórmulas como `6 x 100 g` se conservan sin normalizar.
- No hay extracción incremental: cada ejecución recarga todo (de forma idempotente).
- Los notebooks se guardan en Git sin salidas por la política del workspace; las salidas están exportadas a HTML en `docs/`.
 
## 11. Autoría y reutilización
 
Código: © los integrantes del grupo, con fines docentes. Datos: Open Food Facts y Open Prices (ODbL 1.0); tiendas © OpenStreetMap contributors.
