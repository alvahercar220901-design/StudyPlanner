# StudyPlanner

Sistema inteligente de planificación de estudios escrito en **Haskell**, con interfaz gráfica mediante **Threepenny-gui** y persistencia local en **JSON**.

## Problemática que resuelve

Los estudiantes suelen gestionar materias, entregas y tiempos de estudio de forma dispersa (cuadernos, notas, calendarios genéricos), sin una regla clara de **prioridad académica** ni una propuesta de **distribución semanal** de horas. StudyPlanner concentra ese flujo en una aplicación local, sin bases de datos externas ni servicios en la nube.

## Objetivo general

Ayudar a organizar actividades académicas, calcular prioridades de forma automática y generar un plan semanal respetando la disponibilidad diaria del estudiante, demostrando a la vez el paradigma de **programación funcional** en Haskell.

## Estado actual del proyecto

Versión académica **1.0** (paquete Cabal `0.1.0.0`): aplicación funcional de extremo a extremo, con pruebas automatizadas (`cabal test`) y persistencia JSON local. La interfaz se sirve en el navegador mediante un servidor local Threepenny (`http://127.0.0.1:8023`).

Este repositorio **no incluye** los JSON de datos personales del usuario (`data/*.json` está en `.gitignore`); al primer arranque la aplicación crea archivos vacíos o por defecto.

## Funcionalidades existentes

- Dashboard con indicadores, próximas entregas, prioridades destacadas y resumen del plan.
- Gestión de materias (alta, edición, eliminación con validación de dependencias).
- Gestión de actividades (alta, edición, eliminación, marcar como completada).
- Priorización automática por urgencia y dificultad, con explicación textual.
- Planificación semanal según disponibilidad diaria (permite fraccionar actividades entre días).
- Listado de actividades que no pudieron programarse.
- Seguimiento: pendientes, completadas, porcentaje de avance y vencimientos próximos.
- Persistencia local en JSON con escritura atómica.
- Suite de pruebas unitarias (Models, Storage, Priority, Planner, Statistics).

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

- Tipos algebraicos (`Difficulty`, `TaskStatus`, `DayOfWeek`, `PriorityLevel`, …).
- Funciones puras en `Models` y `Logic` (sin I/O).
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
└───────────────────┬─────────────────────────┘
                    │
┌───────────────────▼─────────────────────────┐
│  Models (puro)                              │
│  Subject · Task · Schedule · Validation     │
└───────────────────┬─────────────────────────┘
                    │
┌───────────────────▼─────────────────────────┐
│  Storage (I/O)                              │
│  JsonStorage → data/*.json                  │
└─────────────────────────────────────────────┘
```

## Estructura de carpetas

```
studyplanner/
├── app/Main.hs                 # Arranque: carga JSON + servidor UI
├── src/
│   ├── Models/                 # Tipos y validación pura
│   ├── Logic/                  # Prioridad, planificación, estadísticas
│   ├── Storage/                # Persistencia JSON
│   └── UI/                     # Interfaz Threepenny
├── test/                       # Pruebas (sin GUI)
├── static/css/style.css
├── data/.gitkeep               # Carpeta de datos (JSON locales no versionados)
├── scripts/with-msys.ps1
├── studyplanner.cabal
├── cabal.project
└── README.md
```

### Módulos principales

| Área | Módulos |
|---|---|
| Models | `Validation`, `Subject`, `Task`, `Schedule` |
| Logic | `Priority`, `Planner`, `Statistics` |
| Storage | `JsonStorage` (`AppData`, load/save) |
| UI | `App`, `Layout`, `Widgets`, Dashboard, Subjects, Tasks, Priority, Planner, Progress |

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

Al ejecutar, se usan (y si hace falta se crean) archivos en `data/`:

| Archivo | Contenido |
|---|---|
| `subjects.json` | Materias |
| `tasks.json` | Actividades |
| `availability.json` | Horas por día |

Esos archivos **no se publican** en GitHub para proteger datos locales del usuario.

## Licencia

MIT — ver `LICENSE`.
