# Registro de aprendizaje

## 2026-11-18 - Módulo 00 (primer corte)

- Objetivo: caracterizar el ambiente y desplegar PostgreSQL con Compose.
- Actividades: 00.1 y 00.2 completados; ver [capítulo 00](00-ambiente-reproducible.md), evidencias 00-01 a 00-09.
- Conocimientos demostrados: arquitectura WSL 2, capacidad frente a disponibilidad de recursos, persistencia de volúmenes y significado del digest.
- Refuerzo realizado: liberar memoria no aumenta la capacidad del entorno Docker.
- Decisiones: mantener recursos actuales, puerto local 5476, registrar digest sin fijarlo todavía.
- Pendientes: conexión autenticada, versión SQL, persistencia efectiva y carga sintética.
- Estado: capítulo en curso; siguiente laboratorio 00.3.

## 2026-11-18 a 2026-11-19 - Módulo 00 (cierre)

- Objetivo: verificar conectividad y configuración, generar datos y validar persistencia y reproducibilidad.
- Actividades: 00.3 y 00.4 completados; [capítulo 00](00-ambiente-reproducible.md), evidencias 00-10 a 00-33 y [scripts SQL](../sql/).
- Conocimientos demostrados: puerto publicado frente al interno, autenticación negativa y positiva, configuración por sesión frente a reinicio, memoria por operación, índices de claves primarias, selectividad, estadísticas estimadas frente a conteos reales.
- Refuerzos: cálculo de memoria concurrente (600 MiB en el escenario de 50 consultas y tres ordenamientos de 4 MiB), efecto de un índice en tamaño de índices y tamaño total. No se probaron todavía mejoras de rendimiento.
- Resultados: PostgreSQL 17.12; 1.011.000 filas; ventas 90/8/2; huellas coincidentes antes y después de recrear y en base separada. Base temporal eliminada y ausencia verificada.
- Decisiones: usar pgAdmin en Windows, esquema lab, generación determinista, MD5 ordenado por clave primaria, base temporal en lugar de reset destructivo.
- Limitaciones: no se verificó igualdad física ni de planes, ubicación física del disco Docker ni eliminación del registro temporal de pgAdmin. La prueba de regeneración fue en la misma instancia.
- Control documental: verificadas 33 rutas de evidencia y tres scripts; corregidos archivo sobrante y bloque ANALYZE omitido en publicación.
- Estado: capítulo 00 completado técnicamente. Siguiente: discutir mejora metodológica propuesta por el estudiante y acordar alcance del capítulo 01 antes de iniciarlo.

## 2026-11-19 - Retrospectiva 01

- Evaluación: se valora el control de calidad aunque exige tiempo; única observación de mejora: evitar referencias personales en la documentación técnica.
- Aprobadas M-001 a M-004: retrospectiva obligatoria, redacción impersonal, separación documental y registro histórico.
- No se requieren nuevos ejercicios ni evidencias. Ver [retrospectiva 01](RETROSPECTIVES.md).
- Estado: mejoras aprobadas y cambios aplicados al proyecto.

## 2026-11-30 - Módulo 01 (inicio)

- Objetivo: interpretar planes estimados y reales, cardinalidad, tiempos y actividad de buffers en PostgreSQL 17.
- Alcance aprobado: diagnóstico, sin creación de índices permanentes ni cambios globales de configuración.
- Laboratorios acordados:
  - 01.1 Fundamentos de los planes de ejecución (30–45 min).
  - 01.2 EXPLAIN y estimaciones del planificador (35–50 min).
  - 01.3 EXPLAIN ANALYZE y ejecución real (40–60 min).
  - 01.4 BUFFERS y acceso a datos (40–60 min).
  - 01.5 Interpretación de planes con múltiples nodos (45–60 min).
  - 01.6 Diagnóstico integrador (30–45 min).
- Decisiones: mejoras M-005 a M-008 aprobadas; conservar metodología experimental y enriquecer calidad pedagógica. Ver [acuerdo metodológico](RETROSPECTIVES.md).
- Estado: en curso, 0 de 6 laboratorios validados. Pendientes: publicación y sincronización de cambios metodológicos, diseño técnico de 01.1 y verificación del ambiente actual.

## 2026-11-30 - Módulo 01 (corte excepcional 01.1)

