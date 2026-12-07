{-# LANGUAGE OverloadedStrings #-}

module AlertsSpec (tests) where

import Data.Time (fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertBool, testCase)

import Logic.Alerts
  ( AlertSeverity (..)
  , AlertType (..)
  , alertSeverity
  , alertType
  , dueSoonTasks
  , generateAlerts
  , overdueTasks
  )
import Logic.Planner (buildWeeklyPlan)
import Models.Schedule
  ( DayOfWeek (..)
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

tests :: TestTree
tests = testGroup "Logic.Alerts"
  [ testCase "detecta vencidas" $
      length (overdueTasks today [overdue, soon, later]) @?= 1

  , testCase "detecta proximas a vencer" $
      length (dueSoonTasks today 2 [overdue, soon, later]) @?= 1

  , testCase "alerta de vencimiento critica" $
      let alerts = generateAlerts today 2 avail [overdue] Nothing
      in assertBool "overdue"
           (any (\a -> alertType a == AlertOverdue
                    && alertSeverity a == AlertCritical) alerts)

  , testCase "alerta de prioridad alta" $
      let alerts = generateAlerts today 7 avail [urgentHard] Nothing
      in assertBool "high" (any ((== AlertHighPriority) . alertType) alerts)

  , testCase "alerta de no programada" $
      let tiny = setHours Monday 0.5 emptyAvailability
          alerts = generateAlerts today 7 tiny [bigTask] Nothing
      in assertBool "unscheduled" (any ((== AlertUnscheduled) . alertType) alerts)

  , testCase "lista vacia no genera alertas" $
      generateAlerts today 3 avail [] Nothing @?= []

  , testCase "completadas no generan vencimiento" $
      length (overdueTasks today [overdue { taskStatus = Completed }]) @?= 0

  , testCase "determinismo" $ do
      let input = [overdue, soon, urgentHard]
          a = generateAlerts today 3 avail input Nothing
          b = generateAlerts today 3 avail input Nothing
          plan = buildWeeklyPlan today avail input
          c = generateAlerts today 3 avail input (Just plan)
      a @?= b
      assertBool "con plan" (not (null c))
  ]

today = fromGregorian 2026 12 7

avail = foldr (\d a -> setHours d 2 a) emptyAvailability [Monday .. Friday]

mk tid due diff hours status = Task
  { taskId = TaskId tid
  , taskName = tid
  , taskDescription = ""
  , taskSubjectId = SubjectId "sub-1"
  , taskDueDate = due
  , taskDifficulty = diff
  , taskEstimatedHours = hours
  , taskStatus = status
  , taskTagIds = []
  }

overdue = mk "t-over" (fromGregorian 2026 12 1) Diff3 2 Pending
soon = mk "t-soon" (fromGregorian 2026 12 8) Diff2 1 Pending
later = mk "t-later" (fromGregorian 2026 12 20) Diff1 1 Pending
urgentHard = mk "t-high" (fromGregorian 2026 12 7) Diff5 2 Pending
bigTask = mk "t-big" (fromGregorian 2026 12 10) Diff4 8 Pending
