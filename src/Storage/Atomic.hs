{-# LANGUAGE OverloadedStrings #-}

-- | Lectura/escritura atómica JSON (sin conocer el modelo de dominio).
--
-- Extraído para que 'Storage.Migration' y 'Storage.JsonStorage' no
-- formen un ciclo de importación.
module Storage.Atomic
  ( ensureDataDirectory
  , readJsonFile
  , writeJsonAtomic
  , ensureJsonFile
  ) where

import Control.Exception (IOException, try)
import Control.Monad (when)
import Data.Aeson (FromJSON, ToJSON, eitherDecode, encode)
import qualified Data.ByteString as BS
import qualified Data.ByteString.Lazy as LBS
import System.Directory
  ( createDirectoryIfMissing
  , doesFileExist
  , removeFile
  , renameFile
  )
import System.FilePath ((<.>))

import Storage.Error (StorageError (..))

-- | Crea el directorio de datos si no existe.
ensureDataDirectory :: FilePath -> IO (Either StorageError ())
ensureDataDirectory dir = do
  result <- try (createDirectoryIfMissing True dir) :: IO (Either IOException ())
  pure $ case result of
    Left ex -> Left (StorageIOError dir (show ex))
    Right _ -> Right ()

-- | Si @path@ no existe, escribe @defaultValue@ de forma atómica.
ensureJsonFile :: ToJSON a => FilePath -> a -> IO (Either StorageError ())
ensureJsonFile path defaultValue = do
  exists <- doesFileExist path
  if exists
    then pure (Right ())
    else writeJsonAtomic path defaultValue

readJsonFile :: FromJSON a => FilePath -> IO (Either StorageError a)
readJsonFile path = do
  exists <- doesFileExist path
  if not exists
    then pure $ Left (StorageIOError path "el archivo no existe")
    else do
      result <- try (BS.readFile path) :: IO (Either IOException BS.ByteString)
      pure $ case result of
        Left ex   -> Left (StorageIOError path (show ex))
        Right raw -> case eitherDecode (LBS.fromStrict raw) of
          Left msg  -> Left (StorageDecodeError path msg)
          Right val -> Right val

-- | Escribe JSON de forma atómica (tmp + rename).
writeJsonAtomic :: ToJSON a => FilePath -> a -> IO (Either StorageError ())
writeJsonAtomic path value = do
  let tmp = path <.> "tmp"
      payload = encode value <> "\n"
  writeResult <- try (LBS.writeFile tmp payload) :: IO (Either IOException ())
  case writeResult of
    Left ex -> pure $ Left (StorageIOError tmp (show ex))
    Right () -> do
      destExists <- doesFileExist path
      when destExists $ do
        _ <- try (removeFile path) :: IO (Either IOException ())
        pure ()
      renameResult <- try (renameFile tmp path) :: IO (Either IOException ())
      case renameResult of
        Left ex -> pure $ Left (StorageIOError path (show ex))
        Right () -> pure (Right ())
