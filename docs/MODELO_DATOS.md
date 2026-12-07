# Modelo de datos de StudyPlanner 2.0

Basado en los módulos reales de `src/Models/` y `src/Storage/`. Nombres de campos según el código Haskell / JSON Aeson.

## 1. Entidades

### Subject (`Models.Subject`)

| Campo | Tipo | Notas |
|-------|------|-------|
| `subjectId` | `SubjectId` (Text) | Único, no vacío |
| `subjectName` | Text | Obligatorio (`mkSubject`) |
| `subjectDescription` | `Maybe Text` | Vacío → `Nothing` |

### Task (`Models.Task`)

| Campo | Tipo | Notas |
|-------|------|-------|
| `taskId` | `TaskId` | Único |
| `taskName` | Text | No vacío |
| `taskDescription` | Text | Puede quedar vacío |
| `taskSubjectId` | `SubjectId` | Debe existir en catálogo |
| `taskDueDate` | `Day` | Fecha de entrega |
| `taskDifficulty` | `Difficulty` (Diff1…Diff5) | JSON 1–5 |
| `taskEstimatedHours` | Double | &gt; 0 |
| `taskStatus` | `TaskStatus` | ver abajo |
| `taskTagIds` | `[TagId]` | Opcional; ausente en JSON 1.0 ⇒ `[]` |

**TaskStatus (JSON):**

| Constructor | JSON |
|-------------|------|
| `Pending` | `"pending"` |
| `InProgress` | `"in_progress"` |
| `Completed` | `"completed"` |

Consultas: `todoTasks` (Pending), `inProgressTasks`, `completedTasks`, `pendingTasks`/`activeTasks` (≠ Completed).

### Subtask (`Models.Subtask`)

| Campo | Tipo | Notas |
|-------|------|-------|
| `subtaskId` | `SubtaskId` | Único |
| `subtaskName` | Text | No vacío |
| `subtaskDescription` | `Maybe Text` | |
| `subtaskStatus` | `TaskStatus` | Reutiliza el ADT de Task |
| `subtaskOrder` | Int | ≥ 0 |
| `subtaskTaskId` | `TaskId` | Actividad padre |

`subtaskProgress` → (completadas, total, %); lista vacía ⇒ (0,0,0).

### Tag (`Models.Tag`)

| Campo | Tipo | Notas |
|-------|------|-------|
| `tagId` | `TagId` | Único |
| `tagName` | Text | Único en catálogo (`Integrity`) |
| `tagColor` | Text | No vacío (p. ej. `#2f6ea5`) |
| `tagDescription` | `Maybe Text` | |

Asociación N:M con Task vía `taskTagIds` (no hay tabla intermedia en JSON).

### TimeEntry (`Models.TimeEntry`)

| Campo | Tipo | Notas |
|-------|------|-------|
| `timeEntryId` | `TimeEntryId` | |
| `timeEntryTaskId` | `TaskId` | |
| `timeEntryDate` | `Day` | |
| `timeEntryDurationMinutes` | Int | &gt; 0 |
| `timeEntryNote` | `Maybe Text` | |

Fuente principal de estudio real (`Logic.TimeTracking`).

### StudySession (`Models.StudySession`)

| Campo | Tipo | Notas |
|-------|------|-------|
| `sessionId` | `SessionId` | |
| `sessionTaskId` | `TaskId` | |
| `sessionStart` | `UTCTime` | |
| `sessionEnd` | `Maybe UTCTime` | Nothing si abierta |
| `sessionDurationMinutes` | Int | |
| `sessionType` | `study` / `break` | |
| `sessionStatus` | `active` / `paused` / `completed` / `cancelled` | |

`mkOpenSession` permite duración acumulada ≥ 0 en active/paused. `mkStudySession` exige duración &gt; 0 y coherencia con el intervalo si hay fin.

### HistoryEntry (`Models.History`)

| Campo | Tipo | Notas |
|-------|------|-------|
| `historyId` | `HistoryId` | |
| `historyKind` | ver abajo | |
| `historyAt` | `UTCTime` | |
| `historyTaskId` | `Maybe TaskId` | Opcional |
| `historySummary` | Text | No vacío |
| `historyMinutes` | `Maybe Int` | Si Just, &gt; 0 |

**HistoryKind (JSON):** `task_completed`, `task_reopened`, `time_logged`, `session_finished`.  
No duplica el snapshot de materias/tareas: solo hechos puntuales.

### Availability (`Models.Schedule.WeeklyAvailability`)

Mapa `DayOfWeek` → horas (≥ 0). Claves JSON: `monday`…`sunday`.  
Por defecto (distribución/semilla): 2 h L–V, 0 fin de semana.

### Plan derivado (no es archivo propio)

- `PlannedSlot`: día, `TaskId`, horas.  
- `WeeklyPlan`: lista de slots + `planUnscheduled`.  
Se calcula en memoria; no se persiste como JSON dedicado en el esquema actual.

---

## 2. Relaciones

```
Subject 1 ──── * Task
Task    1 ──── * Subtask          (subtaskTaskId)
Tag     * ──── * Task             (taskTagIds)
Task    1 ──── * TimeEntry
Task    1 ──── * StudySession
Task    0..1 ─ * HistoryEntry     (historyTaskId opcional)
```

## 3. Integridad (`Models.Integrity`)

Validaciones **puras** (no I/O):

- IDs únicos por colección.
- Nombres de etiqueta únicos.
- Subtask / TimeEntry / Session → Task existente.
- History con `Just taskId` → Task existente.
- `taskTagIds` ⊆ catálogo de tags.

Los constructores `mk*` cubren invariantes locales; Integrity cubre relaciones entre listas.

## 4. Agregado en memoria: `AppData` (`Storage.JsonStorage`)

```haskell
AppData
  { appSubjects, appTasks, appAvailability
  , appSubtasks, appTags, appTimeEntries
  , appSessions, appHistory
  }
```

## 5. Persistencia JSON

| Archivo | Desde esquema | Contenido |
|---------|---------------|-----------|
| `meta.json` | 2+ | `{ "schemaVersion": 2 }` |
| `subjects.json` | 1+ | `[Subject]` |
| `tasks.json` | 1+ | `[Task]` |
| `availability.json` | 1+ | `WeeklyAvailability` |
| `subtasks.json` | 2+ | `[Subtask]` |
| `tags.json` | 2+ | `[Tag]` |
| `time_entries.json` | 2+ | `[TimeEntry]` |
| `sessions.json` | 2+ | `[StudySession]` |
| `history.json` | 2+ | `[HistoryEntry]` |

**Ubicación:**

- Desarrollo: `./data`  
- Distribución Windows: `%LOCALAPPDATA%\StudyPlanner\data`  
- Override: variable `STUDYPLANNER_DATA`

Escritura: `Storage.Atomic` (archivo temporal + reemplazo).  
Los `data/*.json` del usuario **no** se versionan en Git (`.gitignore`).

## 6. Migración de esquema (`Storage.Migration`)

Versión actual: **2** (`Storage.Schema.currentSchemaVersion`).

1. Sin `meta.json` ⇒ se interpreta como versión **1**.
2. Migración 1→2: crea solo JSON **ausentes** del esquema 2 (arrays vacíos) y escribe `meta.json` con versión 2.
3. **No** sobrescribe subjects/tasks/availability existentes.
4. **Idempotente.**
5. Si `schemaVersion` en disco es **mayor** que el soportado → error sin alterar datos.

`prepareUserDataDir` copia semillas de la carpeta de distribución **solo si faltan** archivos en el directorio de usuario; nunca borra datos personales.

## 7. Diagrama ER ( Mermaid )

Ver también [DIAGRAMAS.md](DIAGRAMAS.md). Resumen:

- Subject → Task (1:N)  
- Task → Subtask, TimeEntry, StudySession (1:N)  
- Tag ↔ Task (N:M vía lista de IDs)  
- History → Task (N:0..1)  
