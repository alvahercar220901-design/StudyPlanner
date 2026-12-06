-- | Algoritmo puro de planificación semanal.
--
-- Distribuye actividades pendientes según prioridad y disponibilidad
-- diaria. No realiza I/O: dado el mismo @today@, disponibilidad y
-- lista de tareas, el resultado es determinista.
--
-- __Idea del algoritmo (greedy por prioridad):__
--
-- 1. Filtrar pendientes y ordenarlas por puntuación descendente
--    ('Logic.Priority').
-- 2. Mantener un mapa de __horas restantes__ por día (copia de la
--    disponibilidad; se actualiza de forma inmutable).
-- 3. Para cada actividad, recorrer lunes→domingo e ir colocando
--    @min(horasQueFaltan, horasLibresDelDía)@ — así se permite
--    __fraccionar__ una actividad entre varios días.
-- 4. Si tras recorrer la semana aún faltan horas, el ID entra en
--    'planUnscheduled'.
--
-- __Conceptos FP:__ 'foldl'' sobre evaluaciones, recursividad en
-- 'allocateAcrossWeek', inmutabilidad del mapa de horas libres.
module Logic.Planner
  ( buildWeeklyPlan
  , remainingHoursByDay
  , totalScheduledHours
  , scheduledHoursForTask
  ) where

import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import Data.Time (Day)

import Logic.Priority
  ( PriorityAssessment (..)
  , assessPendingTasks
  , sortByPriorityDesc
  )
import Models.Schedule
  ( DayOfWeek (..)
  , PlannedSlot (..)
  , WeeklyAvailability
  , WeeklyPlan (..)
  , hoursFor
  )
import Models.Task (Task (..), TaskId)

-- | Genera un plan semanal.
--
-- [@today@] Fecha de referencia para calcular prioridades.
-- [@availability@] Horas libres por día (no se muta; se copia a un mapa).
-- [@tasks@] Catálogo completo; solo se programan pendientes.
--
-- __Resultado:__ 'WeeklyPlan' con bloques y lista de no programadas.
buildWeeklyPlan :: Day -> WeeklyAvailability -> [Task] -> WeeklyPlan
buildWeeklyPlan today availability tasks =
  let ranked = sortByPriorityDesc (assessPendingTasks today tasks)
      -- Copia inicial de la disponibilidad: cada inserción posterior
      -- produce un Map nuevo (inmutabilidad estructural).
      initialRemain = Map.fromList
        [ (d, hoursFor d availability) | d <- [minBound .. maxBound] ]
      -- Acumulamos slots/unscheduled en orden inverso (eficiente en cabeza)
      -- y al final hacemos 'reverse' para presentar lunes→… y orden de alta.
      (slots, unscheduled, _) = foldl' placeTask ([], [], initialRemain) ranked
  in WeeklyPlan
       { planSlots       = reverse slots
       , planUnscheduled = reverse unscheduled
       }

-- | Estado interno del pliegue: slots, IDs sin cupo, horas libres por día.
type PlanState =
  ( [PlannedSlot]
  , [TaskId]
  , Map DayOfWeek Double
  )

-- | Intenta colocar una actividad (ya priorizada) en el estado actual.
--
-- Si 'allocateAcrossWeek' deja un remanente > 'epsilon', el ID se marca
-- como no programado (parcial o totalmente).
placeTask :: PlanState -> PriorityAssessment -> PlanState
placeTask (slots, unscheduled, remain) assessment =
  let task = assessedTask assessment
      tid = taskId task
      needed = taskEstimatedHours task
      (newSlots, stillNeeded, newRemain) =
        allocateAcrossWeek tid needed remain [minBound .. maxBound]
      slots' = newSlots ++ slots
  in if stillNeeded > epsilon
       then (slots', tid : unscheduled, newRemain)
       else (slots', unscheduled, newRemain)

-- | Tolerancia para comparar horas en punto flotante.
epsilon :: Double
epsilon = 1e-9

-- | Recorre los días en orden e intenta colocar las horas restantes.
--
-- __Recursividad:__
--
-- * Lista vacía de días → no hay más huecos; se devuelve lo que aún falta.
-- * @needed ≈ 0@ → actividad cubierta; se corta la recursión.
-- * Día sin cupo → se salta.
-- * En otro caso se reserva @used = min needed free@, se actualiza el
--   mapa (@Map.insert@ → nuevo mapa) y se continúa con el resto de días.
--
-- __Garantías:__ nunca asigna más que @needed@ ni más que @free@.
allocateAcrossWeek
  :: TaskId
  -> Double                     -- ^ Horas que aún faltan por asignar.
  -> Map DayOfWeek Double       -- ^ Horas libres restantes por día.
  -> [DayOfWeek]                -- ^ Días por recorrer (normalmente L–D).
  -> ([PlannedSlot], Double, Map DayOfWeek Double)
allocateAcrossWeek _tid needed remain [] = ([], needed, remain)
allocateAcrossWeek tid needed remain (day:days)
  | needed <= epsilon = ([], 0, remain)
  | otherwise =
      let free = Map.findWithDefault 0 day remain
      in if free <= epsilon
           then allocateAcrossWeek tid needed remain days
           else
             let used = min needed free
                 slot = PlannedSlot day tid used
                 remain' = Map.insert day (free - used) remain
                 needed' = needed - used
                 (restSlots, left, remain'') =
                   allocateAcrossWeek tid needed' remain' days
             in (slot : restSlots, left, remain'')

-- | Horas aún libres por día tras aplicar un plan.
--
-- Parte de la disponibilidad original y resta cada 'slotHours'.
remainingHoursByDay :: WeeklyAvailability -> WeeklyPlan -> Map DayOfWeek Double
remainingHoursByDay availability plan =
  let initial = Map.fromList
        [ (d, hoursFor d availability) | d <- [minBound .. maxBound] ]
      used = foldl' addUse initial (planSlots plan)
  in used
  where
    addUse m slot =
      Map.adjust (\h -> h - slotHours slot) (slotDay slot) m

-- | Suma de horas de todos los bloques del plan.
totalScheduledHours :: WeeklyPlan -> Double
totalScheduledHours plan = sum (map slotHours (planSlots plan))

-- | Horas programadas para una actividad concreta (suma de sus bloques).
scheduledHoursForTask :: TaskId -> WeeklyPlan -> Double
scheduledHoursForTask tid plan =
  sum [ slotHours s | s <- planSlots plan, slotTaskId s == tid ]
