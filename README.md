# Trabajo 1 y 2. Pipeline lakehouse de precios de alimentos (ingesta, calidad, modelo dimensional y orquestación)
 
Integrantes: Lucía Rodríguez Huertas y Claudia Sabrina Torino Blanco
 
## 1. Dominio y preguntas
 
Open Food Facts y Open Prices son bases colaborativas y abiertas: cualquiera puede añadir un producto o un precio, de modo que los datos son abundantes pero heterogéneos. Las preguntas de negocio, que se responden con consultas SQL sobre el modelo dimensional (`docs/` y `queries.sql`), son:
 
1. ¿Cómo varía el precio de un mismo producto entre países, tiendas y cadenas?
2. ¿Son más caros los productos con mejor Nutri-Score (A–B) que los de peor (D–E)?
3. ¿Qué cadenas tienen más precios en oferta y qué descuento medio aplican?
4. ¿Cómo evoluciona el precio por categoría de alimento a lo largo del tiempo?
5. ¿Existen diferencias de precio entre los productos ultraprocesados (NOVA 4) y los productos mínimamente procesados (NOVA 1)?
 
Las claves de cruce entre las fuentes son el código de barras (`product_code` ↔ `code`) y el identificador de establecimiento (`location_id` ↔ `id`). Las comparaciones de precios tienen en cuenta la moneda, la categoría y las unidades de medida.
 
## 2. Fuentes y licencias
 
