{-# LANGUAGE OverloadedStrings #-}

-- | Pruebas de preparacion de datos de usuario (Etapa Windows).
module PathsSpec (tests) where

import Control.Exception (IOException, bracket, catch)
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

import Storage.JsonStorage (AppData (..), loadAppData, subjectsFile)
import Storage.Paths (prepareUserDataDir)

tests :: TestTree
tests = testGroup "Storage.Paths"
  [ testCase "no sobrescribe JSON de usuario existentes" $ withTempDir $ \dir -> do
      let user = dir </> "user"
          seed = dir </> "seed"
      createDirectoryIfMissing True user
      createDirectoryIfMissing True seed
      writeFile (subjectsFile user) "[{\"subjectId\":\"keep\",\"subjectName\":\"Keep\",\"subjectDescription\":null}]\n"
      writeFile (subjectsFile seed) "[]\n"
      result <- prepareUserDataDir user seed
      case result of
        Left err -> assertFailure (show err)
        Right () -> do
          raw <- readFile (subjectsFile user)
          assertBool "debe conservar keep" ("keep" `elem` words (map dash raw))
          loaded <- loadAppData user
          case loaded of
            Right app -> length (appSubjects app) @?= 1
            Left e -> assertFailure (show e)

  , testCase "copia semilla solo si faltan archivos" $ withTempDir $ \dir -> do
      let user = dir </> "user2"
          seed = dir </> "seed2"
      createDirectoryIfMissing True seed
      writeFile (subjectsFile seed) "[]\n"
      result <- prepareUserDataDir user seed
      case result of
        Left err -> assertFailure (show err)
        Right () -> do
          assertBool "subjects" =<< doesFileExist (subjectsFile user)
          loaded <- loadAppData user
          case loaded of
            Right _ -> pure ()
            Left e -> assertFailure (show e)
  ]

dash :: Char -> Char
dash c = if c == ',' || c == '[' || c == ']' || c == '{' || c == '}' || c == ':' || c == '"'
           then ' '
           else c

withTempDir :: (FilePath -> IO a) -> IO a
withTempDir action = do
  base <- getTemporaryDirectory
  t <- getPOSIXTime
  let dir = base </> ("studyplanner-paths-" ++ show (floor (t * 1000000) :: Integer))
  bracket
    (createDirectoryIfMissing True dir >> pure dir)
    (\d -> removeDirectoryRecursive d `catch` ignoreIO)
    action

ignoreIO :: IOException -> IO ()
ignoreIO _ = pure ()
