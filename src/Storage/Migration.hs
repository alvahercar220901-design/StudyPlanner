{-# LANGUAGE OverloadedStrings #-}

-- | Migración explícita e idempotente del directorio de datos JSON.
--
-- Flujo:
--
-- 1. Detectar versión ('detectSchemaVersion').
-- 2. Aplicar pasos 1→2 … hasta 'currentSchemaVersion'.
-- 3. Reejecutar no altera datos ya migrados (idempotencia).
--
-- Reglas de seguridad:
--
-- * Nunca sobrescribe @subjects.json@ \/ @tasks.json@ \/ @availability.json@
--   con listas vacías.
-- * Solo crea archivos ausentes de colecciones nuevas.
-- * Si @meta.json@ está corrupto, falla sin tocar el resto.
--
-- Cómo añadir la versión N+1: ver Haddock de 'Storage.Schema'.
module Storage.Migration
  ( detectSchemaVersion
  , migrateDataDir
  , migrateToVersion2
  ) where

import Control.Exception (IOException, try)
import Data.Aeson (ToJSON, eitherDecode)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as LBS
import System.Directory (doesFileExist)

import Models.History (HistoryEntry)
import Models.StudySession (StudySession)
import Models.Subtask (Subtask)
import Models.Tag (Tag)
import Models.TimeEntry (TimeEntry)
import Storage.Atomic (ensureDataDirectory, writeJsonAtomic)
import Storage.Error (StorageError (..))
import Storage.Schema
  ( SchemaMeta (..)
  , SchemaVersion
  , currentSchemaVersion
  , historyFile
  , metaFile
  , schemaVersion1
  , schemaVersion2
  , sessionsFile
  , subtasksFile
  , tagsFile
  , timeEntriesFile
  )

-- | Detecta la versión efectiva del directorio.
--
-- * @meta.json@ válido → su 'schemaVersion'.
-- * Sin meta (layout StudyPlanner 1.0) → versión 1.
detectSchemaVersion :: FilePath -> IO (Either StorageError SchemaVersion)
detectSchemaVersion dir = do
  let metaPath = metaFile dir
  hasMeta <- doesFileExist metaPath
  if not hasMeta
    then pure (Right schemaVersion1)
    else do
      rawResult <- try (BS.readFile metaPath) :: IO (Either IOException BS.ByteString)
      pure $ case rawResult of
        Left ex -> Left (StorageIOError metaPath (show ex))
        Right raw -> case eitherDecode (LBS.fromStrict raw) of
          Left msg -> Left (StorageDecodeError metaPath msg)
          Right (SchemaMeta v)
            | v > 0 -> Right v
            | otherwise ->
                Left (StorageDecodeError metaPath "schemaVersion debe ser > 0")

-- | Aplica migraciones hasta 'currentSchemaVersion'.
--
-- Idempotente respecto a los JSON de negocio ya presentes.
migrateDataDir :: FilePath -> IO (Either StorageError SchemaVersion)
migrateDataDir dir = do
  dirResult <- ensureDataDirectory dir
  case dirResult of
    Left err -> pure (Left err)
    Right () -> do
      detected <- detectSchemaVersion dir
      case detected of
        Left err -> pure (Left err)
        Right v  -> advance v
  where
    advance v
      | v > currentSchemaVersion =
          pure $ Left $ StorageDecodeError (metaFile dir) $
            "schemaVersion " ++ show v
              ++ " es más nueva que esta aplicación ("
              ++ show currentSchemaVersion ++ ")"
      | v == currentSchemaVersion = do
          step <- migrateToVersion2 dir
          pure $ fmap (const currentSchemaVersion) step
      | v == schemaVersion1 = do
          step <- migrateToVersion2 dir
          case step of
            Left err -> pure (Left err)
            Right () -> advance schemaVersion2
      | otherwise =
          pure $ Left $ StorageDecodeError (metaFile dir) $
            "schemaVersion no soportada: " ++ show v

-- | Migración 1 → 2: colecciones nuevas vacías + @meta.json@ = 2.
--
-- No modifica subjects\/tasks\/availability existentes.
migrateToVersion2 :: FilePath -> IO (Either StorageError ())
migrateToVersion2 dir = do
  dirResult <- ensureDataDirectory dir
  case dirResult of
    Left err -> pure (Left err)
    Right () ->
      ensureMissing (subtasksFile dir) ([] :: [Subtask]) $
      ensureMissing (tagsFile dir) ([] :: [Tag]) $
      ensureMissing (timeEntriesFile dir) ([] :: [TimeEntry]) $
      ensureMissing (sessionsFile dir) ([] :: [StudySession]) $
      ensureMissing (historyFile dir) ([] :: [HistoryEntry]) $
      writeMetaIfNeeded dir schemaVersion2

ensureMissing
  :: ToJSON a
  => FilePath
  -> a
  -> IO (Either StorageError ())
  -> IO (Either StorageError ())
ensureMissing path value next = do
  exists <- doesFileExist path
  if exists
    then next
    else do
      result <- writeJsonAtomic path value
      case result of
        Left err -> pure (Left err)
        Right () -> next

writeMetaIfNeeded :: FilePath -> SchemaVersion -> IO (Either StorageError ())
writeMetaIfNeeded dir target = do
  let path = metaFile dir
  exists <- doesFileExist path
  if not exists
    then writeJsonAtomic path (SchemaMeta target)
    else do
      rawResult <- try (BS.readFile path) :: IO (Either IOException BS.ByteString)
      case rawResult of
        Left ex -> pure $ Left (StorageIOError path (show ex))
        Right raw -> case eitherDecode (LBS.fromStrict raw) of
          Left msg -> pure $ Left (StorageDecodeError path msg)
          Right (SchemaMeta v)
            | v == target -> pure (Right ())
            | v < target  -> writeJsonAtomic path (SchemaMeta target)
            | otherwise   ->
                pure $ Left $ StorageDecodeError path $
                  "no se puede degradar schemaVersion de "
                    ++ show v ++ " a " ++ show target
