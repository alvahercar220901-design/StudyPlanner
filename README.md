# StudyPlanner

Sistema inteligente de planificación de estudios escrito en **Haskell**, con interfaz gráfica mediante **Threepenny-gui** y persistencia local en **JSON**.

## Problemática que resuelve

Los estudiantes suelen gestionar materias, entregas y tiempos de estudio de forma dispersa (cuadernos, notas, calendarios genéricos), sin una regla clara de **prioridad académica** ni una propuesta de **distribución semanal** de horas. StudyPlanner concentra ese flujo en una aplicación local, sin bases de datos externas ni servicios en la nube.

## Objetivo general

Ayudar a organizar actividades académicas, calcular prioridades de forma automática y generar un plan semanal respetando la disponibilidad diaria del estudiante, demostrando a la vez el paradigma de **programación funcional** en Haskell.

## Estado actual del proyecto

Línea **StudyPlanner 2.0** (paquete Cabal `0.1.0.0`): aplicación funcional de extremo a extremo, ejecutable Windows con lanzador silencioso, persistencia JSON versionada (esquema 2) y pruebas automatizadas (`cabal test`). La interfaz se sirve en el navegador mediante un servidor local Threepenny (`http://127.0.0.1:8023`).

La **rama `main`** conserva la versión 1.0 estable. El desarrollo 2.0 avanza en `feature/windows-launcher`.

Este repositorio **no incluye** los JSON de datos personales del usuario (`data/*.json` está en `.gitignore`); al primer arranque la aplicación crea archivos vacíos o por defecto y migra el esquema si hace falta.

## Funcionalidades existentes

- Dashboard con indicadores, próximas entregas, prioridades destacadas y resumen del plan.
- Gestión de materias (alta, edición, eliminación con validación de dependencias).
- Gestión de actividades (alta, edición, eliminación, marcar como completada).
- Priorización automática por urgencia y dificultad, con explicación textual.
- Planificación semanal según disponibilidad diaria (permite fraccionar actividades entre días).
- Listado de actividades que no pudieron programarse.
- Seguimiento: pendientes, completadas, porcentaje de avance y vencimientos próximos.
- Persistencia local en JSON con escritura atómica y **versionado de esquema**.
- Modelos 2.0 preparados (sin UI todavía): subtareas, etiquetas, registros de tiempo, sesiones e historial.
- Suite de pruebas unitarias (Models, Domain, Storage, Migration, Priority, Planner, Statistics).

## Tecnologías utilizadas

| Componente | Tecnología |
|---|---|
| Lenguaje | Haskell (probado con GHC 9.10.3) |
| Build | Cabal 3.16+ |
| Interfaz | Threepenny-gui (servidor local + navegador) |
| Presentación | HTML/CSS |
| JSON | Aeson |
| Persistencia | Archivos JSON en `./data` |
| Pruebas | tasty + tasty-hunit |

## Paradigma de programación

El núcleo de negocio está escrito en estilo **funcional**:

- Tipos algebraicos (`Difficulty`, `TaskStatus`, `SessionType`, `HistoryKind`, …).
- Funciones puras en `Models` y `Logic` (sin I/O); validaciones e integridad relacional en `Either`.
- Inmutabilidad (p. ej. `setHours` / `Map.insert` producen valores nuevos).
- Pattern matching, composición, `map` / `filter` / `foldl` / recursividad en el planificador.
- Separación explícita entre lógica pura, almacenamiento e interfaz.

Ejemplo de composición:

```haskell
highPriorityTasks today =
  map assessedTask
    . filter ((== High) . assessedLevel)
    . assessPendingTasks today
```

## Arquitectura

```
┌─────────────────────────────────────────────┐
│  UI (Threepenny)                            │
│  Layout · vistas · widgets · AppEnv/IORef   │
└───────────────────┬─────────────────────────┘
                    │
┌───────────────────▼─────────────────────────┐
│  Logic (puro)                               │
│  Priority · Planner · Statistics            │
│  Alerts · Workload · TimeTracking · Replan  │
└───────────────────┬─────────────────────────┘
                    │
┌───────────────────▼─────────────────────────┐
│  Models (puro)                              │
│  Subject · Task · Tag · Subtask · TimeEntry │
│  StudySession · History · Integrity · …     │
└───────────────────┬─────────────────────────┘
                    │
┌───────────────────▼─────────────────────────┐
│  Storage (I/O)                              │
│  Schema · Migration · JsonStorage → JSON    │
└─────────────────────────────────────────────┘
```

## Estructura de carpetas

```
studyplanner/
├── app/Main.hs                 # Arranque: rutas, migración, servidor UI
├── src/
│   ├── Models/                 # Tipos, validación e integridad pura
│   ├── Logic/                  # Prioridad, planificación, estadísticas
│   ├── Storage/                # Esquema, migración, persistencia JSON
│   └── UI/                     # Interfaz Threepenny
├── packaging/                  # Lanzador Windows (VBS) y guía de usuario
├── scripts/                    # with-msys.ps1, package-windows.ps1
├── test/                       # Pruebas (sin GUI)
├── static/css/style.css
├── data/.gitkeep
├── studyplanner.cabal
└── README.md
```

### Módulos principales

| Área | Módulos |
|---|---|
| Models | `Validation`, `Subject`, `Task`, `Schedule`, `Tag`, `Subtask`, `TimeEntry`, `StudySession`, `History`, `Integrity` |
| Logic | `Priority`, `Planner`, `Statistics`, `Alerts`, `Workload`, `TimeTracking`, `Replanner` |
| Storage | `Schema`, `Migration`, `JsonStorage`, `Paths`, `Runtime` |
| UI | `App`, `Layout`, `Widgets`, Dashboard, Subjects, Tasks, Priority, Planner, Progress, Alerts, Workload, Time, Replan |

