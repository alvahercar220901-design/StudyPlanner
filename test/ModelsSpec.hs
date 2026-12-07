{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas de modelos, validación y serialización JSON (Etapa 2).
module ModelsSpec (tests) where

import Data.Aeson (decode, encode)
import Data.Time (fromGregorian)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertFailure, testCase)

import Models.Schedule
  ( DayOfWeek (..)
  , defaultAvailability
  , emptyAvailability
  , hoursFor
  , mkWeeklyAvailability
  , setHours
  , validateAvailability
  )
import Models.Subject
  ( Subject (..)
  , SubjectId (..)
  , findSubjectById
  , mkSubject
  )
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  , completedTasks
  , difficultyToInt
  , inProgressTasks
  , mkDifficulty
  , mkTask
  , pendingTasks
  , todoTasks
  , validateTaskSubject
  )
import Models.Validation (ValidationError (..))

tests :: TestTree
tests = testGroup "Models"
  [ validationTests
  , jsonRoundTripTests
  , queryTests
  ]

sampleSubject :: Subject
sampleSubject = Subject
  { subjectId          = SubjectId "sub-1"
  , subjectName        = "Álgebra"
  , subjectDescription = Just "Curso básico"
  }

sampleTask :: Task
sampleTask = Task
  { taskId             = TaskId "task-1"
  , taskName           = "Tarea 1"
  , taskDescription    = "Ejercicios"
  , taskSubjectId      = SubjectId "sub-1"
  , taskDueDate        = fromGregorian 2026 12 15
  , taskDifficulty     = Diff3
  , taskEstimatedHours = 2.5
  , taskStatus         = Pending
  , taskTagIds         = []
  }

validationTests :: TestTree
validationTests = testGroup "validación"
  [ testCase "materia sin nombre es inválida" $
      mkSubject (SubjectId "s1") "   " Nothing @?= Left (EmptyName "la materia")

  , testCase "materia válida" $
      case mkSubject (SubjectId "s1") " Cálculo " (Just "  ") of
        Right s -> do
          subjectName s @?= "Cálculo"
          subjectDescription s @?= Nothing
        Left err -> assertFailure (show err)

  , testCase "dificultad fuera de rango" $
      mkDifficulty 0 @?= Left (DifficultyOutOfRange 0)

  , testCase "dificultad 5 = Diff5" $
      mkDifficulty 5 @?= Right Diff5

  , testCase "difficultyToInt Diff4 = 4" $
      difficultyToInt Diff4 @?= 4

  , testCase "horas estimadas no positivas" $
      mkTask (TaskId "t1") "X" "" (SubjectId "sub-1")
             (fromGregorian 2026 1 1) Diff1 0 Pending
        @?= Left (NonPositiveDuration 0)

  , testCase "actividad con materia inexistente" $
      validateTaskSubject [] sampleTask
        @?= Left (UnknownSubject "sub-1")

  , testCase "actividad con materia existente" $
      validateTaskSubject [sampleSubject] sampleTask @?= Right sampleTask

  , testCase "disponibilidad negativa" $
      validateAvailability (setHours Monday (-1) emptyAvailability)
        @?= Left (NegativeAvailability "monday" (-1))

  , testCase "mkWeeklyAvailability válida" $
      case mkWeeklyAvailability [(Monday, 3), (Tuesday, 1)] of
        Right a -> hoursFor Monday a @?= 3
        Left e  -> assertFailure (show e)
  ]

jsonRoundTripTests :: TestTree
jsonRoundTripTests = testGroup "JSON round-trip"
  [ testCase "Subject" $
      decode (encode sampleSubject) @?= Just sampleSubject

  , testCase "Task" $
      decode (encode sampleTask) @?= Just sampleTask

  , testCase "TaskStatus ADT" $ do
      decode (encode Pending) @?= Just Pending
      decode (encode InProgress) @?= Just InProgress
      decode (encode Completed) @?= Just Completed
      decode "\"in_progress\"" @?= Just InProgress

  , testCase "Difficulty como número 1-5" $ do
      encode Diff1 @?= "1"
      encode Diff5 @?= "5"
      decode "3" @?= Just Diff3

  , testCase "WeeklyAvailability" $
      decode (encode defaultAvailability) @?= Just defaultAvailability

  , testCase "lista de materias" $
      decode (encode [sampleSubject]) @?= Just [sampleSubject]
  ]

queryTests :: TestTree
queryTests = testGroup "consultas puras"
  [ testCase "findSubjectById" $
      findSubjectById (SubjectId "sub-1") [sampleSubject] @?= Just sampleSubject

  , testCase "pendingTasks / completedTasks / Kanban columns" $ do
      let done = sampleTask { taskStatus = Completed }
          prog = sampleTask { taskId = TaskId "task-2", taskStatus = InProgress }
          xs   = [sampleTask, done, prog]
      length (pendingTasks xs) @?= 2
      length (todoTasks xs) @?= 1
      length (inProgressTasks xs) @?= 1
      length (completedTasks xs) @?= 1
      case pendingTasks xs of
        (t:_) -> taskId t @?= TaskId "task-1"
        []    -> assertFailure "se esperaba al menos una pendiente"
  ]
