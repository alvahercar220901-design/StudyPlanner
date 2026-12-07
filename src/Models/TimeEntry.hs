{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Registro de tiempo real de estudio asociado a una actividad.
--
-- Distinto de 'Models.StudySession.StudySession': un 'TimeEntry' es un
-- apunte manual o consolidado (fecha + duración), no necesariamente una
-- sesión cronometrada con inicio/fin.
--
-- __Conceptos FP:__ newtypes, validación pura, sin I/O.
module Models.TimeEntry
  ( TimeEntryId (..)
  , TimeEntry (..)
  , mkTimeEntryId
  , mkTimeEntry
  , findTimeEntryById
  , timeEntriesForTask
  , totalMinutesForTask
  ) where

import Data.Aeson (FromJSON (..), ToJSON (..), withText)
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (Day)
import GHC.Generics (Generic)

import Models.Task (TaskId (..))
import Models.Validation
  ( Validation
  , ValidationError (..)
  , validatePositiveDuration
  )

-- | Identificador único de registro de tiempo.
newtype TimeEntryId = TimeEntryId
  { unTimeEntryId :: Text
  }
  deriving (Eq, Ord, Show, Generic)

instance ToJSON TimeEntryId where
  toJSON (TimeEntryId t) = toJSON t

instance FromJSON TimeEntryId where
  parseJSON = withText "TimeEntryId" $ \t ->
    if T.null (T.strip t)
      then fail "TimeEntryId vacío"
      else pure (TimeEntryId t)

-- | Apunte de tiempo de estudio.
--
-- [@timeEntryDurationMinutes@] Duración en minutos (> 0).
data TimeEntry = TimeEntry
  { timeEntryId               :: TimeEntryId
  , timeEntryTaskId           :: TaskId
  , timeEntryDate             :: Day
  , timeEntryDurationMinutes  :: Int
  , timeEntryNote             :: Maybe Text
  }
  deriving (Eq, Show, Generic)

instance ToJSON TimeEntry
instance FromJSON TimeEntry

-- | Construye un 'TimeEntryId' no vacío.
mkTimeEntryId :: Text -> Validation TimeEntryId
mkTimeEntryId raw =
  let trimmed = T.strip raw
  in if T.null trimmed
       then Left (EmptyName "identificador de registro de tiempo")
       else Right (TimeEntryId trimmed)

-- | Constructor seguro de 'TimeEntry'.
--
-- Valida duración positiva. No comprueba la actividad: use
-- 'Models.Integrity.validateTimeEntryTask'.
mkTimeEntry
  :: TimeEntryId
  -> TaskId
  -> Day
  -> Int           -- ^ Minutos (> 0).
  -> Maybe Text
  -> Validation TimeEntry
mkTimeEntry eid tid day minutes mNote = do
  validMinutes <- validatePositiveDuration minutes
  pure TimeEntry
    { timeEntryId              = eid
    , timeEntryTaskId          = tid
    , timeEntryDate            = day
    , timeEntryDurationMinutes = validMinutes
    , timeEntryNote            = normalizeOptional mNote
    }

normalizeOptional :: Maybe Text -> Maybe Text
normalizeOptional Nothing = Nothing
normalizeOptional (Just t) =
  let s = T.strip t
  in if T.null s then Nothing else Just s

findTimeEntryById :: TimeEntryId -> [TimeEntry] -> Maybe TimeEntry
findTimeEntryById eid =
  foldr (\e acc -> if timeEntryId e == eid then Just e else acc) Nothing

timeEntriesForTask :: TaskId -> [TimeEntry] -> [TimeEntry]
timeEntriesForTask tid = filter ((== tid) . timeEntryTaskId)

-- | Suma de minutos registrados para una actividad (función pura).
totalMinutesForTask :: TaskId -> [TimeEntry] -> Int
totalMinutesForTask tid =
  sum . map timeEntryDurationMinutes . timeEntriesForTask tid
