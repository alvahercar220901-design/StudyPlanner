-- | Estado compartido de la interfaz.
--
-- Concentra el puente entre las vistas Threepenny y la persistencia
-- JSON. El __estado mutable__ vive en un 'IORef' 'AppData'; las
-- transformaciones de dominio se pasan como funciones puras a
-- 'modifyApp' (@AppData -> AppData@).
module UI.App
  ( AppEnv (..)
  , readApp
  , writeApp
  , persistApp
  , modifyApp
  , flashOk
  , flashErr
  ) where

import Data.IORef (IORef, readIORef, writeIORef)
import Data.Text (unpack)
import Data.Time (Day)
import Graphics.UI.Threepenny.Core

import Storage.JsonStorage
  ( AppData
  , formatStorageError
  , saveAppData
  )
import UI.Widgets (setFlash)

-- | Entorno de UI disponible en todas las vistas.
data AppEnv = AppEnv
  { envState   :: IORef AppData
    -- ^ Estado de dominio en memoria.
  , envDataDir :: FilePath
    -- ^ Directorio de persistencia JSON (dev o LOCALAPPDATA).
  , envToday   :: Day
    -- ^ Fecha de referencia fija al arranque (prioridades / plan).
  , envFlash   :: Element
    -- ^ Zona de mensajes OK / error.
  , envContent :: Element
    -- ^ Contenedor donde se monta cada página.
  }

-- | Lee el 'AppData' actual desde el 'IORef'.
readApp :: AppEnv -> UI AppData
readApp env = liftIO (readIORef (envState env))

-- | Sustituye el estado en memoria (sin persistir todavía).
writeApp :: AppEnv -> AppData -> UI ()
writeApp env app = liftIO (writeIORef (envState env) app)

-- | Persiste el estado actual en 'envDataDir'.
--
-- __Resultado:__ 'True' si la escritura tuvo éxito; en caso contrario
-- muestra el error en 'envFlash' y devuelve 'False'.
persistApp :: AppEnv -> UI Bool
persistApp env = do
  app <- readApp env
  result <- liftIO (saveAppData (envDataDir env) app)
  case result of
    Left err -> do
      flashErr env (unpack (formatStorageError err))
      pure False
    Right () -> pure True

-- | Aplica una transformación pura al estado y lo guarda.
--
-- [@f@] Función pura @AppData -> AppData@ (p. ej. añadir una materia).
-- __Resultado:__ éxito de la persistencia posterior.
modifyApp :: AppEnv -> (AppData -> AppData) -> UI Bool
modifyApp env f = do
  app <- readApp env
  writeApp env (f app)
  persistApp env

-- | Mensaje de confirmación (estilo OK).
flashOk :: AppEnv -> String -> UI ()
flashOk env = setFlash (envFlash env) False

-- | Mensaje de error de validación o I/O.
flashErr :: AppEnv -> String -> UI ()
flashErr env = setFlash (envFlash env) True
