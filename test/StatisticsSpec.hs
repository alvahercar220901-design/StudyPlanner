{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas de estadísticas (Etapa 3).
module StatisticsSpec (tests) where

import Data.Text (pack)
import Data.Time (Day, fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), testCase)

import Logic.Priority
  ( PriorityLevel (..)
  , assessPendingTasks
  )
import Logic.Statistics
  ( ProgressStats (..)
  , completionPercentage
  , computeProgressStats
  , countByPriorityLevel
  , tasksDueWithin
  )
import Models.Subject (SubjectId (..))
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  )

tests :: TestTree
tests = testGroup "Logic.Statistics"
  [ testCase "completionPercentage lista vacia = 0" $
      completionPercentage [] @?= 0
  , testCase "completionPercentage 1 de 4 = 25%" $ do
      let tasks =
            [ mk "a" Pending Diff1 today
            , mk "b" Completed Diff1 today
            , mk "c" Pending Diff1 today
            , mk "d" Pending Diff1 today
            ]
      completionPercentage tasks @?= 25
  , testCase "tasksDueWithin incluye vencidas y proximas" $ do
      let tasks =
            [ mk "past" Pending Diff1 (fromGregorian 2026 11 28)
            , mk "soon" Pending Diff1 (fromGregorian 2026 12 3)
            , mk "far"  Pending Diff1 (fromGregorian 2026 12 20)
            , mk "done" Completed Diff1 (fromGregorian 2026 11 28)
            ]
      length (tasksDueWithin today 2 tasks) @?= 2
  , testCase "countByPriorityLevel" $ do
      let tasks =
            [ mk "hi"  Pending Diff5 today                      -- 100 High
            , mk "mid" Pending Diff2 (fromGregorian 2026 12 6)  -- 50 Medium
            , mk "low" Pending Diff1 (fromGregorian 2026 12 21) -- 20 Low
            ]
          assessed = assessPendingTasks today tasks
      countByPriorityLevel High assessed @?= 1
      countByPriorityLevel Medium assessed @?= 1
      countByPriorityLevel Low assessed @?= 1
  , testCase "computeProgressStats agrega totales" $ do
      let tasks =
            [ mk "hi"  Pending Diff5 today
            , mk "mid" Pending Diff2 (fromGregorian 2026 12 6)
            , mk "done" Completed Diff3 (fromGregorian 2026 12 10)
            ]
          stats = computeProgressStats today 7 tasks
      statsTotalTasks stats @?= 3
      statsPending stats @?= 2
      statsCompleted stats @?= 1
      statsHighPriority stats @?= 1
      statsMediumPriority stats @?= 1
      statsLowPriority stats @?= 0
      statsCompletionPct stats @?= (100 / 3)
      statsDueSoon stats @?= 2
  ]

today :: Day
today = fromGregorian 2026 12 1

mk :: String -> TaskStatus -> Difficulty -> Day -> Task
mk tid status diff due = Task
  { taskId             = TaskId (pack tid)
  , taskName           = "t"
  , taskDescription    = ""
  , taskSubjectId      = SubjectId "sub-1"
  , taskDueDate        = due
  , taskDifficulty     = diff
  , taskEstimatedHours = 1
  , taskStatus         = status
  , taskTagIds         = []
  }
