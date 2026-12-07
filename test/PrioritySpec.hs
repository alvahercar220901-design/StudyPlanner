{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas de priorización (Etapa 3).
module PrioritySpec (tests) where

import Data.Time (Day, fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertBool, testCase)

import Logic.Priority
  ( PriorityAssessment (..)
  , PriorityLevel (..)
  , assessPendingTasks
  , assessTask
  , classifyPriority
  , difficultyPoints
  , highPriorityTasks
  , priorityScore
  , sortByPriorityDesc
  , urgencyPoints
  )
import Models.Subject (SubjectId (..))
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  )

tests :: TestTree
tests = testGroup "Logic.Priority"
  [ urgencyTests
  , scoreTests
  , classificationTests
  , orderingTests
  , pendingOnlyTests
  ]

today :: Day
today = fromGregorian 2026 12 1

mkTaskOn :: Day -> Difficulty -> TaskStatus -> Task
mkTaskOn due diff status = Task
  { taskId             = TaskId "t1"
  , taskName           = "Actividad"
  , taskDescription    = ""
  , taskSubjectId      = SubjectId "sub-1"
  , taskDueDate        = due
  , taskDifficulty     = diff
  , taskEstimatedHours = 2
  , taskStatus         = status
  , taskTagIds         = []
  }

urgencyTests :: TestTree
urgencyTests = testGroup "urgencia"
  [ testCase "vencida => 50" $
      urgencyPoints today (fromGregorian 2026 11 30) @?= 50
  , testCase "vence hoy => 50" $
      urgencyPoints today today @?= 50
  , testCase "vence en 2 dias => 40" $
      urgencyPoints today (fromGregorian 2026 12 3) @?= 40
  , testCase "vence en 5 dias => 30" $
      urgencyPoints today (fromGregorian 2026 12 6) @?= 30
  , testCase "vence en 10 dias => 20" $
      urgencyPoints today (fromGregorian 2026 12 11) @?= 20
  , testCase "vence en 20 dias => 10" $
      urgencyPoints today (fromGregorian 2026 12 21) @?= 10
  ]

scoreTests :: TestTree
scoreTests = testGroup "puntuacion"
  [ testCase "dificultad 3 => 30 puntos" $
      difficultyPoints (mkTaskOn today Diff3 Pending) @?= 30
  , testCase "Prioridad = Urgencia + Dificultad*10" $ do
      let task = mkTaskOn (fromGregorian 2026 12 3) Diff5 Pending
      -- urgencia 40 + 50 = 90
      priorityScore today task @?= 90
  , testCase "assessTask rellena score y razon" $ do
      let task = mkTaskOn today Diff2 Pending
          a = assessTask today task
      assessedScore a @?= 70  -- 50 + 20
      assessedLevel a @?= Medium
      assertBool "razon no vacia" (not (null (show (assessedReason a))))
  ]

classificationTests :: TestTree
classificationTests = testGroup "clasificacion"
  [ testCase "80-100 alta" $ do
      classifyPriority 80 @?= High
      classifyPriority 100 @?= High
  , testCase "50-79 media" $ do
      classifyPriority 50 @?= Medium
      classifyPriority 79 @?= Medium
  , testCase "menos de 50 baja" $ do
      classifyPriority 49 @?= Low
      classifyPriority 10 @?= Low
  ]

orderingTests :: TestTree
orderingTests = testGroup "ordenamiento"
  [ testCase "ordena de mayor a menor puntuacion" $ do
      let low = mkTaskOn (fromGregorian 2026 12 21) Diff1 Pending  -- 10+10=20
          mid = mkTaskOn (fromGregorian 2026 12 6) Diff2 Pending   -- 30+20=50
          hi  = mkTaskOn today Diff5 Pending                       -- 50+50=100
          ranked = sortByPriorityDesc (assessPendingTasks today [low, hi, mid])
      map assessedScore ranked @?= [100, 50, 20]
  ]

pendingOnlyTests :: TestTree
pendingOnlyTests = testGroup "solo pendientes"
  [ testCase "completadas no aparecen como prioritarias" $ do
      let pending = mkTaskOn today Diff5 Pending
          done    = (mkTaskOn today Diff5 Completed) { taskId = TaskId "done" }
          assessed = assessPendingTasks today [pending, done]
      length assessed @?= 1
      length (highPriorityTasks today [pending, done]) @?= 1
      case assessed of
        (a:_) -> taskStatus (assessedTask a) @?= Pending
        []    -> error "se esperaba una evaluacion"
  ]
