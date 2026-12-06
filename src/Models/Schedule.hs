{-# LANGUAGE DeriveGeneric #-}

-- | Disponibilidad semanal y tipos del plan generado.
--
-- Este módulo modela datos y validación; el algoritmo de asignación
-- vive en 'Logic.Planner'.
--
-- __Conceptos FP:__ ADT 'DayOfWeek', newtype inmutable
-- 'WeeklyAvailability', actualizaciones que producen un valor nuevo
-- ('setHours'), 'foldr'/'map' sobre días.
module Models.Schedule
  ( DayOfWeek (..)
  , dayToText
  , dayFromText
  , WeeklyAvailability (..)
  , hoursFor
  , setHours
  , emptyAvailability
  , defaultAvailability
  , mkWeeklyAvailability
  , validateAvailability
  , availabilityToList
  , PlannedSlot (..)
  , WeeklyPlan (..)
  ) where

import Data.Aeson
  ( FromJSON (..)
  , ToJSON (..)
  , object
  , withObject
  , withText
  , (.:)
  , (.=)
  )
import Data.Aeson.Key (fromText)
import Data.Map.Strict (Map)
import qualified Data.Map.Strict as Map
import Data.Text (Text)
import qualified Data.Text as T
import GHC.Generics (Generic)

import Models.Task (TaskId)
import Models.Validation
  ( Validation
  , ValidationError (..)
  )

-- | Días de la semana (lunes a domingo).
--
-- 'Enum'/'Bounded' permiten recorrer @\[minBound .. maxBound\]@ sin
-- listar constructores a mano.
data DayOfWeek
  = Monday     -- ^ Lunes.
  | Tuesday    -- ^ Martes.
  | Wednesday  -- ^ Miércoles.
  | Thursday   -- ^ Jueves.
  | Friday     -- ^ Viernes.
  | Saturday   -- ^ Sábado.
  | Sunday     -- ^ Domingo.
  deriving (Eq, Ord, Show, Enum, Bounded, Generic)

-- | Serialización canónica en inglés minúsculas (claves JSON).
dayToText :: DayOfWeek -> Text
dayToText day = case day of
  Monday    -> "monday"
  Tuesday   -> "tuesday"
  Wednesday -> "wednesday"
  Thursday  -> "thursday"
  Friday    -> "friday"
  Saturday  -> "saturday"
  Sunday    -> "sunday"

-- | Parseo inverso de 'dayToText' (case-insensitive). 'Nothing' si no coincide.
dayFromText :: Text -> Maybe DayOfWeek
dayFromText t = case T.toLower t of
  "monday"    -> Just Monday
  "tuesday"   -> Just Tuesday
  "wednesday" -> Just Wednesday
  "thursday"  -> Just Thursday
  "friday"    -> Just Friday
  "saturday"  -> Just Saturday
  "sunday"    -> Just Sunday
  _           -> Nothing

instance ToJSON DayOfWeek where
  toJSON = toJSON . dayToText

instance FromJSON DayOfWeek where
  parseJSON = withText "DayOfWeek" $ \t ->
    maybe (fail $ "Día desconocido: " ++ T.unpack t) pure (dayFromText t)

-- | Horas disponibles por día de la semana.
--
-- El mapa interno no se muta: 'setHours' devuelve una __nueva__
-- disponibilidad (inmutabilidad).
newtype WeeklyAvailability = WeeklyAvailability
  { availabilityMap :: Map DayOfWeek Double
    -- ^ Horas libres indexadas por día.
  }
  deriving (Eq, Show)

-- | Consulta pura de horas de un día (0 si la clave no está).
hoursFor :: DayOfWeek -> WeeklyAvailability -> Double
hoursFor day (WeeklyAvailability m) = Map.findWithDefault 0 day m

-- | Actualiza las horas de un día devolviendo un valor nuevo.
--
-- No valida negatividad; use 'validateAvailability' o 'mkWeeklyAvailability'.
setHours :: DayOfWeek -> Double -> WeeklyAvailability -> WeeklyAvailability
setHours day hrs (WeeklyAvailability m) =
  WeeklyAvailability (Map.insert day hrs m)

-- | Disponibilidad en cero para todos los días.
emptyAvailability :: WeeklyAvailability
emptyAvailability =
  WeeklyAvailability $ Map.fromList [(d, 0) | d <- [minBound .. maxBound]]

-- | Valor inicial razonable: 2 h de lunes a viernes, 0 el fin de semana.
defaultAvailability :: WeeklyAvailability
defaultAvailability =
  WeeklyAvailability $ Map.fromList
    [ (Monday, 2), (Tuesday, 2), (Wednesday, 2), (Thursday, 2)
    , (Friday, 2), (Saturday, 0), (Sunday, 0)
    ]

-- | Construye disponibilidad a partir de pares día/horas y la valida.
mkWeeklyAvailability :: [(DayOfWeek, Double)] -> Validation WeeklyAvailability
mkWeeklyAvailability pairs =
  let base = emptyAvailability
      avail = foldr (\(d, h) acc -> setHours d h acc) base pairs
  in validateAvailability avail

-- | Ningún día puede tener horas negativas.
--
-- Recorre los siete días con 'foldr' y corta en el primer error.
validateAvailability :: WeeklyAvailability -> Validation WeeklyAvailability
validateAvailability avail =
  case foldr check Nothing [minBound .. maxBound] of
    Just err -> Left err
    Nothing  -> Right avail
  where
    check day acc = case acc of
      Just _  -> acc
      Nothing ->
        let h = hoursFor day avail
        in if h < 0
             then Just (NegativeAvailability (dayToText day) h)
             else Nothing

-- | Vista ordenada lunes→domingo (útil para UI y pruebas).
availabilityToList :: WeeklyAvailability -> [(DayOfWeek, Double)]
availabilityToList (WeeklyAvailability m) =
  map (\d -> (d, Map.findWithDefault 0 d m)) [minBound .. maxBound]

instance ToJSON WeeklyAvailability where
  toJSON avail = object
    [ fromText (dayToText d) .= hoursFor d avail
    | d <- [minBound .. maxBound]
    ]

instance FromJSON WeeklyAvailability where
  parseJSON = withObject "WeeklyAvailability" $ \o -> do
    let loadDay day = do
          hrs <- o .: fromText (dayToText day)
          pure (day, hrs)
    pairs <- mapM loadDay [minBound .. maxBound]
    case mkWeeklyAvailability pairs of
      Right a  -> pure a
      Left err -> fail (show err)

-- | Bloque de tiempo asignado a una actividad en un día concreto.
--
-- Generado por 'Logic.Planner.buildWeeklyPlan'. Una misma actividad
-- puede producir varios 'PlannedSlot' si se reparte entre días.
data PlannedSlot = PlannedSlot
  { slotDay    :: DayOfWeek  -- ^ Día del bloque.
  , slotTaskId :: TaskId     -- ^ Actividad programada.
  , slotHours  :: Double     -- ^ Horas asignadas ese día (≤ disponibilidad).
  }
  deriving (Eq, Show, Generic)

instance ToJSON PlannedSlot
instance FromJSON PlannedSlot

-- | Resultado del planificador semanal.
--
-- [@planSlots@] Bloques asignados (pueden fraccionar una actividad).
-- [@planUnscheduled@] IDs de actividades pendientes que no cupieron del todo.
data WeeklyPlan = WeeklyPlan
  { planSlots       :: [PlannedSlot]
  , planUnscheduled :: [TaskId]
  }
  deriving (Eq, Show, Generic)

instance ToJSON WeeklyPlan
instance FromJSON WeeklyPlan
