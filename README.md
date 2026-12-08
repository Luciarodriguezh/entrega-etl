# Trabajo 1. Pipeline de ingesta y calidad del dato. Precios de alimentos
 
Integrantes: Lucía Rodríguez Huertas y Claudia Sabrina Torino Blanco
 
## 1. Dominio y preguntas
 
Open Food Facts y Open Prices son bases colaborativas y abiertas: cualquiera puede añadir un producto o un precio, de modo que los datos son abundantes pero heterogéneos. Las preguntas analíticas que responderemos en el Trabajo 2 son:
 
1. ¿Cómo varía el precio de un mismo producto entre países, tiendas y cadenas?
2. ¿Son más caros los productos con mejor Nutri-Score (A–B) que los de peor (D–E)?
3. ¿Qué cadenas tienen más precios en oferta y qué descuento medio aplican?
4. ¿Cómo evoluciona el precio por categoría de alimento a lo largo del tiempo?
5. ¿Existen diferencias de precio entre los productos ultraprocesados (NOVA 4) y los productos mínimamente procesados (NOVA 1)?
 
Las claves de cruce entre nuestras fuentes son el código de barras (`product_code` ↔ `code`) y el identificador de establecimiento (`location_id` ↔ `id`). La fecha de observación del precio permite incorporar la dimensión temporal al análisis.

Las comparaciones de precios tendrán en cuenta la moneda, la categoría del producto y las unidades de medida para garantizar su comparabilidad.
 
## 2. Fuentes y licencias
 
