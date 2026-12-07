-- | Errores de la capa de almacenamiento (compartidos por JSON y migración).
module Storage.Error
  ( StorageError (..)
  , formatStorageError
  ) where

import Data.Text (Text)
import qualified Data.Text as T

-- | Errores de capa de almacenamiento (I/O y JSON).
data StorageError
  = StorageIOError FilePath String
    -- ^ Fallo del sistema de archivos (ruta + mensaje).
  | StorageDecodeError FilePath String
    -- ^ JSON inválido o incompatible con el esquema.
  | StorageEncodeError FilePath String
    -- ^ Reservado para fallos de codificación.
  deriving (Eq, Show)

-- | Mensaje legible a partir de 'StorageError'.
formatStorageError :: StorageError -> Text
formatStorageError err = case err of
  StorageIOError path msg ->
    "Error de E/S en " <> T.pack path <> ": " <> T.pack msg
  StorageDecodeError path msg ->
    "No se pudo decodificar JSON en " <> T.pack path <> ": " <> T.pack msg
  StorageEncodeError path msg ->
    "No se pudo codificar JSON para " <> T.pack path <> ": " <> T.pack msg
