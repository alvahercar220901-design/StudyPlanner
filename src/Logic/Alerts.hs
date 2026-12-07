{-# LANGUAGE OverloadedStrings #-}

-- | Sistema puro de alertas académicas.
--
-- Genera avisos __derivados__ del estado actual. No los persiste.
--
-- __Complejidad:__ O(T + S) sobre tareas y slots.
module Logic.Alerts
  ( AlertId (..)
  , AlertType (..)
  , AlertSeverity (..)
  , Alert (..)
  , generateAlerts
  , overdueTasks
  , dueSoonTasks
  ) where

import Data.List (sortBy)
import Data.Ord (comparing)
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (Day, diffDays)

import Logic.Planner (buildWeeklyPlan, scheduledHoursForTask)
import Logic.Priority
  ( PriorityAssessment (..)
  , assessPendingTasks
  , highPriorityTasks
  )
import Logic.Workload
  ( DayLoad (..)
  , analyzeWorkload
  , overloadedDays
  )
import Models.Schedule
  ( DayOfWeek
  , WeeklyAvailability
  , WeeklyPlan (..)
  , dayToText
  , hoursFor
  )
import Models.Task
  ( Task (..)
  , TaskId (..)
  , pendingTasks
  , unTaskId
  )

newtype AlertId = AlertId
  { unAlertId :: Text
  }
  deriving (Eq, Ord, Show)

data AlertType
  = AlertOverdue
  | AlertDueSoon
  | AlertHighPriority
  | AlertUnscheduled
  | AlertInsufficientTime
  | AlertPlanConflict
  deriving (Eq, Ord, Show)

data AlertSeverity
  = AlertCritical
  | AlertWarning
  | AlertInfo
  deriving (Eq, Ord, Show)

data Alert = Alert
  { alertId       :: AlertId
  , alertType     :: AlertType
  , alertSeverity :: AlertSeverity
  , alertTaskId   :: Maybe TaskId
  , alertMessage  :: Text
  , alertRefDay   :: Day
  }
  deriving (Eq, Show)

overdueTasks :: Day -> [Task] -> [Task]
overdueTasks today =
  filter (\t -> diffDays (taskDueDate t) today < 0) . pendingTasks

dueSoonTasks :: Day -> Integer -> [Task] -> [Task]
dueSoonTasks today n =
  filter (\t ->
    let d = diffDays (taskDueDate t) today
    in d >= 0 && d <= n) . pendingTasks

-- | Genera alertas deterministas a partir del estado actual.
generateAlerts
  :: Day
  -> Integer
  -> WeeklyAvailability
  -> [Task]
  -> Maybe WeeklyPlan
  -> [Alert]
generateAlerts today dueSoonWindow availability tasks mPlan =
  let plan = maybe (buildWeeklyPlan today availability tasks) id mPlan
      workload = analyzeWorkload today availability plan tasks []
      overdue = map (mkOverdue today) (overdueTasks today tasks)
      soon = map (mkDueSoon today) (dueSoonTasks today dueSoonWindow tasks)
      -- Evitar duplicar overdue en high si ya es crítica de vencimiento:
      -- la alerta high se emite igual (regla distinta: prioridad).
      high = map (mkHigh today) (highPriorityTasks today tasks)
      unsched = map (mkUnscheduled today tasks) (planUnscheduled plan)
      insuff =
        [ mkInsufficient today availability plan t
        | t <- pendingTasks tasks
        , needsInsufficient availability plan t
        ]
      conflicts = map (mkConflict today) (overloadedDays workload)
  in sortAlerts (overdue ++ soon ++ high ++ unsched ++ insuff ++ conflicts)

sortAlerts :: [Alert] -> [Alert]
sortAlerts = sortBy $
  comparing alertSeverity
    <> comparing alertType
    <> comparing (fmap unTaskId . alertTaskId)

mkOverdue :: Day -> Task -> Alert
mkOverdue today task =
  let days = abs (diffDays (taskDueDate task) today)
  in Alert
    { alertId = AlertId ("overdue-" <> unTaskId (taskId task))
    , alertType = AlertOverdue
    , alertSeverity = AlertCritical
    , alertTaskId = Just (taskId task)
    , alertMessage =
        "La actividad \"" <> taskName task
          <> "\" esta vencida desde hace "
          <> T.pack (show days) <> " dia(s)."
    , alertRefDay = today
    }

mkDueSoon :: Day -> Task -> Alert
mkDueSoon today task =
  let days = diffDays (taskDueDate task) today
      whenTxt = if days == 0
                  then "vence hoy"
                  else "vence en " <> T.pack (show days) <> " dia(s)"
  in Alert
    { alertId = AlertId ("duesoon-" <> unTaskId (taskId task))
    , alertType = AlertDueSoon
    , alertSeverity = AlertWarning
    , alertTaskId = Just (taskId task)
    , alertMessage =
        "La actividad \"" <> taskName task <> "\" " <> whenTxt <> "."
    , alertRefDay = today
    }

mkHigh :: Day -> Task -> Alert
mkHigh today task =
  let reason = case assessPendingTasks today [task] of
        (a:_) -> assessedReason a
        []    -> "prioridad alta"
  in Alert
    { alertId = AlertId ("high-" <> unTaskId (taskId task))
    , alertType = AlertHighPriority
    , alertSeverity = AlertWarning
    , alertTaskId = Just (taskId task)
    , alertMessage =
        "La actividad \"" <> taskName task
          <> "\" tiene prioridad alta. " <> reason
    , alertRefDay = today
    }

mkUnscheduled :: Day -> [Task] -> TaskId -> Alert
mkUnscheduled today tasks tid =
  let name = maybe (unTaskId tid) taskName (findTask tid tasks)
  in Alert
    { alertId = AlertId ("unscheduled-" <> unTaskId tid)
    , alertType = AlertUnscheduled
    , alertSeverity = AlertWarning
    , alertTaskId = Just tid
    , alertMessage =
        "La actividad \"" <> name
          <> "\" no pudo programarse porque los espacios disponibles son insuficientes."
    , alertRefDay = today
    }

mkInsufficient :: Day -> WeeklyAvailability -> WeeklyPlan -> Task -> Alert
mkInsufficient today availability plan task =
  let weekHours = sumAvailability availability
      scheduled = scheduledHoursForTask (taskId task) plan
      needed = taskEstimatedHours task
  in Alert
    { alertId = AlertId ("insufficient-" <> unTaskId (taskId task))
    , alertType = AlertInsufficientTime
    , alertSeverity = AlertCritical
    , alertTaskId = Just (taskId task)
    , alertMessage =
        "La actividad \"" <> taskName task
          <> "\" no puede completarse dentro del tiempo disponible: requiere "
          <> fmtHours needed <> " h estimadas; la semana ofrece "
          <> fmtHours weekHours <> " h y solo se asignaron "
          <> fmtHours scheduled <> " h."
    , alertRefDay = today
    }

mkConflict :: Day -> DayLoad -> Alert
mkConflict today load =
  Alert
    { alertId = AlertId ("conflict-" <> dayToText (dayLoadDay load))
    , alertType = AlertPlanConflict
    , alertSeverity = AlertWarning
    , alertTaskId = Nothing
    , alertMessage =
        "El " <> dayToText (dayLoadDay load)
          <> " supera la disponibilidad en "
          <> fmtHours (dayLoadDeficit load) <> " hora(s)."
    , alertRefDay = today
    }

-- | Insuficiente si la estimación supera toda la semana, o quedó
-- parcialmente\/totalmente fuera del plan.
needsInsufficient :: WeeklyAvailability -> WeeklyPlan -> Task -> Bool
needsInsufficient availability plan task =
  let week = sumAvailability availability
      needed = taskEstimatedHours task
      scheduled = scheduledHoursForTask (taskId task) plan
      unscheduled = taskId task `elem` planUnscheduled plan
  in needed > week + 1e-9 || (unscheduled && needed - scheduled > 1e-9)

sumAvailability :: WeeklyAvailability -> Double
sumAvailability avail =
  sum [ hoursFor d avail | d <- [minBound .. maxBound] :: [DayOfWeek] ]

fmtHours :: Double -> Text
fmtHours h =
  let rounded :: Double
      rounded = fromIntegral (round (h * 100) :: Int) / 100
  in T.pack (show rounded)

findTask :: TaskId -> [Task] -> Maybe Task
findTask tid = foldr (\t acc -> if taskId t == tid then Just t else acc) Nothing
