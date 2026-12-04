# 01 - EXPLAIN, ANALYZE y BUFFERS

[Inicio](../README.md) · [Roadmap](../ROADMAP.md) · [Capítulo anterior](00-ambiente-reproducible.md)

**Estado:** 🟨 En curso - 2 de 6 laboratorios validados. Corte: 2026-12-04.

## Objetivo y alcance

Interpretar cómo PostgreSQL selecciona y ejecuta planes, distinguir estimaciones de mediciones reales y diagnosticar el trabajo del motor mediante filas, tiempos y buffers. El capítulo se centra en diagnóstico, sin crear índices permanentes ni modificar parámetros globales. Un plan diferente no demuestra por sí mismo una mejora de rendimiento.

| Laboratorio | Objetivo | Estado |
|---|---|---|
| 01.1 | Fundamentos de los planes de ejecución | Completado |
| 01.2 | EXPLAIN y estimaciones del planificador | Completado |
| 01.3 | EXPLAIN ANALYZE y ejecución real | Pendiente |
| 01.4 | BUFFERS y acceso a datos | Pendiente |
| 01.5 | Interpretación de planes con múltiples nodos | Pendiente |
| 01.6 | Diagnóstico integrador | Pendiente |

## 01.1 - Fundamentos de los planes de ejecución

### Objetivo y prerrequisitos

Reconocer estrategias de acceso, distinguir nodos de propiedades e interpretar relaciones padre-hijo. Se reutiliza el [ambiente reproducible](00-ambiente-reproducible.md), PostgreSQL 17.12, pgAdmin y la base `performance_lab`. Los datos sintéticos se preparan con los [scripts SQL](../sql/). No se requiere modificar datos ni estructuras.

### 1. Del SQL al plan

SQL es declarativo: especifica el resultado deseado, no el procedimiento físico para obtenerlo. Una misma consulta puede admitir distintas estrategias. El planificador evalúa alternativas mediante estimaciones y selecciona un plan; el ejecutor realiza las operaciones que lo componen. La elección no garantiza el menor tiempo real.

```mermaid
flowchart TD
 A[Consulta SQL] --> B[Análisis sintáctico y semántico]
 B --> C[Reescritura]
 C --> D[Planificador]
 D --> E[Árbol del plan]
 E --> F[Ejecutor]
 F --> G[Resultado]
```

`EXPLAIN` muestra el plan seleccionado sin ejecutar la consulta principal cuando no se utiliza `ANALYZE`. `COSTS OFF` oculta las estimaciones de costo, filas y ancho, permitiendo concentrarse en la estructura. No desactiva el cálculo de costos del planificador. `EXPLAIN ANALYZE`, en cambio, ejecuta la sentencia; debe evaluarse el riesgo antes de utilizarlo con escrituras.

### 2. Estrategias de acceso

La tabla heap almacena versiones de filas en páginas. Un índice es una estructura adicional que permite localizar entradas según sus claves. El acceso a una página no equivale necesariamente a una lectura física de disco.

| Estrategia | Funcionamiento | Escenario habitual |
|---|---|---|
| Seq Scan | Recorre páginas de la tabla y evalúa visibilidad y filtros | Tabla pequeña, muchas filas o ausencia de índice adecuado |
| Index Scan | Localiza candidatos en el índice y recupera datos del heap | Búsqueda selectiva compatible con el índice |
| Index Only Scan | Obtiene valores del índice; consulta el heap si la visibilidad lo exige | Todas las columnas necesarias disponibles en el índice |
| Bitmap Scan | Construye un mapa de ubicaciones y accede a páginas del heap | Cantidad intermedia de candidatos |

No existe un porcentaje universal que determine la estrategia. Influyen estadísticas, costos, orden requerido, columnas solicitadas y características del acceso. La lista no es exhaustiva.

```mermaid
flowchart LR
 A[Seq Scan] --> B[Heap]
 C[Index Scan] --> D[Índice] --> E[Heap]
 F[Bitmap Index Scan] --> G[Bitmap de ubicaciones] --> H[Bitmap Heap Scan] --> I[Heap]
```

Un B-tree organiza claves en páginas raíz, internas cuando existen y hojas. Las hojas permiten localizar tuplas mediante TID, compuesto por número de bloque y número de elemento. La altura y distribución físicas del índice del laboratorio no se inspeccionaron. En un Bitmap Scan, el mapa puede representar ubicaciones exactas o páginas que requieren reevaluación; agrupar accesos por página puede reducir trabajo respecto a búsquedas individuales.

### 3. Verificación del escenario

Ejecutar en pgAdmin conectado a `performance_lab`:

```sql
SELECT current_database() AS database_name,
       current_setting('server_version') AS pg_version,
       (SELECT count(*) FROM lab.customers) AS customer_count,
       (SELECT string_agg(indexdef, ' | ' ORDER BY indexname)
        FROM pg_indexes
        WHERE schemaname = 'lab' AND tablename = 'customers') AS available_indexes;
```

Resultado observado: base `performance_lab`, versión `17.12 (Debian 17.12-1.pgdg12+1)`, 10.000 clientes y un único índice:

```sql
CREATE UNIQUE INDEX customers_pkey ON lab.customers USING btree (customer_id)
```

La tabla contiene `customer_id` (integer), `name` (varchar(100)) y `region` (varchar(50)). Solo la primera columna está indexada. El conteo ejecutado verifica volumen, no distribución ni condiciones de caché.

![01-01 - Verificación de base, versión, filas e índice](images/tema-01/01-01-contexto-ambiente.png)

### 4. Experimento 1 - Acceso completo

**Problema:** determinar si disponer de una clave primaria implica utilizar su índice al solicitar toda la tabla.

**Hipótesis H01.1-01:** se seleccionará Seq Scan porque se solicitan todas las filas y columnas, sin filtro ni orden requerido. Recorrer el índice no reduce el conjunto solicitado y puede añadir trabajo.

```sql
EXPLAIN (COSTS OFF)
SELECT * FROM lab.customers;
```

Plan observado:

```text
Seq Scan on customers
```

![01-02 - Plan de acceso completo](images/tema-01/01-02-plan-acceso-tabla.png)

`Seq Scan` es el tipo de nodo; `on customers` identifica la relación. El único nodo es raíz y hoja. La hipótesis queda confirmada respecto a la selección del plan. No se han medido filas procesadas, páginas ni tiempos reales.

### 5. Experimento 2 - Acceso con filtrado

Acceder a registros y filtrar registros son responsabilidades distintas. Una consulta que devuelve pocas filas puede necesitar examinar toda la tabla si no existe un mecanismo adecuado para localizar candidatos.

**Hipótesis H01.1-02:** se seleccionará Seq Scan con Filter porque el índice sobre customer_id no permite localizar directamente coincidencias por region.

```sql
EXPLAIN (COSTS OFF)
SELECT * FROM lab.customers WHERE region = 'Norte';
```

Plan observado:

```text
Seq Scan on customers
  Filter: ((region)::text = 'Norte'::text)
```

![01-03 - Recorrido secuencial con filtro](images/tema-01/01-03-plan-filtrado.png)

`Filter` es una propiedad del nodo, no un segundo nodo. La representación `::text` expresa conversiones de tipo compatibles con varchar; no demuestra un problema de rendimiento. La hipótesis queda confirmada. No se verificó cuántas filas pertenecen a Norte ni cuántas se descartarían durante la ejecución.

**Transferencia:** reducir filas devueltas no implica reducir filas examinadas ni páginas accedidas.

### 6. Experimento 3 - Búsqueda por clave primaria

La igualdad sobre una clave primaria limita el resultado lógico a cero o una fila. El índice permite localizar candidatos, pero no contiene name ni region. Para SELECT * se requiere recuperar esas columnas del heap si existe una fila visible.

**Hipótesis H01.1-03:** se seleccionará Index Scan usando customers_pkey, con Index Cond sobre customer_id.

```sql
EXPLAIN (COSTS OFF)
SELECT * FROM lab.customers WHERE customer_id = 500;
```

Plan observado:

```text
Index Scan using customers_pkey on customers
  Index Cond: (customer_id = 500)
```

![01-04 - Acceso mediante clave primaria](images/tema-01/01-04-plan-clave-primaria.png)

La hipótesis queda confirmada. El plan contiene un único nodo que involucra índice y tabla. `Index Cond` restringe la búsqueda mediante el índice; `Filter` evalúa condiciones sobre candidatos obtenidos por el nodo. Ambas propiedades pueden coexistir. No se comprobó la existencia de la fila mediante esta consulta EXPLAIN ni se midió una mejora de rendimiento.

### 7. Experimento 4 - Jerarquía y ordenamiento

Un plan es un árbol: la raíz produce el resultado final; un padre consume resultados de sus hijos; una hoja no tiene hijos. Además de accesos existen nodos como Sort, Aggregate, Hash Join y Limit. La indentación y `->` identifican relaciones en el formato textual. Leer desde la raíz ayuda a reconocer dependencias; desde las hojas ayuda a entender el flujo de datos. No es una cronología estricta: el ejecutor solicita filas a los hijos según demanda.

ORDER BY name equivale a ORDER BY name ASC. Un B-tree puede proporcionar orden compatible con sus claves, pero el índice existente ordena customer_id, no name. Un Sort convencional consume su entrada antes de producir filas ordenadas y puede requerir memoria o almacenamiento temporal.

**Hipótesis H01.1-04:** se seleccionará Sort como raíz y Seq Scan como hijo; Sort Key será name.

```sql
EXPLAIN (COSTS OFF)
SELECT * FROM lab.customers ORDER BY name;
```

Plan observado:

```text
Sort
  Sort Key: name
  ->  Seq Scan on customers
```

![01-05 - Jerarquía de nodos](images/tema-01/01-05-plan-jerarquia-nodos.png)

```mermaid
flowchart BT
 A[Tabla customers] --> B[Seq Scan: hoja]
 B -->|Filas| C[Sort: raíz]
 C -->|Filas ordenadas| D[Resultado]
 C -. Solicitud de filas .-> B
```

La hipótesis queda confirmada. Sort Key es una propiedad, no un nodo. El diagrama representa flujo conceptual, no una medición. No se conoce el algoritmo de ordenamiento, memoria consumida ni uso de disco temporal.

### 8. Aplicación integradora - Index Only Scan

Si solo se solicita la clave indexada, el índice contiene los valores necesarios. La igualdad sobre una clave única implica como máximo una fila, por lo que no se necesita ordenar; además, el B-tree puede proporcionar orden compatible.

```sql
EXPLAIN (COSTS OFF)
SELECT customer_id FROM lab.customers
WHERE customer_id = 500 ORDER BY customer_id;
```

Plan observado:

```text
Index Only Scan using customers_pkey on customers
  Index Cond: (customer_id = 500)
```

![01-06 - Acceso Index Only Scan](images/tema-01/01-06-plan-index-only-scan.png)

PostgreSQL utiliza MVCC para decidir qué versiones son visibles. El índice B-tree no almacena toda la información de visibilidad. El Visibility Map registra, por página del heap, si todas las tuplas son visibles para todas las transacciones. Si la página correspondiente está marcada all-visible, puede evitarse la consulta al heap; de lo contrario, se requiere comprobar la visibilidad en la tabla.

```mermaid
flowchart TD
 A[Entrada candidata del índice] --> B{Página all-visible?}
 B -->|Sí| C[Obtener valores del índice]
 B -->|No| D[Consultar heap para visibilidad]
 D --> E[Entregar fila si es visible]
 C --> E
```

Index Only Scan no garantiza cero accesos al heap. Heap Fetches, disponible en el plan ejecutado con ANALYZE, permitirá comprobarlos posteriormente. Para esta consulta concreta no se conoce el estado de visibilidad ni el tiempo real. Puede esperarse menos trabajo, pero no afirmarse una mejora medida. Además, SELECT customer_id y SELECT * no devuelven las mismas columnas, por lo que no son una comparación funcionalmente equivalente de optimización.

