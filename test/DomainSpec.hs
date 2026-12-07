{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas de modelos 2.0, validaciones e integridad relacional.
module DomainSpec (tests) where

import Data.Aeson (decode, encode)
import Data.Time (UTCTime (..), fromGregorian, secondsToDiffTime)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertFailure, testCase)

import Models.History
  ( HistoryId (..)
  , HistoryKind (..)
  , mkHistoryEntry
  )
import Models.Integrity
  ( validateAllSubtasks
  , validateAllTags
  , validateAllTimeEntries
  , validateSessionTask
  , validateSubtaskTask
  , validateTaskTags
  , validateTimeEntryTask
  , validateUniqueIds
  )
import Models.StudySession
  ( SessionId (..)
  , SessionStatus (..)
  , SessionType (..)
  , mkStudySession
  , sessionDurationFromRange
  )
import Models.Subject (SubjectId (..))
import Models.Subtask
  ( Subtask (..)
  , SubtaskId (..)
  , mkSubtask
  , sortSubtasks
  , subtasksForTask
  )
import Models.Tag
  ( Tag (..)
  , TagId (..)
  , mkTag
  )
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  )
import Models.TimeEntry
  ( TimeEntryId (..)
  , mkTimeEntry
  , totalMinutesForTask
  )
import Models.Validation (ValidationError (..))

tests :: TestTree
tests = testGroup "Domain 2.0"
  [ constructionTests
  , validationTests
  , jsonTests
  , integrityTests
  ]

sampleTask :: Task
sampleTask = Task
  { taskId             = TaskId "task-1"
  , taskName           = "Informe"
  , taskDescription    = ""
  , taskSubjectId      = SubjectId "sub-1"
  , taskDueDate        = fromGregorian 2026 12 20
  , taskDifficulty     = Diff3
  , taskEstimatedHours = 2
  , taskStatus         = Pending
  , taskTagIds         = []
  }

t0 :: UTCTime
t0 = UTCTime (fromGregorian 2026 12 7) (secondsToDiffTime 3600)

t1 :: UTCTime
t1 = UTCTime (fromGregorian 2026 12 7) (secondsToDiffTime 5400) -- +30 min

constructionTests :: TestTree
constructionTests = testGroup "construcción"
  [ testCase "subtareas ordenadas por order" $
      case (mkSubtask (SubtaskId "a") "A" Nothing Pending 2 (TaskId "task-1")
           , mkSubtask (SubtaskId "b") "B" Nothing Pending 0 (TaskId "task-1")) of
        (Right a, Right b) ->
          map subtaskId (sortSubtasks [a, b]) @?= [SubtaskId "b", SubtaskId "a"]
        _ -> assertFailure "mkSubtask falló"

  , testCase "etiqueta válida" $
      case mkTag (TagId "tag-1") "Urgente" "#C0392B" (Just "  ") of
        Right tag -> do
          tagName tag @?= "Urgente"
          tagDescription tag @?= Nothing
        Left err -> assertFailure (show err)

  , testCase "time entry y total de minutos" $
      case mkTimeEntry (TimeEntryId "te-1") (TaskId "task-1")
                       (fromGregorian 2026 12 7) 45 (Just "pomodoro") of
        Right e -> totalMinutesForTask (TaskId "task-1") [e] @?= 45
        Left err -> assertFailure (show err)

  , testCase "sesión con intervalo coherente" $
      case mkStudySession (SessionId "s1") (TaskId "task-1") t0 (Just t1)
                          30 SessionStudy SessionCompleted of
        Right _ -> sessionDurationFromRange t0 t1 @?= Right 30
        Left err -> assertFailure (show err)

  , testCase "historial con minutos opcionales" $
      case mkHistoryEntry (HistoryId "h1") HistoryTimeLogged t0
                          (Just (TaskId "task-1")) "45 min" (Just 45) of
        Right _ -> pure ()
        Left err -> assertFailure (show err)
  ]

validationTests :: TestTree
validationTests = testGroup "validaciones"
  [ testCase "orden negativo de subtarea" $
      mkSubtask (SubtaskId "x") "X" Nothing Pending (-1) (TaskId "task-1")
        @?= Left (InvalidOrder (-1))

  , testCase "duración de tiempo no positiva" $
      mkTimeEntry (TimeEntryId "te") (TaskId "task-1")
                  (fromGregorian 2026 12 7) 0 Nothing
        @?= Left (NonPositiveDuration 0)

  , testCase "fin anterior al inicio" $
      sessionDurationFromRange t1 t0
        @?= Left (InvalidTimeRange "el fin es anterior al inicio")

  , testCase "sesión con fin anterior al inicio" $
      mkStudySession (SessionId "s") (TaskId "task-1") t1 (Just t0)
                     10 SessionStudy SessionCompleted
        @?= Left (InvalidTimeRange "el fin de la sesión es anterior al inicio")

  , testCase "historial con minutos inválidos" $
      mkHistoryEntry (HistoryId "h") HistorySessionFinished t0 Nothing "x" (Just 0)
        @?= Left (NonPositiveDuration 0)

  , testCase "etiqueta sin color" $
      mkTag (TagId "t") "Nombre" "  " Nothing
        @?= Left (EmptyName "el color de la etiqueta")
  ]

