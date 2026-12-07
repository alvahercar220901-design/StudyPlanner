{-# LANGUAGE OverloadedStrings #-}

-- | Persistencia local en archivos JSON.
--
-- Capa de __I/O__ deliberadamente separada de 'Models' y 'Logic'.
-- La escritura usa un fichero temporal + 'renameFile'.
--
-- Archivos bajo el directorio de datos:
--
-- * @meta.json@ — versión de esquema ('Storage.Schema')
-- * @subjects.json@, @tasks.json@, @availability.json@ — esquema 1+
-- * @subtasks.json@, @tags.json@, @time_entries.json@,
--   @sessions.json@, @history.json@ — esquema 2+
module Storage.JsonStorage
  ( StorageError (..)
  , formatStorageError
  , AppData (..)
  , emptyAppData
  , dataDirectory
  , subjectsFile
  , tasksFile
  , availabilityFile
  , subtasksFile
  , tagsFile
  , timeEntriesFile
  , sessionsFile
  , historyFile
  , ensureDataDirectory
  , initializeStorage
  , loadSubjects
  , saveSubjects
  , loadTasks
  , saveTasks
  , loadAvailability
  , saveAvailability
  , loadSubtasks
  , saveSubtasks
  , loadTags
  , saveTags
  , loadTimeEntries
  , saveTimeEntries
  , loadSessions
  , saveSessions
  , loadHistory
  , saveHistory
  , loadAppData
  , saveAppData
  , writeJsonAtomic
  , newSubjectId
  , newTaskId
  , newSubtaskId
  , newTagId
  , newTimeEntryId
  , newSessionId
  , newHistoryId
  ) where

import Data.Text (Text)
import qualified Data.Text as T
import Data.Time.Clock.POSIX (getPOSIXTime)

import Models.History (HistoryEntry, HistoryId (..))
import Models.Schedule (WeeklyAvailability, defaultAvailability)
import Models.StudySession (SessionId (..), StudySession)
import Models.Subject (Subject, SubjectId (..))
import Models.Subtask (Subtask, SubtaskId (..))
import Models.Tag (Tag, TagId (..))
import Models.Task (Task, TaskId (..))
import Models.TimeEntry (TimeEntry, TimeEntryId (..))
import Storage.Atomic
  ( ensureDataDirectory
  , ensureJsonFile
  , readJsonFile
  , writeJsonAtomic
  )
import Storage.Error (StorageError (..), formatStorageError)
import Storage.Migration (migrateDataDir)
import Storage.Schema
  ( availabilityFile
  , defaultMeta
  , historyFile
  , metaFile
  , sessionsFile
  , subjectsFile
  , subtasksFile
  , tagsFile
  , tasksFile
  , timeEntriesFile
  )

-- | Estado completo de la aplicación en memoria / disco.
data AppData = AppData
  { appSubjects     :: [Subject]
  , appTasks        :: [Task]
  , appAvailability :: WeeklyAvailability
  , appSubtasks     :: [Subtask]
  , appTags         :: [Tag]
  , appTimeEntries  :: [TimeEntry]
  , appSessions     :: [StudySession]
  , appHistory      :: [HistoryEntry]
  }
  deriving (Eq, Show)

-- | Agregado vacío con disponibilidad por defecto.
emptyAppData :: AppData
emptyAppData = AppData
  { appSubjects     = []
  , appTasks        = []
  , appAvailability = defaultAvailability
  , appSubtasks     = []
  , appTags         = []
  , appTimeEntries  = []
  , appSessions     = []
  , appHistory      = []
  }

-- | Directorio relativo por defecto (@data@).
dataDirectory :: FilePath
dataDirectory = "data"

-- | Inicializa archivos ausentes y migra el esquema (idempotente).
initializeStorage :: FilePath -> IO (Either StorageError ())
initializeStorage dir = do
  dirResult <- ensureDataDirectory dir
  case dirResult of
    Left err -> pure (Left err)
    Right () -> do
      s <- ensureJsonFile (subjectsFile dir) ([] :: [Subject])
      case s of
        Left err -> pure (Left err)
        Right () -> do
          t <- ensureJsonFile (tasksFile dir) ([] :: [Task])
          case t of
            Left err -> pure (Left err)
            Right () -> do
              a <- ensureJsonFile (availabilityFile dir) defaultAvailability
              case a of
                Left err -> pure (Left err)
                Right () -> do
                  mig <- migrateDataDir dir
                  pure $ case mig of
                    Left err -> Left err
                    Right _  -> Right ()

loadSubjects :: FilePath -> IO (Either StorageError [Subject])
loadSubjects dir = readJsonFile (subjectsFile dir)

saveSubjects :: FilePath -> [Subject] -> IO (Either StorageError ())
saveSubjects dir = writeJsonAtomic (subjectsFile dir)

loadTasks :: FilePath -> IO (Either StorageError [Task])
loadTasks dir = readJsonFile (tasksFile dir)

saveTasks :: FilePath -> [Task] -> IO (Either StorageError ())
saveTasks dir = writeJsonAtomic (tasksFile dir)

loadAvailability :: FilePath -> IO (Either StorageError WeeklyAvailability)
loadAvailability dir = readJsonFile (availabilityFile dir)

saveAvailability :: FilePath -> WeeklyAvailability -> IO (Either StorageError ())
saveAvailability dir = writeJsonAtomic (availabilityFile dir)

loadSubtasks :: FilePath -> IO (Either StorageError [Subtask])
loadSubtasks dir = readJsonFile (subtasksFile dir)

saveSubtasks :: FilePath -> [Subtask] -> IO (Either StorageError ())
saveSubtasks dir = writeJsonAtomic (subtasksFile dir)

loadTags :: FilePath -> IO (Either StorageError [Tag])
loadTags dir = readJsonFile (tagsFile dir)

saveTags :: FilePath -> [Tag] -> IO (Either StorageError ())
saveTags dir = writeJsonAtomic (tagsFile dir)

loadTimeEntries :: FilePath -> IO (Either StorageError [TimeEntry])
loadTimeEntries dir = readJsonFile (timeEntriesFile dir)

saveTimeEntries :: FilePath -> [TimeEntry] -> IO (Either StorageError ())
saveTimeEntries dir = writeJsonAtomic (timeEntriesFile dir)

loadSessions :: FilePath -> IO (Either StorageError [StudySession])
loadSessions dir = readJsonFile (sessionsFile dir)

saveSessions :: FilePath -> [StudySession] -> IO (Either StorageError ())
saveSessions dir = writeJsonAtomic (sessionsFile dir)

loadHistory :: FilePath -> IO (Either StorageError [HistoryEntry])
loadHistory dir = readJsonFile (historyFile dir)

saveHistory :: FilePath -> [HistoryEntry] -> IO (Either StorageError ())
saveHistory dir = writeJsonAtomic (historyFile dir)

-- | Carga el estado completo tras migrar el esquema si hace falta.
loadAppData :: FilePath -> IO (Either StorageError AppData)
loadAppData dir = do
  initResult <- initializeStorage dir
  case initResult of
    Left err -> pure (Left err)
    Right () -> do
      subjects <- loadSubjects dir
      case subjects of
        Left err -> pure (Left err)
        Right ss -> do
          tasks <- loadTasks dir
          case tasks of
            Left err -> pure (Left err)
            Right ts -> do
              avail <- loadAvailability dir
              case avail of
                Left err -> pure (Left err)
                Right a -> do
                  subs <- loadSubtasks dir
                  case subs of
                    Left err -> pure (Left err)
                    Right subtasks -> do
                      tags <- loadTags dir
                      case tags of
                        Left err -> pure (Left err)
                        Right tg -> do
                          entries <- loadTimeEntries dir
                          case entries of
                            Left err -> pure (Left err)
                            Right te -> do
                              sessions <- loadSessions dir
                              case sessions of
                                Left err -> pure (Left err)
                                Right sess -> do
                                  hist <- loadHistory dir
                                  pure $ case hist of
                                    Left err -> Left err
                                    Right h -> Right AppData
                                      { appSubjects     = ss
                                      , appTasks        = ts
                                      , appAvailability = a
                                      , appSubtasks     = subtasks
                                      , appTags         = tg
                                      , appTimeEntries  = te
                                      , appSessions     = sess
                                      , appHistory      = h
                                      }

-- | Persiste el agregado completo (atómico por archivo).
saveAppData :: FilePath -> AppData -> IO (Either StorageError ())
saveAppData dir app = do
  dirResult <- ensureDataDirectory dir
  case dirResult of
    Left err -> pure (Left err)
    Right () ->
      saveSubjects dir (appSubjects app) `andThen` \_ ->
      saveTasks dir (appTasks app) `andThen` \_ ->
      saveAvailability dir (appAvailability app) `andThen` \_ ->
      saveSubtasks dir (appSubtasks app) `andThen` \_ ->
      saveTags dir (appTags app) `andThen` \_ ->
      saveTimeEntries dir (appTimeEntries app) `andThen` \_ ->
      saveSessions dir (appSessions app) `andThen` \_ ->
      saveHistory dir (appHistory app) `andThen` \_ ->
      ensureJsonFile (metaFile dir) defaultMeta

andThen
  :: IO (Either StorageError a)
  -> (a -> IO (Either StorageError b))
  -> IO (Either StorageError b)
andThen action cont = do
  result <- action
  case result of
    Left err -> pure (Left err)
    Right x  -> cont x

newSubjectId :: IO SubjectId
newSubjectId = SubjectId <$> newId "sub"

newTaskId :: IO TaskId
newTaskId = TaskId <$> newId "task"

newSubtaskId :: IO SubtaskId
newSubtaskId = SubtaskId <$> newId "subtask"

newTagId :: IO TagId
newTagId = TagId <$> newId "tag"

newTimeEntryId :: IO TimeEntryId
newTimeEntryId = TimeEntryId <$> newId "time"

newSessionId :: IO SessionId
newSessionId = SessionId <$> newId "session"

newHistoryId :: IO HistoryId
newHistoryId = HistoryId <$> newId "hist"

newId :: Text -> IO Text
newId prefix = do
  t <- getPOSIXTime
  let micros = floor (t * 1000000) :: Integer
  pure (prefix <> "-" <> T.pack (show micros))
