# Presentación académica — StudyPlanner 2.0

Material para defensa o exposición. Contenido verificado contra el repositorio (`feature/windows-launcher`).

---

## 1. Descripción del problema

Los estudiantes gestionan entregas, dificultad y tiempo de forma fragmentada (notas, calendarios genéricos) sin una regla explícita de prioridad académica ni una propuesta de distribución semanal que respete su disponibilidad real.

## 2. Justificación

Se necesita una herramienta **local**, auditable y **determinista**, que demuestre el paradigma funcional en Haskell y ofrezca apoyo a la decisión sin depender de la nube ni de modelos de aprendizaje automático.

## 3. Objetivo general

Desarrollar un sistema de planificación académica en Haskell que priorice actividades, genere planes semanales, registre tiempo de estudio y presente indicadores de avance y productividad, con persistencia JSON y distribución Windows.

## 4. Objetivos específicos

1. Modelar el dominio con ADTs y validación pura.  
2. Implementar prioridad, planificación greedy, alertas, carga y replanificación deterministas.  
3. Exponer la funcionalidad en una UI Threepenny (navegador + servidor local).  
4. Persistir con esquema versionado y escritura atómica.  
5. Cubrir el núcleo con pruebas automatizadas (tasty/HUnit).  
6. Empaquetar un ejecutable Windows con lanzador silencioso.

## 5. Alcance

**Incluye:** materias, actividades (estados pendiente/en progreso/completada), subtareas, etiquetas, calendario, Kanban, plan semanal, alertas, carga, tiempo, concentración, productividad, JSON local, empaquetado Windows.

**No incluye:** multiusuario en red, sincronización en la nube, ML, notificaciones push del SO, aplicación nativa WinUI/WebView2 (la UI es navegador + Threepenny).

## 6. Tecnologías

Haskell (GHC 9.10.3), Cabal, Threepenny-gui, HTML/CSS, Aeson/JSON, tasty + tasty-hunit, scripts PowerShell/VBS para Windows.

## 7. Arquitectura (resumen)

Cuatro capas: **UI** (efectos) → **Logic** (puro) → **Models** (puro) ← **Storage** (I/O). Detalle en [ARQUITECTURA.md](ARQUITECTURA.md).

## 8. Paradigma funcional

- Tipos algebraicos (`TaskStatus`, `Difficulty`, `PriorityLevel`, …).  
- Funciones puras en Logic/Models; composición `map`/`filter`/`foldl'`.  
- Inmutabilidad estructural (mapas y registros nuevos).  
- Errores con `Either`.  
- I/O confinado a Main, Storage y UI.

## 9. Algoritmos inteligentes (deterministas)

Prioridad = urgencia + dificultad×10; planificador greedy con fraccionamiento; alertas derivadas; workload; replan con horas restantes; anti doble conteo TimeEntry/sesiones. Ver [ALGORITMOS.md](ALGORITMOS.md).

## 10. Modelo de datos

Subject, Task, Subtask, Tag, TimeEntry, StudySession, History, WeeklyAvailability; esquema JSON 2 y migración 1→2. Ver [MODELO_DATOS.md](MODELO_DATOS.md).

## 11. Pruebas realizadas

Suite `cabal test`: modelos, dominio, storage, migración, paths, priority, planner, statistics, alerts, workload, time tracking, replanner, Stage4b. En la línea documentada: **126 pruebas** aprobadas (verificar con `cabal test` en la máquina de defensa).

Validación manual adicional: UI en navegador, empaquetado Windows, lanzador VBS, segunda instancia, preservación de `%LOCALAPPDATA%`.

## 12. Resultados

Aplicación usable de extremo a extremo: inteligencia pura reutilizada por varias vistas; distribución Windows independiente de Cabal en tiempo de uso; datos de usuario separados del código.

## 13. Limitaciones

- UI no es ventana nativa (navegador).  
- Planificador greedy (no optimalidad global garantizada).  
- Una instancia local por usuario/máquina (lock + puerto).  
- Historial de eventos es conteo por tipo, no dashboard temporal completo.  
- Modo concentración simplifica el panel pero el sidebar sigue visible.

## 14. Mejoras futuras (propuestas, no implementadas)

Ocultar navegación en foco; DnD Kanban; exportación PDF/ICS; recordatorios del sistema; más métricas históricas; empaquetador MSI/instalador firmado.

---

## Guion de demostración (≈ 10 minutos)

| Min | Acción |
|-----|--------|
| 0:00–0:45 | Presentar problema y que **no** es ML; abrir StudyPlanner (VBS o `cabal run`). |
| 0:45–1:30 | **Dashboard**: indicadores y alertas recientes. |
| 1:30–2:30 | **Materias** + **Actividades**: alta rápida; subtarea y etiqueta. |
| 2:30–3:30 | **Priorizacion**: mostrar score y explicación. |
| 3:30–4:30 | **Plan semanal**: slots y no programadas; comentar greedy. |
| 4:30–5:15 | **Calendario** mes → semana (sobrecarga) → día. |
| 5:15–6:00 | **Kanban**: mover a En progreso con botones. |
| 6:00–6:45 | **Alertas** + **Carga**: severidad y déficit. |
| 6:45–7:45 | **Concentracion**: iniciar, pausar, mostrar reloj; opcional finalizar. |
| 7:45–8:30 | **Tiempo** / **Productividad**: TimeEntry y vacío o gráficas. |
| 8:30–9:15 | **Replanificar**: horas restantes. |
| 9:15–10:00 | Datos en LOCALAPPDATA / `./data`; pruebas `cabal test`; cierre. |

Ajustar tiempos si alguna sección no tiene datos de demo: crear 1–2 actividades con fechas cercanas antes de empezar.

---

## Preguntas frecuentes del evaluador (con respuestas reales)

**¿Por qué Haskell?**  
Para modelar el dominio con ADTs, mantener la lógica de decisión pura y comprobable, y separar claramente efectos (UI/disco).

**¿Es inteligencia artificial?**  
En el sentido de apoyo automatizado a la decisión, sí; en el sentido de ML, **no**. Son algoritmos y reglas fijas.

**¿Cómo se calcula la prioridad?**  
`Urgencia(fecha) + dificultad×10`, con tramos de urgencia 50/40/30/20/10 y umbrales 80/50 para alta/media/baja (`Logic.Priority`).

**¿El plan es óptimo?**  
No se garantiza optimalidad global: es **greedy** por prioridad con fraccionamiento diario (`Logic.Planner`).

**¿Dónde viven los datos?**  
Desarrollo: `./data`. Windows empaquetado: `%LOCALAPPDATA%\StudyPlanner\data`.

**¿Qué pasa si falla la carga JSON?**  
El arranque aborta **sin** sobrescribir archivos existentes (`Main`).

**¿Cómo evitan contar el tiempo dos veces?**  
`effectiveStudiedMinutesForTask`: TimeEntry tiene prioridad; si no hay, sesiones de estudio (`Logic.TimeTracking`).

**¿Threepenny es una app de escritorio nativa?**  
No: servidor local + navegador. El VBS oculta la consola y abre el browser.

**¿Cuántas pruebas hay?**  
Ejecutar `cabal test`. En la validación de documentación reciente: 126 casos en la suite unitaria.

**¿Cómo se versiona el esquema?**  
`meta.json` + `Storage.Migration` 1→2 idempotente; no pisa subjects/tasks/availability.

**¿Qué demuestra el paradigma funcional en la UI?**  
La UI es efectiva, pero **delega** en funciones puras; el estado se transforma con `AppData -> AppData` antes de persistir.
