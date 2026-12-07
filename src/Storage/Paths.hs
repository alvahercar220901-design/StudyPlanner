-- | Resolución de rutas para desarrollo y distribución Windows.
--
-- Distingue el árbol de desarrollo (cabal + ./data) de la instalación
-- portable (ejecutable + static/), y coloca los datos de usuario en
-- %LOCALAPPDATA%\\StudyPlanner\\data cuando no se está en desarrollo.
module Storage.Paths
  ( AppPaths (..)
  , resolveAppPaths
  , prepareUserDataDir
  , preferredPort
  , portFilePath
  , lockFilePath
  , isDevelopmentTree
  ) where

import Control.Exception (IOException, try)
import System.Directory
  ( copyFile
  , createDirectoryIfMissing
  , doesDirectoryExist
  , doesFileExist
  , getCurrentDirectory
  )
import System.Environment (getExecutablePath, lookupEnv)
import System.FilePath ((</>), takeDirectory)

import Storage.JsonStorage
  ( StorageError (..)
  , availabilityFile
  , ensureDataDirectory
  , historyFile
  , initializeStorage
  , sessionsFile
  , subjectsFile
  , subtasksFile
  , tagsFile
  , tasksFile
  , timeEntriesFile
  )

-- | Rutas resueltas al arranque.
data AppPaths = AppPaths
  { pathsAppRoot   :: FilePath
    -- ^ Directorio que contiene @static/@.
  , pathsStaticDir :: FilePath
    -- ^ @appRoot/static@ (recursos CSS).
  , pathsUserData  :: FilePath
    -- ^ Directorio de JSON del usuario.
  , pathsSeedData  :: FilePath
    -- ^ Semilla opcional junto a la distribución (@appRoot/data@).
  , pathsRuntime   :: FilePath
    -- ^ Puerto/lock en %LOCALAPPDATA%\\StudyPlanner\\runtime.
  , pathsDevMode   :: Bool
    -- ^ 'True' si se detectó el árbol de desarrollo.
  }
  deriving (Eq, Show)

-- | Puerto preferido (sobreescribible con STUDYPLANNER_PORT).
preferredPort :: IO Int
preferredPort = do
  m <- lookupEnv "STUDYPLANNER_PORT"
  pure $ case m >>= readMaybe of
    Just n | n > 0 && n < 65535 -> n
    _ -> 8023

readMaybe :: Read a => String -> Maybe a
readMaybe s = case reads s of
  [(x, "")] -> Just x
  _         -> Nothing

-- | ¿Estamos en el árbol fuente (cabal + static en CWD o appRoot)?
isDevelopmentTree :: FilePath -> IO Bool
isDevelopmentTree root = do
  cabal <- doesFileExist (root </> "studyplanner.cabal")
  src   <- doesDirectoryExist (root </> "src")
  pure (cabal && src)

-- | Resuelve todas las rutas de la aplicación.
resolveAppPaths :: IO AppPaths
resolveAppPaths = do
  appRoot <- resolveAppRoot
  dev <- isDevelopmentTree appRoot
  userData <- resolveUserDataDir dev appRoot
  runtime <- resolveRuntimeDir
  let staticDir = appRoot </> "static"
      seedData  = appRoot </> "data"
  pure AppPaths
    { pathsAppRoot   = appRoot
    , pathsStaticDir = staticDir
    , pathsUserData  = userData
    , pathsSeedData  = seedData
    , pathsRuntime   = runtime
    , pathsDevMode   = dev
    }

-- | Raíz de la app: CWD en desarrollo; carpeta del .exe en distribución.
resolveAppRoot :: IO FilePath
resolveAppRoot = do
  cwd <- getCurrentDirectory
  cwdIsDev <- isDevelopmentTree cwd
  staticInCwd <- doesDirectoryExist (cwd </> "static")
  if cwdIsDev && staticInCwd
    then pure cwd
    else do
      exe <- getExecutablePath
      let exeDir = takeDirectory exe
      staticBeside <- doesDirectoryExist (exeDir </> "static")
      if staticBeside
        then pure exeDir
        else
          -- Último recurso: CWD si tiene static/
          if staticInCwd then pure cwd else pure exeDir

