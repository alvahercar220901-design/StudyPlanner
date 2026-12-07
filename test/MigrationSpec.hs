{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas de versionado y migración de esquema JSON.
module MigrationSpec (tests) where

import Control.Exception (IOException, bracket, catch)
import Data.Aeson (encode)
import qualified Data.ByteString.Lazy as LBS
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

import Models.Subject (Subject (..), SubjectId (..))
import Models.Task (Task (..), taskName, taskTagIds)
import Storage.JsonStorage
  ( AppData (..)
  , historyFile
  , loadAppData
  , loadSubjects
  , loadTasks
  , sessionsFile
  , subjectsFile
  , subtasksFile
  , tagsFile
  , tasksFile
  , timeEntriesFile
  )
import Storage.Migration (detectSchemaVersion, migrateDataDir)
import Storage.Schema
  ( SchemaMeta (..)
  , currentSchemaVersion
  , metaFile
  , schemaVersion1
  , schemaVersion2
  )

tests :: TestTree
tests = testGroup "Storage.Migration"
  [ testCase "layout 1.0 sin meta se detecta como v1" $ withTempDir $ \dir -> do
      writeSubjectsTasks dir
      detected <- detectSchemaVersion dir
      detected @?= Right schemaVersion1

  , testCase "migra 1→2 creando colecciones y meta" $ withTempDir $ \dir -> do
      writeSubjectsTasks dir
      result <- migrateDataDir dir
      case result of
        Left err -> assertFailure (show err)
        Right v -> do
          v @?= schemaVersion2
          assertBool "meta" =<< doesFileExist (metaFile dir)
          assertBool "subtasks" =<< doesFileExist (subtasksFile dir)
          assertBool "tags" =<< doesFileExist (tagsFile dir)
          assertBool "time_entries" =<< doesFileExist (timeEntriesFile dir)
          assertBool "sessions" =<< doesFileExist (sessionsFile dir)
          assertBool "history" =<< doesFileExist (historyFile dir)
          subjects <- loadSubjects dir
          subjects @?= Right [v1Subject]
          tasks <- loadTasks dir
          case tasks of
            Right [t] -> do
              taskName t @?= "Lista"
              taskTagIds t @?= []
            other -> assertFailure (show other)

  , testCase "migración repetida es idempotente" $ withTempDir $ \dir -> do
      writeSubjectsTasks dir
      r1 <- migrateDataDir dir
      r1 @?= Right currentSchemaVersion
      beforeSubjects <- LBS.readFile (subjectsFile dir)
      beforeTasks <- LBS.readFile (tasksFile dir)
      beforeMeta <- LBS.readFile (metaFile dir)
      r2 <- migrateDataDir dir
      r2 @?= Right currentSchemaVersion
      afterSubjects <- LBS.readFile (subjectsFile dir)
      afterTasks <- LBS.readFile (tasksFile dir)
      afterMeta <- LBS.readFile (metaFile dir)
      afterSubjects @?= beforeSubjects
      afterTasks @?= beforeTasks
      afterMeta @?= beforeMeta

  , testCase "loadAppData migra y conserva datos 1.0" $ withTempDir $ \dir -> do
      writeSubjectsTasks dir
      loaded <- loadAppData dir
      case loaded of
        Left err -> assertFailure (show err)
        Right app -> do
          appSubjects app @?= [v1Subject]
          length (appTasks app) @?= 1
          appSubtasks app @?= []
          appTags app @?= []
          appTimeEntries app @?= []
          appSessions app @?= []
          appHistory app @?= []
          assertBool "meta tras load" =<< doesFileExist (metaFile dir)

  , testCase "no degrada schemaVersion más nueva" $ withTempDir $ \dir -> do
      createDirectoryIfMissing True dir
      LBS.writeFile (metaFile dir) (encode (SchemaMeta 99) <> "\n")
      result <- migrateDataDir dir
      case result of
        Left _  -> pure ()
        Right v -> assertFailure $ "se esperaba error, got " ++ show v
  ]

v1Subject :: Subject
v1Subject = Subject (SubjectId "sub-demo-1") "Cálculo" (Just "Integrales")

-- | Escribe subjects/tasks como en StudyPlanner 1.0 (sin taskTagIds, sin meta).
writeSubjectsTasks :: FilePath -> IO ()
writeSubjectsTasks dir = do
  createDirectoryIfMissing True dir
  LBS.writeFile (subjectsFile dir) (encode [v1Subject] <> "\n")
  LBS.writeFile (tasksFile dir)
    "[{\"taskId\":\"task-demo-1\",\"taskName\":\"Lista\",\"taskDescription\":\"\",\
    \\"taskSubjectId\":\"sub-demo-1\",\"taskDueDate\":\"2026-12-10\",\
    \\"taskDifficulty\":4,\"taskEstimatedHours\":3.5,\"taskStatus\":\"pending\"}]\n"

withTempDir :: (FilePath -> IO a) -> IO a
withTempDir action = do
  base <- getTemporaryDirectory
  t <- getPOSIXTime
  let dir = base </> ("studyplanner-mig-" ++ show (floor (t * 1000000) :: Integer))
  bracket
    (createDirectoryIfMissing True dir >> pure dir)
    (\d -> removeDirectoryRecursive d `catch` ignoreIO)
    action

ignoreIO :: IOException -> IO ()
ignoreIO _ = pure ()
