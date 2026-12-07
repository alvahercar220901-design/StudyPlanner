{-# LANGUAGE OverloadedStrings #-}

module ReplannerSpec (tests) where

import qualified Data.Map.Strict as Map
import qualified Data.Text as T
import Data.Time (fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertBool, testCase)

import Logic.Planner (scheduledHoursForTask)
import Logic.Replanner
  ( ReplanResult (..)
  , UnscheduledInfo (..)
  , remainingEstimatedHours
  , replanWeek
  , tasksForReplan
  )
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
tests = testGroup "Logic.Replanner"
  [ testCase "no incluye completadas" $
      length (tasksForReplan [pending, done] Map.empty) @?= 1

  , testCase "horas restantes restan estudiado" $
      remainingEstimatedHours pending 0.5 @?= 1.5

  , testCase "no asigna mas que disponibilidad" $ do
      let result = replanWeek today avail [pending, big] Map.empty Nothing
          plan = replanPlan result
      assertBool "unscheduled big"
        (any ((== TaskId "big") . unschedTaskId) (replanUnscheduled result))
      assertBool "cupo"
        (scheduledHoursForTask (TaskId "big") plan <= 10 + 1e-9)

  , testCase "respeto a fecha limite en explicacion" $ do
      let result = replanWeek today tinyAvail [overdueBig] Map.empty Nothing
      assertBool "explica"
        (any (T.isInfixOf "fecha limite" . unschedReason)
             (replanUnscheduled result))

  , testCase "determinismo" $ do
      let a = replanWeek today avail [pending, mid] Map.empty Nothing
          b = replanWeek today avail [pending, mid] Map.empty Nothing
      replanPlan a @?= replanPlan b

  , testCase "parcialmente realizada reduce horas" $ do
      let studied = Map.singleton (TaskId "p") 1.0
          result = replanWeek today avail [pending] studied Nothing
      taskEstimatedHours (head (replanAdjustedTasks result)) @?= 1.0

  , testCase "plan previo identico no genera moves" $ do
      let first = replanWeek today avail [pending, mid] Map.empty Nothing
          second = replanWeek today avail [pending, mid] Map.empty
                     (Just (replanPlan first))
      replanMoves second @?= []
  ]

today = fromGregorian 2026 12 7
avail = foldr (\d a -> setHours d 2 a) emptyAvailability [Monday .. Friday]
tinyAvail = setHours Monday 0.25 emptyAvailability

mk tid due hours status = Task
  { taskId = TaskId tid
  , taskName = tid
  , taskDescription = ""
  , taskSubjectId = SubjectId "sub-1"
  , taskDueDate = due
  , taskDifficulty = Diff3
  , taskEstimatedHours = hours
  , taskStatus = status
  , taskTagIds = []
  }

pending = mk "p" (fromGregorian 2026 12 12) 2 Pending
mid = mk "m" (fromGregorian 2026 12 14) 3 Pending
done = mk "d" (fromGregorian 2026 12 1) 5 Completed
big = mk "big" (fromGregorian 2026 12 20) 20 Pending
overdueBig = mk "ob" (fromGregorian 2026 12 1) 10 Pending
