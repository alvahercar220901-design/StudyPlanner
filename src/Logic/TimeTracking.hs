{-# LANGUAGE OverloadedStrings #-}

-- | Métricas puras de tiempo de estudio.
--
-- == Fuentes de verdad
--
-- * __Tiempo real de estudio (principal):__ suma de 'TimeEntry'
--   ('timeEntryDurationMinutes').
--
-- * __Sesiones ('StudySession'):__ ritmo (promedio, conteo, descansos).
--   Solo cuentan sesiones 'SessionCompleted'.
--
-- * __Anti doble conteo:__ 'effectiveStudiedMinutesForTask' usa TimeEntry
--   si la actividad tiene al menos uno; si no, usa minutos de sesiones
--   'SessionStudy' completadas. Nunca suma ambas fuentes a la vez.
module Logic.TimeTracking
  ( TaskTimeStats (..)
  , SubjectTimeStats (..)
  , PeriodTimeStats (..)
  , SessionStats (..)
  , EstimateActual (..)
  , minutesToHours
  , hoursToMinutes
  , studiedMinutesFromEntries
  , studiedMinutesFromSessions
  , breakMinutesFromSessions
  , effectiveStudiedMinutesForTask
  , effectiveStudiedHoursMap
  , taskTimeStats
  , subjectTimeStats
  , periodTimeStats
  , sessionStats
  , estimateVsActual
  , averageSessionMinutes
  ) where

import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import Data.Time (Day, utctDay)

import Models.StudySession
  ( SessionStatus (..)
  , SessionType (..)
  , StudySession (..)
  , sessionsForTask
  )
import Models.Subject (SubjectId)
import Models.Task (Task (..), TaskId)
import Models.TimeEntry
  ( TimeEntry (..)
  , totalMinutesForTask
  )

-- | Estadísticas de tiempo por actividad.
data TaskTimeStats = TaskTimeStats
  { taskTimeId               :: TaskId
  , taskTimeEntryMinutes     :: Int
  , taskTimeSessionMinutes   :: Int
  , taskTimeEffectiveMinutes :: Int
  , taskTimeEstimatedMinutes :: Int
  }
  deriving (Eq, Show)

-- | Agregado por materia (minutos efectivos).
data SubjectTimeStats = SubjectTimeStats
  { subjectTimeId      :: SubjectId
  , subjectTimeMinutes :: Int
  , subjectTimeTasks   :: Int
  }
  deriving (Eq, Show)

-- | Totales en un rango de fechas [from, to] inclusive.
data PeriodTimeStats = PeriodTimeStats
  { periodFrom           :: Day
  , periodTo             :: Day
  , periodStudyMinutes   :: Int
  , periodSessionMinutes :: Int
  , periodBreakMinutes   :: Int
  }
  deriving (Eq, Show)

-- | Resumen de sesiones.
data SessionStats = SessionStats
  { sessionStatsCompletedStudy  :: Int
  , sessionStatsCompletedBreak  :: Int
  , sessionStatsStudyMinutes    :: Int
  , sessionStatsBreakMinutes    :: Int
  , sessionStatsAvgStudyMinutes :: Double
  }
  deriving (Eq, Show)

-- | Comparación estimado vs real (horas).
data EstimateActual = EstimateActual
  { eaTaskId         :: TaskId
  , eaEstimatedHours :: Double
  , eaActualHours    :: Double
  , eaDeltaHours     :: Double
  }
  deriving (Eq, Show)

minutesToHours :: Int -> Double
minutesToHours m = fromIntegral m / 60

hoursToMinutes :: Double -> Int
hoursToMinutes h = round (h * 60)

studiedMinutesFromEntries :: [TimeEntry] -> Int
studiedMinutesFromEntries = sum . map timeEntryDurationMinutes

studiedMinutesFromSessions :: [StudySession] -> Int
studiedMinutesFromSessions =
  sum . map sessionDurationMinutes . filter isCompletedStudy

breakMinutesFromSessions :: [StudySession] -> Int
breakMinutesFromSessions =
  sum . map sessionDurationMinutes . filter isCompletedBreak

isCompletedStudy :: StudySession -> Bool
isCompletedStudy s =
  sessionStatus s == SessionCompleted && sessionType s == SessionStudy

isCompletedBreak :: StudySession -> Bool
isCompletedBreak s =
  sessionStatus s == SessionCompleted && sessionType s == SessionBreak

-- | Minutos efectivos de una actividad (anti doble conteo).
effectiveStudiedMinutesForTask
  :: TaskId -> [TimeEntry] -> [StudySession] -> Int
effectiveStudiedMinutesForTask tid entries sessions =
  let fromEntries = totalMinutesForTask tid entries
      fromSessions =
        studiedMinutesFromSessions (sessionsForTask tid sessions)
  in if fromEntries > 0 then fromEntries else fromSessions

effectiveStudiedHoursMap
  :: [Task] -> [TimeEntry] -> [StudySession] -> Map TaskId Double
effectiveStudiedHoursMap tasks entries sessions =
  Map.fromList
    [ ( taskId t
      , minutesToHours
          (effectiveStudiedMinutesForTask (taskId t) entries sessions)
      )
    | t <- tasks
    ]

taskTimeStats :: Task -> [TimeEntry] -> [StudySession] -> TaskTimeStats
taskTimeStats task entries sessions =
  let tid = taskId task
      eMin = totalMinutesForTask tid entries
      sMin = studiedMinutesFromSessions (sessionsForTask tid sessions)
  in TaskTimeStats
       { taskTimeId = tid
       , taskTimeEntryMinutes = eMin
       , taskTimeSessionMinutes = sMin
       , taskTimeEffectiveMinutes =
           effectiveStudiedMinutesForTask tid entries sessions
       , taskTimeEstimatedMinutes = hoursToMinutes (taskEstimatedHours task)
       }

subjectTimeStats
  :: [Task] -> [TimeEntry] -> [StudySession] -> [SubjectTimeStats]
subjectTimeStats tasks entries sessions =
  let bySub = foldl' acc Map.empty tasks
      acc m t =
        let mins = effectiveStudiedMinutesForTask (taskId t) entries sessions
        in if mins <= 0
             then m
             else Map.insertWith
                    (\(a, n) (b, k) -> (a + b, n + k))
                    (taskSubjectId t)
                    (mins, 1 :: Int)
                    m
  in [ SubjectTimeStats sid mins n
     | (sid, (mins, n)) <- Map.toList bySub
     ]

periodTimeStats
  :: Day -> Day -> [TimeEntry] -> [StudySession] -> PeriodTimeStats
periodTimeStats fromDay toDay entries sessions =
  let inRange d = d >= fromDay && d <= toDay
      entryMins =
        sum [ timeEntryDurationMinutes e
            | e <- entries
            , inRange (timeEntryDate e)
            ]
      studySess =
        filter (\s -> isCompletedStudy s && inRange (utctDay (sessionStart s))) sessions
      breakSess =
        filter (\s -> isCompletedBreak s && inRange (utctDay (sessionStart s))) sessions
  in PeriodTimeStats
       { periodFrom = fromDay
       , periodTo = toDay
       , periodStudyMinutes = entryMins
       , periodSessionMinutes = studiedMinutesFromSessions studySess
       , periodBreakMinutes = breakMinutesFromSessions breakSess
       }

sessionStats :: [StudySession] -> SessionStats
sessionStats sessions =
  let studies = filter isCompletedStudy sessions
      breaks' = filter isCompletedBreak sessions
      studyMins = studiedMinutesFromSessions studies
      breakMins = breakMinutesFromSessions breaks'
      n = length studies
  in SessionStats
       { sessionStatsCompletedStudy = n
       , sessionStatsCompletedBreak = length breaks'
       , sessionStatsStudyMinutes = studyMins
       , sessionStatsBreakMinutes = breakMins
       , sessionStatsAvgStudyMinutes =
           if n == 0 then 0 else fromIntegral studyMins / fromIntegral n
       }

averageSessionMinutes :: [StudySession] -> Double
averageSessionMinutes = sessionStatsAvgStudyMinutes . sessionStats

estimateVsActual :: Task -> [TimeEntry] -> [StudySession] -> EstimateActual
estimateVsActual task entries sessions =
  let actual = minutesToHours
        (effectiveStudiedMinutesForTask (taskId task) entries sessions)
      est = taskEstimatedHours task
  in EstimateActual
       { eaTaskId = taskId task
       , eaEstimatedHours = est
       , eaActualHours = actual
       , eaDeltaHours = actual - est
       }
