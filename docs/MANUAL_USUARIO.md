# Manual de usuario — StudyPlanner 2.0

Guía práctica basada en las etiquetas reales de la interfaz (`UI.Layout` y vistas). La interfaz se abre en el **navegador**; el programa corre como servidor local.

## Inicio y cierre (Windows)

### Distribución (`release\StudyPlanner`)

1. Doble clic en **StudyPlanner.vbs** (sin terminal).
2. Se abre el navegador en `http://127.0.0.1:<puerto>` (preferido 8023).
3. Para detener: doble clic en **StopStudyPlanner.vbs**.
4. Acceso directo opcional: ejecutar **CreateDesktopShortcut.ps1** en esa carpeta.

### Desarrollo

```powershell
cabal run studyplanner
```

Abrir la URL que imprime la consola. Detener con `Ctrl+C`.

### Dónde se guardan los datos

| Modo | Carpeta |
|------|---------|
| Desarrollo | `./data` del repositorio |
| Distribución Windows | `%LOCALAPPDATA%\StudyPlanner\data` |

No borres esa carpeta si quieres conservar materias y actividades.

---

## Navegación

Barra lateral en tres grupos:

| Grupo | Opciones |
|-------|----------|
| Organizar | Dashboard, Materias, Actividades, Calendario, Kanban, Priorizacion, Plan semanal |
| Inteligencia | Alertas, Carga, Tiempo, Replanificar |
| Avance | Seguimiento, Concentracion, Productividad |

---

## Dashboard

Resumen: tarjetas de materias, pendientes, completadas, prioridad alta, avance %, horas planificadas, alertas críticas, cumplimiento %; barra de progreso; paneles de alertas recientes, próximas entregas, top prioridades y resumen semanal.

Úsalo al abrir la aplicación para ver el estado global.

---

## Materias

1. Entra en **Materias**.
2. Completa el formulario (nombre y descripción opcional).
3. Usa **Registrar** / guardar cambios según los botones de la vista.
4. Edita o elimina desde el listado (la eliminación respeta validaciones de dependencia si aplica en la UI).

Sin materias no podrás asociar actividades.

---

## Actividades

1. **Actividades** → nombre, descripción, materia, fecha de entrega, dificultad 1–5, horas estimadas, estado (`Pendiente` / `En progreso` / `Completada`).
2. **Registrar** o **Guardar cambios** / **Limpiar**.
3. En el listado: **Editar**, **Completar**, **Eliminar**.
4. Con una actividad en edición: panel **Subtareas y etiquetas**:
   - Añadir, completar/reabrir, renombrar y eliminar subtareas; se muestra el % de avance.
   - Asignar etiquetas existentes, crear nuevas (nombre + color), quitar etiquetas (chips de color).

---

## Calendario

1. **Calendario** → modos **Mes**, **Semana**, **Dia**; flechas y **Hoy**.
2. Filtros: materia, prioridad, estado, etiqueta → **Aplicar filtros**.
3. **Mes:** celdas ligeras con puntos (actividad, entrega próxima, vencida, sobrecarga). Clic → detalle; **Abrir vista diaria**.
4. **Semana:** por día, disponibilidad vs demanda de entrega, prioridades y **Ver dia**; listado de no programadas.
5. **Dia:** detalle de actividades, subtareas y tiempo registrado.

---

## Kanban

Tres columnas: **Pendientes**, **En progreso**, **Completadas**.

Cada tarjeta muestra nombre, materia, entrega, dificultad, horas, progreso de subtareas y etiquetas.

Botones: **→ Pendiente**, **→ Progreso**, **→ Completada** (los cambios se guardan). No hay arrastrar y soltar obligatorio; los botones son el control oficial.

---

## Priorizacion

Lista de pendientes con puntuación, nivel (alta/media/baja) y explicación generada por la fórmula de urgencia + dificultad. Solo lectura de análisis (no edita el estado aquí).

---

## Plan semanal

Muestra el plan generado a partir de disponibilidad y prioridades: bloques por día y actividades que **no pudieron programarse** por falta de cupo. La disponibilidad se gestiona en esta área según los controles de la vista (horas por día).

---

## Alertas

Listado recalculado: vencidas, próximas, prioridad alta, no programadas, tiempo insuficiente, conflictos de carga. Cada tarjeta indica severidad y mensaje. No es un buzón persistente: cambia al actualizar datos.

---

## Carga

Informe de horas pendientes estimadas, planificadas, disponibles, déficit, días sobrecargados y carga por materia. Sirve para ver si la semana está saturada.

---

## Tiempo

Registro manual de **TimeEntry** (actividad, fecha, minutos, nota opcional) con botón **Registrar tiempo**. Muestra resúmenes de periodo, sesiones y comparación estimado/real según datos existentes.

---

## Replanificar

Genera un nuevo plan usando horas **restantes** (estimado − estudiado). Muestra movimientos respecto al plan previo (si cambian) y lo no programado con explicación. No altera actividades completadas.

---

## Seguimiento

Pendientes, completadas, avance %, alta prioridad, vencen en 3 días; listados y medidor de avance global.

---

## Concentracion

1. Elige actividad, tipo (**Estudio** / **Descanso**), meta en minutos (0 = libre).
2. **Iniciar sesion** → modo simplificado: nombre, reloj grande, progreso, **Pausar** / **Reanudar**, **Finalizar**, **Cancelar**.
3. Al finalizar un estudio con duración suficiente se guardan sesión y registro de tiempo (sin doble conteo efectivo).
4. **Sesiones anteriores** lista sesiones completadas recientes.

El tiempo se calcula con reloj de pared (UTC), no solo con el refresco de pantalla.

---

## Productividad

Gráficas y tablas de estudio por día (TimeEntry), distribución por materia, estimado vs real, cumplimiento semanal, duración media de sesión e historial de eventos. Si no hay datos, muestra estado vacío (no inventa productividad cero como logro).

---

## Consejos

1. Crea materias antes que actividades.  
2. Ajusta disponibilidad realista antes de confiar en el plan.  
3. Usa Kanban o el estado de Actividades de forma coherente.  
4. Combina Tiempo (manual) y Concentracion (cronómetro) sin miedo: el motor evita sumar ambas fuentes a la vez por actividad.  
5. Al actualizar el `.exe`, no borres `%LOCALAPPDATA%\StudyPlanner\data`.
