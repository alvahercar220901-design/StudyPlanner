{-# LANGUAGE OverloadedStrings #-}

-- | Replanificación determinista de la semana.
--
-- Reutiliza 'Logic.Planner.buildWeeklyPlan' sobre un catálogo ajustado:
-- solo pendientes, con horas __restantes__ = estimado − estudiado efectivo.
--
-- == Reglas
--
-- 1. Nunca modifica actividades completadas (ni las incluye).
-- 2. No asigna más horas que la disponibilidad (garantía del planificador).
-- 3. Si una actividad queda fuera o parcial, se lista con explicación;
--    no se descarta del informe.
-- 4. Si el plan anterior colocaba la actividad en otros días, se explica
--    la reubicación.
-- 5. Evita ruido: si el nuevo plan es idéntico en slots al anterior,
--    'replanMoves' queda vacío.
--
-- == Determinismo
--
-- Misma fecha, disponibilidad, tareas y mapa de horas estudiadas ⇒
-- mismo 'ReplanResult' (el planificador greedy es determinista).
--
-- __Complejidad:__ O(T log T + T·D) como el planificador base.
module Logic.Replanner
  ( ReplanMove (..)
  , UnscheduledInfo (..)
  , ReplanResult (..)
  , remainingEstimatedHours
  , tasksForReplan
  , replanWeek
  , explainUnscheduled
  ) where

import Data.List (find, nub, sort)
import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (Day, diffDays)

import Logic.Planner
  ( buildWeeklyPlan
  , scheduledHoursForTask
  )
import Logic.Priority (assessTask, assessedScore)
import Models.Schedule
  ( DayOfWeek
  , PlannedSlot (..)
  , WeeklyAvailability
  , WeeklyPlan (..)
  )
import Models.Task
  ( Task (..)
  , TaskId
  , pendingTasks
  )

-- | Cambio de ubicación respecto a un plan previo.
data ReplanMove = ReplanMove
  { moveTaskId  :: TaskId
  , moveFrom    :: [DayOfWeek]
  , moveTo      :: [DayOfWeek]
  , moveReason  :: Text
  }
  deriving (Eq, Show)

-- | Actividad que no cupo (total o parcialmente) tras replanificar.
data UnscheduledInfo = UnscheduledInfo
  { unschedTaskId :: TaskId
  , unschedReason :: Text
  }
  deriving (Eq, Show)

-- | Resultado completo de la replanificación.
data ReplanResult = ReplanResult
  { replanPlan         :: WeeklyPlan
  , replanMoves        :: [ReplanMove]
  , replanUnscheduled  :: [UnscheduledInfo]
  , replanAdjustedTasks :: [Task]
    -- ^ Pendientes con horas restantes usadas como entrada.
  }
  deriving (Eq, Show)

-- | Horas restantes a planificar: @max(0, estimado − estudiado)@.
remainingEstimatedHours :: Task -> Double -> Double
remainingEstimatedHours task studiedHours =
  max 0 (taskEstimatedHours task - studiedHours)

-- | Pendientes con horas restantes > 0 (completadas excluidas).
tasksForReplan :: [Task] -> Map TaskId Double -> [Task]
tasksForReplan tasks studied =
  [ t { taskEstimatedHours = remaining }
  | t <- pendingTasks tasks
  , let remaining =
          remainingEstimatedHours t (Map.findWithDefault 0 (taskId t) studied)
  , remaining > 1e-9
  ]

-- | Replanifica la semana.
--
-- [@today@] Referencia de prioridad y explicaciones.
-- [@availability@] Cupo diario.
-- [@tasks@] Catálogo completo.
-- [@studiedHours@] Horas ya estudiadas por actividad (p. ej. desde
--   'Logic.TimeTracking.effectiveStudiedHoursMap').
-- [@mPrevious@] Plan anterior para detectar reubicaciones; 'Nothing'
--   si es la primera planificación.
replanWeek
  :: Day
  -> WeeklyAvailability
  -> [Task]
  -> Map TaskId Double
  -> Maybe WeeklyPlan
  -> ReplanResult
replanWeek today availability tasks studied mPrevious =
  let adjusted = tasksForReplan tasks studied
      -- Incluir completadas en el catálogo pasado al planificador no
      -- cambia nada (filtra pendientes), pero usamos solo adjusted.
      newPlan = buildWeeklyPlan today availability adjusted
      moves = case mPrevious of
        Nothing -> []
        Just old -> detectMoves today adjusted old newPlan
      unsched =
        [ UnscheduledInfo tid (explainUnscheduled today availability adjusted tid newPlan)
        | tid <- planUnscheduled newPlan
        ]
  in ReplanResult
       { replanPlan = newPlan
       , replanMoves = moves
       , replanUnscheduled = unsched
       , replanAdjustedTasks = adjusted
       }

detectMoves :: Day -> [Task] -> WeeklyPlan -> WeeklyPlan -> [ReplanMove]
detectMoves today tasks old new =
  let tids = nub (map slotTaskId (planSlots old) ++ map slotTaskId (planSlots new))
  in concatMap (maybeMove today tasks old new) tids

maybeMove :: Day -> [Task] -> WeeklyPlan -> WeeklyPlan -> TaskId -> [ReplanMove]
maybeMove today tasks old new tid =
  let fromDays = sort (daysOf tid old)
      toDays   = sort (daysOf tid new)
  in if fromDays == toDays || null fromDays
       then []
       else
         [ ReplanMove
             { moveTaskId = tid
             , moveFrom = fromDays
             , moveTo = toDays
             , moveReason = explainMove today tasks tid
             }
         ]

daysOf :: TaskId -> WeeklyPlan -> [DayOfWeek]
daysOf tid plan =
  nub [ slotDay s | s <- planSlots plan, slotTaskId s == tid ]

explainMove :: Day -> [Task] -> TaskId -> Text
explainMove today tasks tid =
  case find ((== tid) . taskId) tasks of
    Nothing ->
      "La actividad se reubico para aprovechar mejor la disponibilidad semanal."
    Just task ->
      let daysLeft = diffDays (taskDueDate task) today
          score = assessedScore (assessTask today task)
      in "Esta actividad se reubico porque no fue completada y su fecha limite "
           <> (if daysLeft < 0
                 then "ya vencio"
                 else "continua vigente (" <> T.pack (show daysLeft) <> " dia(s))")
           <> "; prioridad actual " <> T.pack (show score)
           <> " pts."

-- | Explica por qué una actividad quedó sin programar (o incompleta).
explainUnscheduled
  :: Day -> WeeklyAvailability -> [Task] -> TaskId -> WeeklyPlan -> Text
explainUnscheduled today _availability tasks tid plan =
  case find ((== tid) . taskId) tasks of
    Nothing ->
      "No hay espacios suficientes para programar la actividad restante."
    Just task ->
      let needed = taskEstimatedHours task
          got = scheduledHoursForTask tid plan
          daysLeft = diffDays (taskDueDate task) today
          afterDeadline =
            if daysLeft < 0
              then " Ademas, la fecha limite ya paso; cualquier hueco posterior queda senalado como critico."
              else ""
      in if got <= 1e-9
           then "La actividad \"" <> taskName task
                  <> "\" no pudo programarse porque los espacios disponibles son insuficientes para "
                  <> T.pack (show needed) <> " h restantes."
                  <> afterDeadline
           else "La actividad \"" <> taskName task
                  <> "\" solo pudo cubrir "
                  <> T.pack (show got) <> " de "
                  <> T.pack (show needed)
                  <> " h; el resto no cabe en la disponibilidad semanal."
                  <> afterDeadline
