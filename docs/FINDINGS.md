# Hallazgos técnicos

## F-001 - Capacidad de Docker frente a memoria física
- Laboratorio: 00.1; PostgreSQL todavía no desplegado.
- Observación: Docker informa 15,34 GiB, Windows 32 GB instalados. [Docker](images/tema-00/00-03-docker-recursos.png), [Windows](images/tema-00/00-05-windows-memoria.png).
- Interpretación: liberar procesos reduce competencia, no aumenta por sí mismo la capacidad del entorno.
- Alcance: configuración observada de Docker/WSL 2; no es medición de rendimiento PostgreSQL.
- Aplicación: mantener capacidad actual; ampliar solo con necesidad demostrada.
- Referencia: [Docker Desktop settings](https://docs.docker.com/desktop/settings-and-maintenance/settings/).

## F-002 - Estado saludable y montaje no equivalen a prueba funcional
- Laboratorio: 00.2; imagen postgres:17.12-bookworm, versión SQL pendiente.
- Observación: [contenedor healthy](images/tema-00/00-08-postgresql-contenedor.png) y [volumen montado](images/tema-00/00-09-postgresql-volumen-imagen.png).
- Interpretación: la infraestructura está iniciada; autenticación, consultas y conservación de datos requieren pruebas separadas.
- Aplicación: validar conexión en 00.3 y persistencia en 00.4. Registrar digest para identificar la imagen original.
- Referencias: [Docker volumes](https://docs.docker.com/engine/storage/volumes/), [PostgreSQL pg_isready](https://www.postgresql.org/docs/17/app-pg-isready.html).

## F-003 - Puerto publicado y autenticación son capas distintas
- Laboratorio: 00.3; PostgreSQL 17.12.
- Observación: cliente conecta a 5476, servidor reporta 5432; contraseña incorrecta rechazada, correcta aceptada. [TCP](images/tema-00/00-12-postgresql-conexion-externa.png), [HBA](images/tema-00/00-13-postgresql-reglas-autenticacion.png), [rechazo](images/tema-00/00-14-postgresql-autenticacion-fallida.png), [éxito](images/tema-00/00-15-postgresql-autenticacion-exitosa.png).
- Diagnóstico: redirección Docker y reglas de autenticación independientes; pg_hba_file_rules representa archivo actual, no necesariamente reglas cargadas.
- Aplicación: comprobar sesión real y autenticación con pruebas positiva y negativa; no cambiar puerto interno sin necesidad.
- Referencia: [HBA](https://www.postgresql.org/docs/17/auth-pg-hba-conf.html).

## F-004 - Memoria de trabajo por operación, no por conexión
- Laboratorio: 00.3; PostgreSQL 17.12.
- Observación: [pg_settings](images/tema-00/00-16-postgresql-parametros-rendimiento.png): work_mem 4 MiB, shared_buffers 128 MiB, effective_cache_size 4 GiB.
- Interpretación: work_mem es límite base por operación; múltiples operaciones y trabajadores pueden aumentar consumo. effective_cache_size no reserva memoria. shared_buffers requiere reinicio.
- Aplicación: evaluar concurrencia y operaciones; probar cambios de sesión controlados. No se midió consumo real ni se ajustaron parámetros.
- Referencia: [Configuración de recursos](https://www.postgresql.org/docs/17/runtime-config-resource.html).

## F-005 - Índices primarios y costo de almacenamiento
- Laboratorio: 00.4; PostgreSQL 17.12.
- Observación: [tres índices únicos B-tree](images/tema-00/00-20-postgresql-indices-iniciales.png); [sales 65 MB de tabla y 21 MB de índices](images/tema-00/00-25-postgresql-tamano-tablas-indices.png).
- Interpretación: claves primarias respaldadas por índices; las claves foráneas no crean automáticamente índices en columnas referenciantes. Índices representan ≈24,4 % del total informado de sales.
- Aplicación: inventariar índices y medir tamaño total antes y después de optimizar. No se ha probado todavía beneficio de índices secundarios.
- Referencia: [Restricciones](https://www.postgresql.org/docs/17/ddl-constraints.html).

## F-006 - Distribución real y estimada no son idénticas
- Laboratorio: 00.4; PostgreSQL 17.12.
- Observación: [distribución exacta](images/tema-00/00-24-postgresql-distribucion-estados.png) 90/8/2; [pg_stats](images/tema-00/00-27-postgresql-estadisticas-distribucion.png) 90,07/7,963333/1,9666666 %.
- Interpretación: diferencias compatibles con muestreo de ANALYZE; n_live_tup coincidente no garantiza exactitud de estimaciones por filtro.
- Aplicación: contrastar plan real y estimado; no asumir que un índice siempre será utilizado. Por ahora solo se verificaron estadísticas, no planes.
- Referencias: [ANALYZE](https://www.postgresql.org/docs/17/sql-analyze.html), [pg_stats](https://www.postgresql.org/docs/17/view-pg-stats.html).

## F-007 - Persistencia y regeneración requieren pruebas distintas
- Laboratorio: 00.4; PostgreSQL 17.12.
- Observación: [huellas iniciales](images/tema-00/00-28-postgresql-huellas-antes-recreacion.png), [contenedor nuevo](images/tema-00/00-30-docker-contenedor-despues-recreacion.png), [huellas posteriores](images/tema-00/00-31-postgresql-huellas-despues-recreacion.png), [regeneración](images/tema-00/00-32-postgresql-regeneracion-reproducible.png).
- Diagnóstico: ID diferente, mismo volumen, conteos y MD5 coincidentes; scripts deterministas regeneran contenido lógico en otra base de la misma instancia.
- Aplicación: comparar huellas ordenadas, verificar conexión antes de ejecutar y usar base separada para evitar borrar originales. MD5 no garantiza igualdad absoluta ni física; no elimina necesidad de backups. No usar down -v para preservar datos.
- Referencias: [Compose up](https://docs.docker.com/reference/cli/docker/compose/up/), [CREATE DATABASE](https://www.postgresql.org/docs/17/sql-createdatabase.html).

## F-008 - Existencia de índice no implica utilización
- Laboratorio: 01.1; PostgreSQL 17.12.
- Observación: [inventario](images/tema-01/01-01-contexto-ambiente.png), [Seq Scan](images/tema-01/01-02-plan-acceso-tabla.png), [Filter](images/tema-01/01-03-plan-filtrado.png), [Index Scan](images/tema-01/01-04-plan-clave-primaria.png).
- Interpretación: el índice de customer_id no se seleccionó para recuperar toda la tabla ni para filtrar por region; sí para igualdad por ID. Filter e Index Cond tienen responsabilidades diferentes.
- Aplicación: revisar condiciones y columnas solicitadas antes de recomendar índices. No se midió rendimiento real.
- Referencia: [Using EXPLAIN](https://www.postgresql.org/docs/17/using-explain.html).

## F-009 - Ordenamiento y jerarquía del plan
- Laboratorio: 01.1; PostgreSQL 17.12.
- Observación: [Sort sobre Seq Scan](images/tema-01/01-05-plan-jerarquia-nodos.png) al ordenar por name.
- Interpretación: el índice existente no proporciona el orden requerido; Sort consume filas del hijo. Sort Key es propiedad, no nodo.
- Aplicación: identificar dependencias y flujo antes de analizar tiempos; no inferir algoritmo, memoria o disco temporal de EXPLAIN sin ANALYZE.
- Referencia: [Indexes and ORDER BY](https://www.postgresql.org/docs/17/indexes-ordering.html).

## F-010 - Index Only Scan no garantiza ausencia de acceso al heap
- Laboratorio: 01.1; PostgreSQL 17.12.
- Observación: [Index Only Scan](images/tema-01/01-06-plan-index-only-scan.png) al proyectar únicamente customer_id con igualdad por clave primaria.
- Interpretación: el índice contiene los valores solicitados; la visibilidad puede exigir acceso al heap. No se midieron Heap Fetches ni tiempos.
- Aplicación: comprobar Heap Fetches con EXPLAIN ANALYZE y comparar consultas funcionalmente equivalentes antes de afirmar mejoras.
- Referencia: [Index-Only Scans](https://www.postgresql.org/docs/17/indexes-index-only-scans.html).

## F-011 - Menor cardinalidad no implica menor costo de un recorrido completo
- Laboratorio: 01.2; PostgreSQL 17.12.
- Observación: [sin filtro](images/tema-01/01-08-plan-costos-seq-scan.png) costo 174, filas 10000; [con filtro](images/tema-01/01-10-plan-costos-seq-scan-filtro.png) costo 199, filas 2000. [completed](images/tema-01/01-13-plan-costos-status-completed.png) y [pending](images/tema-01/01-14-plan-costos-status-pending.png) costo 20765 con cardinalidades distintas.
- Interpretación: para estos recorridos completos y proyección simple, el filtro se cobra por tupla considerada, no emitida. Las expresiones de salida y otras operaciones pueden depender de cardinalidad de salida.
- Aplicación: separar trabajo de acceso, filtrado y salida; no deducir tiempos ni mejoras de costos estimados.
- Referencia: [Using EXPLAIN](https://www.postgresql.org/docs/17/using-explain.html).

## F-012 - MCV permite reconstruir cardinalidades de igualdad
- Laboratorio: 01.2; PostgreSQL 17.12.
- Observación: [conteo](images/tema-01/01-09-distribucion-real-region.png), [MCV region](images/tema-01/01-11-estadisticas-distribucion-region.png), [MCV status](images/tema-01/01-12-estadisticas-distribucion-status.png). Region 1: 10000 × 0,2 = 2000, coincidente con conteo. Status: 900700, 79633 y 19667 estimadas, coincidentes con planes.
- Interpretación: estadísticas representan frecuencias individuales; histograma NULL es coherente cuando MCV cubre la distribución. No se repitió conteo actual de sales.
- Aplicación: contrastar pg_class, pg_stats y planes; comprobar cardinalidad real antes de atribuir discrepancias a muestreo o desactualización.
- Referencia: [Row Estimation Examples](https://www.postgresql.org/docs/17/row-estimation-examples.html).

## F-013 - Cardinalidad influye en el costo de Gather y elección de paralelismo
- Laboratorio: 01.2; PostgreSQL 17.12.
- Observación: [plan cancelled](images/tema-01/01-15-plan-costos-status-cancelled.png), [parámetros](images/tema-01/01-16-contexto-modelo-costos-paralelo.png); dos workers previstos, divisor 2,4; hijo 13473,33; Gather 16440,03.
- Interpretación: costo CPU dividido por factor paralelo; costo de páginas no dividido; preparación 1000 y comunicación 0,1 × 19667. La comparación reconstruida explica coherentemente selección frente a recorridos seriales; alternativas no seleccionadas son hipotéticas.
- Aplicación: comparar costos completos de planes; no generalizar umbral calculado de 6,29 % ni confundir modificar constantes con mejorar ejecución. No se iniciaron trabajadores mediante EXPLAIN ni se midieron tiempos.
- Referencia: [costsize.c 17.12](https://github.com/postgres/postgres/blob/REL_17_12/src/backend/optimizer/path/costsize.c), funciones cost_seqscan, get_parallel_divisor y cost_gather.

## F-014 - Reconstrucción de costo B-tree para igualdad única
- Laboratorio: 01.2; PostgreSQL 17.12.
- Observación: [caracterización](images/tema-01/01-17-caracterizacion-indice-customers.png), [altura](images/tema-01/01-18-altura-btree-customers.png), [plan](images/tema-01/01-19-plan-costos-index-scan.png). 30 páginas de índice, 74 de heap, 10000 entradas estimadas, correlación 1, fastlevel 1.
- Interpretación: inicio 0,285; I/O índice 4; CPU índice 0,0075; I/O heap 4; CPU heap 0,01; total 8,3025, coincidente con 8,30 mostrado. No son lecturas ni tiempos medidos.
- Aplicación: verificar metadatos, estadísticas, constantes y condiciones de búsqueda antes de reconstruir costos. No extrapolar a recorridos repetidos ni otros tipos de índice.
- Referencias: [selfuncs.c](https://github.com/postgres/postgres/blob/REL_17_12/src/backend/utils/adt/selfuncs.c), [costsize.c](https://github.com/postgres/postgres/blob/REL_17_12/src/backend/optimizer/path/costsize.c).

## F-015 - Cambio de estrategia no coincide con cruce aritmético simplificado
- Laboratorio: 01.2; PostgreSQL 17.12. Estado: investigación diferida.
- Observación: [51,85 %](images/tema-01/01-24-plan-costos-selectividad-limite-inferior.png) Index Scan 197,02; [51,86 %](images/tema-01/01-25-plan-costos-selectividad-limite-superior.png) Seq Scan 199. El modelo simplificado estima 197,0225 y 197,04 respectivamente para Index Scan.
- Interpretación: el cruce aritmético corregido ocurre entre 5270 y 5271 entradas (52,70–52,71 %), pero el cambio observado es anterior. Causa no confirmada. No se observó directamente el costo de la alternativa descartada.
- Aplicación: conservar evidencia del motor; investigar posteriormente comparación de caminos, costos internos y estimaciones sin asumir que el menor costo reconstruido garantiza selección. No generalizar umbrales ni forzar planes como solución.
- Referencia: [costsize.c](https://github.com/postgres/postgres/blob/REL_17_12/src/backend/optimizer/path/costsize.c).

## F-016 - Width depende de la proyección
- Laboratorio: 01.2; PostgreSQL 17.12.
- Observación: [avg_width](images/tema-01/01-26-estadisticas-ancho-columnas.png), [proyección](images/tema-01/01-27-plan-width-proyeccion.png). customers 26 bytes para SELECT *, 22 para name,region; ambos Seq Scan costo 174. sales 33 bytes para todas las columnas.
- Interpretación: width estima ancho de salida, no tamaño físico completo de la tupla. La proyección simple no cambia el costo de este recorrido completo.
- Aplicación: considerar ancho y cardinalidad de salida al interpretar operaciones posteriores; no inferir mejora real de una reducción de width.
- Referencia: [pg_stats](https://www.postgresql.org/docs/17/view-pg-stats.html).

## Plantilla de hallazgo
- ID y título:
- Laboratorio y versión PostgreSQL:
- Observación y evidencia (ruta relativa):
- Interpretación:
- Condiciones y limitaciones:
- Aplicación práctica:
- Referencia oficial, si corresponde:
