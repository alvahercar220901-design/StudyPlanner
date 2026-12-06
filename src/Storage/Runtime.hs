-- | Utilidades de arranque: puerto libre, instancia única y archivo de puerto.
module Storage.Runtime
  ( findAvailablePort
  , isPortFree
  , isLocalPortOpen
  , writePortFile
  , readPortFile
  , writeLockFile
  , removeRuntimeFiles
  ) where

import Control.Exception (IOException, bracket, try)
import Data.Maybe (listToMaybe)
import Network.Socket
  ( AddrInfo (..)
  , AddrInfoFlag (..)
  , Family (..)
  , SocketType (..)
  , bind
  , close
  , connect
  , defaultHints
  , getAddrInfo
  , socket
  )
import System.Directory (doesFileExist, removeFile)

import Storage.Paths (lockFilePath, portFilePath)

-- | Comprueba si se puede enlazar un puerto local (TCP).
isPortFree :: Int -> IO Bool
isPortFree port = do
  result <- try openAndClose :: IO (Either IOException ())
  pure $ case result of
    Right () -> True
    Left _   -> False
  where
    openAndClose = do
      let hints = defaultHints
            { addrFlags = [AI_PASSIVE]
            , addrFamily = AF_INET
            , addrSocketType = Stream
            }
      addrs <- getAddrInfo (Just hints) (Just "127.0.0.1") (Just (show port))
      case listToMaybe addrs of
        Nothing -> ioError (userError "sin addrinfo")
        -- Sin ReuseAddr: en Windows SO_REUSEADDR permite enlazar un
        -- puerto ya ocupado y daría falsos "libre".
        Just addr -> bracket
          (socket (addrFamily addr) (addrSocketType addr) (addrProtocol addr))
          close
          (\sock -> bind sock (addrAddress addr))

-- | ¿Hay algo escuchando en 127.0.0.1:port? (conexión saliente).
isLocalPortOpen :: Int -> IO Bool
isLocalPortOpen port = do
  result <- try attempt :: IO (Either IOException ())
  pure $ case result of
    Right () -> True
    Left _   -> False
  where
    attempt = do
      let hints = defaultHints { addrSocketType = Stream, addrFamily = AF_INET }
      addrs <- getAddrInfo (Just hints) (Just "127.0.0.1") (Just (show port))
      case listToMaybe addrs of
        Nothing -> ioError (userError "sin addrinfo")
        Just addr -> bracket
          (socket (addrFamily addr) (addrSocketType addr) (addrProtocol addr))
          close
          (\sock -> connect sock (addrAddress addr))

-- | Busca el primer puerto libre en @[start .. start+maxOff]@.
findAvailablePort :: Int -> Int -> IO (Maybe Int)
findAvailablePort start maxOff = go 0
  where
    go n
      | n > maxOff = pure Nothing
      | otherwise = do
          let p = start + n
          free <- isPortFree p
          if free then pure (Just p) else go (n + 1)

writePortFile :: FilePath -> Int -> IO ()
writePortFile runtimeDir port =
  writeFile (portFilePath runtimeDir) (show port ++ "\n")

readPortFile :: FilePath -> IO (Maybe Int)
readPortFile runtimeDir = do
  let path = portFilePath runtimeDir
  exists <- doesFileExist path
  if not exists
    then pure Nothing
    else do
      contents <- Prelude.readFile path
      pure $ case reads (takeWhile (/= '\n') contents) of
        [(n, "")] -> Just n
        _         -> Nothing

-- | Escribe un candado simple (contenido informativo).
-- No es un mutex OS perfecto; se combina con la detección de puerto.
writeLockFile :: FilePath -> Int -> IO ()
writeLockFile runtimeDir port =
  writeFile (lockFilePath runtimeDir)
    ("StudyPlanner\nport=" ++ show port ++ "\n")

-- | Elimina port/lock al salir (mejor esfuerzo).
removeRuntimeFiles :: FilePath -> IO ()
removeRuntimeFiles runtimeDir = do
  _ <- try (removeFile (portFilePath runtimeDir)) :: IO (Either IOException ())
  _ <- try (removeFile (lockFilePath runtimeDir)) :: IO (Either IOException ())
  pure ()
