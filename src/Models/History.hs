{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Historial de eventos académicos relevantes para estadísticas.
--
-- __Diseño:__ no duplica el estado actual de materias/actividades.
-- Solo conserva hechos puntuales que no se reconstruyen trivialmente
-- desde el snapshot actual (p. ej. cuándo se completó una actividad,
-- cuándo terminó una sesión, cuántos minutos se consolidaron).
--
-- Los totales derivados (porcentaje de avance, pendientes, etc.) siguen
-- calculándose desde 'Task' / 'TimeEntry' en 'Logic.Statistics'.
module Models.History
  ( HistoryId (..)
  , HistoryKind (..)
  , HistoryEntry (..)
  , mkHistoryId
  , mkHistoryEntry
  , findHistoryById
  , historyForTask
  ) where

import Data.Aeson
  ( FromJSON (..)
  , ToJSON (..)
  , withText
  )
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (UTCTime)
import GHC.Generics (Generic)

import Models.Task (TaskId (..))
import Models.Validation
  ( Validation
  , ValidationError (..)
  , validateNonEmptyText
  )

-- | Identificador único de entrada histórica.
newtype HistoryId = HistoryId
  { unHistoryId :: Text
  }
  deriving (Eq, Ord, Show, Generic)

instance ToJSON HistoryId where
  toJSON (HistoryId t) = toJSON t

instance FromJSON HistoryId where
  parseJSON = withText "HistoryId" $ \t ->
    if T.null (T.strip t)
      then fail "HistoryId vacío"
      else pure (HistoryId t)

-- | Tipo de hecho histórico (ADT cerrado).
data HistoryKind
  = HistoryTaskCompleted
    -- ^ Actividad marcada como completada.
  | HistoryTaskReopened
    -- ^ Actividad reabierta (vuelve a pendiente).
  | HistoryTimeLogged
    -- ^ Se consolidó un registro de tiempo.
  | HistorySessionFinished
    -- ^ Sesión de estudio/descanso finalizada.
  deriving (Eq, Ord, Show, Generic)

instance ToJSON HistoryKind where
  toJSON HistoryTaskCompleted   = "task_completed"
  toJSON HistoryTaskReopened    = "task_reopened"
  toJSON HistoryTimeLogged      = "time_logged"
  toJSON HistorySessionFinished = "session_finished"

instance FromJSON HistoryKind where
  parseJSON = withText "HistoryKind" $ \t -> case t of
    "task_completed"   -> pure HistoryTaskCompleted
    "task_reopened"    -> pure HistoryTaskReopened
    "time_logged"      -> pure HistoryTimeLogged
    "session_finished" -> pure HistorySessionFinished
    _ -> fail $ "HistoryKind desconocido: " ++ T.unpack t

-- | Entrada de historial (hecho puntual).
--
-- [@historySummary@] Texto corto legible (no dump JSON completo).
-- [@historyMinutes@] Minutos asociados si aplica (sesión / time log).
data HistoryEntry = HistoryEntry
  { historyId       :: HistoryId
  , historyKind     :: HistoryKind
  , historyAt       :: UTCTime
  , historyTaskId   :: Maybe TaskId
  , historySummary  :: Text
  , historyMinutes  :: Maybe Int
  }
  deriving (Eq, Show, Generic)

instance ToJSON HistoryEntry
instance FromJSON HistoryEntry

-- | Construye un 'HistoryId' no vacío.
mkHistoryId :: Text -> Validation HistoryId
mkHistoryId raw =
  let trimmed = T.strip raw
  in if T.null trimmed
       then Left (EmptyName "identificador de historial")
       else Right (HistoryId trimmed)

-- | Constructor seguro de 'HistoryEntry'.
--
-- Exige resumen no vacío. Si se informa 'historyMinutes', debe ser > 0.
mkHistoryEntry
  :: HistoryId
  -> HistoryKind
  -> UTCTime
  -> Maybe TaskId
  -> Text
  -> Maybe Int
  -> Validation HistoryEntry
mkHistoryEntry hid kind at mTid summary mMinutes = do
  validSummary <- validateNonEmptyText "el resumen histórico" summary
  validMinutes <- case mMinutes of
    Nothing -> pure Nothing
    Just n
      | n > 0     -> pure (Just n)
      | otherwise -> Left (NonPositiveDuration (fromIntegral n))
  pure HistoryEntry
    { historyId      = hid
    , historyKind    = kind
    , historyAt      = at
    , historyTaskId  = mTid
    , historySummary = validSummary
    , historyMinutes = validMinutes
    }

findHistoryById :: HistoryId -> [HistoryEntry] -> Maybe HistoryEntry
findHistoryById hid =
  foldr (\h acc -> if historyId h == hid then Just h else acc) Nothing

-- | Filtra el historial ligado a una actividad.
historyForTask :: TaskId -> [HistoryEntry] -> [HistoryEntry]
historyForTask tid =
  filter (\h -> historyTaskId h == Just tid)
