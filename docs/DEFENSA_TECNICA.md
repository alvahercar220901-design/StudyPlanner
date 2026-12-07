# Defensa técnica — StudyPlanner 2.0

Documento de preparación académica. Ejemplos y afirmaciones contrastados con el código de `feature/windows-launcher` (commit base de auditoría: `98e36fa` y siguientes solo documentales).

---

## A. Explicación general

**Qué es.** StudyPlanner 2.0 es una aplicación local de planificación académica en Haskell. Expone una interfaz en el navegador mediante un servidor Threepenny en `127.0.0.1` y persiste datos en JSON.

**Problema.** Estudiantes con múltiples entregas, dificultades distintas y disponibilidad limitada suelen priorizar “a ojo”, sin un plan semanal coherente ni registro fiable del tiempo.

**A quién va dirigido.** Estudiantes (o docentes en demo) que necesiten organizar el trabajo académico en un solo equipo, sin nube ni cuentas.

**Propuesta de valor.** Priorización y planificación **deterministas y explicables**, alertas de riesgo, seguimiento de tiempo sin doble conteo, UI integrada y distribución Windows usable sin instalar GHC.

---

## B. Arquitectura

### Estructura

```
app/Main.hs          Arranque, puerto, carga, servidor
src/Models/          Tipos y validación pura
src/Logic/           Algoritmos puros
src/Storage/         I/O JSON, rutas, migración, runtime
src/UI/              Threepenny (efectos + llamadas a Logic/Storage)
test/                Pruebas sin GUI
packaging/ + scripts/  Distribución Windows
docs/                Documentación
```

### Capas

| Capa | Responsabilidad | Efectos |
|------|-----------------|---------|
| UI | Formularios, navegación, `IORef` | Sí |
| Logic | Prioridad, plan, alertas, carga, tiempo, stats… | No |
| Models | ADTs, `mk*`, Integrity | No |
| Storage | Leer/escribir JSON, migrar, puerto | Sí |

### Flujo de información

Usuario → evento Threepenny → transformación `AppData -> AppData` (`modifyApp`) → `saveAppData` atómico → JSON. Las lecturas de inteligencia (alertas, plan) se **recalculan** desde el snapshot; no se cachean como fuente de verdad.

### Persistencia

- Desarrollo: `./data`
- Distribución: `%LOCALAPPDATA%\StudyPlanner\data`
- Esquema 2 + migración 1→2 idempotente
- Runtime: `%LOCALAPPDATA%\StudyPlanner\runtime` (`port.txt`, lock)

Detalle: [ARQUITECTURA.md](ARQUITECTURA.md), [MODELO_DATOS.md](MODELO_DATOS.md).

---

## C. Programación funcional — ejemplos reales

### 1. Función pura

**Archivo:** `src/Logic/Priority.hs` — `urgencyPoints`

```haskell
urgencyPoints today due =
  let daysLeft = diffDays due today
  in case () of
       _ | daysLeft <= 0  -> 50
         | daysLeft <= 2  -> 40
         | daysLeft <= 7  -> 30
         | daysLeft <= 14 -> 20
         | otherwise      -> 10
```

Misma entrada ⇒ misma salida; sin I/O.  
**Límite:** la fecha `today` la aporta el arranque/UI (efecto externo).

### 2. Inmutabilidad

**Archivo:** `src/Models/Schedule.hs` — `setHours` / uso en Planner con `Map.insert`. El planificador copia la disponibilidad a un `Map` y cada asignación produce un mapa nuevo (`Logic.Planner.allocateAcrossWeek`).

### 3. Composición / orden superior

**Archivo:** `src/Logic/Priority.hs` — `highPriorityTasks`

```haskell
highPriorityTasks today =
  map assessedTask
    . filter ((== High) . assessedLevel)
    . assessPendingTasks today
```

Pipeline `map` · `filter` · función parcial.

### 4. Tipos algebraicos + pattern matching

**Archivo:** `src/Models/Task.hs` — `TaskStatus`

```haskell
data TaskStatus = Pending | InProgress | Completed
```

JSON vía `toJSON`/`parseJSON` con patrones sobre `Text`.  
**Archivo:** `src/UI/Layout.hs` — `pageTitle` hace matching sobre `PageId`.

### 5. Transformación de datos

**Archivo:** `src/Logic/Planner.hs` — `foldl' placeTask` transforma (slots, unscheduled, remain) actividad a actividad.

### 6. Manejo de errores

**Archivo:** `src/Models/Validation.hs` — `Validation = Either ValidationError`.  
**Archivo:** `src/Storage/Error.hs` + `Main`: fallo de carga **no** borra JSON.

### 7. Separación efectos / pureza

Logic y Models no importan `UI` ni (en Models) Storage.  
UI usa `liftIO`, `modifyApp`, `getCurrentTime` (`FocusView`).  
**Límite:** la aplicación completa **no** es puramente funcional; el núcleo de decisión sí lo es.

---

## D. Inteligencia del sistema (determinista)

| Módulo | Idea |
|--------|------|
| Priority | Urgencia por tramos + dificultad×10 → High/Medium/Low |
| Planner | Greedy por score; fracciona horas L→D; lista no programadas |
| Alerts | Recalcula overdue, due soon, high, unscheduled, insufficient, conflict |
| Workload | Separa estimadas / planificadas / estudiadas; déficit |
| Replanner | Planner sobre horas restantes; moves solo si cambian slots |
| TimeTracking | TimeEntry preferente; si no, sesiones study; nunca ambas |
| Statistics | Avance, cumplimiento semanal, sesgo est./real, historial por kind |
| Focus | Segundos por `diffUTCTime` (reloj de pared) |

