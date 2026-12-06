-- | Punto de entrada de StudyPlanner.
--
-- Arranque compatible con desarrollo (@cabal run@) y con la carpeta
-- de distribución Windows (doble clic / lanzador VBS).
--
-- Responsabilidades (I/O):
--
-- 1. Resolver rutas (static, datos de usuario, runtime).
-- 2. Preparar persistencia sin destruir datos existentes.
-- 3. Detectar instancia ya en ejecución / elegir puerto libre.
-- 4. Escribir @port.txt@ para el lanzador.
-- 5. Arrancar Threepenny-gui.
module Main (main) where

import Control.Exception (finally)
import Data.IORef (newIORef)
import Data.Text (unpack)
import Data.Time (Day, getCurrentTime, utctDay)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core
import System.Directory (doesDirectoryExist)
import System.Exit (exitFailure, exitSuccess)
import System.FilePath ((</>))
import System.IO (BufferMode (..), hFlush, hSetBuffering, stderr, stdout)

import Models.Task (completedTasks, pendingTasks)
import Storage.JsonStorage
  ( AppData (..)
  , formatStorageError
  , loadAppData
  )
import Storage.Paths
  ( AppPaths (..)
  , preferredPort
  , prepareUserDataDir
  , resolveAppPaths
  )
import Storage.Runtime
  ( findAvailablePort
  , isLocalPortOpen
  , readPortFile
  , removeRuntimeFiles
  , writeLockFile
  , writePortFile
  )
import UI.App (AppEnv (..))
import UI.Layout (setupAppShell)
import UI.Widgets (mkFlash)

-- | Arranque de la aplicación.
main :: IO ()
main = do
  hSetBuffering stdout LineBuffering
  hSetBuffering stderr LineBuffering
  paths <- resolveAppPaths
  prefPort <- preferredPort

  -- Segunda instancia: si ya hay servidor nuestro, salir OK (el VBS abre el navegador).
  mExisting <- readPortFile (pathsRuntime paths)
  case mExisting of
    Just existingPort -> do
      open <- isLocalPortOpen existingPort
      if open
        then do
          putStrLn $ "READY http://127.0.0.1:" ++ show existingPort
          putStrLn "ALREADY_RUNNING"
          hFlush stdout
          exitSuccess
        else
          removeRuntimeFiles (pathsRuntime paths)
    Nothing -> pure ()

  putStrLn "========================================"
  putStrLn "  StudyPlanner"
  putStrLn "========================================"
  putStrLn $ "Modo: " ++ if pathsDevMode paths then "desarrollo" else "distribucion"
  putStrLn $ "App root: " ++ pathsAppRoot paths
  putStrLn $ "Static:   " ++ pathsStaticDir paths
  putStrLn $ "Datos:    " ++ pathsUserData paths

  staticOk <- doesDirectoryExist (pathsStaticDir paths)
  if not staticOk
    then do
      putStrLn "ERROR: no se encontro la carpeta static/ junto a la aplicacion."
      putStrLn "Asegurate de iniciar StudyPlanner desde la carpeta de distribucion"
      putStrLn "o desde la raiz del proyecto (cabal run)."
      writeErrorFile (pathsRuntime paths) "missing-static"
      exitFailure
    else pure ()

  prep <- prepareUserDataDir (pathsUserData paths) (pathsSeedData paths)
  case prep of
    Left err -> do
      putStrLn $ "ERROR preparando datos: " ++ unpack (formatStorageError err)
      writeErrorFile (pathsRuntime paths) "data-prepare-failed"
      exitFailure
    Right () -> pure ()

  appResult <- loadAppData (pathsUserData paths)
  initialApp <- case appResult of
    Left err -> do
      -- No sustituimos datos en disco: solo fallamos el arranque.
      putStrLn $ "ERROR de almacenamiento: " ++ unpack (formatStorageError err)
      putStrLn "No se modificaron archivos existentes. Corrige el JSON o restaura una copia."
      writeErrorFile (pathsRuntime paths) "data-load-failed"
      exitFailure
    Right app -> do
      putStrLn $ "  Materias:     " ++ show (length (appSubjects app))
      putStrLn $ "  Actividades:  " ++ show (length (appTasks app))
      putStrLn $ "  Pendientes:   " ++ show (length (pendingTasks (appTasks app)))
      putStrLn $ "  Completadas:  " ++ show (length (completedTasks (appTasks app)))
      pure app

  mPort <- findAvailablePort prefPort 40
  port <- case mPort of
    Just p -> pure p
    Nothing -> do
      putStrLn $ "ERROR: no hay puertos libres desde " ++ show prefPort ++ " en adelante."
      writeErrorFile (pathsRuntime paths) "no-free-port"
      exitFailure

  if port /= prefPort
    then putStrLn $ "AVISO: el puerto " ++ show prefPort ++ " estaba ocupado; usando " ++ show port
    else pure ()

  today <- utctDay <$> getCurrentTime
  writePortFile (pathsRuntime paths) port
  writeLockFile (pathsRuntime paths) port
  putStrLn $ "Fecha de referencia: " ++ show today
  putStrLn $ "Interfaz: http://127.0.0.1:" ++ show port
  putStrLn $ "READY http://127.0.0.1:" ++ show port
  hFlush stdout

  let run = startGUI
        defaultConfig
          { jsPort       = Just port
          -- Threepenny sirve este directorio bajo la URL /static/
          , jsStatic     = Just (pathsStaticDir paths)
          , jsWindowReloadOnDisconnect = True
          }
        (setup (pathsUserData paths) initialApp today)

  -- Limpia port/lock al terminar el proceso (Ctrl+C / cierre).
  finally run (removeRuntimeFiles (pathsRuntime paths))

-- | Construye 'AppEnv' y monta la UI.
setup :: FilePath -> AppData -> Day -> Window -> UI ()
setup dataDir initialApp today window = do
  stateRef <- liftIO (newIORef initialApp)
  flash <- mkFlash
  content <- UI.div # set UI.class_ "content-root"
  let env = AppEnv
        { envState   = stateRef
        , envDataDir = dataDir
        , envToday   = today
        , envFlash   = flash
        , envContent = content
        }
  setupAppShell window env

writeErrorFile :: FilePath -> String -> IO ()
writeErrorFile runtimeDir code =
  writeFile (runtimeDir </> "error.txt") (code ++ "\n")
