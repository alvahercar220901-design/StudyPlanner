{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas de persistencia JSON (Etapa 2).
module StorageSpec (tests) where

import Control.Exception (IOException, bracket, catch)
import Data.Time (fromGregorian)
import Data.Time.Clock.POSIX (getPOSIXTime)
import System.Directory
  ( createDirectoryIfMissing
  , doesFileExist
  , getTemporaryDirectory
  , removeDirectoryRecursive
  )
import System.FilePath ((</>))
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), assertBool, assertFailure, testCase)

import Models.Schedule
  ( DayOfWeek (..)
  , defaultAvailability
  , hoursFor
  , setHours
  )
import Models.Subject (Subject (..), SubjectId (..))
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  )
import Storage.JsonStorage
  ( AppData (..)
  , StorageError (..)
  , availabilityFile
  , emptyAppData
  , initializeStorage
  , loadAppData
  , loadAvailability
  , loadSubjects
  , loadTasks
  , saveAppData
  , saveAvailability
  , saveSubjects
  , saveTasks
  , subjectsFile
  , subtasksFile
  , tagsFile
  , tasksFile
  )
import Storage.Schema (metaFile)


tests :: TestTree
tests = testGroup "Storage.JsonStorage"
  [ testCase "inicializa archivos ausentes" $ withTempDir $ \dir -> do
      result <- initializeStorage dir
      case result of
        Left err -> assertFailure (show err)
        Right () -> do
          assertBool "subjects.json" =<< doesFileExist (subjectsFile dir)
          assertBool "tasks.json" =<< doesFileExist (tasksFile dir)
          assertBool "availability.json" =<< doesFileExist (availabilityFile dir)
          assertBool "subtasks.json" =<< doesFileExist (subtasksFile dir)
          assertBool "tags.json" =<< doesFileExist (tagsFile dir)
          assertBool "meta.json" =<< doesFileExist (metaFile dir)
          subjects <- loadSubjects dir
          subjects @?= Right []
          tasks <- loadTasks dir
          tasks @?= Right []
          avail <- loadAvailability dir
          case avail of
            Right a -> hoursFor Monday a @?= 2
            Left e  -> assertFailure (show e)

  , testCase "guarda y recupera materias" $ withTempDir $ \dir -> do
      _ <- initializeStorage dir
      let subject = Subject (SubjectId "sub-math") "Matemáticas" (Just "Análisis")
      saveResult <- saveSubjects dir [subject]
      saveResult @?= Right ()
      loaded <- loadSubjects dir
      loaded @?= Right [subject]

  , testCase "guarda y recupera actividades" $ withTempDir $ \dir -> do
      _ <- initializeStorage dir
      let task = sampleTask
      saveResult <- saveTasks dir [task]
      saveResult @?= Right ()
      loaded <- loadTasks dir
      loaded @?= Right [task]

  , testCase "guarda y recupera disponibilidad" $ withTempDir $ \dir -> do
      _ <- initializeStorage dir
      let avail = setHours Saturday 4 defaultAvailability
      saveResult <- saveAvailability dir avail
      saveResult @?= Right ()
      loaded <- loadAvailability dir
      loaded @?= Right avail

  , testCase "persiste AppData tras reinicio simulado" $ withTempDir $ \dir -> do
      let subject = Subject (SubjectId "sub-1") "Física" Nothing
          task    = sampleTask
          avail   = setHours Sunday 1.5 defaultAvailability
          app     = emptyAppData
            { appSubjects     = [subject]
            , appTasks        = [task]
            , appAvailability = avail
            }
      saveResult <- saveAppData dir app
      saveResult @?= Right ()
      -- "Reinicio": nueva carga sin reutilizar el valor en memoria.
      loaded <- loadAppData dir
      loaded @?= Right app

  , testCase "decode inválido produce StorageDecodeError" $ withTempDir $ \dir -> do
      _ <- initializeStorage dir
      writeFile (subjectsFile dir) "{ not-valid-json"
      loaded <- loadSubjects dir
      case loaded of
        Left (StorageDecodeError path _) ->
          assertBool "ruta correcta" (path == subjectsFile dir)
        Left other -> assertFailure $ "se esperaba DecodeError, got: " ++ show other
        Right _    -> assertFailure "se esperaba fallo de decodificación"
  ]

sampleTask :: Task
sampleTask = Task
  { taskId             = TaskId "task-1"
  , taskName           = "Informe lab"
  , taskDescription    = "Práctica 2"
  , taskSubjectId      = SubjectId "sub-1"
  , taskDueDate        = fromGregorian 2026 12 20
  , taskDifficulty     = Diff4
  , taskEstimatedHours = 3
  , taskStatus         = Pending
  , taskTagIds         = []
  }

-- | Directorio temporal exclusivo por prueba.
withTempDir :: (FilePath -> IO a) -> IO a
withTempDir action = do
  base <- getTemporaryDirectory
  t <- getPOSIXTime
  let dir = base </> ("studyplanner-stage2-" ++ show (floor (t * 1000000) :: Integer))
  bracket
    (createDirectoryIfMissing True dir >> pure dir)
    (\d -> removeDirectoryRecursive d `catch` ignoreIO)
    action

ignoreIO :: IOException -> IO ()
ignoreIO _ = pure ()
