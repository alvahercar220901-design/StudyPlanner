{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas del planificador semanal (Etapa 4).
module PlannerSpec (tests) where

import Data.Time (Day, fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertBool, testCase)

import Logic.Planner
  ( buildWeeklyPlan
  , remainingHoursByDay
  , scheduledHoursForTask
  , totalScheduledHours
  )
import Models.Schedule
  ( DayOfWeek (..)
  , PlannedSlot (..)
  , WeeklyAvailability
  , WeeklyPlan (..)
  , emptyAvailability
  , setHours
  )
import Models.Subject (SubjectId (..))
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  )
import qualified Data.Map.Strict as Map
import Data.Text (pack)

tests :: TestTree
tests = testGroup "Logic.Planner"
  [ testCase "no programa actividades completadas" $ do
      let done = mk "done" Completed Diff5 today 5
          plan = buildWeeklyPlan today (hoursAll 8) [done]
      planSlots plan @?= []
      planUnscheduled plan @?= []

  , testCase "no supera disponibilidad diaria" $ do
      let task = mk "t1" Pending Diff5 today 5
          avail = setHours Monday 2 emptyAvailability
          plan = buildWeeklyPlan today avail [task]
          mondayHours = sum
            [ slotHours s | s <- planSlots plan, slotDay s == Monday ]
      assertBool "lunes <= 2" (mondayHours <= 2 + 1e-9)
      Map.findWithDefault 0 Monday (remainingHoursByDay avail plan) @?= 0

  , testCase "no asigna mas horas de las estimadas" $ do
      let task = mk "t1" Pending Diff3 today 3
          plan = buildWeeklyPlan today (hoursAll 10) [task]
      scheduledHoursForTask (TaskId "t1") plan @?= 3
      planUnscheduled plan @?= []

  , testCase "divide una actividad entre varios dias" $ do
      let task = mk "big" Pending Diff4 today 5
          avail = setHours Monday 2 (setHours Tuesday 2 emptyAvailability)
          plan = buildWeeklyPlan today avail [task]
          days = map slotDay (planSlots plan)
      assertBool "usa mas de un dia" (length (planSlots plan) >= 2)
      assertBool "incluye lunes" (Monday `elem` days)
      assertBool "incluye martes" (Tuesday `elem` days)
      scheduledHoursForTask (TaskId "big") plan @?= 4
      planUnscheduled plan @?= [TaskId "big"]

  , testCase "prioriza la actividad de mayor puntuacion" $ do
      let low = (mk "low" Pending Diff1 (fromGregorian 2026 12 21) 3)
          high = (mk "high" Pending Diff5 today 3)
          avail = setHours Monday 3 emptyAvailability
          plan = buildWeeklyPlan today avail [low, high]
      case planSlots plan of
        (firstSlot:_) -> slotTaskId firstSlot @?= TaskId "high"
        []            -> assertBool "debia haber slots" False
      planUnscheduled plan @?= [TaskId "low"]

  , testCase "reporta no programadas cuando no hay cupo" $ do
      let task = mk "x" Pending Diff2 today 4
          plan = buildWeeklyPlan today emptyAvailability [task]
      planSlots plan @?= []
      planUnscheduled plan @?= [TaskId "x"]

  , testCase "totalScheduledHours respeta la suma de slots" $ do
      let t1 = mk "a" Pending Diff5 today 2
          t2 = mk "b" Pending Diff5 today 2
          plan = buildWeeklyPlan today (hoursAll 10) [t1, t2]
      totalScheduledHours plan @?= 4
  ]

today :: Day
today = fromGregorian 2026 12 1

hoursAll :: Double -> WeeklyAvailability
hoursAll h = foldr (\d a -> setHours d h a) emptyAvailability [minBound .. maxBound]

mk :: String -> TaskStatus -> Difficulty -> Day -> Double -> Task
mk tid status diff due hours = Task
  { taskId             = TaskId (pack tid)
  , taskName           = pack tid
  , taskDescription    = ""
  , taskSubjectId      = SubjectId "sub-1"
  , taskDueDate        = due
  , taskDifficulty     = diff
  , taskEstimatedHours = hours
  , taskStatus         = status
  , taskTagIds         = []
  }
