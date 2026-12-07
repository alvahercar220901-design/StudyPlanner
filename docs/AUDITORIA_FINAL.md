# Auditoría integral final — StudyPlanner 2.0

**Fecha de auditoría:** 2026-12-07  
**Rama:** `feature/windows-launcher`  
**Commit auditado (código + docs previas):** `98e36fa`  
**Alcance:** revisión estática del código, `cabal build all`, `cabal test`, inspección de `release\StudyPlanner\`, spot-check de UI en proceso ya en ejecución.  
**No se modificó** código funcional, CSS, migraciones ni datos de usuario.

---

## 1. Resumen ejecutivo

StudyPlanner 2.0 se encuentra en estado **apto para presentación académica**: arquitectura en capas coherente, núcleo de decisión puro y testeado (126/126), distribución Windows presente, documentación técnica existente. No se detectaron hallazgos **críticos** de pérdida de datos en el flujo normal. Sí hay limitaciones de integridad en persistencia rutinaria, historial incompleto y detalles de UX del calendario/foco que deben mencionarse con honestidad en la defensa.

**Veredicto:** preparado para demo y defensa, con deuda técnica media documentada y **sin** correcciones de código en esta etapa (requieren autorización).

---

## 2. Estado general del proyecto

| Área | Estado |
|------|--------|
| Compilación | OK (`cabal build all`) |
| Pruebas unitarias | **126/126** OK |
| Separación UI / Logic / Storage | Sólida; Logic no importa UI/Storage |
| Persistencia | Atómica; migración 1→2 segura |
| Distribución Windows | Presente en `release\StudyPlanner\` |
| Documentación | ARQUITECTURA, ALGORITMOS, MODELO, DIAGRAMAS, MANUAL, PRESENTACION, DEFENSA |
| UI | Navegación completa; spot-check Dashboard + Calendario OK |

---

## 3. Hallazgos críticos

**Ninguno** con evidencia de pérdida de datos o vulnerabilidad grave en uso normal.

Evidencias a favor:

- Fallo de `loadAppData` → aborta sin reescribir (`Main`).
- `writeJsonAtomic` (tmp + rename).
- Eliminación de materia bloqueada si hay actividades (`SubjectsView`).
- Eliminación de actividad limpia subtareas asociadas (`TasksView`).
- Runtime y datos de usuario bajo LOCALAPPDATA en distribución.

---

## 4. Hallazgos importantes / medios / bajos

### Alto

| ID | Hallazgo | Evidencia | Impacto | Reproducción | Corrección propuesta (no aplicada) |
|----|----------|-----------|---------|--------------|-------------------------------------|
| H1 | `Models.Integrity` no se invoca en `saveAppData` / `loadAppData` | Grep: Integrity solo en módulo + tests | JSON editado a mano o bugs futuros pueden dejar FK rotas cargables | Editar `tasks.json` con `taskSubjectId` inexistente y arrancar | Llamar `validateAll*` tras load (modo estricto) o al guardar; reportar error sin borrar |

### Medio

| ID | Hallazgo | Evidencia | Impacto | Corrección propuesta |
|----|----------|-----------|---------|----------------------|
| M1 | Completar actividad no escribe `HistoryTaskCompleted` | `TasksView` solo cambia status; Focus sí escribe `HistorySessionFinished` | Panel de historial/productividad incompleto | Emitir `mkHistoryEntry` al completar/reabrir |
| M2 | `envToday` fijo al arranque | `Main` pasa `today` una vez a `AppEnv` | Tras medianoche, prioridades/planes usan día viejo hasta reinicio | Refrescar `Day` al navegar o periódicamente |
| M3 | Abandonar Concentración deja sesión `active` | Focus en `IORef` + persist open session; navegación no cancela | Sesiones huérfanas en `sessions.json` | Cancelar/pausar al salir de página o reconciliar al arranque |
| M4 | Iniciar sesión fuerza `InProgress` | `bumpInProgress` en `FocusView` | Cambio de estado colateral al cronometrar | Documentar o pedir confirmación |

### Bajo

| ID | Hallazgo | Notas |
|----|----------|-------|
| B1 | Navegación mensual ±28 días | No alinea mes civil; mejora UX pendiente (ya conocida) |
| B2 | Modo foco no oculta sidebar | Concentración simplifica panel, no toda la chrome |
| B3 | Duplicación `parseDay` / `fmt` en varias vistas | Mantenibilidad; extraer a Widgets |
| B4 | Vistas UI muy largas (`TasksView`, `CalendarView`, `FocusView`) | Refactor opcional |
| B5 | Suite sin tests de GUI Threepenny | Esperable; cubrir con E2E manual |
| B6 | Acentos omitidos en títulos UI (“Priorizacion”, “Concentracion”) | Cosmético |

---

## 5. Mejoras recomendadas (prioridad)

1. Cablear Integrity en load (fail-soft o fail-strict configurable).  
2. Historial al completar/reabrir tareas.  
3. Reconciliar sesiones abiertas al arranque.  
4. `today` dinámico.  
5. Navegación de calendario por mes civil.  
6. Extraer parsers/formatters UI comunes.

**No ejecutar sin autorización explícita.**

---

## 6. Resultados de compilación

```
cabal build all  →  OK (2026-12-07, GHC 9.10.3)
```

---

## 7. Resultados de pruebas

```
cabal test  →  All 126 tests passed
```

Cobertura: Models, Domain, Storage, Migration, Paths, Priority, Planner, Statistics, Alerts, Workload, TimeTracking, Replanner, Stage4b.

**Automatizadas:** ejecutadas en esta auditoría.  
**GUI automatizada:** no existe en el repo.

---

## 8. Validación manual

### Ejecutada en esta auditoría

| Escenario | Resultado |
|-----------|-----------|
| Proceso en `127.0.0.1:8023` responde | OK (instancia ya activa) |
| Dashboard carga nav completa (14 secciones) | OK (snapshot) |
| Calendario mes + filtros visibles | OK (snapshot) |
| Inventario `release\StudyPlanner\` | OK: exe ~51 MB, VBS, CSS 15447 B, semilla vacía |
| No tocar LOCALAPPDATA data | Cumplido |

### Pendientes (no ejecutadas aquí / no destructivas)

Escenarios E2E 1–12 del enunciado (crear materia/actividad/subtareas/etiquetas/plan/estado/tiempo/sesión/stats/reinicio) en **entorno temporal** (`STUDYPLANNER_DATA` apuntando a carpeta vacía).  
No se usaron datos reales del usuario para altas/bajas.

También pendiente: doble clic visual VBS “sin flash de consola” en Explorador; `CreateDesktopShortcut.ps1`.

### Ya validados en etapas 5A/4B (referencia, no re-ejecutados todos)

Empaquetado, segunda instancia, Stop VBS, Kanban move, foco iniciar/tick, productividad vacío.

---

## 9. Estado de distribución

Ruta: `C:\Users\alvac\Documents\StudyPlanner\release\StudyPlanner\`

| Elemento | Estado |
|----------|--------|
| `StudyPlanner.exe` | Presente (53 726 208 bytes; build ~10:39 del 2026-12-07) |
| `StudyPlanner.vbs` / `StopStudyPlanner.vbs` | Presentes |
| `static\css\style.css` | Presente (15447 bytes) |
| Semilla `data\` | Arrays vacíos (no datos personales) |
| Commits posteriores solo docs | El `.exe` sigue correspondiendo al código 4B+packaging; docs no lo invalidan |

**No se regeneró** la distribución en esta etapa (no era necesario para la auditoría).

---

## 10. Limitaciones conocidas

Ver también [DEFENSA_TECNICA.md](DEFENSA_TECNICA.md) §F y [PRESENTACION.md](PRESENTACION.md).

Resumen: UI vía navegador; planner greedy; today fijo; Integrity no en save path; historial incompleto; foco/sidebar; calendario ±28 días; sin multiusuario.

---

## 11. Evaluación de preparación para presentación

| Criterio | Nota |
|----------|------|
| Demo funcional | Lista |
| Explicar FP con código real | Lista (`Priority`, `Planner`) |
| Explicar algoritmos | Lista |
| Admitir límites | Documentado |
| Pruebas que mostrar | `cabal test` 126 OK |
| Riesgo de sorpresa en defensa | Bajo–medio (Integrity/historial si preguntan persistencia profunda) |

**Conclusión:** el proyecto está **listo para presentación** si el expositor conoce las limitaciones H1/M1–M3.

---

## Anexo A — Auditoría FP (mapa rápido)

| Concepto | Ubicación real |
|----------|----------------|
| Pura | `Logic.Priority.urgencyPoints`, casi todo `Logic.*` |
| Inmutabilidad | `Map.insert` en Planner; `setHours` |
| Composición | `highPriorityTasks` |
| HOF | `map`/`filter`/`foldl'` en Logic |
| ADT | `TaskStatus`, `Difficulty`, `AlertType` |
| Pattern matching | JSON instances; `pageTitle` |
| Either | `Validation`, `StorageError` |
| Efectos | `UI.*`, `Storage.*`, `Main`, `FocusView` ticker |