jsonTests :: TestTree
jsonTests = testGroup "JSON"
  [ testCase "Task 1.0 sin taskTagIds decodifica a []" $
      let raw = "{\"taskId\":\"task-1\",\"taskName\":\"T\",\"taskDescription\":\"\",\
                \\"taskSubjectId\":\"sub-1\",\"taskDueDate\":\"2026-12-20\",\
                \\"taskDifficulty\":3,\"taskEstimatedHours\":2,\"taskStatus\":\"pending\"}"
      in case decode raw of
           Just t  -> taskTagIds (t :: Task) @?= []
           Nothing -> assertFailure "decode falló"

  , testCase "round-trip Subtask" $
      case mkSubtask (SubtaskId "st-1") "Paso 1" (Just "detalle") Pending 1 (TaskId "task-1") of
        Right s -> decode (encode s) @?= Just s
        Left e  -> assertFailure (show e)

  , testCase "round-trip Tag" $
      case mkTag (TagId "tag-1") "Examen" "#2F6FED" Nothing of
        Right tag -> decode (encode tag) @?= Just tag
        Left e    -> assertFailure (show e)

  , testCase "round-trip TimeEntry" $
      case mkTimeEntry (TimeEntryId "te-1") (TaskId "task-1")
                       (fromGregorian 2026 12 7) 25 Nothing of
        Right e -> decode (encode e) @?= Just e
        Left err -> assertFailure (show err)

  , testCase "round-trip StudySession" $
      case mkStudySession (SessionId "s1") (TaskId "task-1") t0 (Just t1)
                          30 SessionBreak SessionCompleted of
        Right s -> decode (encode s) @?= Just s
        Left e  -> assertFailure (show e)

  , testCase "round-trip HistoryEntry" $
      case mkHistoryEntry (HistoryId "h1") HistoryTaskCompleted t0
                          (Just (TaskId "task-1")) "completada" Nothing of
        Right h -> decode (encode h) @?= Just h
        Left e  -> assertFailure (show e)
  ]

integrityTests :: TestTree
integrityTests = testGroup "integridad"
  [ testCase "subtarea sin actividad padre" $
      case mkSubtask (SubtaskId "st") "X" Nothing Pending 0 (TaskId "missing") of
        Right sub -> validateSubtaskTask [sampleTask] sub
                       @?= Left (UnknownTask "missing")
        Left e -> assertFailure (show e)

  , testCase "subtarea con padre válido" $
      case mkSubtask (SubtaskId "st") "X" Nothing Pending 0 (TaskId "task-1") of
        Right sub -> validateSubtaskTask [sampleTask] sub @?= Right sub
        Left e -> assertFailure (show e)

  , testCase "time entry con actividad inexistente" $
      case mkTimeEntry (TimeEntryId "te") (TaskId "nope")
                       (fromGregorian 2026 12 7) 10 Nothing of
        Right e -> validateTimeEntryTask [sampleTask] e
                     @?= Left (UnknownTask "nope")
        Left err -> assertFailure (show err)

  , testCase "sesión con actividad inexistente" $
      case mkStudySession (SessionId "s") (TaskId "nope") t0 Nothing
                          15 SessionStudy SessionActive of
        Right s -> validateSessionTask [sampleTask] s
                     @?= Left (UnknownTask "nope")
        Left e -> assertFailure (show e)

  , testCase "etiqueta desconocida en task" $
      let task = sampleTask { taskTagIds = [TagId "ghost"] }
      in validateTaskTags [] task @?= Left (UnknownTag "ghost")

  , testCase "ids de subtarea duplicados" $
      case mkSubtask (SubtaskId "dup") "A" Nothing Pending 0 (TaskId "task-1") of
        Right sub ->
          validateAllSubtasks [sampleTask] [sub, sub]
            @?= Left (DuplicateId "subtarea")
        Left e -> assertFailure (show e)

  , testCase "nombres de etiqueta duplicados" $
      case (mkTag (TagId "1") "Mismo" "#111111" Nothing
           , mkTag (TagId "2") "Mismo" "#222222" Nothing) of
        (Right a, Right b) -> validateAllTags [a, b] @?= Left DuplicateTagName
        _ -> assertFailure "mkTag"

  , testCase "filtro subtareas por tarea" $
      case (mkSubtask (SubtaskId "a") "A" Nothing Pending 0 (TaskId "task-1")
           , mkSubtask (SubtaskId "b") "B" Nothing Pending 0 (TaskId "other")) of
        (Right a, Right b) -> length (subtasksForTask (TaskId "task-1") [a, b]) @?= 1
        _ -> assertFailure "mkSubtask"

  , testCase "validateUniqueIds OK" $
      validateUniqueIds "x" id ["a", "b" :: String] @?= Right ()

  , testCase "validateAllTimeEntries OK" $
      case mkTimeEntry (TimeEntryId "te") (TaskId "task-1")
                       (fromGregorian 2026 12 7) 10 Nothing of
        Right e -> validateAllTimeEntries [sampleTask] [e] @?= Right ()
        Left err -> assertFailure (show err)
  ]