## Fórmula de prioridad

```
Urgencia:
  vencida / hoy     -> 50
  1-2 días          -> 40
  3-7 días          -> 30
  8-14 días         -> 20
  > 14 días         -> 10

Prioridad = Urgencia + (Dificultad × 10)

Clasificación:
  80-100  Alta
  50-79   Media
  < 50    Baja
```

Las actividades **completadas** no se priorizan ni se planifican.

## Motor de inteligencia funcional (2.0)

Capa pura (sin I/O ni UI) para apoyo a la decisión. Los mismos datos producen el mismo resultado.

### Alertas (`Logic.Alerts`)

Detecta vencidas, próximas a vencer, prioridad alta, no programadas, tiempo insuficiente y conflictos de carga. Cada alerta incluye tipo, severidad, mensaje explicable e id determinista. No se persisten: se recalculan.

### Carga (`Logic.Workload`)

Separa **estimadas** (pendientes), **planificadas** (slots) y **estudiadas** (mapa opcional). Calcula déficit semanal, días sobrecargados (plan o demanda por fecha límite) y concentración en un solo día.

### Tiempo (`Logic.TimeTracking`)

- Fuente principal de estudio real: `TimeEntry`.
- Sesiones: métricas de ritmo; descansos aparte (`SessionBreak`).
- Anti doble conteo: si hay TimeEntry para una actividad, no se suman también sus sesiones de estudio.

### Replanificación (`Logic.Replanner`)

Reutiliza el planificador greedy sobre horas **restantes** (estimado − estudiado). No toca completadas, no supera disponibilidad, lista y explica lo no programado, y solo reporta movimientos si el plan cambia.

### Productividad (`Logic.Statistics`)

Además del avance 1.0: cumplimiento semanal (`100 * estudio_real / planificado`), sesgo estimado/real, distribución por materia y tendencias de `History`.

## Requisitos de instalación (Windows)

1. **GHC** y **Cabal** (recomendado [GHCup](https://www.haskell.org/ghcup/)).
2. **MSYS2 de GHCup** con `sh` en el `PATH` (necesario para compilar la dependencia `network` de Threepenny):

```powershell
$env:Path = "C:\ghcup\msys64\usr\bin;" + $env:Path
```

   Alternativa: `.\scripts\with-msys.ps1 cabal build all`

3. Navegador web moderno.

Versiones verificadas: **GHC 9.10.3**, **cabal-install 3.16.x**, **threepenny-gui 0.9.4.2**.

## Instrucciones de ejecución

```powershell
cd C:\Users\alvac\Documents\StudyPlanner
$env:Path = "C:\ghcup\msys64\usr\bin;" + $env:Path
cabal build all
cabal run studyplanner
```

Abrir: [http://127.0.0.1:8023](http://127.0.0.1:8023)

Detener: `Ctrl+C` en la terminal.

## Ejecución de pruebas

```powershell
cabal test
```

Las pruebas cubren validación/JSON, prioridades, planificador y estadísticas. **No** requieren GUI.

Documentación Haddock (opcional):

```powershell
cabal haddock
```

## Persistencia

En desarrollo se usa `./data`. En la distribución Windows, los datos viven en `%LOCALAPPDATA%\StudyPlanner\data`.

### Esquema JSON

| Archivo | Esquema | Contenido |
|---|---|---|
| `meta.json` | 2+ | `{ "schemaVersion": 2 }` |
| `subjects.json` | 1+ | Materias |
| `tasks.json` | 1+ | Actividades (`taskTagIds` opcional desde 2) |
| `availability.json` | 1+ | Horas por día |
| `subtasks.json` | 2+ | Subtareas |
| `tags.json` | 2+ | Etiquetas |
| `time_entries.json` | 2+ | Registros de tiempo |
| `sessions.json` | 2+ | Sesiones de estudio/descanso |
| `history.json` | 2+ | Eventos históricos (no duplican el snapshot actual) |

### Migración 1 → 2

1. Sin `meta.json` ⇒ se interpreta como StudyPlanner **1.0** (`schemaVersion = 1`).
2. `migrateDataDir` crea solo los JSON **ausentes** del esquema 2 (arrays vacíos) y escribe `meta.json` con versión 2.
3. **No** sobrescribe `subjects.json` / `tasks.json` / `availability.json` existentes.
4. Es **idempotente**: reejecutarla no duplica ni altera datos ya migrados.
5. Si `schemaVersion` es **mayor** que el soportado por la app, falla sin tocar datos.

#### Cómo añadir la versión N+1

1. Incrementar `currentSchemaVersion` en `Storage.Schema`.
2. Implementar `migrateToVersionN` en `Storage.Migration` y encadenarlo en `migrateDataDir`.
3. Añadir pruebas de migración e idempotencia.
4. Documentar campos nuevos aquí y en Haddock.

### Relaciones de dominio (2.0)

```
Subject 1──* Task
Task    1──* Subtask
Tag     *──* Task          (vía taskTagIds)
Task    1──* TimeEntry
Task    1──* StudySession
Task    0..1──* HistoryEntry (referencia opcional)
```

`History` guarda hechos puntuales (`task_completed`, `time_logged`, …) para estadísticas temporales; no copia el estado completo de materias/actividades.

Esos archivos **no se publican** en GitHub para proteger datos locales del usuario.

## Licencia

MIT — ver `LICENSE`.
