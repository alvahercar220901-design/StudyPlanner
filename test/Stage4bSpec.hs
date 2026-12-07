{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas Etapa 4B: filtros, calendario, foco, subtareas.
module Stage4bSpec (tests) where

import Data.Text (Text)
import Data.Time
  ( Day
  , UTCTime (..)
  , addUTCTime
  , fromGregorian
  , secondsToDiffTime
  )
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertBool, testCase)

import Logic.Calendar
  ( calendarMonth
  , cellInMonth
  , tasksOnDay
  , weekDays
  )
import Logic.Focus
  ( FocusPhase (..)
  , FocusState (..)
  , accumulateOnPause
  , displayedSeconds
  , elapsedSeconds
  , idleFocus
  , progressTowardGoal
  )
import Logic.Priority (PriorityLevel (..))
import Logic.TaskFilter
  ( TaskFilter (..)
  , applyTaskFilter
  , emptyTaskFilter
  )
import Models.StudySession
  ( SessionId (..)
  , SessionStatus (..)
  , SessionType (..)
  , StudySession (..)
  , mkOpenSession
  )
import Models.Subtask
  ( SubtaskId (..)
  , mkSubtask
  , subtaskProgress
  )
import Models.Subject (SubjectId (..))
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  )

tests :: TestTree
tests = testGroup "Stage4b"
  [ filterTests
  , calendarTests
  , focusTests
  , subtaskTests
  , openSessionTests
  ]

today :: Day
today = fromGregorian 2026 12 7

mk :: Text -> TaskStatus -> Difficulty -> Day -> Task
mk tid st diff due = Task
  { taskId = TaskId tid
  , taskName = tid
  , taskDescription = ""
  , taskSubjectId = SubjectId "s1"
  , taskDueDate = due
  , taskDifficulty = diff
  , taskEstimatedHours = 2
  , taskStatus = st
  , taskTagIds = []
  }

filterTests :: TestTree
filterTests = testGroup "TaskFilter"
  [ testCase "empty filter preserves all" $
      length (applyTaskFilter today emptyTaskFilter
        [mk "a" Pending Diff5 (fromGregorian 2026 12 8)
        , mk "b" Completed Diff1 (fromGregorian 2026 12 20)]) @?= 2

  , testCase "filtra por estado" $
      length (applyTaskFilter today
        emptyTaskFilter { tfStatus = Just Pending }
        [mk "a" Pending Diff3 (fromGregorian 2026 12 8)
        , mk "b" InProgress Diff3 (fromGregorian 2026 12 8)]) @?= 1

  , testCase "filtra por prioridad alta" $
      let high = mk "h" Pending Diff5 (fromGregorian 2026 12 8)
          low  = mk "l" Pending Diff1 (fromGregorian 2026 12 28)
          xs = applyTaskFilter today
                 emptyTaskFilter { tfPriority = Just High }
                 [high, low]
      in length xs @?= 1
  ]

calendarTests :: TestTree
calendarTests = testGroup "Calendar"
  [ testCase "rejilla mensual diciembre 2026" $
      length (filter cellInMonth (calendarMonth today)) @?= 31

  , testCase "weekDays tiene 7 dias" $
      length (weekDays today) @?= 7

  , testCase "tasksOnDay" $
      length (tasksOnDay today
        [mk "a" Pending Diff2 today
        , mk "b" Pending Diff2 (fromGregorian 2026 12 8)]) @?= 1
  ]

focusTests :: TestTree
focusTests = testGroup "Focus"
  [ testCase "elapsedSeconds usa reloj de pared" $
      let t0 = UTCTime today (secondsToDiffTime 0)
          t1 = addUTCTime 125 t0
      in elapsedSeconds t0 t1 @?= 125

  , testCase "accumulateOnPause congela tramo" $
      let t0 = UTCTime today (secondsToDiffTime 0)
          t1 = addUTCTime 90 t0
          st = idleFocus
                 { focusPhase = FocusRunning
                 , focusSegmentStart = Just t0
                 , focusAccumSeconds = 30
                 }
          paused = accumulateOnPause st t1
      in do
        focusPhase paused @?= FocusPaused
        focusAccumSeconds paused @?= 120
        displayedSeconds paused t1 @?= 120

  , testCase "progreso hacia meta" $
      let t0 = UTCTime today (secondsToDiffTime 0)
          st = idleFocus
                 { focusPhase = FocusRunning
                 , focusSegmentStart = Just t0
                 , focusGoalMinutes = 2
                 }
          t1 = addUTCTime 60 t0
      in progressTowardGoal st t1 @?= Just 50
  ]

subtaskTests :: TestTree
subtaskTests = testGroup "Subtask progress"
  [ testCase "lista vacia = 0" $
      subtaskProgress [] @?= (0, 0, 0)

  , testCase "porcentaje parcial" $
      case ( mkSubtask (SubtaskId "1") "a" Nothing Completed 0 (TaskId "t")
           , mkSubtask (SubtaskId "2") "b" Nothing Pending 1 (TaskId "t")
           ) of
        (Right a, Right b) ->
          let (d, tot, pct) = subtaskProgress [a, b]
          in do
            d @?= 1
            tot @?= 2
            assertBool "50%" (abs (pct - 50) < 1e-9)
        _ -> error "mkSubtask"
  ]

openSessionTests :: TestTree
openSessionTests = testGroup "mkOpenSession"
  [ testCase "permite acumulado 0 activa" $
      let t0 = UTCTime today (secondsToDiffTime 0)
      in case mkOpenSession (SessionId "s1") (TaskId "t1") t0 0 SessionStudy SessionActive of
           Right s -> sessionDurationMinutes s @?= 0
           Left e  -> error (show e)

  , testCase "rechaza completed" $
      let t0 = UTCTime today (secondsToDiffTime 0)
      in case mkOpenSession (SessionId "s1") (TaskId "t1") t0 5 SessionStudy SessionCompleted of
           Left _  -> pure ()
           Right _ -> error "debia fallar"
  ]
