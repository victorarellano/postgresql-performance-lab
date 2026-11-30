# 01 — EXPLAIN, ANALYZE y BUFFERS

[Inicio](../README.md) · [Roadmap](../ROADMAP.md) · [Capítulo anterior](00-ambiente-reproducible.md)

**Estado:** 🟨 En curso — 1 de 6 laboratorios validados. Corte: 2026-11-30.

## Objetivo y alcance

Interpretar cómo PostgreSQL selecciona y ejecuta planes, distinguir estimaciones de mediciones reales y diagnosticar el trabajo del motor mediante filas, tiempos y buffers. El capítulo se centra en diagnóstico, sin crear índices permanentes ni modificar parámetros globales. Un plan diferente no demuestra por sí mismo una mejora de rendimiento.

| Laboratorio | Objetivo | Estado |
|---|---|---|
| 01.1 | Fundamentos de los planes de ejecución | Completado |
| 01.2 | EXPLAIN y estimaciones del planificador | Pendiente |
| 01.3 | EXPLAIN ANALYZE y ejecución real | Pendiente |
| 01.4 | BUFFERS y acceso a datos | Pendiente |
| 01.5 | Interpretación de planes con múltiples nodos | Pendiente |
| 01.6 | Diagnóstico integrador | Pendiente |

## 01.1 — Fundamentos de los planes de ejecución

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

![01-01 — Verificación de base, versión, filas e índice](images/tema-01/01-01-contexto-ambiente.png)

### 4. Experimento 1 — Acceso completo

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

![01-02 — Plan de acceso completo](images/tema-01/01-02-plan-acceso-tabla.png)

`Seq Scan` es el tipo de nodo; `on customers` identifica la relación. El único nodo es raíz y hoja. La hipótesis queda confirmada respecto a la selección del plan. No se han medido filas procesadas, páginas ni tiempos reales.

### 5. Experimento 2 — Acceso con filtrado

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

![01-03 — Recorrido secuencial con filtro](images/tema-01/01-03-plan-filtrado.png)

`Filter` es una propiedad del nodo, no un segundo nodo. La representación `::text` expresa conversiones de tipo compatibles con varchar; no demuestra un problema de rendimiento. La hipótesis queda confirmada. No se verificó cuántas filas pertenecen a Norte ni cuántas se descartarían durante la ejecución.

**Transferencia:** reducir filas devueltas no implica reducir filas examinadas ni páginas accedidas.

### 6. Experimento 3 — Búsqueda por clave primaria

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

![01-04 — Acceso mediante clave primaria](images/tema-01/01-04-plan-clave-primaria.png)

La hipótesis queda confirmada. El plan contiene un único nodo que involucra índice y tabla. `Index Cond` restringe la búsqueda mediante el índice; `Filter` evalúa condiciones sobre candidatos obtenidos por el nodo. Ambas propiedades pueden coexistir. No se comprobó la existencia de la fila mediante esta consulta EXPLAIN ni se midió una mejora de rendimiento.

### 7. Experimento 4 — Jerarquía y ordenamiento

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

![01-05 — Jerarquía de nodos](images/tema-01/01-05-plan-jerarquia-nodos.png)

```mermaid
flowchart BT
 A[Tabla customers] --> B[Seq Scan: hoja]
 B -->|Filas| C[Sort: raíz]
 C -->|Filas ordenadas| D[Resultado]
 C -. Solicitud de filas .-> B
```

La hipótesis queda confirmada. Sort Key es una propiedad, no un nodo. El diagrama representa flujo conceptual, no una medición. No se conoce el algoritmo de ordenamiento, memoria consumida ni uso de disco temporal.

### 8. Aplicación integradora — Index Only Scan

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

![01-06 — Acceso Index Only Scan](images/tema-01/01-06-plan-index-only-scan.png)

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
| Tabla completa | Seq Scan | — | 1 |
| Filtro region | Seq Scan | Filter | 1 |
| Igualdad por ID | Index Scan | Index Cond | 1 |
| Orden por name | Sort + Seq Scan | Sort Key | 2 |
| Proyección de ID | Index Only Scan | Index Cond | 1 |

Cuatro hipótesis experimentales confirmadas y una aplicación adicional observada. Se validaron seis capturas visualmente; su publicación está pendiente de verificación. Bitmap Scan se estudió conceptualmente, no se observó en estos planes. No hubo intervenciones de optimización ni mediciones de tiempos o buffers. No se requiere limpieza porque no se modificaron datos ni estructuras.

### 10. Criterios de cierre y transferencia

Se validó la interpretación de estrategias, propiedades y jerarquía, y se aclararon los límites de EXPLAIN y de Index Only Scan. Estado pedagógico: Completado. El siguiente laboratorio introducirá costos, filas estimadas, ancho y selectividad. Para reproducir el diagnóstico en otra tabla, inventariar índices y columnas, formular hipótesis, obtener el plan y separar selección estimada de comportamiento medido.

### Referencias oficiales — PostgreSQL 17

- [Using EXPLAIN](https://www.postgresql.org/docs/17/using-explain.html)
- [EXPLAIN](https://www.postgresql.org/docs/17/sql-explain.html)
- [Index Types](https://www.postgresql.org/docs/17/indexes-types.html)
- [Indexes and ORDER BY](https://www.postgresql.org/docs/17/indexes-ordering.html)
- [Combining Multiple Indexes](https://www.postgresql.org/docs/17/indexes-bitmap-scans.html)
- [Index-Only Scans](https://www.postgresql.org/docs/17/indexes-index-only-scans.html)
- [Visibility Map](https://www.postgresql.org/docs/17/storage-vm.html)
