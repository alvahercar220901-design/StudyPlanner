{-# LANGUAGE OverloadedStrings #-}

-- | Filtros puros de actividades para calendario y listados.
module Logic.TaskFilter
  ( TaskFilter (..)
  , emptyTaskFilter
  , applyTaskFilter
  ) where

import Data.Time (Day)

import Logic.Priority
  ( PriorityLevel (..)
  , assessTask
  , assessedLevel
  )
import Models.Tag (TagId)
import Models.Task
  ( Task (..)
  , TaskStatus (..)
  )
import Models.Subject (SubjectId)

-- | Criterios opcionales (Nothing = sin filtro).
data TaskFilter = TaskFilter
  { tfSubject  :: Maybe SubjectId
  , tfPriority :: Maybe PriorityLevel
  , tfStatus   :: Maybe TaskStatus
  , tfTag      :: Maybe TagId
  }
  deriving (Eq, Show)

emptyTaskFilter :: TaskFilter
emptyTaskFilter = TaskFilter Nothing Nothing Nothing Nothing

-- | Aplica filtros; la prioridad se evalúa con @today@.
applyTaskFilter :: Day -> TaskFilter -> [Task] -> [Task]
applyTaskFilter today filt =
  filter match
  where
    match t =
      subjectOk t && statusOk t && tagOk t && priorityOk t
    subjectOk t =
      maybe True (== taskSubjectId t) (tfSubject filt)
    statusOk t =
      maybe True (== taskStatus t) (tfStatus filt)
    tagOk t =
      case tfTag filt of
        Nothing -> True
        Just tid -> tid `elem` taskTagIds t
    priorityOk t =
      case tfPriority filt of
        Nothing -> True
        Just lvl -> assessedLevel (assessTask today t) == lvl