### 9. Resultados y límites

| Caso | Plan observado | Propiedad | Nodos |
|---|---|---|---:|
| Tabla completa | Seq Scan | - | 1 |
| Filtro region | Seq Scan | Filter | 1 |
| Igualdad por ID | Index Scan | Index Cond | 1 |
| Orden por name | Sort + Seq Scan | Sort Key | 2 |
| Proyección de ID | Index Only Scan | Index Cond | 1 |

Cuatro hipótesis experimentales confirmadas y una aplicación adicional observada. Se validaron seis capturas visualmente; su publicación está pendiente de verificación. Bitmap Scan se estudió conceptualmente, no se observó en estos planes. No hubo intervenciones de optimización ni mediciones de tiempos o buffers. No se requiere limpieza porque no se modificaron datos ni estructuras.

### 10. Criterios de cierre y transferencia

Se validó la interpretación de estrategias, propiedades y jerarquía, y se aclararon los límites de EXPLAIN y de Index Only Scan. Estado pedagógico: Completado. El siguiente laboratorio introducirá costos, filas estimadas, ancho y selectividad. Para reproducir el diagnóstico en otra tabla, inventariar índices y columnas, formular hipótesis, obtener el plan y separar selección estimada de comportamiento medido.

### Referencias oficiales - PostgreSQL 17

- [Using EXPLAIN](https://www.postgresql.org/docs/17/using-explain.html)
- [EXPLAIN](https://www.postgresql.org/docs/17/sql-explain.html)
- [Index Types](https://www.postgresql.org/docs/17/indexes-types.html)
- [Indexes and ORDER BY](https://www.postgresql.org/docs/17/indexes-ordering.html)
- [Combining Multiple Indexes](https://www.postgresql.org/docs/17/indexes-bitmap-scans.html)
- [Index-Only Scans](https://www.postgresql.org/docs/17/indexes-index-only-scans.html)
- [Visibility Map](https://www.postgresql.org/docs/17/storage-vm.html)

## 01.2 - EXPLAIN y estimaciones del planificador

**Estado:** Completado. Unidades 1–5, ampliación paralela y evaluación integradora validadas.

### Objetivo y escenario

Comprender cómo el planificador estima trabajo y cardinalidad antes de ejecutar una consulta. Se reutiliza PostgreSQL 17.12, `performance_lab`, pgAdmin y los datos sintéticos del capítulo 00. El laboratorio es de diagnóstico: no modifica datos, índices ni parámetros de configuración; incorpora pageinspect con aprobación; no mide tiempos reales ni actividad de buffers. Las consultas de catálogo y conteo sí se ejecutan; los EXPLAIN aquí utilizados no ejecutan la consulta principal.

### Unidad 1 - Contexto del modelo de costos

El costo es una magnitud relativa, no tiempo en milisegundos. El planificador utiliza una escala en la que el acceso secuencial a una página vale por defecto una unidad. Combina trabajo de acceso y CPU para comparar alternativas.

| Constante | Valor predeterminado y observado | Significado |
|---|---:|---|
| seq_page_cost | 1 | Acceso secuencial a una página |
| random_page_cost | 4 | Acceso no secuencial a una página |
| cpu_tuple_cost | 0,01 | Procesamiento básico de una tupla |
| cpu_index_tuple_cost | 0,005 | Procesamiento de una entrada de índice |
| cpu_operator_cost | 0,0025 | Costo básico de un operador o función |

Por ejemplo, ocho accesos secuenciales ponderados cuestan 8; tres accesos aleatorios ponderados cuestan 12. Es una ilustración, no un modelo completo de Index Scan ni una medición de latencia. En esta escala, procesar 100 tuplas, 200 entradas de índice o 400 operadores de costo básico equivale aritméticamente a una unidad, sin implicar igualdad temporal real.

El catálogo `pg_class` proporciona estimaciones de páginas (`relpages`), tuplas vivas (`reltuples`) y páginas all-visible (`relallvisible`). No es un inventario en tiempo real; el planificador puede ajustar estimaciones según el tamaño actual. Se comprueba además si el tablespace tiene constantes particulares.

```sql
SELECT
    current_database() AS database_name,
    current_setting('server_version') AS pg_version,
    current_setting('block_size')::integer AS block_size_bytes,
    current_setting('seq_page_cost')::numeric AS seq_page_cost,
    current_setting('random_page_cost')::numeric AS random_page_cost,
    current_setting('cpu_tuple_cost')::numeric AS cpu_tuple_cost,
    current_setting('cpu_index_tuple_cost')::numeric AS cpu_index_tuple_cost,
    current_setting('cpu_operator_cost')::numeric AS cpu_operator_cost,
    current_setting('effective_cache_size') AS effective_cache_size,
    c.relpages, c.reltuples, c.relallvisible,
    pg_relation_size(c.oid) AS heap_size_bytes,
    c.reltablespace, t.spcoptions AS tablespace_options
FROM pg_class c
LEFT JOIN pg_tablespace t ON t.oid = CASE
    WHEN c.reltablespace = 0 THEN (
        SELECT dattablespace FROM pg_database
        WHERE datname = current_database()
    ) ELSE c.reltablespace END
WHERE c.oid = 'lab.customers'::regclass;
```

![01-07 - Contexto del modelo de costos](images/tema-01/01-07-contexto-modelo-costos.png)

| Indicador | Observado |
|---|---:|
| Base / versión | performance_lab / 17.12 |
| block_size | 8192 bytes |
| effective_cache_size | 4 GB |
| relpages | 74 |
| reltuples | 10000 |
| relallvisible | 74 |
| heap_size_bytes | 606208 |
| reltablespace | 0 |
| tablespace_options | NULL |

El heap ocupa 606208 / 8192 = 74 páginas (592 KiB), coincidiendo con el catálogo. La densidad media estimada es 10000 / 74 = 135,14 filas por página, no una ocupación uniforme. No se observaron opciones de costo particulares del tablespace predeterminado. `effective_cache_size` es una estimación para el planificador, no una reserva de memoria.

La proporción all-visible registrada es 74/74 = 100 %. Este dato refuerza la expectativa de evitar consultas al heap en el Index Only Scan del laboratorio anterior, pero no verifica el mapa página por página ni demuestra retrospectivamente cero Heap Fetches. Esa medición queda pendiente de ANALYZE.

### Unidad 2 - Costo de un Seq Scan completo

Un `Startup Cost` representa el trabajo inicial estimado antes de producir filas; no indica acceso remoto ni un tiempo real de espera. Un Seq Scan sencillo puede producir filas progresivamente. Un Sort convencional debe consumir la entrada y ordenarla antes de emitir filas. Por ello puede tener un costo inicial considerable, incluso cuando el hijo tiene startup cero.

```mermaid
flowchart LR
 A[Heap] --> B[Seq Scan] --> C[Filas progresivas]
 D[Heap] --> E[Seq Scan] --> F[Sort: consume entrada] --> G[Filas ordenadas]
```

**Hipótesis H01.2-01:** recorrido secuencial no paralelo, sin filtro ni expresiones adicionales; costo inicial 0, costo total 74 × 1 + 10000 × 0,01 = 174, cardinalidad 10000. Ancho aún no determinado.

```sql
EXPLAIN SELECT * FROM lab.customers;
```

```text
Seq Scan on customers (cost=0.00..174.00 rows=10000 width=26)
```

![01-08 - Plan con costos de Seq Scan](images/tema-01/01-08-plan-costos-seq-scan.png)

Hipótesis confirmada. El primer costo es startup; el segundo incluye el primero y representa completar el nodo. `rows` estima filas emitidas; `width` estima bytes promedio de cada fila emitida. El producto 10000 × 26 = 260000 bytes (253,91 KiB) es un volumen lógico estimado, no el tamaño físico del heap, que incluye cabeceras, alineación y espacio libre. Startup 0 no significa respuesta instantánea.

### Unidad 3 - Selectividad y cardinalidad

La selectividad es la fracción de filas que cumple una condición; una condición muy selectiva devuelve una fracción pequeña. Para una igualdad sencilla, cardinalidad estimada de salida = cardinalidad estimada de entrada × selectividad estimada. `rows` no indica necesariamente cuántas filas se examinan.

En un Seq Scan completo con un filtro simple, el costo básico de acceder y procesar tuplas se mantiene y se añade la evaluación del filtro sobre las tuplas consideradas. Para los casos de este laboratorio: C = páginas × seq_page_cost + tuplas × (cpu_tuple_cost + cpu_operator_cost). No es una fórmula universal: las expresiones de proyección pueden agregar costo por fila de salida, y otros nodos o planes tienen componentes diferentes.

#### Distribución uniforme: customers.region

Antes de seleccionar un valor representativo se verifica la distribución real:

```sql
SELECT region, count(*) FROM lab.customers GROUP BY region;
```

![01-09 - Distribución real de region](images/tema-01/01-09-distribucion-real-region.png)

Se observaron cinco valores, `Region 1` a `Region 5`, con 2000 filas cada uno: 20 % por valor. El valor `Norte`, utilizado para mostrar la propiedad Filter en 01.1, no existe en la distribución actual; se utiliza `Region 1` para estudiar coincidencias existentes.

**Hipótesis H01.2-02:** Seq Scan no paralelo con startup 0, costo 174 + 10000 × 0,0025 = 199; width 26; cardinalidad posiblemente 2000 según el conteo, todavía sin comprobar estadísticas.

```sql
EXPLAIN SELECT * FROM lab.customers WHERE region = 'Region 1';
```

```text
Seq Scan on customers (cost=0.00..199.00 rows=2000 width=26)
  Filter: ((region)::text = 'Region 1'::text)
```

![01-10 - Plan de Seq Scan con filtro](images/tema-01/01-10-plan-costos-seq-scan-filtro.png)

Hipótesis confirmada. El incremento de 25 unidades (25/174 = 14,37 %) coincide con el costo de evaluación de la condición, mientras la cardinalidad de salida disminuye 80 %. No se han medido tiempos reales. Las consultas devuelven resultados distintos y no constituyen una prueba de optimización equivalente.

#### Origen de la estimación: pg_stats

El planificador no necesita contar las coincidencias de cada consulta. Utiliza estadísticas recopiladas previamente. `null_frac` representa la fracción estimada de nulos; `n_distinct` es una cantidad estimada si es positivo, o una proporción negativa respecto al tamaño de la tabla; `most_common_vals` y `most_common_freqs` (MCV) corresponden por posición; `histogram_bounds` representa intervalos de valores fuera de MCV; `avg_width` estima bytes por valor.

```sql
SELECT schemaname, tablename, attname, null_frac, n_distinct,
       most_common_vals, most_common_freqs, histogram_bounds, avg_width
FROM pg_stats
WHERE schemaname = 'lab' AND tablename = 'customers' AND attname = 'region';
```

![01-11 - Estadísticas de region](images/tema-01/01-11-estadisticas-distribucion-region.png)

Se observaron null_frac=0, n_distinct=5, MCV Region 1 a Region 5, frecuencias {0.2,0.2,0.2,0.2,0.2}, histograma NULL y avg_width=9. La lista cubre toda la distribución observada, de modo que no queda distribución residual que representar en un histograma. NULL no implica ausencia general de estadísticas.

```mermaid
flowchart TD
 A[pg_class: 10000 tuplas] --> C[Multiplicar]
 B[pg_stats: Region 1 frecuencia 0.2] --> C
 C --> D[2000 filas estimadas]
 E[Conteo real: 2000] --> F[Error relativo: 0%]
 D --> F
```

La estimación coincide con el conteo: |2000−2000| / 2000 = 0 %. Esto no garantiza exactitud para otras condiciones. El costo 199 y rows 2000 quedan reconstruidos; width 26 se estudiará en la unidad 5.

#### Distribución no uniforme: sales.status

Se reutiliza la distribución histórica comprobada en el capítulo 00: 900000 completed, 80000 pending y 20000 cancelled. El conteo no se repitió en esta sesión.

```sql
SELECT c.reltuples, c.relpages, s.attname, s.null_frac, s.n_distinct,
       s.most_common_vals, s.most_common_freqs, s.histogram_bounds, s.avg_width
FROM pg_stats s JOIN pg_class c ON c.oid = 'lab.sales'::regclass
WHERE s.schemaname = 'lab' AND s.tablename = 'sales' AND s.attname = 'status';
```

![01-12 - Estadísticas de status](images/tema-01/01-12-estadisticas-distribucion-status.png)

Se observaron reltuples=1000000, relpages=8265, null_frac=0, n_distinct=3, histograma NULL y avg_width=9.

| Estado | Frecuencia histórica real | Frecuencia MCV | Filas estimadas (redondeadas) |
|---|---:|---:|---:|
| completed | 90 % | 0,9007 | 900700 |
| pending | 8 % | 0,07963333 | 79633 |
| cancelled | 2 % | 0,019666666 | 19667 |

Las diferencias son compatibles con el muestreo de ANALYZE, sin atribuirlas exclusivamente a este mecanismo: falta un conteo actual independiente. Suponer una distribución uniforme de 1/3 daría unas 333333 filas para cada estado, muy distinto de las frecuencias observadas. MCV permite representar la asimetría.

**Hipótesis H01.2-03:** si se utiliza Seq Scan no paralelo, con tamaño actual igual al estimado y constantes aplicables iguales a las verificadas, las tres consultas tienen costo 8265 + 1000000 × 0,01 + 1000000 × 0,0025 = 20765. La cardinalidad de salida varía, pero cada recorrido considera un millón de tuplas y evalúa el filtro sobre ellas. No se presupone que las tres estrategias elegidas sean iguales.

```sql
EXPLAIN SELECT * FROM lab.sales WHERE status = 'completed';
EXPLAIN SELECT * FROM lab.sales WHERE status = 'pending';
EXPLAIN SELECT * FROM lab.sales WHERE status = 'cancelled';
```

```text
Seq Scan on sales (cost=0.00..20765.00 rows=900700 width=33)
  Filter: ((status)::text = 'completed'::text)
```

![01-13 - Plan completed](images/tema-01/01-13-plan-costos-status-completed.png)

```text
Seq Scan on sales (cost=0.00..20765.00 rows=79633 width=33)
  Filter: ((status)::text = 'pending'::text)
```

![01-14 - Plan pending](images/tema-01/01-14-plan-costos-status-pending.png)

```text
Gather (cost=1000.00..16440.03 rows=19667 width=33)
  Workers Planned: 2
  -> Parallel Seq Scan on sales (cost=0.00..13473.33 rows=8195 width=33)
       Filter: ((status)::text = 'cancelled'::text)
```

![01-15 - Plan cancelled](images/tema-01/01-15-plan-costos-status-cancelled.png)

Las tres cardinalidades coinciden con las predicciones. Los dos recorridos no paralelos confirman el costo 20765; el tercero selecciona otra estrategia, fuera de la condición inicial. El modelo no representa el peor caso: estima completar el nodo bajo la estrategia elegida. Incluso si ninguna fila satisface el filtro, un recorrido completo debe examinar las tuplas para determinarlo (salvo que el planificador pueda eliminar el recorrido o que se detenga anticipadamente). Reducir cardinalidad no reduce necesariamente trabajo de búsqueda. Las operaciones posteriores como Sort o Join sí pueden depender de las filas emitidas. El costo tampoco incluye conversión de resultados para el cliente ni transmisión o renderización, por lo que igualdad de costos no implica igualdad de tiempo de respuesta.

### Ampliación aprobada - Modelo de costos paralelo

El Parallel Seq Scan distribuye el recorrido entre procesos; Gather reúne las filas en el líder, que también puede participar en la parte paralela. Workers Planned indica trabajadores previstos, no trabajadores realmente iniciados. La cantidad efectiva y distribución de trabajo requieren ejecutar el plan.

```mermaid
flowchart BT
 A[Heap sales] --> B[Parallel Seq Scan]
 B --> C[Worker 1]
 B --> D[Worker 2]
 B --> E[Leader participante]
 C --> F[Gather en líder]
 D --> F
 E --> F
 F --> G[19667 filas estimadas]
```

Se verifican las constantes sin modificarlas:

```sql
SELECT name, setting, unit, boot_val FROM pg_settings
WHERE name IN ('parallel_setup_cost', 'parallel_tuple_cost',
 'parallel_leader_participation', 'max_parallel_workers_per_gather',
 'max_parallel_workers', 'max_worker_processes', 'min_parallel_table_scan_size')
ORDER BY name;
```

![01-16 - Contexto del modelo paralelo](images/tema-01/01-16-contexto-modelo-costos-paralelo.png)

| Parámetro | setting (igual a boot_val) |
|---|---:|
| max_parallel_workers | 8 |
| max_parallel_workers_per_gather | 2 |
| max_worker_processes | 8 |
| min_parallel_table_scan_size | 1024 bloques de 8 KiB = 8 MiB |
| parallel_leader_participation | on |
| parallel_setup_cost | 1000 |
| parallel_tuple_cost | 0,1 |

El umbral de tamaño es un requisito de consideración, no garantía de selección. `boot_val` identifica el valor incorporado por defecto.

#### Reconstrucción del nodo hijo

El código fuente oficial de PostgreSQL 17.12 (`cost_seqscan`, `get_parallel_divisor`, `cost_gather`) fue consultado durante la consolidación. Confirma que el costo CPU se divide por el divisor paralelo, el costo de páginas no se divide y la cardinalidad del hijo se ajusta por el mismo divisor. Con participación del líder, este divisor es W + max(0, 1 − 0,3W); el factor 0,3 es una heurística interna y no una medición de CPU. Para dos trabajadores, D=2,4.

| Componente | Cálculo |
|---|---:|
| Acceso | 8265 × 1 = 8265 |
| CPU básica | 10000 / 2,4 ≈ 4166,67 |
| Filtro | 2500 / 2,4 ≈ 1041,67 |
| Total sin redondeos intermedios | 8265 + 12500 / 2,4 = 13473,33 |

Rows del hijo ≈ 19667 / 2,4 = 8195. No implica que cada proceso emita exactamente esa cantidad.

#### Reconstrucción de Gather

El costo total incluye el hijo, el costo fijo de preparación y el costo de comunicación imputado por fila estimada de salida de Gather. Startup = 0 + 1000 = 1000. Total = 13473,333… + 1000 + 19667 × 0,1 = 16440,03, coincidiendo con el plan. El cargo de comunicación usa todas las filas estimadas de Gather en el modelo, no un conteo medido de filas transmitidas entre procesos.

| Estado | Seq Scan no paralelo | Gather hipotético con dos trabajadores |
|---|---:|---:|
| completed | 20765,00 (observado) | 104543,33 |
| pending | 20765,00 (observado) | 22436,63 |
| cancelled | 20765,00 (hipotético) | 16440,03 (observado) |

La selección observada es coherente con estas comparaciones. Las alternativas no seleccionadas son reconstrucciones, no planes obtenidos ni una traza exhaustiva de las decisiones del planificador.

El punto de equilibrio de estas dos alternativas, manteniendo las condiciones, se obtiene de 20765 = 13473,333… + 1000 + 0,1N; N ≈ 62916,67 filas (6,29 %). No es un umbral universal. Cambiar tamaño, costos, expresiones, índices o número de trabajadores cambia la comparación.

#### Cambiar el modelo no equivale a optimizar

Si hipotéticamente parallel_tuple_cost disminuye a 0,01, el costo de Gather para cancelled se reduce a 13473,333… + 1000 + 19667 × 0,01 = 14670,00. El hijo permanece igual. La alternativa paralela se vuelve más atractiva frente a la serial en el modelo, pero la transferencia física no se acelera por cambiar una constante. No se aplicó ese cambio ni se midieron tiempos. Para determinar una mejora real se necesitan consultas funcionalmente equivalentes, condiciones comparables y mediciones de ejecución; EXPLAIN ANALYZE ejecuta la sentencia.

### Unidad 4 - Costos de acceso mediante índices

**Objetivo:** reconstruir el costo de un Index Scan B-tree y explicar la elección de acceso al variar la selectividad. Se conserva PostgreSQL 17.12, la base performance_lab, los datos y parámetros anteriores. No se crean índices ni se cambian parámetros. Se incorpora pageinspect con aprobación para inspeccionar metadatos del índice (véase el capítulo 00).

#### 4.1 Caracterización

```sql
SELECT t.relname AS table_name,t.reltuples AS table_tuples,t.relpages AS table_pages,
       i.relname AS index_name,i.reltuples AS index_tuples,i.relpages AS index_pages,
       pg_relation_size(i.oid) AS index_bytes,s.n_distinct,s.correlation
FROM pg_class t JOIN pg_index ix ON ix.indrelid=t.oid
JOIN pg_class i ON i.oid=ix.indexrelid
JOIN pg_stats s ON s.schemaname='lab' AND s.tablename=t.relname AND s.attname='customer_id'
WHERE t.oid='lab.customers'::regclass AND ix.indisprimary;
```

![01-17 - Caracterización del índice](images/tema-01/01-17-caracterizacion-indice-customers.png)

| Indicador | Valor observado |
|---|---:|
| Tuplas estimadas de tabla e índice | 10000 cada uno |
| Páginas del heap | 74 |
| Páginas del índice | 30 |
| Tamaño del índice | 245760 bytes (240 KiB) |
| n_distinct | -1 |
| correlation | 1 |

El índice representa 30/74 = 40,54 % del tamaño del heap principal. La suma de ambos tamaños principales es 832 KiB; no equivale necesariamente al tamaño total de la relación con sus estructuras auxiliares. n_distinct=-1 indica una proporción estimada de valores distintos igual al número de filas. La correlación mide la relación estadística entre el orden lógico de valores y el orden físico: cerca de +1 o -1 favorece accesos agrupados; cerca de cero sugiere dispersión. No es una medición de páginas realmente leídas.

#### 4.2 Modelo de costos

Para un Index Scan simple, no paralelo, de un solo recorrido B-tree, con proyección directa y sin filtros residuales, el costo total se descompone en cinco componentes:

```mermaid
flowchart LR
 A[Descenso B-tree: CPU inicial] --> B[Entradas del índice: I/O y CPU]
 B --> C[TID: referencia al heap]
 C --> D[Heap: I/O y CPU]
```

C_total = C_inicio + C_IO_indice + C_CPU_indice + C_IO_heap + C_CPU_heap.

Una entrada hoja contiene la clave y una referencia TID al heap. La cantidad estimada de entradas procesadas (Nb) no es el total de entradas del índice (Nt), ni necesariamente la cardinalidad final. Para igualdad sobre todas las columnas clave de un índice único, el modelo B-tree estima una entrada bajo las condiciones de esta consulta. Los rangos pueden abarcar muchas entradas. Los filtros residuales pueden reducir la salida sin reducir las entradas recorridas.

| Símbolo | Significado | Valor para igualdad |
|---|---|---:|
| Nt | Entradas totales estimadas | 10000 |
| Nb | Entradas estimadas del recorrido | 1 |
| Pi | Páginas totales del índice | 30 |
| Ph | Páginas totales del heap | 74 |
| Nh | Tuplas estimadas a recuperar del heap | 1 |
| S | Selectividad del índice | 0,0001 |
| r | Correlación | 1 |
| q | Operadores de condición del índice en este caso | 1 |
| Cr / Cs | random_page_cost / seq_page_cost | 4 / 1 |
| Ci / Ct / Co | cpu_index_tuple_cost / cpu_tuple_cost / cpu_operator_cost | 0,005 / 0,01 / 0,0025 |

Las fórmulas se basan en btcostestimate y genericcostestimate (selfuncs.c) y cost_index (costsize.c), versión REL_17_12. No son universales para todos los tipos de índice, recorridos repetidos, expresiones o planes. Se presupone que las constantes aplicables al índice coinciden con las registradas; la coincidencia experimental respalda el cálculo, pero no sustituye la inspección independiente del tablespace del índice.

#### 4.3 Reconstrucción de la igualdad por clave primaria

**Hipótesis H01.2-04:** Index Scan, startup 0,29, total 8,30, rows 1, width 26.

**CPU inicial.** C_inicio = ceil(log2(Nt)) × Co + (h+1) × 50 × Co. El primer término aproxima comparaciones; el segundo imputa CPU por nivel, incluida la hoja. 50 es DEFAULT_PAGE_CPU_MULTIPLIER, no una cantidad medida de operaciones. La altura h se verifica, no se deduce del número de páginas.

```sql
SELECT name, default_version, installed_version
FROM pg_available_extensions WHERE name='pageinspect';
-- Instalar si falta, con privilegios adecuados y aprobación:
CREATE EXTENSION pageinspect;
SELECT * FROM bt_metap('lab.customers_pkey');
```

![01-18 - Metadatos B-tree](images/tema-01/01-18-altura-btree-customers.png)

Se observó root=3, level=1, fastroot=3, fastlevel=1, version=4 (formato B-tree, no versión de extensión). El nivel cero corresponde a hojas; el recorrido tiene dos niveles. El costo inicial es 14 × 0,0025 + 2 × 50 × 0,0025 = 0,285. No incluye un cargo independiente de I/O para niveles superiores, que el modelo supone habitualmente en caché.

**I/O del índice.** Páginas estimadas = ceil(Nb × Pi / Nt) = ceil(1 × 30 / 10000) = 1. C_IO_indice = 1 × Cr = 4. El redondeo hacia arriba evita imputar fracciones de página en esta aproximación. No representa un conteo de lecturas físicas.

**CPU del índice.** C_CPU_indice = Nb × (Ci + q × Co) = 1 × (0,005 + 0,0025) = 0,0075.

**I/O del heap.** El modelo interpola Cmax + r² × (Cmin − Cmax). Cmax corresponde al acceso sin correlación (estimación de páginas con el modelo de caché de index_pages_fetched); Cmin al acceso perfectamente correlacionado. Con r=1 basta calcular Cmin. Páginas = ceil(S × Ph) = ceil(0,0001 × 74) = 1. Para al menos una página, Cmin = Cr + (páginas − 1) × Cs = 4. Con una sola página no se obtiene ahorro por accesos secuenciales adicionales.

**CPU del heap.** C_CPU_heap = Nh × Ct = 1 × 0,01 = 0,01. No hay filtro residual ni expresiones adicionales.

| Componente | Costo |
|---|---:|
| Inicio | 0,285 |
| I/O índice | 4 |
| CPU índice | 0,0075 |
| I/O heap | 4 |
| CPU heap | 0,01 |
| Total | 8,3025 |

```sql
EXPLAIN SELECT * FROM lab.customers WHERE customer_id = 500;
```

```text
Index Scan using customers_pkey on customers (cost=0.29..8.30 rows=1 width=26)
  Index Cond: (customer_id = 500)
```

![01-19 - Validación de costos](images/tema-01/01-19-plan-costos-index-scan.png)

Hipótesis confirmada a la precisión mostrada. El I/O representa 8/8,3025 ≈ 96,36 % del costo estimado, no del tiempo real.

#### 4.4 Selectividad variable

**Hipótesis H01.2-05:** para rangos de 1, 10 y 50 % se seleccionará Index Scan; para 90 %, Seq Scan. Con correlación 1 y una condición simple, reutilizar las fórmulas anteriores sustituyendo Nb y Nh por N y S por N/10000. El Seq Scan completo cuesta 74 × 1 + 10000 × (0,01 + 0,0025) = 199.

| Componente | 100 | 1000 | 5000 | 9000 |
|---|---:|---:|---:|---:|
| Inicio | 0,285 | 0,285 | 0,285 | 0,285 |
| I/O índice | 4 | 12 | 60 | 108 |
| CPU índice | 0,75 | 7,5 | 37,5 | 67,5 |
| I/O heap | 4 | 11 | 40 | 70 |
| CPU heap | 1 | 10 | 50 | 90 |
| Total calculado | 10,035 | 40,785 | 187,785 | 335,785 |

```sql
EXPLAIN SELECT * FROM lab.customers WHERE customer_id <= 100;
EXPLAIN SELECT * FROM lab.customers WHERE customer_id <= 1000;
EXPLAIN SELECT * FROM lab.customers WHERE customer_id <= 5000;
EXPLAIN SELECT * FROM lab.customers WHERE customer_id <= 9000;
```

| Selectividad estimada | Plan observado | Startup | Total | Rows | Width |
|---|---|---:|---:|---:|---:|
| 1 % | Index Scan | 0,29 | 10,04 | 100 | 26 |
| 10 % | Index Scan | 0,29 | 40,78 | 1000 | 26 |
| 50 % | Index Scan | 0,29 | 187,78 | 5000 | 26 |
| 90 % | Seq Scan | 0 | 199 | 9000 | 26 |

![01-20 - Selectividad 1 %](images/tema-01/01-20-plan-costos-index-selectividad-01.png)

![01-21 - Selectividad 10 %](images/tema-01/01-21-plan-costos-index-selectividad-10.png)

![01-22 - Selectividad 50 %](images/tema-01/01-22-plan-costos-index-selectividad-50.png)

![01-23 - Selectividad 90 %](images/tema-01/01-23-plan-costos-index-selectividad-90.png)

Hipótesis confirmada en los cuatro casos. Las diferencias de 0,01 respecto al redondeo decimal inicialmente previsto son compatibles con representación numérica; causa exacta no verificada. A 50 %, la diferencia observada frente al Seq Scan calculado es 199−187,78=11,22 (5,64 %). A 90 % el costo del Index Scan es hipotético, no un plan observado.

#### 4.5 Umbral observado y límites del modelo

El costo reconstruido del Index Scan para N entradas es:

C(N) = 0,285 + 4 × ceil(30N/10000) + 0,0175N + 3 + ceil(74N/10000).

Para N positivos en este escenario, la fórmula presenta escalones. La primera superación de 199 en el modelo simplificado ocurre entre 5270 (198,51) y 5271 (199,5275), es decir 52,70–52,71 %. Se corrige así el cálculo preliminar de la sesión.

```sql
EXPLAIN SELECT * FROM lab.customers WHERE customer_id <= 5185;
EXPLAIN SELECT * FROM lab.customers WHERE customer_id <= 5186;
```

| N | Selectividad | Index Scan calculado | Plan observado | Costo observado |
|---:|---:|---:|---|---:|
| 5185 | 51,85 % | 197,0225 | Index Scan | 197,02 |
| 5186 | 51,86 % | 197,04 | Seq Scan | 199 |

![01-24 - Límite inferior](images/tema-01/01-24-plan-costos-selectividad-limite-inferior.png)

![01-25 - Límite superior](images/tema-01/01-25-plan-costos-selectividad-limite-superior.png)

El cambio observado entre estas consultas precede al cruce aritmético. El costo del Index Scan no seleccionado no se observó directamente. No se ha demostrado la causa de la discrepancia; la comparación de costos reconstruidos no reproduce necesariamente todos los criterios de selección de caminos del planificador. Se conserva el resultado experimental y se difiere la investigación. No se fuerza ningún plan ni se generaliza el umbral a otras tablas.

### Unidad 5 - Interpretación y reconstrucción de width

Width estima bytes promedio por fila emitida por un nodo. En una proyección simple de columnas, se puede reconstruir sumando avg_width de las columnas solicitadas; no incluye todo el almacenamiento físico de una tupla. La longitud máxima declarada de varchar no equivale a su ancho medio observado.

```sql
SELECT tablename, attname, avg_width FROM pg_stats
WHERE schemaname='lab' AND tablename IN ('customers','sales')
ORDER BY tablename, attname;
```

![01-26 - Ancho promedio por columna](images/tema-01/01-26-estadisticas-ancho-columnas.png)

| Tabla | Columnas y ancho promedio en bytes | Total |
|---|---|---:|
| customers | customer_id 4, name 13, region 9 | 26 |
| sales | customer_id 4, product_id 4, quantity 4, sale_date 4, sale_id 8, status 9 | 33 |

**Hipótesis H01.2-06:** comprobar el efecto de reducir la proyección sobre width y costo del recorrido completo.

```sql
EXPLAIN SELECT name, region FROM lab.customers;
```

```text
Seq Scan on customers (cost=0.00..174.00 rows=10000 width=22)
```

![01-27 - Proyección y width](images/tema-01/01-27-plan-width-proyeccion.png)

Width = 13+9=22; se excluyen los cuatro bytes de customer_id. El costo sigue siendo 174 porque se recorren las mismas páginas y tuplas sin filtros ni expresiones adicionales. Reducir width puede influir en otros nodos; no se afirma que nunca afecte costos. La proyección sale_id,status de sales permite predecir width=8+9=17 y costo serial 8265+1000000×0,01=18265. Esta última consulta no se ejecutó.

### Evaluación integradora y cierre de 01.2

Criterios técnicos validados: distinguir costo de acceso y CPU, entrada y salida, selectividad y elección de estrategia, estadísticas y cardinalidad, y ancho de proyección. Para una misma consulta de igualdad, comparar 8,3025 con 199 justifica la preferencia estimada por Index Scan; no demuestra mejora real. Consultas con filtros diferentes no son alternativas equivalentes. Las estadísticas pueden diferir por muestreo o cambios de datos; una discrepancia no demuestra desactualización.

**Estado: Completado.** Unidades 1–5 y evaluación integradora validadas, con refuerzos registrados en LEARNING-LOG. Evidencias 01-01 a 01-27 del capítulo; las nuevas capturas 01-17 a 01-27 se validaron visualmente durante la sesión, publicación pendiente de verificación. No se midieron tiempos ni buffers. No se modificaron datos, índices ni parámetros; pageinspect permanece instalado como herramienta de diagnóstico aprobada. No se requiere limpieza de datos. Siguiente: 01.3, previa preparación y aprobación de diseño.

### Referencias adicionales - PostgreSQL 17

- [pageinspect](https://www.postgresql.org/docs/17/pageinspect.html)
- [pg_stats](https://www.postgresql.org/docs/17/view-pg-stats.html)
- [selfuncs.c REL_17_12](https://github.com/postgres/postgres/blob/REL_17_12/src/backend/utils/adt/selfuncs.c): btcostestimate, genericcostestimate.
- [costsize.c REL_17_12](https://github.com/postgres/postgres/blob/REL_17_12/src/backend/optimizer/path/costsize.c): cost_index, index_pages_fetched, cost_seqscan.

### Referencias - PostgreSQL 17

- [Using EXPLAIN](https://www.postgresql.org/docs/17/using-explain.html)
- [Planner Cost Constants](https://www.postgresql.org/docs/17/runtime-config-query.html#RUNTIME-CONFIG-QUERY-CONSTANTS)
- [pg_class](https://www.postgresql.org/docs/17/catalog-pg-class.html)
- [pg_stats](https://www.postgresql.org/docs/17/view-pg-stats.html)
- [ANALYZE](https://www.postgresql.org/docs/17/sql-analyze.html)
- [Row Estimation Examples](https://www.postgresql.org/docs/17/row-estimation-examples.html)
- [How Parallel Query Works](https://www.postgresql.org/docs/17/how-parallel-query-works.html)
- [Código fuente 17.12: costsize.c](https://github.com/postgres/postgres/blob/REL_17_12/src/backend/optimizer/path/costsize.c) - funciones verificadas: cost_seqscan, get_parallel_divisor, cost_gather.
