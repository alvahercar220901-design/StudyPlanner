# StudyPlanner 2.0

Sistema inteligente de **planificación académica** escrito en **Haskell**, con interfaz vía **Threepenny-gui** (servidor local + navegador) y persistencia **JSON** versionada.

La “inteligencia” del sistema es **determinista** (reglas y algoritmos funcionales). **No** utiliza aprendizaje automático.

## Descripción

StudyPlanner ayuda a registrar materias y actividades, calcular prioridades, generar un plan semanal según la disponibilidad, detectar alertas de carga y plazos, registrar tiempo de estudio, realizar sesiones de concentración y consultar indicadores de productividad — todo en una aplicación **local**, sin base de datos externa ni nube.

## Características

- Dashboard con indicadores, alertas recientes, próximas entregas y prioridades.
- Materias y actividades (estados: pendiente, en progreso, completada).
- Subtareas y etiquetas con color.
- Priorización automática (urgencia + dificultad) con explicación textual.
- Plan semanal greedy con fraccionamiento entre días.
- Calendario (mes / semana / día) con filtros.
- Tablero Kanban con cambio de estado persistente.
- Alertas, carga académica y replanificación.
- Registro de tiempo (`TimeEntry`) y centro de concentración (`StudySession`).
- Productividad visual (sin inventar datos).
- Persistencia JSON atómica, esquema 2 y migración 1→2.
- Distribución Windows con lanzador silencioso (VBS).
- Pruebas automatizadas con tasty / HUnit.

## Tecnologías

| Área | Tecnología |
|------|------------|
| Lenguaje | Haskell (GHC 9.10.3 verificado) |
| Build | Cabal 3.x |
| UI | Threepenny-gui + HTML/CSS |
| JSON | Aeson |
| Pruebas | tasty, tasty-hunit |

## Arquitectura resumida

```
UI (Threepenny, I/O) → Logic (puro) → Models (puro)
         ↓
   Storage (I/O JSON) → disco / %LOCALAPPDATA%
```

Documentación detallada:

| Documento | Contenido |
|-----------|-----------|
| [docs/ARQUITECTURA.md](docs/ARQUITECTURA.md) | Capas, FP, dependencias, pruebas |
| [docs/ALGORITMOS.md](docs/ALGORITMOS.md) | Prioridad, plan, alertas, replan, tiempo |
| [docs/MODELO_DATOS.md](docs/MODELO_DATOS.md) | Entidades, integridad, JSON, migración |
| [docs/DIAGRAMAS.md](docs/DIAGRAMAS.md) | Diagramas Mermaid |
| [docs/MANUAL_USUARIO.md](docs/MANUAL_USUARIO.md) | Uso de cada sección de la UI |
| [docs/PRESENTACION.md](docs/PRESENTACION.md) | Guion académico y preguntas frecuentes |
| [docs/DEFENSA_TECNICA.md](docs/DEFENSA_TECNICA.md) | Defensa: FP, decisiones, 25 Q&A |
| [docs/AUDITORIA_FINAL.md](docs/AUDITORIA_FINAL.md) | Auditoría de calidad y hallazgos |
| [packaging/README-USUARIO.txt](packaging/README-USUARIO.txt) | Guía corta Windows |

## Paradigma funcional

- ADTs (`Difficulty`, `TaskStatus`, `PriorityLevel`, …).
- Funciones puras en `Models` y `Logic` (sin I/O).
- Inmutabilidad; composición `map` / `filter` / `foldl'`.
- Validación e integridad con `Either`.
- Efectos (UI, disco, red local) separados del núcleo.

Ejemplo:

```haskell
highPriorityTasks today =
  map assessedTask
    . filter ((== High) . assessedLevel)
    . assessPendingTasks today
```

## Fórmula de prioridad

```
Urgencia: ≤0→50 · 1–2→40 · 3–7→30 · 8–14→20 · >14→10
Prioridad = Urgencia + (Dificultad × 10)
Alta ≥80 · Media ≥50 · Baja <50
```

Las actividades **completadas** no se priorizan ni se planifican.

## Estado del repositorio

- Paquete Cabal `0.1.0.0`.
- Desarrollo 2.0 en la rama `feature/windows-launcher`.
- La rama `main` puede conservar la línea 1.0 estable.
- `data/*.json` está en `.gitignore` (no se publican datos personales).
- `release/` está en `.gitignore` (se regenera con el script de empaquetado).

## Requisitos de desarrollo (Windows)

1. **GHC** y **Cabal** ([GHCup](https://www.haskell.org/ghcup/)).
2. **MSYS** de GHCup con `sh` en el `PATH` (dependencia `network` / Threepenny):

```powershell
$env:Path = "C:\ghcup\bin;C:\ghcup\msys64\usr\bin;" + $env:Path
```

   Alternativa: `.\scripts\with-msys.ps1 cabal build all`

3. Navegador web moderno.

Versiones verificadas: **GHC 9.10.3**, **cabal-install 3.16.x**, **threepenny-gui 0.9.4.x**.

## Instalación y ejecución (desarrollo)

```powershell
cd C:\Users\alvac\Documents\StudyPlanner
$env:Path = "C:\ghcup\bin;C:\ghcup\msys64\usr\bin;" + $env:Path
cabal build all
cabal run studyplanner
```

Abrir la URL impresa (por defecto [http://127.0.0.1:8023](http://127.0.0.1:8023)).  
Detener: `Ctrl+C` en la terminal.

Puerto alternativo: variable de entorno `STUDYPLANNER_PORT`.  
Directorio de datos alternativo: `STUDYPLANNER_DATA`.

## Pruebas

```powershell
cabal test
```

Cubren modelos, migración, prioridad, planificador, alertas, carga, tiempo, replan, estadísticas y utilidades 4B. **No** requieren GUI.

Haddock (opcional):

```powershell
cabal haddock
```

## Distribución Windows

```powershell
.\scripts\package-windows.ps1
```

Salida: `release\StudyPlanner\` (ejecutable, `static\`, lanzadores VBS, README).

Inicio: doble clic en `StudyPlanner.vbs`.  
Cierre: `StopStudyPlanner.vbs`.  
Detalle: [packaging/README-USUARIO.txt](packaging/README-USUARIO.txt).

## Ubicación de datos

| Modo | Ruta |
|------|------|
| Desarrollo (`cabal run`) | `./data` |
| Distribución Windows | `%LOCALAPPDATA%\StudyPlanner\data` |

Runtime (puerto/lock): `%LOCALAPPDATA%\StudyPlanner\runtime`.

### Esquema JSON (v2)

| Archivo | Contenido |
|---------|-----------|
| `meta.json` | `{ "schemaVersion": 2 }` |
| `subjects.json` | Materias |
| `tasks.json` | Actividades (`taskTagIds` opcional) |
| `availability.json` | Horas por día |
| `subtasks.json` / `tags.json` | Subtareas / etiquetas |
| `time_entries.json` / `sessions.json` | Tiempo / sesiones |
| `history.json` | Eventos históricos |

Migración 1→2: crea solo archivos ausentes; **no** sobrescribe subjects/tasks/availability; es idempotente.

## Licencia

MIT — ver `LICENSE`.
