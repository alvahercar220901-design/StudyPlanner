{-# LANGUAGE OverloadedStrings #-}

-- | Análisis puro de carga académica.
--
-- Distingue tres magnitudes que __no__ deben confundirse:
--
-- * __Estimadas__ — 'taskEstimatedHours' de actividades pendientes.
-- * __Planificadas__ — horas asignadas en un 'WeeklyPlan' (slots).
-- * __Estudiadas__ — tiempo real ('Logic.TimeTracking'); este módulo
--   solo acepta un mapa opcional actividad→horas para restar del pendiente.
--
-- __Complejidad:__ O(T + S + D) con T tareas, S slots, D=7 días.
module Logic.Workload
  ( DayLoad (..)
  , SubjectLoad (..)
  , WorkloadReport (..)
  , analyzeWorkload
  , analyzeWorkloadWithStudied
  , requiredHoursPending
  , plannedHoursByDay
  , availableHoursByDay
  , overloadedDays
  , weeklyDeficit
  , subjectPendingLoads
  , concentrationScore
  , dueDemandByDay
  , dateOfWeekDay
  ) where

import Data.List (sortBy)
import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import Data.Ord (comparing, Down (..))
import Data.Text (Text)
import Data.Time (Day, addDays, diffDays)
import Data.Time.Calendar.WeekDate (toWeekDate)

import Models.Schedule
  ( DayOfWeek (..)
  , PlannedSlot (..)
  , WeeklyAvailability
  , WeeklyPlan (..)
  , hoursFor
  )
import Models.Subject (Subject (..), SubjectId (..), unSubjectId)
import Models.Task
  ( Task (..)
  , TaskId
  , pendingTasks
  )

-- | Carga de un día concreto.
data DayLoad = DayLoad
  { dayLoadDay       :: DayOfWeek
  , dayLoadRequired  :: Double
    -- ^ Horas planificadas (slots) ese día.
  , dayLoadAvailable :: Double
    -- ^ Disponibilidad declarada.
  , dayLoadDeficit   :: Double
    -- ^ @max(0, required - available)@.
  }
  deriving (Eq, Show)

-- | Carga pendiente agregada por materia (horas estimadas).
data SubjectLoad = SubjectLoad
  { subjectLoadId    :: SubjectId
  , subjectLoadName  :: Text
  , subjectLoadHours :: Double
  , subjectLoadTasks :: Int
  }
  deriving (Eq, Show)

-- | Informe completo de carga.
data WorkloadReport = WorkloadReport
  { workloadRefDay         :: Day
  , workloadPendingHours   :: Double
  , workloadPlannedHours   :: Double
  , workloadAvailableHours :: Double
  , workloadWeeklyDeficit  :: Double
  , workloadDayLoads       :: [DayLoad]
  , workloadSubjectLoads   :: [SubjectLoad]
  , workloadConcentration  :: Double
  }
  deriving (Eq, Show)

-- | Horas estimadas aún pendientes.
requiredHoursPending :: [Task] -> Double
requiredHoursPending = sum . map taskEstimatedHours . pendingTasks

-- | Horas planificadas por día a partir de los slots.
plannedHoursByDay :: WeeklyPlan -> Map DayOfWeek Double
plannedHoursByDay plan =
  foldl' add Map.empty (planSlots plan)
  where
    add m slot =
      Map.insertWith (+) (slotDay slot) (slotHours slot) m

-- | Disponibilidad por día.
availableHoursByDay :: WeeklyAvailability -> Map DayOfWeek Double
availableHoursByDay avail =
  Map.fromList [ (d, hoursFor d avail) | d <- [minBound .. maxBound] ]

-- | Días con déficit > 0 (plan o demanda por vencimiento).
overloadedDays :: WorkloadReport -> [DayLoad]
overloadedDays = filter ((> 1e-9) . dayLoadDeficit) . workloadDayLoads

-- | Índice ISO 1=lunes … 7=domingo → 'DayOfWeek'.
isoToDayOfWeek :: Int -> DayOfWeek
isoToDayOfWeek n = toEnum (n - 1)

-- | 'DayOfWeek' → índice ISO.
dayOfWeekToIso :: DayOfWeek -> Int
dayOfWeekToIso = (+ 1) . fromEnum

-- | Fecha calendario del día de la semana en la semana de @today@.
dateOfWeekDay :: Day -> DayOfWeek -> Day
dateOfWeekDay today dow =
  let (_, _, todayIso) = toWeekDate today
      targetIso = dayOfWeekToIso dow
  in addDays (fromIntegral (targetIso - todayIso)) today

-- | Demanda estimada de pendientes que vencen cada día de la semana.
dueDemandByDay :: Day -> [Task] -> Map DayOfWeek Double
dueDemandByDay today tasks =
  foldl' add Map.empty (pendingTasks tasks)
  where
    add m t =
      let due = taskDueDate t
          delta = diffDays due today
      in if delta < 0 || delta > 6
           then m
           else
             let (_, _, iso) = toWeekDate due
                 dow = isoToDayOfWeek iso
             in Map.insertWith (+) dow (taskEstimatedHours t) m

-- | Déficit semanal: pendientes estimadas vs disponibilidad total.
weeklyDeficit :: WeeklyAvailability -> [Task] -> Double
weeklyDeficit avail tasks =
  max 0 (requiredHoursPending tasks - sum (Map.elems (availableHoursByDay avail)))

-- | Carga pendiente por materia, ordenada de mayor a menor.
subjectPendingLoads :: [Subject] -> [Task] -> [SubjectLoad]
subjectPendingLoads subjects tasks =
  let pending = pendingTasks tasks
      bySub = foldl' acc Map.empty pending
      acc m t =
        Map.insertWith
          (\(h, n) (h', n') -> (h + h', n + n'))
          (taskSubjectId t)
          (taskEstimatedHours t, 1 :: Int)
          m
      nameOf sid =
        maybe (unSubjectId sid) subjectName
          (foldr (\s a -> if subjectId s == sid then Just s else a) Nothing subjects)
  in sortBy (comparing (Down . subjectLoadHours))
       [ SubjectLoad sid (nameOf sid) hrs n
       | (sid, (hrs, n)) <- Map.toList bySub
       ]

-- | Concentración: fracción de horas planificadas en el día pico.
concentrationScore :: WeeklyPlan -> Double
concentrationScore plan =
  let total = sum (map slotHours (planSlots plan))
      byDay = plannedHoursByDay plan
      peak = maximum (0 : Map.elems byDay)
  in if total <= 1e-9 then 0 else peak / total

-- | Análisis estándar (sin restar tiempo estudiado).
analyzeWorkload
  :: Day
  -> WeeklyAvailability
  -> WeeklyPlan
  -> [Task]
  -> [Subject]
  -> WorkloadReport
analyzeWorkload today avail plan tasks subjects =
  analyzeWorkloadWithStudied today avail plan tasks subjects Map.empty

-- | Resta horas ya estudiadas por actividad del pendiente estimado.
analyzeWorkloadWithStudied
  :: Day
  -> WeeklyAvailability
  -> WeeklyPlan
  -> [Task]
  -> [Subject]
  -> Map TaskId Double
  -> WorkloadReport
analyzeWorkloadWithStudied today avail plan tasks subjects studied =
  let pendingAdj =
        [ t { taskEstimatedHours = remHours t }
        | t <- pendingTasks tasks
        , remHours t > 1e-9
        ]
      remHours t =
        max 0 (taskEstimatedHours t - Map.findWithDefault 0 (taskId t) studied)
      pendingHours = sum (map taskEstimatedHours pendingAdj)
      plannedMap = plannedHoursByDay plan
      demandMap = dueDemandByDay today pendingAdj
      availMap = availableHoursByDay avail
      -- Déficit = max(plan vs cupo, demanda por vencimiento vs cupo).
      dayLoads =
        [ let planned = Map.findWithDefault 0 d plannedMap
              demand  = Map.findWithDefault 0 d demandMap
              req     = max planned demand
              av      = Map.findWithDefault 0 d availMap
          in DayLoad d req av (max 0 (req - av))
        | d <- [minBound .. maxBound]
        ]
      availTotal = sum (Map.elems availMap)
      plannedTotal = sum (Map.elems plannedMap)
  in WorkloadReport
       { workloadRefDay         = today
       , workloadPendingHours   = pendingHours
       , workloadPlannedHours   = plannedTotal
       , workloadAvailableHours = availTotal
       , workloadWeeklyDeficit  = max 0 (pendingHours - availTotal)
       , workloadDayLoads       = dayLoads
       , workloadSubjectLoads   = subjectPendingLoads subjects pendingAdj
       , workloadConcentration  = concentrationScore plan
       }