## Anexo B — Algoritmos (checklist)

| Módulo | Determinista | Completadas excluidas | Datos vacíos | Notas |
|--------|--------------|----------------------|--------------|-------|
| Priority | Sí | Sí (assessPending) | Score N/A | |
| Planner | Sí | Sí | Plan vacío OK | Greedy |
| Alerts | Sí | Overdue solo pending | Lista vacía OK | |
| Workload | Sí | Pending hours | Ceros OK | |
| Replanner | Sí | Sí | Moves vacíos si igual | |
| TimeTracking | Sí | N/A | 0 sin inventar logro UI | Anti doble conteo |
| Statistics | Sí | % con total 0 → 0 | Compliance 0 sin plan | |
| Focus | Reloj UTC | N/A | Idle | UI con I/O |
| TaskFilter / Calendar | Sí | Filtro por status | Marcas 0 | |

## Anexo C — Persistencia / seguridad

- Sin secretos en JSON de dominio.  
- Datos de desarrollo (`./data`) distintos de LOCALAPPDATA.  
- Semilla de release vacía.  
- Binding conceptual localhost; no se auditó escucha en `0.0.0.0` a nivel de binario Threepenny en esta pasada (mensajes y checks usan `127.0.0.1`).  
- No pruebas destructivas sobre datos reales.
