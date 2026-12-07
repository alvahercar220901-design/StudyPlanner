{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Subtareas asociadas a una actividad principal ('Models.Task.Task').
--
-- Permiten descomponer una actividad sin alterar el modelo 1.0 de 'Task'
-- más allá de la relación por 'TaskId'.
--
-- __Conceptos FP:__ newtypes, reutilización de 'TaskStatus', validación
-- pura con 'Either'.
module Models.Subtask
  ( SubtaskId (..)
  , Subtask (..)
  , mkSubtaskId
  , mkSubtask
  , findSubtaskById
  , subtasksForTask
  , sortSubtasks
  , subtaskProgress
  ) where

import Data.Aeson (FromJSON (..), ToJSON (..), withText)
import Data.List (sortOn)
import Data.Text (Text)
import qualified Data.Text as T
import GHC.Generics (Generic)

import Models.Task (TaskId (..), TaskStatus (..))
import Models.Validation
  ( Validation
  , ValidationError (..)
  , validateNonEmptyText
  )

-- | Identificador único de subtarea.
newtype SubtaskId = SubtaskId
  { unSubtaskId :: Text
  }
  deriving (Eq, Ord, Show, Generic)

instance ToJSON SubtaskId where
  toJSON (SubtaskId t) = toJSON t

instance FromJSON SubtaskId where
  parseJSON = withText "SubtaskId" $ \t ->
    if T.null (T.strip t)
      then fail "SubtaskId vacío"
      else pure (SubtaskId t)

-- | Subtarea de una actividad.
--
-- [@subtaskOrder@] Orden relativo (≥ 0) dentro de la actividad padre.
-- [@subtaskTaskId@] Actividad principal; debe existir en el catálogo.
data Subtask = Subtask
  { subtaskId          :: SubtaskId
  , subtaskName        :: Text
  , subtaskDescription :: Maybe Text
  , subtaskStatus      :: TaskStatus
  , subtaskOrder       :: Int
  , subtaskTaskId      :: TaskId
  }
  deriving (Eq, Show, Generic)

instance ToJSON Subtask
instance FromJSON Subtask

-- | Construye un 'SubtaskId' no vacío.
mkSubtaskId :: Text -> Validation SubtaskId
mkSubtaskId raw =
  let trimmed = T.strip raw
  in if T.null trimmed
       then Left (EmptyName "identificador de subtarea")
       else Right (SubtaskId trimmed)

-- | Constructor seguro de 'Subtask' (validaciones locales).
--
-- No comprueba la existencia de la actividad padre: use
-- 'Models.Integrity.validateSubtaskTask'.
mkSubtask
  :: SubtaskId
  -> Text
  -> Maybe Text
  -> TaskStatus
  -> Int
  -> TaskId
  -> Validation Subtask
mkSubtask sid name mDesc status order tid = do
  validName <- validateNonEmptyText "la subtarea" name
  validOrder <- validateNonNegativeOrder order
  pure Subtask
    { subtaskId          = sid
    , subtaskName        = validName
    , subtaskDescription = normalizeOptional mDesc
    , subtaskStatus      = status
    , subtaskOrder       = validOrder
    , subtaskTaskId      = tid
    }

validateNonNegativeOrder :: Int -> Validation Int
validateNonNegativeOrder n
  | n >= 0    = Right n
  | otherwise = Left (InvalidOrder n)

normalizeOptional :: Maybe Text -> Maybe Text
normalizeOptional Nothing = Nothing
normalizeOptional (Just t) =
  let s = T.strip t
  in if T.null s then Nothing else Just s

-- | Busca una subtarea por id.
findSubtaskById :: SubtaskId -> [Subtask] -> Maybe Subtask
findSubtaskById sid =
  foldr (\s acc -> if subtaskId s == sid then Just s else acc) Nothing

-- | Subtareas de una actividad dada.
subtasksForTask :: TaskId -> [Subtask] -> [Subtask]
subtasksForTask tid = filter ((== tid) . subtaskTaskId)

-- | Ordena por 'subtaskOrder' ascendente (estable respecto a igualdad).
sortSubtasks :: [Subtask] -> [Subtask]
sortSubtasks = sortOn subtaskOrder

-- | Progreso de subtareas: @(completadas, total, porcentaje 0–100)@.
--
-- Lista vacía ⇒ @(0, 0, 0)@ (no se inventa avance).
subtaskProgress :: [Subtask] -> (Int, Int, Double)
subtaskProgress xs =
  let total = length xs
      done  = length (filter ((== Completed) . subtaskStatus) xs)
  in if total == 0
       then (0, 0, 0)
       else (done, total, (fromIntegral done * 100) / fromIntegral total)
