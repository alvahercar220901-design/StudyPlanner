{-# LANGUAGE OverloadedStrings #-}

-- | Utilidades puras de calendario académico (rejilla y marcas diarias).
module Logic.Calendar
  ( MonthCell (..)
  , DayMarks (..)
  , calendarMonth
  , dayMarks
  , weekDays
  , tasksOnDay
  , unscheduledPending
  ) where

import Data.Time
  ( Day
  , addDays
  , fromGregorian
  , gregorianMonthLength
  , toGregorian
  )
import Data.Time.Calendar.WeekDate (toWeekDate)

import Logic.Alerts (dueSoonTasks, overdueTasks)
import Logic.Planner (buildWeeklyPlan, scheduledHoursForTask)
import Logic.Workload
  ( DayLoad (..)
  , analyzeWorkload
  , dateOfWeekDay
  , workloadDayLoads
  )
import Models.Schedule
  ( DayOfWeek (..)
  , WeeklyAvailability
  )
import Models.Subject (Subject)
import Models.Task
  ( Task (..)
  , pendingTasks
  )

-- | Celda de la rejilla mensual (incluye días de meses adyacentes).
data MonthCell = MonthCell
  { cellDay     :: Day
  , cellInMonth :: Bool
  }
  deriving (Eq, Show)

-- | Indicadores discretos de un día (sin tarjetas de color).
data DayMarks = DayMarks
  { markActivityCount :: Int
  , markDueSoon       :: Bool
  , markOverdue       :: Bool
  , markOverloaded    :: Bool
  }
  deriving (Eq, Show)

-- | Rejilla lunes→domingo que cubre el mes de @anchor@.
calendarMonth :: Day -> [MonthCell]
calendarMonth anchor =
  let (y, m, _) = toGregorian anchor
      first = fromGregorian y m 1
      len = gregorianMonthLength y m
      lastDay = fromGregorian y m len
      (_, _, isoFirst) = toWeekDate first
      padStart = fromIntegral (isoFirst - 1)
      start = addDays (-padStart) first
      (_, _, isoLast) = toWeekDate lastDay
      padEnd = fromIntegral (7 - isoLast)
      end = addDays padEnd lastDay
  in [ MonthCell d (let (yy, mm, _) = toGregorian d in yy == y && mm == m)
     | d <- [start .. end]
     ]

-- | Siete días de la semana ISO que contiene @today@.
weekDays :: Day -> [Day]
weekDays today =
  [ dateOfWeekDay today d | d <- [Monday .. Sunday] ]

-- | Actividades cuya entrega cae exactamente en @day@.
tasksOnDay :: Day -> [Task] -> [Task]
tasksOnDay day = filter ((== day) . taskDueDate)

-- | Marcas del día a partir de Logic (alertas + carga).
dayMarks
  :: Day
  -> Day
  -> WeeklyAvailability
  -> [Task]
  -> [Subject]
  -> DayMarks
dayMarks today day avail tasks subjects =
  let onDay = tasksOnDay day tasks
      soonIds = map taskId (dueSoonTasks today 3 tasks)
      overdueIds = map taskId (overdueTasks today tasks)
      soon = any ((`elem` soonIds) . taskId) onDay
      overdue = any ((`elem` overdueIds) . taskId) onDay
      plan = buildWeeklyPlan today avail tasks
      report = analyzeWorkload today avail plan tasks subjects
      (_, _, iso) = toWeekDate day
      dow = toEnum (iso - 1) :: DayOfWeek
      overloaded =
        any (\dl -> dayLoadDay dl == dow && dayLoadDeficit dl > 1e-9)
            (workloadDayLoads report)
  in DayMarks
       { markActivityCount = length onDay
       , markDueSoon = soon
       , markOverdue = overdue
       , markOverloaded = overloaded
       }

-- | Pendientes sin horas en el plan semanal.
unscheduledPending :: Day -> WeeklyAvailability -> [Task] -> [Task]
unscheduledPending today avail tasks =
  let plan = buildWeeklyPlan today avail tasks
  in filter (\t -> scheduledHoursForTask (taskId t) plan <= 1e-9) (pendingTasks tasks)