- Actividades: diseño aprobado, ambiente verificado y cuatro experimentos completados; aplicación adicional Index Only Scan. Ver [capítulo 01](01-explain-analyze-buffers.md), evidencias 01-01 a 01-06.
- Conocimientos demostrados: estrategias de acceso, Filter frente a Index Cond, jerarquía y ordenamiento; cuatro hipótesis confirmadas.
- Evaluación: identificación correcta de Index Only Scan y ausencia de Sort. Se aclaró la diferencia entre comportamiento esperado y comprobado, visibilidad del heap y ausencia de tiempos reales. La evaluación se dio por validada tras la aclaración del estudiante; no se realizó una segunda prueba.
- Observaciones para retrospectiva: explicar alternativas antes de pedir hipótesis; distinguir preguntas sobre escenario concreto, teoría general y evidencia medida. No constituyen cambios metodológicos aprobados.
- Decisiones: corte excepcional solicitado al terminar 01.1; documentación impersonal y autónoma. Sin cambios de datos, índices o configuración.
- Estado: 01.1 completado pedagógicamente; capítulo en curso, 1 de 6. Pendiente publicación y verificación de seis capturas y documentos; siguiente 01.2, previa preparación y aprobación del diseño.

## 2026-12-02 - Módulo 01 (corte parcial 01.2)

- Actividades: unidades 1–3 y ampliación paralela aprobada y completada; [capítulo 01](01-explain-analyze-buffers.md), evidencias 01-07 a 01-16 validadas visualmente.
- Conocimientos demostrados: cálculo de costos seriales, selectividad, MCV, diferencia entre entrada y salida, identificación del cargo de transferencia en Gather y necesidad de comparar alternativas y ejecución real.
- Refuerzos: explicar startup antes de preguntar; corregir multiplicaciones de frecuencias y aplicar costo del filtro a tuplas consideradas, no solo emitidas. Se aclaró por qué el costo de un Seq Scan completo no representa peor caso. El refuerzo se consideró suficiente sin nuevas capturas.
- Decisiones: utilizar Region 1 en lugar de Norte tras comprobar distribución; incorporar conteo adicional como evidencia; ampliar modelo paralelo con aprobación expresa; corte documental excepcional acordado antes de unidad 4.
- Control técnico: reconstruidos 174, 199, 20765, 13473,33 y 16440,03; código fuente 17.12 verificado al consolidar. No hubo mediciones reales ni cambios de configuración.
- Observaciones para retrospectiva: introducir todos los fundamentos requeridos antes de evaluar; comprobar valores de filtros contra datos existentes; evitar cálculos repetitivos cuando ya se demuestra el razonamiento. No se aprobaron cambios metodológicos en este corte.
- Estado: 01.2 en curso; capítulo 1 de 6 laboratorios completados. Pendiente publicación y verificación de evidencias y documentos. Retomar unidad 4, luego unidad 5 y evaluación; revisar protocolo de preparación y alcance antes de continuar. Próxima evidencia prevista 01-17, sujeta a verificación de secuencia.

## 2026-12-04 - Módulo 01 (cierre 01.2)

- Actividades: unidades 4–5 y evaluación integradora completadas; [capítulo 01](01-explain-analyze-buffers.md), evidencias 01-17 a 01-27 validadas visualmente.
- Conocimientos demostrados: costo inicial B-tree, entradas estimadas, I/O y CPU de índice y heap, selectividad y elección de acceso, width de proyección; reconstrucción de costo serial para sales. Se contrastaron costos de alternativas de la misma consulta.
- Refuerzos: distinguir costo de filtro de acceso a páginas; no comparar consultas diferentes como alternativas; costo estimado no determina tiempo real; cardinalidad puede diferir por muestreo además de desactualización; width suma columnas proyectadas. Se corrigieron las respuestas durante la evaluación; no se realizó una segunda prueba independiente.
- Decisiones: instalación aprobada de pageinspect, sin cambios de datos, índices o parámetros; registrar discrepancia del umbral y diferir investigación por decisión del estudiante. Cierre de sesión tras consolidación.
- Observaciones para retrospectiva: presentar fórmulas y significado de variables antes de pedir cálculos; verificar incógnitas (altura) en vez de inferirlas; responder dudas concretas sin extensiones innecesarias; estimaciones de duración superadas ampliamente; evitar confirmaciones repetitivas. Limitar evaluación a contenidos enseñados: se anuló la calificación de una pregunta que exigía herramientas de laboratorios futuros y se sustituyó por una pregunta de costos. No se aprueban cambios metodológicos en este corte.
- Control técnico: igualdad 8,3025 reconstruida; cuatro escenarios de selectividad confirmados; cambio observado 51,85–51,86 %, discrepancia pendiente. Width 26/33 reconstruido y proyección 22 comprobada. No hubo mediciones reales.
- Estado: 01.2 completado pedagógicamente; capítulo en curso, 2 de 6. Pendiente incorporación y publicación de documentos y verificación de rutas. Siguiente 01.3, previa preparación y aprobación del diseño. Próxima evidencia 01-28, sujeta a verificación de secuencia.

## Plantilla de sesión
- Fecha y módulo:
- Objetivo:
- Actividades y evidencias (rutas relativas):
- Conocimientos demostrados:
- Dudas o bloqueos:
- Estado y siguiente acción:
