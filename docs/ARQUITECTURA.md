# Arquitectura de StudyPlanner 2.0

Documento técnico alineado con el código de la rama `feature/windows-launcher` (paquete Cabal `studyplanner` 0.1.0.0). No describe funcionalidades inexistentes.

## 1. Visión general

StudyPlanner es una aplicación **local** de planificación académica escrita en **Haskell**. La interfaz se construye con **Threepenny-gui**: un proceso servidor escucha en `127.0.0.1` (puerto preferido `8023`) y el usuario interactúa desde el **navegador**. La persistencia es **JSON en disco**, con esquema versionado.

El diseño separa cuatro capas:

| Capa | Directorio | Efectos |
|------|------------|---------|
| Arranque | `app/Main.hs` | I/O: rutas, puerto, carga, servidor |
| Interfaz | `src/UI/` | I/O: DOM Threepenny, `IORef`, persistencia vía Storage |
| Lógica | `src/Logic/` | **Pura** (sin I/O) |
| Modelos | `src/Models/` | **Pura** (tipos, validación, integridad) |
| Almacenamiento | `src/Storage/` | I/O: archivos, migración, runtime |

```
Usuario (navegador)
        │
        ▼
   UI Threepenny  ──modifyApp──►  Storage.JsonStorage  ──►  JSON en disco
        │                              ▲
        │ lee AppData / envToday       │
        ▼                              │
   Logic.* (puro) ◄── Models.* (puro) ─┘
```

## 2. Responsabilidad de cada capa

### 2.1 Arranque (`app/Main.hs`)

1. Resuelve rutas (`Storage.Paths.resolveAppPaths`): desarrollo (`./data`) vs distribución (`%LOCALAPPDATA%\StudyPlanner\data`).
2. Detecta instancia ya en ejecución (`port.txt` + `isLocalPortOpen`); si hay servidor vivo, sale con éxito (`ALREADY_RUNNING`) para que el lanzador VBS reabra el navegador.
3. Prepara datos sin destruir existentes (`prepareUserDataDir`).
4. Carga `AppData`, elige puerto libre, escribe `port.txt` / `instance.lock`.
5. Arranca Threepenny con `jsStatic` apuntando a `static/`.

### 2.2 Modelos (`src/Models/`)

Tipos algebraicos, constructores seguros (`mk*`) y validaciones locales. Sin lectura/escritura de archivos.

| Módulo | Rol |
|--------|-----|
| `Validation` | Tipo `Validation` (= `Either ValidationError`) |
| `Subject` | Materias |
| `Task` | Actividades, `TaskStatus`, `Difficulty` |
| `Schedule` | Disponibilidad semanal, slots, plan |
| `Tag`, `Subtask`, `TimeEntry`, `StudySession`, `History` | Entidades 2.0 |
| `Integrity` | FK lógicas, unicidad de IDs/nombres |

### 2.3 Lógica (`src/Logic/`)

Algoritmos **deterministas** y funciones puras. Misma entrada ⇒ misma salida.

| Módulo | Rol |
|--------|-----|
| `Priority` | Urgencia + dificultad → puntuación y nivel |
| `Planner` | Plan semanal greedy por prioridad |
| `Alerts` | Alertas derivadas (no persistidas) |
| `Workload` | Carga estimada / planificada / déficit |
| `TimeTracking` | Minutos efectivos, anti doble conteo |
| `Replanner` | Replan con horas restantes |
| `Statistics` | Avance y productividad |
| `TaskFilter` | Filtros de calendario/listados |
| `Calendar` | Rejilla mensual y marcas diarias |
| `Focus` | Temporizador por reloj de pared (UTC) |

### 2.4 Almacenamiento (`src/Storage/`)

| Módulo | Rol |
|--------|-----|
| `Schema` | Versión actual (= 2), nombres de archivos |
| `Migration` | Migración 1→2 idempotente |
| `JsonStorage` | `AppData`, carga/guardado, IDs nuevos |
| `Atomic` | Escritura atómica (tmp + rename) |
| `Error` | Errores de I/O/decode |
| `Paths` | Desarrollo vs distribución, semillas |
| `Runtime` | Puerto libre, lock, `port.txt` |

### 2.5 Interfaz (`src/UI/`)

| Módulo | Rol |
|--------|-----|
| `App` | `AppEnv`, `readApp` / `modifyApp` / `persistApp` |
| `Layout` | Sidebar agrupada y navegación |
| `Widgets` | Componentes reutilizables |
| Vistas | Dashboard, Subjects, Tasks, Calendar, Kanban, Priority, Planner, Alerts, Workload, Time, Replan, Progress, Focus, Productivity |

Navegación real (`UI.Layout.pageTitle`):

- **Organizar:** Dashboard, Materias, Actividades, Calendario, Kanban, Priorizacion, Plan semanal  
- **Inteligencia:** Alertas, Carga, Tiempo, Replanificar  
- **Avance:** Seguimiento, Concentracion, Productividad  

## 3. Flujo de información (usuario → disco)

1. El usuario pulsa un control en una vista Threepenny.
2. La vista lee valores del formulario y valida con constructores `mk*` / parsers locales.
3. Si es válido, llama `modifyApp env f` (`UI.App`): aplica `f :: AppData -> AppData` sobre el `IORef` y llama `saveAppData`.
4. `saveAppData` escribe los JSON correspondientes de forma atómica.
5. La vista refresca el DOM (vuelve a leer `AppData` y/o recalcula `Logic.*`).

Las lecturas de inteligencia (alertas, plan, prioridades) **no escriben** resultados derivados: se recalculan en cada render a partir del snapshot.

## 4. Paradigma funcional (aplicación real)

### Funciones puras

Todo `Logic.*` y la mayor parte de `Models.*` carecen de I/O. Ejemplo:

```haskell
assessPendingTasks today = map (assessTask today) . pendingTasks
```

### Inmutabilidad

Los registros y mapas no se mutan in-place. `setHours` y `Map.insert` en el planificador producen valores nuevos; el estado de UI se reemplaza con un `AppData` actualizado.

### Composición y transformación

Pipelines `map` / `filter` / `foldl'` / `sortBy` en prioridad, planificador, alertas y estadísticas.

### Separación lógica / efectos

| Puro | Con efectos |
|------|-------------|
| Calcular prioridad, plan, alertas | Servir HTTP/WebSocket (Threepenny) |
| Validar `mkTask` | Leer/escribir JSON |
| `displayedSeconds` (Focus) | `getCurrentTime`, `forkIO` ticker |

**No** se afirma que “toda la aplicación sea puramente funcional”: la UI y el Storage son necesariamente efectivos.

### Errores

- Dominio: `Either ValidationError a` (`Validation`).
- Disco: `Either StorageError a`; fallo de carga **no** borra JSON existentes (`Main`).

## 5. Dependencias principales (`studyplanner.cabal`)

`base`, `aeson`, `bytestring`, `containers`, `directory`, `filepath`, `network`, `text`, `time`, `threepenny-gui`.  
Pruebas: `tasty`, `tasty-hunit`.

## 6. Organización de pruebas (`test/`)

Suite `studyplanner-tests` (`Spec.hs`), sin GUI:

| Spec | Enfoque |
|------|---------|
| `ModelsSpec`, `DomainSpec` | Modelos, JSON, integridad |
| `StorageSpec`, `MigrationSpec`, `PathsSpec` | Persistencia y rutas |
| `PrioritySpec`, `PlannerSpec` | Prioridad y plan |
| `AlertsSpec`, `WorkloadSpec`, `TimeTrackingSpec`, `ReplannerSpec`, `StatisticsSpec` | Motor 2.0 |
| `Stage4bSpec` | Filtros, calendario, foco, subtareas, `mkOpenSession` |

Ejecución: `cabal test`.

## 7. Distribución Windows (resumen)

- Empaquetado: `scripts/package-windows.ps1` → `release/StudyPlanner/` (ignorado por Git).
- Lanzador: `packaging/StudyPlanner.vbs` (sin consola).
- Cierre: `StopStudyPlanner.vbs`.
- Guía: `packaging/README-USUARIO.txt`.

## 8. Referencias internas

- [ALGORITMOS.md](ALGORITMOS.md) — reglas y ejemplos  
- [MODELO_DATOS.md](MODELO_DATOS.md) — entidades y JSON  
- [DIAGRAMAS.md](DIAGRAMAS.md) — Mermaid  
- [MANUAL_USUARIO.md](MANUAL_USUARIO.md) — uso de la UI  
- [PRESENTACION.md](PRESENTACION.md) — guion académico  
