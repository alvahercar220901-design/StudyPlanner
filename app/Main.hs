-- | Punto de entrada de StudyPlanner.
--
-- Responsabilidades (efectos / I/O):
--
-- 1. Cargar o inicializar JSON via 'loadAppData'.
-- 2. Obtener la fecha de referencia del sistema.
-- 3. Arrancar el servidor Threepenny y montar 'UI.Layout.setupAppShell'.
--
-- La lógica de negocio permanece en 'Logic.*' y 'Models.*'.
module Main (main) where

import Data.IORef (newIORef)
import Data.Text (unpack)
import Data.Time (Day, getCurrentTime, utctDay)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core
import System.Directory (doesDirectoryExist, makeAbsolute)
import System.IO (BufferMode (..), hSetBuffering, stderr, stdout)

import Models.Schedule (defaultAvailability)
import Models.Task (completedTasks, pendingTasks)
import Storage.JsonStorage
  ( AppData (..)
  , dataDirectory
  , formatStorageError
  , loadAppData
  )
import UI.App (AppEnv (..))
import UI.Layout (setupAppShell)
import UI.Widgets (mkFlash)

-- | Puerto local del servidor de interfaz.
appPort :: Int
appPort = 8023

-- | Arranque de la aplicación.
main :: IO ()
main = do
  hSetBuffering stdout LineBuffering
  hSetBuffering stderr LineBuffering
  staticAbs <- resolveStaticDir
  putStrLn "========================================"
  putStrLn "  StudyPlanner"
  putStrLn "========================================"

  appResult <- loadAppData dataDirectory
  initialApp <- case appResult of
    Left err -> do
      putStrLn $ "ERROR de almacenamiento: " ++ unpack (formatStorageError err)
      putStrLn "Se usara un estado vacio en memoria."
      pure AppData
        { appSubjects = []
        , appTasks = []
        , appAvailability = defaultAvailability
        }
    Right app -> do
      putStrLn $ "Datos cargados desde ./" ++ dataDirectory
      putStrLn $ "  Materias:     " ++ show (length (appSubjects app))
      putStrLn $ "  Actividades:  " ++ show (length (appTasks app))
      putStrLn $ "  Pendientes:   " ++ show (length (pendingTasks (appTasks app)))
      putStrLn $ "  Completadas:  " ++ show (length (completedTasks (appTasks app)))
      pure app

  today <- utctDay <$> getCurrentTime
  putStrLn $ "Fecha de referencia: " ++ show today
  putStrLn $ "Interfaz: http://127.0.0.1:" ++ show appPort
  putStrLn $ "Estaticos: " ++ staticAbs
  putStrLn "Abre esa URL en tu navegador."
  putStrLn "Ctrl+C para detener."

  startGUI
    defaultConfig
      { jsPort = Just appPort
      , jsStatic = Just staticAbs
      , jsWindowReloadOnDisconnect = True
      }
    (setup initialApp today)

-- | Construye 'AppEnv' y delega el layout.
setup :: AppData -> Day -> Window -> UI ()
setup initialApp today window = do
  stateRef <- liftIO (newIORef initialApp)
  flash <- mkFlash
  content <- UI.div # set UI.class_ "content-root"
  let env = AppEnv
        { envState = stateRef
        , envToday = today
        , envFlash = flash
        , envContent = content
        }
  setupAppShell window env

-- | Resuelve la ruta absoluta de @static/@ (CSS) desde el CWD.
resolveStaticDir :: IO FilePath
resolveStaticDir = do
  let candidate = "static"
  exists <- doesDirectoryExist candidate
  if exists
    then makeAbsolute candidate
    else do
      putStrLn "AVISO: no se encontro ./static - CSS puede no cargarse."
      putStrLn "Ejecuta cabal run studyplanner desde la raiz del proyecto."
      makeAbsolute candidate
