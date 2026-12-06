{-# LANGUAGE OverloadedStrings #-}

-- | Persistencia local en archivos JSON.
--
-- Capa de __I/O__ deliberadamente separada de 'Models' y 'Logic':
-- aquí viven lectura/escritura, inicialización y generación de IDs.
-- La lógica de negocio nunca llama al sistema de archivos directamente.
--
-- Archivos bajo el directorio de datos (por defecto @data/@):
--
-- * @subjects.json@
-- * @tasks.json@
-- * @availability.json@
--
-- La escritura usa un fichero temporal + 'renameFile' para reducir
-- pérdida ante cierres inesperados.
module Storage.JsonStorage
  ( StorageError (..)
  , formatStorageError
  , AppData (..)
  , dataDirectory
  , subjectsFile
  , tasksFile
  , availabilityFile
  , ensureDataDirectory
  , initializeStorage
  , loadSubjects
  , saveSubjects
  , loadTasks
  , saveTasks
  , loadAvailability
  , saveAvailability
  , loadAppData
  , saveAppData
  , newSubjectId
  , newTaskId
  ) where

import Control.Exception (IOException, try)
import Control.Monad (when)
import Data.Aeson (FromJSON, ToJSON, eitherDecode, encode)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as LBS
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time.Clock.POSIX (getPOSIXTime)
import System.Directory
  ( createDirectoryIfMissing
  , doesFileExist
  , removeFile
  , renameFile
  )
import System.FilePath ((</>), (<.>))

import Models.Schedule (WeeklyAvailability, defaultAvailability)
import Models.Subject (Subject, SubjectId (..))
import Models.Task (Task, TaskId (..))

-- | Errores de capa de almacenamiento (I/O y JSON).
data StorageError
  = StorageIOError FilePath String
    -- ^ Fallo del sistema de archivos (ruta + mensaje).
  | StorageDecodeError FilePath String
    -- ^ JSON inválido o incompatible con el esquema.
  | StorageEncodeError FilePath String
    -- ^ Reservado para fallos de codificación.
  deriving (Eq, Show)

-- | Mensaje legible a partir de 'StorageError' (pattern matching).
formatStorageError :: StorageError -> Text
formatStorageError err = case err of
  StorageIOError path msg ->
    "Error de E/S en " <> T.pack path <> ": " <> T.pack msg
  StorageDecodeError path msg ->
    "No se pudo decodificar JSON en " <> T.pack path <> ": " <> T.pack msg
  StorageEncodeError path msg ->
    "No se pudo codificar JSON para " <> T.pack path <> ": " <> T.pack msg

-- | Estado completo de la aplicación en memoria / disco.
--
-- Es el agregado que cargan 'loadAppData' y persisten 'saveAppData'.
data AppData = AppData
  { appSubjects     :: [Subject]
  , appTasks        :: [Task]
  , appAvailability :: WeeklyAvailability
  }
  deriving (Eq, Show)

-- | Directorio relativo por defecto (@data@).
dataDirectory :: FilePath
dataDirectory = "data"

-- | Ruta de @subjects.json@ dentro de un directorio base.
subjectsFile :: FilePath -> FilePath
subjectsFile dir = dir </> "subjects.json"

-- | Ruta de @tasks.json@.
tasksFile :: FilePath -> FilePath
tasksFile dir = dir </> "tasks.json"

-- | Ruta de @availability.json@.
availabilityFile :: FilePath -> FilePath
availabilityFile dir = dir </> "availability.json"

-- | Crea el directorio de datos si no existe.
--
-- [@dir@] Ruta del directorio.
-- __Resultado:__ 'Right' () o 'StorageIOError'.
ensureDataDirectory :: FilePath -> IO (Either StorageError ())
ensureDataDirectory dir = do
  result <- try (createDirectoryIfMissing True dir) :: IO (Either IOException ())
  pure $ case result of
    Left ex -> Left (StorageIOError dir (show ex))
    Right _ -> Right ()

-- | Inicializa archivos JSON ausentes con valores vacíos / por defecto.
--
-- No sobrescribe ficheros existentes. Materias/tareas → @[]@;
-- disponibilidad → 'defaultAvailability'.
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
            Right () ->
              ensureJsonFile (availabilityFile dir) defaultAvailability

-- | Si @path@ no existe, escribe @defaultValue@ de forma atómica.
ensureJsonFile :: ToJSON a => FilePath -> a -> IO (Either StorageError ())
ensureJsonFile path defaultValue = do
  exists <- doesFileExist path
  if exists
    then pure (Right ())
    else writeJsonAtomic path defaultValue

-- | Lectura de materias.
loadSubjects :: FilePath -> IO (Either StorageError [Subject])
loadSubjects dir = readJsonFile (subjectsFile dir)

-- | Escritura de materias.
saveSubjects :: FilePath -> [Subject] -> IO (Either StorageError ())
saveSubjects dir = writeJsonAtomic (subjectsFile dir)

-- | Lectura de actividades.
loadTasks :: FilePath -> IO (Either StorageError [Task])
loadTasks dir = readJsonFile (tasksFile dir)

-- | Escritura de actividades.
saveTasks :: FilePath -> [Task] -> IO (Either StorageError ())
saveTasks dir = writeJsonAtomic (tasksFile dir)

-- | Lectura de disponibilidad semanal.
loadAvailability :: FilePath -> IO (Either StorageError WeeklyAvailability)
loadAvailability dir = readJsonFile (availabilityFile dir)

-- | Escritura de disponibilidad semanal.
saveAvailability :: FilePath -> WeeklyAvailability -> IO (Either StorageError ())
saveAvailability dir = writeJsonAtomic (availabilityFile dir)

-- | Carga el estado completo.
--
-- Primero 'initializeStorage', luego lee los tres JSON.
-- Punto de entrada típico al arrancar la aplicación.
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
              pure $ case avail of
                Left err -> Left err
                Right a  -> Right AppData
                  { appSubjects     = ss
                  , appTasks        = ts
                  , appAvailability = a
                  }

-- | Persiste materias, actividades y disponibilidad (atómico por archivo).
--
-- Se invoca tras cada mutación exitosa desde la UI ('UI.App.persistApp').
saveAppData :: FilePath -> AppData -> IO (Either StorageError ())
saveAppData dir app = do
  dirResult <- ensureDataDirectory dir
  case dirResult of
    Left err -> pure (Left err)
    Right () -> do
      s <- saveSubjects dir (appSubjects app)
      case s of
        Left err -> pure (Left err)
        Right () -> do
          t <- saveTasks dir (appTasks app)
          case t of
            Left err -> pure (Left err)
            Right () -> saveAvailability dir (appAvailability app)

-- ---------------------------------------------------------------------------
-- Identificadores
-- ---------------------------------------------------------------------------

-- | Genera un identificador de materia basado en tiempo POSIX.
newSubjectId :: IO SubjectId
newSubjectId = SubjectId <$> newId "sub"

-- | Genera un identificador de actividad basado en tiempo POSIX.
newTaskId :: IO TaskId
newTaskId = TaskId <$> newId "task"

-- | Genera un ID @prefix-microsegundosPOSIX@ (efecto: reloj del sistema).
newId :: Text -> IO Text
newId prefix = do
  t <- getPOSIXTime
  let micros = floor (t * 1000000) :: Integer
  pure (prefix <> "-" <> T.pack (show micros))

-- ---------------------------------------------------------------------------
-- Utilidades JSON / I/O
-- ---------------------------------------------------------------------------

-- | Lee y decodifica un JSON tipado.
--
-- Usa lectura __estricta__ ('BS.readFile') porque en Windows la variante
-- perezosa puede dejar el archivo bloqueado.
readJsonFile :: FromJSON a => FilePath -> IO (Either StorageError a)
readJsonFile path = do
  exists <- doesFileExist path
  if not exists
    then pure $ Left (StorageIOError path "el archivo no existe")
    else do
      -- Lectura estricta: en Windows, LBS.readFile mantiene el archivo bloqueado.
      result <- try (BS.readFile path) :: IO (Either IOException BS.ByteString)
      pure $ case result of
        Left ex   -> Left (StorageIOError path (show ex))
        Right raw -> case eitherDecode (LBS.fromStrict raw) of
          Left msg  -> Left (StorageDecodeError path msg)
          Right val -> Right val

-- | Escribe JSON de forma atómica (tmp + rename) para reducir pérdida ante cortes.
writeJsonAtomic :: ToJSON a => FilePath -> a -> IO (Either StorageError ())
writeJsonAtomic path value = do
  let tmp = path <.> "tmp"
      payload = encode value <> "\n"
  writeResult <- try (LBS.writeFile tmp payload) :: IO (Either IOException ())
  case writeResult of
    Left ex -> pure $ Left (StorageIOError tmp (show ex))
    Right () -> do
      -- En Windows, rename falla si el destino existe.
      destExists <- doesFileExist path
      when destExists $ do
        _ <- try (removeFile path) :: IO (Either IOException ())
        pure ()
      renameResult <- try (renameFile tmp path) :: IO (Either IOException ())
      case renameResult of
        Left ex -> pure $ Left (StorageIOError path (show ex))
        Right () -> pure (Right ())