| Fuente | Formato | Acceso oficial | Volumen | Licencia | Carpeta en `raw/` | Tabla bronze |
|---|---|---|---|---|---|---|
| **Open Food Facts · productos** | TSV comprimido (`.csv.gz`), 211 columnas originales | [Descargar archivo](https://static.openfoodfacts.org/data/en.openfoodfacts.org.products.csv.gz) | 4.952.842 filas | ODbL 1.0 y DbCL 1.0 | `raw/productos/` | `bronze_productos` |
| **Open Prices · precios** | Parquet, 78 columnas originales | [Descargar archivo](https://huggingface.co/datasets/openfoodfacts/open-prices/resolve/main/prices.parquet) | 354.578 filas | ODbL 1.0 | `raw/precios/` | `bronze_precios` |
| **Open Prices · tiendas** | JSON, API REST paginada, con respaldo JSONL.GZ | [API REST](https://prices.openfoodfacts.org/api/v1/locations) · [Descargar respaldo](https://prices.openfoodfacts.org/data/locations.jsonl.gz) | 8.156 tiendas | ODbL 1.0 · © OpenStreetMap contributors | `raw/establecimientos/` | `bronze_establecimientos` |

 
Los datos de Open Food Facts y Open Prices se reutilizan bajo la licencia ODbL: se acredita a *Open Food Facts* y *Open Prices*, y los datos de tiendas incluyen información de © OpenStreetMap contributors.
Documentación oficial de las fuentes:
- https://world.openfoodfacts.org/data
- https://huggingface.co/datasets/openfoodfacts/open-prices
- https://openfoodfacts.github.io/open-prices/guides/data/
Licencias:
- https://opendatacommons.org/licenses/odbl/1-0/
- https://opendatacommons.org/licenses/dbcl/1-0/
 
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
 
```text
entrega-etl/
├── .databricks/
│   └── commit_outputs
├── README.md
├── .gitignore
├── notebooks/
│   ├── 00_config.ipynb
│   ├── 01_extraccion_bronze.ipynb
│   ├── 02_perfilado.ipynb
│   ├── 03_transformacion_silver.ipynb
│   └── 04_metricas_calidad.ipynb
├── src/
├── docs/
└── muestras/
```

Los notebooks contienen el código, las validaciones y las evidencias de ejecución del pipeline. Los archivos originales necesarios para reproducir el trabajo deben descargarse directamente desde las fuentes oficiales.

 
## 5. Cómo ejecutarlo

Se requiere una cuenta de Databricks Free Edition, acceso a Unity Catalog y Serverless Compute. Para consultar la API se necesita conexión a Internet. No se requieren claves de API ni credenciales para acceder a las fuentes públicas utilizadas.

1. Importar el repositorio desde Workspace → Create → Git folder, utilizando la URL de este repositorio y seleccionando la rama `main`.

2. Conectar los notebooks a Serverless Compute.

3. Ejecutar `00_config.ipynb` para crear el esquema `etl_macro`, los volúmenes `raw` y `ops` y los directorios de cada fuente.

4. Descargar los archivos originales desde los enlaces oficiales de la sección 2, sin modificar ni descomprimir su contenido.

5. Subir los archivos desde Catalog → workspace → etl_macro → raw → Upload to this volume, respetando las siguientes rutas:

   | Fichero | Ruta en el volumen | Procedencia |
   |---|---|---|
   | `en.openfoodfacts.org.products.csv.gz` | `raw/productos/` | Open Food Facts |
   | `prices.parquet` | `raw/precios/` | Open Prices en Hugging Face |
   | `locations.jsonl.gz` | `raw/establecimientos/` | Exportación oficial de Open Prices |

6. Ejecutar los notebooks en orden: `01` → `02` → `03` → `04`, utilizando Run All y comprobando las validaciones de cada etapa antes de continuar.

La carga de productos procesa aproximadamente 1,5 GB comprimidos en un único fichero GZIP, por lo que su ejecución puede requerir varios minutos.

La extracción de establecimientos se realiza mediante la API REST. Si esta no está disponible, se utiliza el archivo oficial `locations.jsonl.gz` como respaldo.

Los resultados pueden variar respecto a la ejecución documentada debido a las actualizaciones periódicas de las fuentes.
 
### Parámetros
 
| Parámetro | Dónde | Valor | Qué hace |
|---|---|---|---|
| `CATALOG`, `SCHEMA` | todos | `workspace`, `etl_macro` | Catálogo y esquema de trabajo |
| `USAR_API` | 01 | `True` | `False` fuerza el uso del fichero de respaldo |
| `URL_API`, `TAMANO_PAGINA` | 01 | `.../api/v1/locations`, `100` | Llamada paginada a la API |
| `reintentos`, `timeout` | 01 (`obtener_pagina`) | `3`, `30 s` | Resiliencia de la API |
 
## 6. Qué hace cada notebook
- **00 · Configuración.** Crea el esquema de trabajo, los volúmenes y los directorios necesarios. Centraliza las rutas de almacenamiento y realiza comprobaciones del entorno para facilitar la reproducibilidad del pipeline. 
- **01 · Bronze.** Lee los tres formatos (TSV, Parquet, JSON) y añade `_source_file` (`_metadata.file_path`) e `_ingest_ts`. La API se llama con `timeout`, reintentos con backoff exponencial (respeta `Retry-After`), reintento solo ante 429/5xx, pausa de 1 s entre páginas y comprobación de total, páginas e ids únicos. Cada respuesta se guarda en bruto en `raw/establecimientos/api_locations/<fecha_hora>/pagina_XXXXX.json` antes de crear la tabla. Si la API falla se usa `locations.jsonl.gz` y la columna `_origen` lo registra (`api` o `fallback`). La carga es **idempotente** (`overwrite`) y hay una prueba con una tabla auxiliar.
- **02 · Perfilado.** Por tabla: filas, columnas, tipo, % de nulos y vacíos, valores distintos, más frecuentes, rangos y patrones de formato (`regexp_extract`). Resume los problemas por dimensión.
- **03 · Silver.** Catálogo de 18 reglas (R01–R18) con tipado, normalización, deduplicación (exacta y por `row_number`), integridad referencial y **cuarentena** (`silver_precios_cuarentena`, con las columnas originales y el `motivo`). Añade **restricciones CHECK** en `silver_precios` con una demostración de rechazo, comentarios de tablas y columnas y etiquetas (`capa`, `pii`).
- **04 · Métricas.** Calcula en bronze y en silver completitud, validez, consistencia, unicidad e integridad referencial, y guarda 25 métricas en `calidad_metricas` (`tabla, columna, dimension, metrica, valor_antes, valor_despues, fecha_calculo` y el nº de filas evaluadas e incumplidas). Los `assert` fallan si una métrica empeora, si queda una regla incumplida en silver o si no cuadran los recuentos.
 
## 7. Tablas generadas (`workspace.etl_macro`)
 
| Capa | Tablas |
|---|---|
| Bronze | `bronze_productos` (4.952.842) · `bronze_precios` (354.578) · `bronze_establecimientos` (8.156) |
| Silver | `silver_productos` (4.952.785) · `silver_precios` (316.832) · `silver_establecimientos` (8.156) |
| Cuarentena | `silver_precios_cuarentena` (37.746) |
| Calidad | `calidad_metricas` (25 métricas por ejecución) |

En total, se procesaron 5.315.576 registros en Bronze y se conservaron 5.277.773 registros en Silver.

`calidad_metricas` conserva el histórico: cada ejecución del notebook 04 añade 25 filas con su `fecha_calculo`; el propio notebook consulta solo la ejecución actual.

 
## 8. Calidad del dato

El catálogo completo de las 18 reglas está documentado en el notebook 03.

Resultados de la limpieza:

- **Productos:** 57 registros excedentes por código eliminados; 21.602 productos con algún valor nutricional inválido o fuera de rango. Los valores afectados se sustituyen por `NULL` y se identifican mediante `nutricion_invalida`.
- **Precios:** 37.746 observaciones trasladadas a cuarentena por incumplimiento de las reglas de calidad, conservando 316.832 registros en Silver.
- **Establecimientos:** se conservan los 8.156 registros originales (8.007 OSM y 149 ONLINE).

Se verifica la conservación de los registros mediante las siguientes comprobaciones:

| Entidad | Bronze | Silver | Eliminados o en cuarentena |
|---|---:|---:|---:|
| Productos | 4.952.842 | 4.952.785 | 57 |
| Precios | 354.578 | 316.832 | 37.746 |
| Establecimientos | 8.156 | 8.156 | 0 |
| **Total** | **5.315.576** | **5.277.773** | **37.803** |

Se evalúan 25 métricas agrupadas en cinco dimensiones: completitud, validez, consistencia, unicidad e integridad referencial.

Un resultado del 100 % en Silver significa que se cumplen las reglas evaluadas, no que todos los datos sean perfectos o estén completos. Por este motivo, también se analiza por separado la disponibilidad de información nutricional.

La exactitud y la actualidad no se evalúan por falta de una referencia independiente y de un SLA.

 
## 9. Datos personales
 
Las fuentes incluyen identificadores de colaboradores (`owner`, `proof_owner`, `product_creator`). Las tablas silver no los incorporan; en la tabla de cuarentena, que conserva las columnas originales, quedan etiquetados con `pii = 'si'` en Unity Catalog.
 
## 10. Limitaciones
 
- Un precio sin producto en Open Food Facts va a cuarentena por integridad referencial; no es necesariamente erróneo en origen, y se revisa y reprocesa desde la tabla.
- Los umbrales (energía 0–1000 kcal, nutrientes 0–100 g por 100 g) son criterios operativos del proyecto.
- Las cantidades se normalizan solo en formatos simples (`1 kg`, `500 gr`, `1,5 l`); fórmulas como `6 x 100 g` se conservan sin normalizar.
- No hay extracción incremental: cada ejecución recarga todo (de forma idempotente).
- Los notebooks se guardan en el repositorio en formato `.ipynb`, incluyendo las salidas y evidencias de la ejecución documentada.
- Las fuentes son dinámicas y se actualizan periódicamente. Por ello, una nueva descarga desde los enlaces oficiales puede generar recuentos y métricas diferentes.
- La evaluación de calidad se limita a las reglas definidas en el proyecto y no garantiza la exactitud absoluta de los datos.

 
## 11. Autoría y reutilización
 
Código: © los integrantes del grupo, con fines docentes. Datos: Open Food Facts y Open Prices (ODbL 1.0); tiendas © OpenStreetMap contributors.
