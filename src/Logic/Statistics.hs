{-# LANGUAGE OverloadedStrings #-}

-- | Estadísticas puras de avance y productividad.
--
-- Fórmulas documentadas en cada función. Sin I\/O.
--
-- == Métricas base (1.0)
--
-- * Completadas \/ total × 100 = avance.
-- * Conteos por nivel de prioridad sobre pendientes.
--
-- == Extensiones 2.0
--
-- * Cumplimiento semanal = horas de TimeEntry en la ventana \/
--   horas planificadas (slots). Si no hay plan, 0.
-- * Delta estimado\/real vía 'Logic.TimeTracking'.
-- * Distribución por materia (minutos efectivos).
-- * Tendencias históricas desde 'HistoryEntry' (conteos por tipo).
module Logic.Statistics
  ( ProgressStats (..)
  , ProductivityStats (..)
  , HistoryTrend (..)
  , computeProgressStats
  , completionPercentage
  , tasksDueWithin
  , countByPriorityLevel
  , weeklyCompliance
  , computeProductivityStats
  , historyTrends
  ) where

import qualified Data.Map.Strict as Map
import Data.Time (Day, addDays, diffDays)

import Logic.Planner (totalScheduledHours)
import Logic.Priority
  ( PriorityAssessment (..)
  , PriorityLevel (..)
  , assessPendingTasks
  )
import Logic.TimeTracking
  ( EstimateActual (..)
  , SubjectTimeStats (..)
  , estimateVsActual
  , minutesToHours
  , periodStudyMinutes
  , periodTimeStats
  , sessionStats
  , sessionStatsAvgStudyMinutes
  , sessionStatsBreakMinutes
  , subjectTimeStats
  )
import Models.History (HistoryEntry (..), HistoryKind (..))
import Models.Schedule (WeeklyPlan)
import Models.StudySession (StudySession)
import Models.Task
  ( Task (..)
  , completedTasks
  , pendingTasks
  )
import Models.TimeEntry (TimeEntry)

-- | Resumen cuantitativo del estado académico (Dashboard \/ Seguimiento).
data ProgressStats = ProgressStats
  { statsTotalTasks     :: Int
  , statsPending        :: Int
  , statsCompleted      :: Int
  , statsHighPriority   :: Int
  , statsMediumPriority :: Int
  , statsLowPriority    :: Int
  , statsCompletionPct  :: Double
  , statsDueSoon        :: Int
  }
  deriving (Eq, Show)

-- | Productividad 2.0 (tiempo real + cumplimiento).
--
-- [@prodWeeklyCompliancePct@] @100 * studyHours \/ plannedHours@,
--   acotado a [0, 100] si hay plan; 0 si planned=0.
-- [@prodEstimateBiasHours@] media de (actual − estimado) sobre tareas
--   con tiempo registrado; 0 si ninguna.
data ProductivityStats = ProductivityStats
  { prodRealStudyHours       :: Double
  , prodBreakHours           :: Double
  , prodPlannedHours         :: Double
  , prodWeeklyCompliancePct  :: Double
  , prodAvgSessionMinutes    :: Double
  , prodEstimateBiasHours    :: Double
  , prodBySubject            :: [SubjectTimeStats]
  , prodEstimateDeltas       :: [EstimateActual]
  }
  deriving (Eq, Show)

-- | Conteo de eventos históricos por tipo.
data HistoryTrend = HistoryTrend
  { trendKind  :: HistoryKind
  , trendCount :: Int
  }
  deriving (Eq, Show)

-- | Porcentaje de avance (0–100). Lista vacía ⇒ 0.
completionPercentage :: [Task] -> Double
completionPercentage tasks =
  let total = length tasks
      done  = length (completedTasks tasks)
  in if total == 0
       then 0
       else (fromIntegral done * 100) / fromIntegral total

-- | Pendientes que vencen dentro de @n@ días (incluye vencidas y hoy).
tasksDueWithin :: Day -> Integer -> [Task] -> [Task]
tasksDueWithin today n =
  filter dueSoon . pendingTasks
  where
    dueSoon task =
      let daysLeft = diffDays (taskDueDate task) today
      in daysLeft <= n

countByPriorityLevel :: PriorityLevel -> [PriorityAssessment] -> Int
countByPriorityLevel level =
  foldl (\acc a -> if assessedLevel a == level then acc + 1 else acc) 0

computeProgressStats :: Day -> Integer -> [Task] -> ProgressStats
computeProgressStats today dueSoonDays tasks =
  let pending = pendingTasks tasks
      done = completedTasks tasks
      assessments = assessPendingTasks today tasks
  in ProgressStats
       { statsTotalTasks     = length tasks
       , statsPending        = length pending
       , statsCompleted      = length done
       , statsHighPriority   = countByPriorityLevel High assessments
       , statsMediumPriority = countByPriorityLevel Medium assessments
       , statsLowPriority    = countByPriorityLevel Low assessments
       , statsCompletionPct  = completionPercentage tasks
       , statsDueSoon        = length (tasksDueWithin today dueSoonDays tasks)
       }

-- | Cumplimiento semanal (%): tiempo real (TimeEntry en [today-6, today])
-- respecto a horas planificadas del 'WeeklyPlan'.
--
-- Si @planned = 0@, el resultado es 0 (no se inventa 100%).
weeklyCompliance :: Day -> WeeklyPlan -> [TimeEntry] -> Double
weeklyCompliance today plan entries =
  let fromDay = addDays (-6) today
      studied = minutesToHours (periodStudyMinutes (periodTimeStats fromDay today entries []))
      planned = totalScheduledHours plan
  in if planned <= 1e-9
       then 0
       else min 100 (100 * studied / planned)

-- | Panel de productividad 2.0.
computeProductivityStats
  :: Day
  -> WeeklyPlan
  -> [Task]
  -> [TimeEntry]
  -> [StudySession]
  -> ProductivityStats
computeProductivityStats today plan tasks entries sessions =
  let fromDay = addDays (-6) today
      period = periodTimeStats fromDay today entries sessions
      sess = sessionStats sessions
      planned = totalScheduledHours plan
      realHrs = minutesToHours (periodStudyMinutes period)
      breakHrs = minutesToHours (sessionStatsBreakMinutes sess)
      deltas =
        [ estimateVsActual t entries sessions
        | t <- tasks
        , eaActualHours (estimateVsActual t entries sessions) > 0
        ]
      bias =
        if null deltas
          then 0
          else sum (map eaDeltaHours deltas) / fromIntegral (length deltas)
  in ProductivityStats
       { prodRealStudyHours = realHrs
       , prodBreakHours = breakHrs
       , prodPlannedHours = planned
       , prodWeeklyCompliancePct = weeklyCompliance today plan entries
       , prodAvgSessionMinutes = sessionStatsAvgStudyMinutes sess
       , prodEstimateBiasHours = bias
       , prodBySubject = subjectTimeStats tasks entries sessions
       , prodEstimateDeltas = deltas
       }

-- | Tendencias: conteo por 'HistoryKind', orden estable por constructor.
historyTrends :: [HistoryEntry] -> [HistoryTrend]
historyTrends entries =
  let kinds =
        [ HistoryTaskCompleted
        , HistoryTaskReopened
        , HistoryTimeLogged
        , HistorySessionFinished
        ]
      counts = foldl' bump Map.empty entries
      bump m e = Map.insertWith (+) (historyKind e) (1 :: Int) m
  in [ HistoryTrend k (Map.findWithDefault 0 k counts) | k <- kinds ]