**No es ML.** Ver [ALGORITMOS.md](ALGORITMOS.md).

---

## E. Decisiones técnicas

| Decisión | Justificación |
|----------|----------------|
| Haskell | ADTs, pureza comprobable, tipado fuerte para dominio académico |
| FP | Lógica de prioridad/plan testeable sin GUI |
| Threepenny | UI en Haskell sin stack web separado; suficiente para desktop local vía browser |
| JSON | Persistencia simple, auditable, migrable; sin servidor de BD |
| Modular UI/Logic/Storage | Evita mezclar algoritmos con DOM/disco |
| Algoritmos deterministas | Explicabilidad académica y reproducibilidad en pruebas |

---

## F. Limitaciones (honestas)

1. UI = navegador + servidor local (no WinUI/WebView2 nativo).  
2. Planificador greedy: no garantiza óptimo global.  
3. `envToday` se fija al arranque: si el proceso cruza medianoche, prioridades usan el día inicial.  
4. `Models.Integrity` se prueba en unit tests pero **no** se invoca en cada `saveAppData`.  
5. Completar actividad no escribe siempre `HistoryTaskCompleted` (el historial de productividad puede quedar incompleto).  
6. Sesión de concentración: salir de la vista puede dejar sesión abierta; sidebar sigue visible en modo foco.  
7. Calendario: navegación mensual aproximada (±28 días), no mes civil exacto.  
8. Una instancia local; no multiusuario en red.

---

## G. Preguntas difíciles (≥ 20) y respuestas

1. **¿Por qué Haskell?** Tipado y pureza para un dominio con reglas claras y pruebas sin GUI.  
2. **¿Toda la app es pura?** No. Logic/Models sí; UI/Storage/Main tienen I/O.  
3. **¿Qué es un ADT aquí?** p. ej. `TaskStatus`, `Difficulty`, `PriorityLevel`, `HistoryKind`.  
4. **¿Cómo serializan Difficulty?** Como entero 1–5 (`toJSON`/`mkDifficulty`).  
5. **Fórmula de prioridad?** Urgencia(tramos) + dificultad×10; umbrales 80/50.  
6. **¿Completadas entran al plan?** No (`pendingTasks` filtra `Completed`).  
7. **¿InProgress se planifica?** Sí: `pendingTasks` = no completadas.  
8. **Complejidad del planner?** Ordenar O(T log T) + O(T·7) asignaciones.  
9. **¿Es óptimo?** No; greedy por prioridad.  
10. **¿Cómo fraccionan actividades?** `min(needed, free)` día a día en `allocateAcrossWeek`.  
11. **¿Dónde se guardan alertas?** No se persisten; `generateAlerts` en cada vista.  
12. **Anti doble conteo?** `effectiveStudiedMinutesForTask` en TimeTracking.  
13. **¿TimeEntry vs Session?** Entry = fuente principal; session = ritmo/descansos.  
14. **Migración peligrosa?** 1→2 solo crea ausentes; no pisa subjects/tasks/availability; idempotente.  
15. **JSON corrupto?** `loadAppData` falla; Main no reescribe datos.  
16. **Escritura atómica?** tmp + `renameFile` (`Storage.Atomic`).  
17. **¿Por qué Threepenny?** UI embebida en el mismo proceso Haskell.  
18. **¿Expone la red?** Pensado para localhost (`127.0.0.1` en mensajes/runtime).  
19. **Segunda instancia?** Si `port.txt` apunta a puerto abierto → exit `ALREADY_RUNNING`.  
20. **Integrity en producción?** Existe y se testea; no está cableada al save rutinario (limitación).  
21. **¿Qué es `Validation`?** Alias de `Either ValidationError`.  
22. **Pruebas de UI?** La suite automatizada no cubre Threepenny; es unitaria de dominio/storage.  
23. **¿ML / IA generativa?** No. Inteligencia = reglas deterministas.  
24. **Kanban sin DnD?** Controles `→ Pendiente/Progreso/Completada` suficientes y accesibles.  
25. **¿Cómo demuestran FP en la defensa?** Mostrar `highPriorityTasks` y el planificador puro + tests.

---

## H. Demostración (~10 minutos)

| Tiempo | Pantalla | Qué decir |
|--------|----------|-----------|
| 0:00 | Inicio | Problema + “determinista, no ML” |
| 0:45 | Dashboard | Indicadores y alertas |
| 1:30 | Materias / Actividades | Alta + subtarea/etiqueta |
| 2:45 | Priorizacion | Score y explicación |
| 3:30 | Plan semanal | Slots y no programadas |
| 4:15 | Calendario | Mes → semana |
| 5:00 | Kanban | Cambio de estado |
| 5:45 | Alertas / Carga | Severidad y déficit |
| 6:30 | Concentracion | Reloj de pared |
| 7:30 | Tiempo / Productividad | TimeEntry y vacío honesto |
| 8:15 | Replanificar | Horas restantes |
| 9:00 | Datos + tests | LOCALAPPDATA / `cabal test` |
| 9:45 | Cierre | Limitaciones en 30 s |

Secuencia ampliada: [PRESENTACION.md](PRESENTACION.md).
