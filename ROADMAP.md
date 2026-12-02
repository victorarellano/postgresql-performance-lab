# Roadmap

[Volver al inicio](README.md) · [Metodología](METHODOLOGY.md) · [Instrucciones](INSTRUCCIONES.md)

## Estados

| Estado | Significado |
|---|---|
| ⬜ `Pendiente` | Aún no iniciado |
| 🟨 `En curso` | Se está estudiando o implementando |
| 🟦 `Revisado` | Conceptos vistos, falta validación práctica |
| ✅ `Completado` | Conceptos revisados y ejercicio validado |
| 🔁 `Reforzar` | Visto anteriormente, pero requiere práctica adicional |
| ⛔ `Bloqueado` | Existe una dependencia o problema que impide continuar |

## Ruta de aprendizaje

Seleccionar el título de un capítulo para acceder a su documentación cuando esté publicada. Los capítulos sin documentación publicada se mantienen sin enlace.

| ID | Tema | Evidencia esperada | Estado |
|---|---|---|---|
| 00 | [Ambiente reproducible](docs/00-ambiente-reproducible.md) | Versión, conexión y carga verificadas | ✅ `Completado` |
| 01 | [EXPLAIN, ANALYZE, BUFFERS](docs/01-explain-analyze-buffers.md) | Interpretación de nodos, filas, tiempos y accesos | 🟨 `En curso` |
| 02 | Índices | Comparación de índices simples, compuestos, parciales y de cobertura | ⬜ `Pendiente` |
| 03 | Consultas | Comparación de JOIN, filtros, agregaciones y ordenamientos | ⬜ `Pendiente` |
| 04 | Planner y estadísticas | Diagnóstico de estimaciones y cardinalidad | ⬜ `Pendiente` |
| 05 | Concurrencia y MVCC | Escenario reproducible de bloqueos | ⬜ `Pendiente` |
| 06 | Mantenimiento | Evidencias de VACUUM, autovacuum y almacenamiento | ⬜ `Pendiente` |
| 07 | Monitoreo | Diagnóstico mediante pg_stat_statements y vistas del sistema | ⬜ `Pendiente` |
| 08 | Caso integrador | Informe autónomo de diagnóstico y optimización | ⬜ `Pendiente` |

## Avance del capítulo 01

1 de 6 laboratorios completados: 01.1. 01.2 — EXPLAIN y estimaciones del planificador en curso: unidades 1–3 y ampliación paralela validadas. Siguiente: unidad 4, costos de acceso mediante índices; después width y evaluación integradora.

## Seguimiento del aprendizaje

- [Registro de aprendizaje](docs/LEARNING-LOG.md)
- [Hallazgos técnicos](docs/FINDINGS.md)
- [Retrospectivas y mejoras](docs/RETROSPECTIVES.md)

[Volver al inicio](README.md)