| Fuente | Formato | Acceso oficial | Volumen | Licencia | Carpeta en `raw/` | Tabla bronze |
|---|---|---|---|---|---|---|
| **Open Food Facts · productos** | TSV comprimido (`.csv.gz`), 211 columnas originales | [Descargar archivo](https://static.openfoodfacts.org/data/en.openfoodfacts.org.products.csv.gz) | 4.952.842 filas | ODbL 1.0 y DbCL 1.0 | `raw/productos/` | `bronze_productos` |
| **Open Prices · precios** | Parquet, 78 columnas originales | [Descargar archivo](https://huggingface.co/datasets/openfoodfacts/open-prices/resolve/main/prices.parquet) | 354.578 filas | ODbL 1.0 | `raw/precios/` | `bronze_precios` |
| **Open Prices · tiendas** | JSON, API REST paginada, con respaldo JSONL.GZ | [API REST](https://prices.openfoodfacts.org/api/v1/locations) · [Descargar respaldo](https://prices.openfoodfacts.org/data/locations.jsonl.gz) | 8.314 tiendas | ODbL 1.0 · © OpenStreetMap contributors | `raw/establecimientos/` | `bronze_establecimientos` |

 
Los datos de Open Food Facts y Open Prices se reutilizan bajo la licencia ODbL: se acredita a *Open Food Facts* y *Open Prices*, y los datos de tiendas incluyen información de © OpenStreetMap contributors.
Documentación oficial de las fuentes:
- https://world.openfoodfacts.org/data
- https://huggingface.co/datasets/openfoodfacts/open-prices
- https://openfoodfacts.github.io/open-prices/guides/data/
Licencias:
- https://opendatacommons.org/licenses/odbl/1-0/
- https://opendatacommons.org/licenses/dbcl/1-0/
 
## 3. Arquitectura

Arquitectura lakehouse (medallion) sobre Databricks Free Edition (Unity Catalog, Delta Lake, PySpark y SQL), con carga ELT por lotes. El diagrama está en `docs/` (PNG/PDF) y es el mismo que el de la memoria.
 
```
flowchart LR
  A[Open Prices · Parquet] --> A1[raw/precios] --> B1[bronze_precios] --> C1[silver_precios]
  B1 --> Q[silver_precios_cuarentena]
  A2[Open Prices · API REST] --> A3[raw/establecimientos<br/>api_locations/*.json] --> B2[bronze_establecimientos] --> C2[silver_establecimientos]
  A4[Open Food Facts · TSV.gz] --> A5[raw/productos] --> B3[bronze_productos] --> C3[silver_productos]
  C1 & C2 & C3 & B1 & B2 & B3 --> M[calidad_metricas]
  C1 & C2 & C3 --> G[gold: fact_precios + dimensiones]
  G --> S[consultas SQL: 5 preguntas de negocio]
```
 
Todo el flujo vive en el esquema `workspace.etl_macro`; los ficheros originales, en los volúmenes `raw` (datos) y `ops` (auxiliares).
 
## 4. Estructura del repositorio
 
```text
entrega-etl/
├── README.md
├── .gitignore
├── notebooks/
│   ├── 00_config.ipynb
│   ├── 01_extraccion_bronze.ipynb
│   ├── 02_perfilado.ipynb
│   ├── 03_transformacion_silver.ipynb
│   ├── 04_metricas_calidad.ipynb
│   ├── 05_carga_modelado_gold.ipynb
│   ├── 06_orquestacion.ipynb
│   └── 07_consultas_negocio.ipynb
├── queries.sql                       # SQL de las 5 preguntas (≥1 función de ventana, ≥1 consulta SCD2)
├── job/etl_alimentacion_pipeline.json  # Job de Lakeflow exportado
├── src/
├── docs/                             # HTML con salidas, capturas del Job y de la ejecución, DESCRIBE HISTORY, diagrama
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

7. **Alternativa por Job:** importar `job/etl_alimentacion_pipeline.json` (Workflows → Jobs) y ejecutarlo. El Job `etl_alimentacion_pipeline` encadena 7 tareas: configuración → bronze → perfilado → silver → métricas → gold → control final. La ejecución documentada (todas las tareas correctas) duró 16 min 59 s y su captura está en `docs/`.

La carga de productos procesa aproximadamente 1,5 GB comprimidos en un único fichero GZIP, por lo que su ejecución puede requerir varios minutos.

La carga de productos procesa aproximadamente 1,5 GB comprimidos en un único fichero GZIP, por lo que puede tardar varios minutos. La extracción de establecimientos usa la API REST y, si no está disponible, el archivo `locations.jsonl.gz` como respaldo. Los resultados pueden variar respecto a la ejecución documentada, porque las fuentes se actualizan periódicamente.
 
### Parámetros
 
| Parámetro | Dónde | Valor | Qué hace |
|---|---|---|---|
| `CATALOG`, `SCHEMA` | todos | `workspace`, `etl_macro` | Catálogo y esquema de trabajo |
| `USAR_API` | 01 | `True` | `False` fuerza el uso del fichero de respaldo |
| `URL_API`, `TAMANO_PAGINA` | 01 | `.../api/v1/locations`, `100` | Llamada paginada a la API |
| `reintentos`, `timeout` | 01 (`obtener_pagina`) | `3`, `30 s` | Resiliencia de la API |
 
Los notebooks de gold, calidad y orquestación aceptan además widgets de Databricks para el catálogo y el esquema, de modo que el Job pueda ejecutarlos con parámetros.

## 6. Qué hace cada notebook
- **00 · Configuración.** Crea el esquema, los volúmenes y los directorios. Centraliza rutas y comprueba el entorno.
- **01 · Bronze.** Lee los tres formatos (TSV, Parquet, JSON) y añade las columnas de trazabilidad `_source_file` e `_ingest_ts` con la misma estructura en todas las tablas. La API se llama con tiempo límite, reintentos con espera creciente y comprobación de totales; cada respuesta se guarda en bruto antes de crear la tabla. Si falla, se usa `locations.jsonl.gz` y la columna `_origen` lo registra. La carga es idempotente. El historial de establecimientos se incorpora con Auto Loader (66.455 registros históricos).
- **02 · Perfilado.** Por tabla: filas, columnas, tipos, porcentaje de nulos y vacíos, valores distintos y patrones de formato; resume los problemas por dimensión.
- **03 · Silver.** Catálogo de 27 reglas con tipado, normalización, deduplicación, integridad referencial y cuarentena (`silver_precios_cuarentena`, con las columnas originales y el motivo). Añade restricciones CHECK en `silver_precios`, comentarios y etiquetas (`capa`, `pii`).
- **04 · Métricas.** Calcula en bronze y en silver completitud, validez, consistencia, unicidad e integridad referencial, y guarda 40 métricas en `calidad_metricas`. Los `assert` fallan si una métrica empeora o no cuadran los recuentos.
- **05 · Carga y modelado gold.** Construye el modelo en estrella: `fact_precios` (grano: una fila por observación de precio, identificada por `id_observacion`) y las dimensiones `dim_fecha`, `dim_producto` (SCD2; el nombre se corrige con SCD1), `dim_establecimiento`, `dim_moneda` y `dim_categoria`, con miembro desconocido (−1) y claves subrogadas deterministas (hash). Carga idempotente con MERGE sobre `id_observacion`; prueba de idempotencia sobre tablas auxiliares con `DESCRIBE HISTORY` y Change Data Feed; 4 restricciones CHECK, comentarios y etiquetas en Unity Catalog, Liquid Clustering por fecha y establecimiento, y 34 métricas bloqueantes que deben dar 0 fallos. Exporta además un data mart SQLite (9,95 MB) con dimensiones y agregados.
- **06 · Orquestación.** Parametriza el esquema para ejecutar el mismo código en `etl_macro` o en un entorno de pruebas (`etl_macro_prueba`, donde se registra una ejecución desde cero). La tarea final registra estado, duración, filas y errores en `pipeline_ejecuciones` y falla ante claves huérfanas, duplicados o métricas bloqueantes incumplidas. Control final de referencia: 23/12/2026, 16:51 UTC, estado OK, 13,08 s, 316.832 hechos y 0 métricas incumplidas (solo la tarea final, no el Job completo).
- **07 · Consultas de negocio.** Las consultas SQL de las cinco preguntas (también en `queries.sql`). Se ejecuta aparte del Job.
 
## 7. Tablas generadas (`workspace.etl_macro`)
 
| Capa | Tablas |
|---|---|
| Bronze | `bronze_productos` (4.952.842) · `bronze_precios` (354.578) · `bronze_establecimientos` (8.314) |
| Silver | `silver_productos` (4.952.785) · `silver_precios` (316.832) · `silver_establecimientos` (8.314) |
| Cuarentena | `silver_precios_cuarentena` (37.746) |
| Calidad y control | `calidad_metricas` (40 métricas por ejecución) · `pipeline_ejecuciones` |
| Gold | `fact_precios` (316.832) · `dim_fecha` (6.574) · `dim_producto` (131.814; 131.813 vigentes) · `dim_establecimiento` (8.315) · `dim_moneda` (95) · `dim_categoria` (15.949) · `gold_precios_mensuales_categoria` (88.925) · `gold_ofertas_mensuales_establecimiento` (12.847) |

En total se procesaron 5.315.734 registros en Bronze y se conservaron 5.277.931 en Silver. `calidad_metricas` conserva el histórico: cada ejecución añade sus filas con su `fecha_calculo`.

## 8. Calidad del dato

Resultados de la limpieza (ejecución documentada):
 
- **Productos:** 57 registros repetidos por código eliminados; los valores nutricionales imposibles se sustituyen por `NULL` y se identifican con `nutricion_invalida`.
- **Precios:** 37.746 observaciones (10,65 %) trasladadas a cuarentena, de las que 28.219 corresponden a un producto sin correspondencia en el catálogo; se conservan 316.832.
- **Establecimientos:** se conservan los 8.314 registros.
 
| Entidad | Bronze | Silver | Eliminados o en cuarentena |
|---|---:|---:|---:|
| Productos | 4.952.842 | 4.952.785 | 57 |
| Precios | 354.578 | 316.832 | 37.746 |
| Establecimientos | 8.314 | 8.314 | 0 |
| **Total** | **5.315.734** | **5.277.931** | **37.803** |
 
La conformidad media de productos pasa del 87,25 % al 100 % (+12,75 puntos) y la de precios, del 98,89 % al 100 % (+1,11). Un 100 % en Silver significa que se cumplen las reglas evaluadas, no que los datos sean perfectos o completos; por ello se analiza aparte la disponibilidad de información nutricional (el Nutri-Score es válido en un 30,18 % de los productos en silver). La exactitud y la actualidad no se evalúan por falta de una referencia independiente.

## 9. Modelo dimensional y orquestación
 
- **Grano:** una fila de `fact_precios` por observación individual de precio.
- **Dimensiones:** fecha, producto (versiones SCD2 con fecha de inicio y fin de validez y marca de versión actual; el nombre se corrige con SCD1), establecimiento, moneda y categoría. El miembro −1 representa el desconocido.
- **Clasificación retroactiva:** cuando no existe una versión anterior del producto, el hecho enlaza la versión base: 305.375 observaciones (96,38 %) retroactivas y 11.457 (3,62 %) desconocidas.
- **Idempotencia:** repetir un lote no cambia el resultado (0 inserciones, 0 actualizaciones, 0 borrados); la evidencia está en `docs/`.
- **Reprocesado:** Delta Lake permite volver a versiones anteriores (Time Travel).
 
## 10. Resultados de las cinco preguntas
 
Los precios se comparan solo en euros y por unidad comparable. Son resultados descriptivos, no causales.
 
| Pregunta | Resultado |
|---|---|
| P1 · Precio de un mismo producto | Nutella 750 g en nueve establecimientos de Croacia, Francia y Bélgica (febrero de 2025): de 6,52 €/kg (Carrefour Market, Francia) a 9,85 €/kg (Plodine, Croacia), alrededor de un 51 % de diferencia. Muestra pequeña. |
| P2 · Nutri-Score A–B frente a D–E | De 17 grupos (todos de Francia), A–B tiene precio medio inferior en 11 grupos, y en 11 por medianas; en 10 grupos lo es por ambas medidas. No hay una relación general: depende de la categoría. |
| P3 · Ofertas | Leclerc (Francia) acumula más ofertas (1.011, el 3,23 % de sus observaciones); Netto (Alemania) tiene la mayor proporción: 499 de 1.570 (31,78 %), con descuento medio del 28,04 %. |
| P4 · Evolución mensual (función ventana) | Precio medio por kilo y mes de las tres categorías con más observaciones, con la variación frente al mes anterior. «Cocoa and hazelnuts spreads» es estable (12–15 €/kg en 2024); «groceries» es muy irregular por ser heterogénea. |
| P5 · NOVA 4 frente a NOVA 1 | NOVA 4 tiene precio medio superior en 14 de 20 grupos; con medianas, la diferencia se mantiene en 10 (9 inferior y 1 igual). Asociación débil y sensible a valores extremos. |
 
**Validación del SCD2:** de las 316.832 observaciones, 305.375 (96,38 %) tienen clasificación retroactiva y apuntan a una versión base vigente, y 11.457 (3,62 %) al miembro desconocido (observaciones de tipo categoría).
 
## 11. Datos personales
 
Las fuentes incluyen identificadores de colaboradores (`owner`, `proof_owner`, `product_creator`). Las tablas silver no los incorporan; en la tabla de cuarentena, que conserva las columnas originales, quedan etiquetados con `pii = 'si'` en Unity Catalog. El tratamiento respeta el RGPD y la LOPDGDD.
 
## 12. Limitaciones
 
- Un precio sin producto en Open Food Facts va a cuarentena por integridad referencial; no es necesariamente erróneo en origen, y se revisa y reprocesa desde la tabla.
- Los umbrales (energía 0–1000 kcal, nutrientes 0–100 g por 100 g) son criterios operativos del proyecto.
- Las cantidades se normalizan solo en formatos simples; fórmulas como `6 x 100 g` se conservan sin normalizar.
- La carga a bronze recarga todo en cada ejecución (de forma idempotente); la carga a gold sí es incremental por MERGE.
- Las fuentes son dinámicas: una nueva descarga puede generar recuentos y métricas diferentes.
- El historial SCD2 depende de los snapshots disponibles: la primera versión de cada producto se aplica también a observaciones anteriores (clasificación retroactiva), así que no se puede demostrar una reconstrucción histórica exacta. Las observaciones de categoría no tienen producto y no entran en los análisis por Nutri-Score o NOVA.
- No hay permisos por rol ni despliegue por entornos; en producción se añadirían, junto con alertas de fallo y pruebas automáticas al subir cambios.
- Las conclusiones de las cinco preguntas son descriptivas y dependen del tamaño desigual de las muestras por establecimiento y categoría.
- La evaluación de calidad se limita a las reglas definidas y no garantiza la exactitud absoluta.

## 13. Declaración de uso de IA
 
Se ha utilizado Claude (Anthropic) como apoyo para depurar errores de los notebooks, revisar el código, redactar borradores de la memoria y del README, preparar el guion y las diapositivas de la presentación y revisar cifras. Todo se ha revisado y ejecutado por el grupo, y las cifras se han comprobado con las salidas de Databricks.
 
## 14. Autoría y reutilización
 
Código: © los integrantes del grupo, con fines docentes. Datos: Open Food Facts y Open Prices (ODbL 1.0); tiendas © OpenStreetMap contributors.
