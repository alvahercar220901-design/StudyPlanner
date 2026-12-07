{-# LANGUAGE OverloadedStrings #-}

module WorkloadSpec (tests) where

import Data.Time (fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertBool, testCase)

import Logic.Planner (buildWeeklyPlan)
import Logic.Workload
  ( DayLoad (..)
  , WorkloadReport (..)
  , analyzeWorkload
  , concentrationScore
  , overloadedDays
  , requiredHoursPending
  , weeklyDeficit
  )
import Models.Schedule
  ( DayOfWeek (..)
  , emptyAvailability
  , setHours
  )
import Models.Subject (Subject (..), SubjectId (..))
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  )

tests :: TestTree
tests = testGroup "Logic.Workload"
  [ testCase "horas requeridas pendientes" $
      requiredHoursPending [t1, t2, done] @?= 5

  , testCase "deficit semanal" $
      let a = setHours Monday 1 emptyAvailability
      in weeklyDeficit a [t1] @?= 1

  , testCase "dia sobrecargado por vencimientos" $ do
      let day = fromGregorian 2026 12 7
          a = setHours Monday 2 emptyAvailability
          plan = buildWeeklyPlan day a [tDueMonday]
          report = analyzeWorkload day a plan [tDueMonday] [subject]
      assertBool "overloaded"
        (any (\d -> dayLoadDay d == Monday && dayLoadDeficit d > 0)
             (overloadedDays report))

  , testCase "concentracion en plan vacio es 0" $
      concentrationScore (buildWeeklyPlan today emptyAvailability []) @?= 0

  , testCase "datos vacios" $ do
      let report = analyzeWorkload today avail
                     (buildWeeklyPlan today avail []) [] []
      workloadPendingHours report @?= 0
  ]

today = fromGregorian 2026 12 7

avail = foldr (\d a -> setHours d 2 a) emptyAvailability [Monday .. Friday]

subject = Subject (SubjectId "sub-1") "Mate" Nothing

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

t1 = mk "t1" (fromGregorian 2026 12 10) 2 Pending
t2 = mk "t2" (fromGregorian 2026 12 12) 3 Pending
done = mk "td" (fromGregorian 2026 12 5) 9 Completed
tDueMonday = mk "tm" (fromGregorian 2026 12 7) 5 Pending
