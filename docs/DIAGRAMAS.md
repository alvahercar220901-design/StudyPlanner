# Diagramas de StudyPlanner 2.0

Diagramas Mermaid alineados con el código. Pueden renderizarse en GitHub, VS Code/Cursor o cualquier visor Mermaid compatible.

---

## 1. Arquitectura general

Capas UI → Logic/Models (puro) → Storage (I/O). El arranque (`Main`) orquesta rutas y el servidor Threepenny.

```mermaid
flowchart TB
  subgraph Cliente
    Browser[Navegador web]
  end

  subgraph Proceso["Proceso StudyPlanner.exe"]
    Main[app/Main.hs]
    UI[UI Threepenny]
    Logic[Logic puro]
    Models[Models puro]
    Storage[Storage I/O]
  end

  subgraph Disco
    Static[static/css]
    JSON["JSON data/"]
    Runtime["LOCALAPPDATA/.../runtime"]
  end

  Browser <-->|HTTP local 127.0.0.1| UI
  Main --> UI
  Main --> Storage
  Main --> Runtime
  UI --> Logic
  UI --> Models
  UI --> Storage
  Logic --> Models
  Storage --> JSON
  UI --> Static
```

---

## 2. Modelo entidad-relación

Relaciones lógicas (FK por identificadores en JSON). `WeeklyPlan` / `PlannedSlot` son derivados en memoria.

```mermaid
erDiagram
  SUBJECT ||--o{ TASK : "subjectId"
  TASK ||--o{ SUBTASK : "subtaskTaskId"
  TASK ||--o{ TIME_ENTRY : "timeEntryTaskId"
  TASK ||--o{ STUDY_SESSION : "sessionTaskId"
  TASK ||--o{ HISTORY_ENTRY : "historyTaskId opcional"
  TAG }o--o{ TASK : "taskTagIds"

  SUBJECT {
    text subjectId PK
    text subjectName
    text subjectDescription
  }

  TASK {
    text taskId PK
    text taskName
    text taskSubjectId FK
    date taskDueDate
    int taskDifficulty
    float taskEstimatedHours
    text taskStatus
  }

  SUBTASK {
    text subtaskId PK
    text subtaskTaskId FK
    text subtaskStatus
    int subtaskOrder
  }

  TAG {
    text tagId PK
    text tagName
    text tagColor
  }

  TIME_ENTRY {
    text timeEntryId PK
    text timeEntryTaskId FK
    date timeEntryDate
    int timeEntryDurationMinutes
  }

  STUDY_SESSION {
    text sessionId PK
    text sessionTaskId FK
    text sessionType
    text sessionStatus
    int sessionDurationMinutes
  }

  HISTORY_ENTRY {
    text historyId PK
    text historyKind
    text historyTaskId FK
  }

  WEEKLY_AVAILABILITY {
    float monday
    float tuesday
    float wednesday
    float thursday
    float friday
    float saturday
    float sunday
  }
```

---

## 3. Flujo de planificación académica

Desde disponibilidad y tareas hasta slots y alertas de no programadas.

```mermaid
flowchart LR
  A[Tareas + today] --> B[assessPendingTasks]
  B --> C[sortByPriorityDesc]
  D[WeeklyAvailability] --> E[Map horas restantes]
  C --> F[foldl placeTask]
  E --> F
  F --> G[WeeklyPlan slots]
  F --> H[planUnscheduled]
  G --> I[UI Plan semanal / Dashboard]
  H --> J[Logic.Alerts Unscheduled]
```

---

## 4. Flujo de una sesión de concentración

Estado en memoria (`Logic.Focus`) + persistencia de `StudySession` / `TimeEntry`.

```mermaid
stateDiagram-v2
  [*] --> Idle: pantalla setup
  Idle --> Running: Iniciar sesion\nmkOpenSession active
  Running --> Paused: Pausar\naccumulateOnPause
  Paused --> Running: Reanudar\nnuevo segmentStart
  Running --> Completed: Finalizar\nStudySession completed\n+ TimeEntry si study
  Paused --> Completed: Finalizar
  Running --> Cancelled: Cancelar / muy corta
  Paused --> Cancelled: Cancelar
  Completed --> [*]
  Cancelled --> [*]
```

```mermaid
sequenceDiagram
  participant U as Usuario
  participant UI as FocusView
  participant F as Logic.Focus
  participant S as Storage

  U->>UI: Iniciar sesion
  UI->>S: guarda StudySession active
  UI->>F: FocusRunning + segmentStart
  loop cada segundo aprox.
    UI->>F: displayedSeconds now UTC
    F-->>UI: reloj / progreso
  end
  U->>UI: Pausar / Reanudar / Finalizar
  UI->>F: accumulateOnPause o cierre
  UI->>S: session completed + TimeEntry + History
```

---

## 5. Persistencia y migración

```mermaid
flowchart TB
  Start[Arranque Main] --> Paths[resolveAppPaths]
  Paths --> Prep[prepareUserDataDir]
  Prep --> Seed{¿Falta JSON\ny hay semilla?}
  Seed -->|Sí| Copy[copyIfMissing]
  Seed -->|No| Init
  Copy --> Init[initializeStorage]
  Init --> Mig[migrateDataDir]
  Mig --> Meta{meta.json}
  Meta -->|Ausente = v1| M12[Crear JSON 2.0 ausentes\nescribir schemaVersion 2]
  Meta -->|v2 OK| Load
  Meta -->|v > actual| Fail[Error sin tocar datos]
  M12 --> Load[loadAppData]
  Load --> UI[Servidor UI]

  subgraph Escritura
    Mod[modifyApp] --> Save[saveAppData atómico]
    Save --> Files[subjects tasks … history]
  end
  UI --> Mod
```

---

## Cómo usar estos diagramas

1. En GitHub: se renderizan al abrir este archivo en el repositorio.  
2. En Cursor/VS Code: extensión Mermaid o vista previa Markdown.  
3. Exportar: pegar el bloque en [mermaid.live](https://mermaid.live).
