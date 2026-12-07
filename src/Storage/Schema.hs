{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Versionado del esquema de persistencia JSON.
--
-- StudyPlanner 1.0 no escribía metadatos de versión: la ausencia de
-- @meta.json@ (o de los archivos nuevos del esquema 2) se interpreta
-- como __versión 1__.
--
-- Cómo añadir una versión futura (p. ej. 3):
--
-- 1. Incrementar 'currentSchemaVersion'.
-- 2. Añadir un paso puro\/I\/O en 'Storage.Migration' (@migrateTo3@).
-- 3. Registrar el paso en la cadena de 'Storage.Migration.migrateDataDir'.
-- 4. Añadir pruebas de migración 2→3 y de idempotencia.
-- 5. Documentar campos nuevos en @README.md@ \/ Haddock.
--
-- Nunca borrar campos desconocidos en lecturas intermedias sin una
-- migración explícita que justifique el cambio.
module Storage.Schema
  ( SchemaVersion
  , SchemaMeta (..)
  , currentSchemaVersion
  , schemaVersion1
  , schemaVersion2
  , metaFile
  , defaultMeta
  , subjectsFile
  , tasksFile
  , availabilityFile
  , subtasksFile
  , tagsFile
  , timeEntriesFile
  , sessionsFile
  , historyFile
  ) where

import Data.Aeson (FromJSON, ToJSON)
import GHC.Generics (Generic)
import System.FilePath ((</>))

-- | Número de versión del esquema de datos en disco.
type SchemaVersion = Int

-- | Metadatos persistidos en @meta.json@.
data SchemaMeta = SchemaMeta
  { schemaVersion :: SchemaVersion
    -- ^ Versión del esquema aplicada al directorio de datos.
  }
  deriving (Eq, Show, Generic)

instance ToJSON SchemaMeta
instance FromJSON SchemaMeta

-- | Versión actual escrita por esta build (StudyPlanner 2.0 datos).
currentSchemaVersion :: SchemaVersion
currentSchemaVersion = schemaVersion2

-- | Esquema StudyPlanner 1.0 (sin meta \/ sin colecciones nuevas).
schemaVersion1 :: SchemaVersion
schemaVersion1 = 1

-- | Esquema con subtareas, etiquetas, tiempo, sesiones e historial.
schemaVersion2 :: SchemaVersion
schemaVersion2 = 2

-- | Ruta de @meta.json@ dentro del directorio de datos.
metaFile :: FilePath -> FilePath
metaFile dir = dir </> "meta.json"

subjectsFile :: FilePath -> FilePath
subjectsFile dir = dir </> "subjects.json"

tasksFile :: FilePath -> FilePath
tasksFile dir = dir </> "tasks.json"

availabilityFile :: FilePath -> FilePath
availabilityFile dir = dir </> "availability.json"

subtasksFile :: FilePath -> FilePath
subtasksFile dir = dir </> "subtasks.json"

tagsFile :: FilePath -> FilePath
tagsFile dir = dir </> "tags.json"

timeEntriesFile :: FilePath -> FilePath
timeEntriesFile dir = dir </> "time_entries.json"

sessionsFile :: FilePath -> FilePath
sessionsFile dir = dir </> "sessions.json"

historyFile :: FilePath -> FilePath
historyFile dir = dir </> "history.json"

-- | Metadatos por defecto para la versión actual.
defaultMeta :: SchemaMeta
defaultMeta = SchemaMeta { schemaVersion = currentSchemaVersion }
