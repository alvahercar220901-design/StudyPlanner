{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Sesión de estudio (o descanso) con inicio/fin cronometrados.
--
-- Complementa a 'Models.TimeEntry.TimeEntry': la sesión modela un
-- intervalo temporal; el registro de tiempo es un consolidado por día.
--
-- __Conceptos FP:__ ADTs para tipo/estado, validación de intervalos,
-- funciones puras de duración.
module Models.StudySession
  ( SessionId (..)
  , SessionType (..)
  , SessionStatus (..)
  , StudySession (..)
  , mkSessionId
  , mkStudySession
  , mkOpenSession
  , sessionDurationFromRange
  , findSessionById
  , sessionsForTask
  ) where

import Data.Aeson
  ( FromJSON (..)
  , ToJSON (..)
  , withText
  )
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (UTCTime, diffUTCTime)
import GHC.Generics (Generic)

import Models.Task (TaskId (..))
import Models.Validation
  ( Validation
  , ValidationError (..)
  , validatePositiveDuration
  )

-- | Identificador único de sesión.
newtype SessionId = SessionId
  { unSessionId :: Text
  }
  deriving (Eq, Ord, Show, Generic)

instance ToJSON SessionId where
  toJSON (SessionId t) = toJSON t

instance FromJSON SessionId where
  parseJSON = withText "SessionId" $ \t ->
    if T.null (T.strip t)
      then fail "SessionId vacío"
      else pure (SessionId t)

-- | Tipo de bloque de la sesión.
data SessionType
  = SessionStudy   -- ^ Estudio activo.
  | SessionBreak   -- ^ Descanso.
  deriving (Eq, Ord, Show, Generic)

instance ToJSON SessionType where
  toJSON SessionStudy = "study"
  toJSON SessionBreak = "break"

instance FromJSON SessionType where
  parseJSON = withText "SessionType" $ \t -> case t of
    "study" -> pure SessionStudy
    "break" -> pure SessionBreak
    _       -> fail $ "SessionType desconocido: " ++ T.unpack t

-- | Estado del ciclo de vida de la sesión.
data SessionStatus
  = SessionActive
  | SessionPaused
  | SessionCompleted
  | SessionCancelled
  deriving (Eq, Ord, Show, Generic)

instance ToJSON SessionStatus where
  toJSON SessionActive    = "active"
  toJSON SessionPaused    = "paused"
  toJSON SessionCompleted = "completed"
  toJSON SessionCancelled = "cancelled"

instance FromJSON SessionStatus where
  parseJSON = withText "SessionStatus" $ \t -> case t of
    "active"    -> pure SessionActive
    "paused"    -> pure SessionPaused
    "completed" -> pure SessionCompleted
    "cancelled" -> pure SessionCancelled
    _           -> fail $ "SessionStatus desconocido: " ++ T.unpack t

-- | Sesión de estudio/descanso.
--
-- [@sessionEnd@] 'Nothing' si aún está activa o pausada sin cierre.
-- [@sessionDurationMinutes@] Duración declarada (> 0 cuando la sesión
--   está completada; puede calcularse con 'sessionDurationFromRange').
data StudySession = StudySession
  { sessionId               :: SessionId
  , sessionTaskId           :: TaskId
  , sessionStart            :: UTCTime
  , sessionEnd              :: Maybe UTCTime
  , sessionDurationMinutes  :: Int
  , sessionType             :: SessionType
  , sessionStatus           :: SessionStatus
  }
  deriving (Eq, Show, Generic)

instance ToJSON StudySession
instance FromJSON StudySession

-- | Construye un 'SessionId' no vacío.
mkSessionId :: Text -> Validation SessionId
mkSessionId raw =
  let trimmed = T.strip raw
  in if T.null trimmed
       then Left (EmptyName "identificador de sesión")
       else Right (SessionId trimmed)

-- | Duración en minutos enteros a partir de un intervalo @start..end@.
--
-- Falla con 'InvalidTimeRange' si @end < start@.
-- Falla con 'NonPositiveDuration' si el intervalo es menor a un minuto.
sessionDurationFromRange :: UTCTime -> UTCTime -> Validation Int
sessionDurationFromRange start end
  | end < start = Left (InvalidTimeRange "el fin es anterior al inicio")
  | otherwise =
      let secs = realToFrac (diffUTCTime end start) :: Double
          mins = floor (secs / 60) :: Int
      in if mins > 0
           then Right mins
           else Left (NonPositiveDuration (secs / 60))

-- | Sesión abierta (activa o pausada) con duración acumulada ≥ 0.
--
-- No exige minutos > 0: el temporizador parte de cero y acumula por reloj.
mkOpenSession
  :: SessionId
  -> TaskId
  -> UTCTime
  -> Int
  -> SessionType
  -> SessionStatus
  -> Validation StudySession
mkOpenSession sid tid start accumulated stype status
  | status /= SessionActive && status /= SessionPaused =
      Left (InvalidTimeRange "mkOpenSession solo admite active o paused")
  | accumulated < 0 =
      Left (NonPositiveDuration (fromIntegral accumulated))
  | otherwise =
      Right StudySession
        { sessionId              = sid
        , sessionTaskId          = tid
        , sessionStart           = start
        , sessionEnd             = Nothing
        , sessionDurationMinutes = accumulated
        , sessionType            = stype
        , sessionStatus          = status
        }

-- | Constructor seguro de 'StudySession' cerrada o con duración positiva.
--
-- Reglas:
--
-- * Si hay 'sessionEnd', debe ser ≥ 'sessionStart'.
-- * La duración debe ser > 0.
-- * Si hay fin y duración, la duración debe coincidir con el intervalo
--   (minutos enteros).
mkStudySession
  :: SessionId
  -> TaskId
  -> UTCTime
  -> Maybe UTCTime
  -> Int
  -> SessionType
  -> SessionStatus
  -> Validation StudySession
mkStudySession sid tid start mEnd minutes stype status = do
  case mEnd of
    Just end | end < start ->
      Left (InvalidTimeRange "el fin de la sesión es anterior al inicio")
    _ -> pure ()
  validMinutes <- validatePositiveDuration minutes
  case mEnd of
    Just end -> do
      computed <- sessionDurationFromRange start end
      if computed == validMinutes
        then pure (build validMinutes)
        else Left (InvalidTimeRange
          "la duración no coincide con el intervalo inicio-fin")
    Nothing ->
      pure (build validMinutes)
  where
    build m = StudySession
      { sessionId              = sid
      , sessionTaskId          = tid
      , sessionStart           = start
      , sessionEnd             = mEnd
      , sessionDurationMinutes = m
      , sessionType            = stype
      , sessionStatus          = status
      }

findSessionById :: SessionId -> [StudySession] -> Maybe StudySession
findSessionById sid =
  foldr (\s acc -> if sessionId s == sid then Just s else acc) Nothing

sessionsForTask :: TaskId -> [StudySession] -> [StudySession]
sessionsForTask tid = filter ((== tid) . sessionTaskId)