-- | Datos de usuario: ./data en desarrollo; LOCALAPPDATA en distribución.
--
-- Variable de entorno @STUDYPLANNER_DATA@ tiene prioridad absoluta.
resolveUserDataDir :: Bool -> FilePath -> IO FilePath
resolveUserDataDir isDev appRoot = do
  mOverride <- lookupEnv "STUDYPLANNER_DATA"
  case mOverride of
    Just p | not (null p) -> pure p
    _ | isDev -> pure (appRoot </> "data")
    _ -> do
      mLocal <- lookupEnv "LOCALAPPDATA"
      case mLocal of
        Just local | not (null local) ->
          pure (local </> "StudyPlanner" </> "data")
        _ ->
          -- Fallback si LOCALAPPDATA no existe
          pure (appRoot </> "data")

-- | Runtime (port/lock), siempre bajo LOCALAPPDATA cuando sea posible.
resolveRuntimeDir :: IO FilePath
resolveRuntimeDir = do
  mLocal <- lookupEnv "LOCALAPPDATA"
  let base = case mLocal of
        Just local | not (null local) -> local </> "StudyPlanner" </> "runtime"
        _ -> "runtime"
  createDirectoryIfMissing True base
  pure base

portFilePath :: FilePath -> FilePath
portFilePath runtimeDir = runtimeDir </> "port.txt"

lockFilePath :: FilePath -> FilePath
lockFilePath runtimeDir = runtimeDir </> "instance.lock"

-- | Prepara el directorio de datos del usuario sin destruir datos existentes.
--
-- 1. Crea el directorio si falta.
-- 2. Si un JSON falta y existe en @seedDir@, lo copia (sin sobrescribir).
-- 3. Completa ausencias con 'initializeStorage' (valores por defecto).
--
-- Nunca borra ni reemplaza archivos ya presentes en @userDir@.
prepareUserDataDir :: FilePath -> FilePath -> IO (Either StorageError ())
prepareUserDataDir userDir seedDir = do
  dirResult <- ensureDataDirectory userDir
  case dirResult of
    Left err -> pure (Left err)
    Right () -> do
      copyResult <- copySeedFiles userDir seedDir
      case copyResult of
        Left err -> pure (Left err)
        Right () -> initializeStorage userDir

-- | Copia archivos semilla solo cuando el destino aún no existe.
copySeedFiles :: FilePath -> FilePath -> IO (Either StorageError ())
copySeedFiles userDir seedDir = do
  seedExists <- doesDirectoryExist seedDir
  if not seedExists
    then pure (Right ())
    else do
      let pairs =
            [ (subjectsFile seedDir, subjectsFile userDir)
            , (tasksFile seedDir, tasksFile userDir)
            , (availabilityFile seedDir, availabilityFile userDir)
            , (subtasksFile seedDir, subtasksFile userDir)
            , (tagsFile seedDir, tagsFile userDir)
            , (timeEntriesFile seedDir, timeEntriesFile userDir)
            , (sessionsFile seedDir, sessionsFile userDir)
            , (historyFile seedDir, historyFile userDir)
            ]
      results <- mapM copyIfMissing pairs
      pure $ case sequence results of
        Left err -> Left err
        Right _  -> Right ()

copyIfMissing :: (FilePath, FilePath) -> IO (Either StorageError ())
copyIfMissing (src, dst) = do
  srcOk <- doesFileExist src
  dstOk <- doesFileExist dst
  if srcOk && not dstOk
    then do
      result <- try (copyFile src dst) :: IO (Either IOException ())
      pure $ case result of
        Left ex -> Left (StorageIOError dst (show ex))
        Right () -> Right ()
    else pure (Right ())
