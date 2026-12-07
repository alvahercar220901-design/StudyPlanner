# Algoritmos e inteligencia determinista de StudyPlanner 2.0

StudyPlanner **no** usa aprendizaje automático, redes neuronales ni modelos estadísticos entrenados. Toda la “inteligencia” son **reglas y algoritmos deterministas** implementados como funciones puras en `src/Logic/`.

Misma entrada ⇒ mismo resultado (salvo la fecha de referencia `today` / reloj UTC en el temporizador).

---

## 1. Priorización (`Logic.Priority`)

### Problema
Ordenar y clasificar actividades pendientes según urgencia de entrega y dificultad.

### Entrada
- `Day` de referencia (`today`).
- `Task` (o lista); solo pendientes vía `pendingTasks` (= no `Completed`, incluye `InProgress`).

### Reglas
```
Urgencia(días hasta entrega):
  ≤ 0 (vencida o hoy)  → 50
  1–2                 → 40
  3–7                 → 30
  8–14                → 20
  > 14                → 10

DificultadPts = difficultyToInt(taskDifficulty) × 10   -- 10…50
Prioridad     = Urgencia + DificultadPts

Clasificación:
  ≥ 80  High
  ≥ 50  Medium
  < 50  Low
```

`explainPriority` genera un texto legible con esos componentes.  
`sortByPriorityDesc` ordena por puntuación descendente.  
`highPriorityTasks` = pendientes con nivel `High`.

### Salida
`PriorityAssessment` (tarea, urgencia, puntos de dificultad, score, nivel, razón).

### Ejemplo
Hoy = 2026-12-07, actividad dificultad 4, entrega 2026-12-08 (1 día):

- Urgencia 40 + dificultad 40 = **80** → **Alta**.

### Distinción ML
No hay pesos aprendidos: la tabla de urgencia está fijada en código.

---

## 2. Planificación semanal (`Logic.Planner`)

### Problema
Asignar horas estimadas de pendientes a los días de la semana sin superar la disponibilidad.

### Entrada
- `today`, `WeeklyAvailability`, lista de `Task`.

### Procedimiento (greedy)
1. Evaluar pendientes y ordenar por prioridad descendente.
2. Copiar disponibilidad a un `Map DayOfWeek Double` de horas restantes (inmutable por actualización).
3. Para cada actividad, recorrer lunes→domingo y asignar `min(horasQueFaltan, libresDelDía)` → permite **fraccionar** entre días.
4. Si tras la semana aún faltan horas (> ε), el `TaskId` entra en `planUnscheduled`.

### Salida
`WeeklyPlan { planSlots, planUnscheduled }`.

### Ejemplo
Disponibilidad 2 h/día L–V; dos pendientes de 3 h y 2 h (mayor prioridad primero): la de 3 h puede ocupar 2 h el lunes + 1 h el martes; la otra usa el resto.

### Complejidad
O(T log T + T·D) con T tareas y D = 7 días (ordenación + recorrido).

---

## 3. Distribución de disponibilidad (`Models.Schedule` + Planner)

### Problema
Representar cupos diarios y consumirlos al planificar.

### Datos
`WeeklyAvailability` (mapa día → horas ≥ 0). `hoursFor` / `setHours` (este último devuelve una **nueva** disponibilidad).

### Uso
El planificador nunca muta la disponibilidad original: trabaja sobre una copia en `Map`. `totalScheduledHours` suma slots; `scheduledHoursForTask` agrega por actividad.

---

## 4. Alertas (`Logic.Alerts`)

### Problema
Avisar riesgos sin persistir un buzón: las alertas se **recalculan**.

### Entrada
`today`, ventana “próximo” (p. ej. 3 días en dashboard), disponibilidad, tareas, plan opcional.

### Tipos (`AlertType`)
| Tipo | Severidad típica | Condición |
|------|------------------|-----------|
| `AlertOverdue` | Critical | Pendiente con entrega &lt; today |
| `AlertDueSoon` | Warning | Pendiente con 0…n días restantes |
| `AlertHighPriority` | Warning | Nivel High |
| `AlertUnscheduled` | Warning | ID en `planUnscheduled` |
| `AlertInsufficientTime` | Critical | Estimación &gt; cupo semanal o no cupo residual |
| `AlertPlanConflict` | Warning | Día con déficit de carga (`Workload`) |

IDs deterministas (`overdue-<taskId>`, etc.). Orden: severidad, tipo, taskId.

### Salida
Lista de `Alert` con mensaje explicable.

---

## 5. Carga académica (`Logic.Workload`)

### Problema
Separar tres magnitudes que no deben confundirse:

1. **Estimadas** — suma de `taskEstimatedHours` de pendientes.  
2. **Planificadas** — horas en slots del `WeeklyPlan`.  
3. **Estudiadas** — mapa opcional actividad→horas (resta del pendiente en `analyzeWorkloadWithStudied`).

### Reglas
- Déficit diario = max(0, max(planificado, demanda por vencimiento en la semana) − disponible).
- Déficit semanal = max(0, pendientes estimadas − disponibilidad total).
- Concentración = horas del día pico / total planificado (0 si no hay plan).

### Salida
`WorkloadReport` (totales, `DayLoad`, cargas por materia, concentración).

---

## 6. Replanificación (`Logic.Replanner`)

### Problema
Regenerar el plan cuando ya hay tiempo estudiado o cambió el contexto.

### Entrada
`today`, disponibilidad, tareas, mapa de horas estudiadas, plan previo opcional.

### Reglas
1. Solo pendientes; horas de entrada = `max(0, estimado − estudiado)`.
2. Reutiliza `buildWeeklyPlan` (mismas garantías de cupo).
3. Explica no programadas; reporta `ReplanMove` solo si los slots **cambian** respecto al plan previo (evita ruido).
4. No modifica actividades completadas.

### Salida
`ReplanResult` (nuevo plan, movimientos, no programadas, tareas ajustadas).

---

## 7. Seguimiento de tiempo (`Logic.TimeTracking`)

### Problema
Medir estudio real sin contar dos veces la misma dedicación.

### Fuentes
- **Principal:** `TimeEntry` (minutos por fecha/actividad).
- **Sesiones:** `StudySession` completadas de tipo estudio (ritmo/descansos).

### Anti doble conteo
`effectiveStudiedMinutesForTask`:

- Si la actividad tiene TimeEntry con minutos &gt; 0 → usa solo TimeEntry.
- Si no → usa minutos de sesiones de estudio completadas.
- **Nunca** suma ambas fuentes a la vez.

También: agregados por materia, periodo, estimado vs real, estadísticas de sesión.

---

## 8. Estadísticas de productividad (`Logic.Statistics`)

### Problema
Resumir avance y productividad 2.0.

### Métricas
- Avance: completadas / total × 100 (lista vacía ⇒ 0).
- Conteos de prioridad sobre pendientes.
- Cumplimiento semanal: `100 * horas_TimeEntry_[today-6,today] / horas_planificadas`, acotado a [0,100]; si plan = 0 ⇒ **0** (no se inventa 100 %).
- Sesgo estimado/real: media de (actual − estimado) solo en tareas con tiempo registrado.
- Distribución por materia (minutos efectivos).
- Tendencias: conteo por `HistoryKind` (no serie temporal inventada).

La UI de Productividad muestra vacío explícito si no hay datos (no interpreta ausencia como logro).

---

## 9. Calendario y filtros (`Logic.Calendar`, `Logic.TaskFilter`)

- `calendarMonth`: rejilla lunes–domingo del mes.
- `dayMarks`: conteo de entregas del día, due soon, overdue, sobrecarga (vía Workload/Alerts).
- `applyTaskFilter`: materia, nivel de prioridad (`assessTask`), estado, etiqueta.

---

## 10. Temporizador de concentración (`Logic.Focus` + UI)

### Problema
Medir sesión pese a suspensión de pestaña o retrasos del navegador.

### Regla
Segundos = acumulado + `floor(diffUTCTime now segmentStart)` mientras corre. Pausar congela el tramo en acumulado. La UI usa `getCurrentTime` y un ticker; el **cálculo** es por reloj de pared, no por “ticks de fe”.

Al finalizar (estudio): sesión `SessionCompleted` + `TimeEntry` (anti doble conteo efectivo) + historial `session_finished` cuando aplica.

---

## Tabla resumen: determinismo vs ML

| Componente | Determinista | ML / entrenamiento |
|------------|--------------|--------------------|
| Prioridad | Sí | No |
| Planner / Replan | Sí (greedy) | No |
| Alertas / Workload | Sí | No |
| TimeTracking / Statistics | Sí | No |
| Focus (tiempo) | Reloj UTC | No |
