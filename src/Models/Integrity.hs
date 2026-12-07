{-# LANGUAGE OverloadedStrings #-}

-- | Validaciones de integridad entre entidades (puras).
--
-- Complementa a los constructores locales ('mkSubtask', 'mkTag', …):
-- aquí se comprueban relaciones (FK lógicas), unicidad de IDs/nombres
-- y consistencia del agregado 'AppData'-like pasado como listas.
--
-- No realiza I/O. No importa 'Storage' (evita ciclos).
module Models.Integrity
  ( validateUniqueIds
  , validateUniqueTagNames
  , validateSubtaskTask
  , validateTimeEntryTask
  , validateSessionTask
  , validateHistoryTask
  , validateTaskTags
  , validateAllSubtasks
  , validateAllTimeEntries
  , validateAllSessions
  , validateAllTags
  , validateAllHistory
  ) where

import Data.List (nub)
import Data.Text (Text)

import Models.History (HistoryEntry (..))
import Models.StudySession (StudySession (..))
import Models.Subtask (Subtask (..))
import Models.Tag (Tag (..), TagId (..), findTagById)
import Models.Task (Task (..), TaskId (..))
import Models.TimeEntry (TimeEntry (..))
import Models.Validation
  ( Validation
  , ValidationError (..)
  )

-- | Exige que la proyección de IDs no tenga duplicados.
--
-- [@label@] Contexto para el mensaje ('DuplicateId').
validateUniqueIds :: Eq a => Text -> (b -> a) -> [b] -> Validation ()
validateUniqueIds label getId xs =
  let ids = map getId xs
  in if length ids == length (nub ids)
       then Right ()
       else Left (DuplicateId label)

-- | Nombres de etiqueta únicos (case-sensitive tras 'mkTag').
validateUniqueTagNames :: [Tag] -> Validation ()
validateUniqueTagNames tags =
  let names = map tagName tags
  in if length names == length (nub names)
       then Right ()
       else Left DuplicateTagName

-- | La subtarea referencia una actividad existente.
validateSubtaskTask :: [Task] -> Subtask -> Validation Subtask
validateSubtaskTask tasks sub =
  case findTask (subtaskTaskId sub) tasks of
    Just _  -> Right sub
    Nothing -> Left (UnknownTask (unTaskId (subtaskTaskId sub)))

-- | El registro de tiempo referencia una actividad existente.
validateTimeEntryTask :: [Task] -> TimeEntry -> Validation TimeEntry
validateTimeEntryTask tasks entry =
  case findTask (timeEntryTaskId entry) tasks of
    Just _  -> Right entry
    Nothing -> Left (UnknownTask (unTaskId (timeEntryTaskId entry)))

-- | La sesión referencia una actividad existente.
validateSessionTask :: [Task] -> StudySession -> Validation StudySession
validateSessionTask tasks sess =
  case findTask (sessionTaskId sess) tasks of
    Just _  -> Right sess
    Nothing -> Left (UnknownTask (unTaskId (sessionTaskId sess)))

-- | Si el historial apunta a una actividad, esta debe existir.
validateHistoryTask :: [Task] -> HistoryEntry -> Validation HistoryEntry
validateHistoryTask tasks entry =
  case historyTaskId entry of
    Nothing  -> Right entry
    Just tid ->
      case findTask tid tasks of
        Just _  -> Right entry
        Nothing -> Left (UnknownTask (unTaskId tid))

-- | Todas las etiquetas referenciadas por una actividad existen.
validateTaskTags :: [Tag] -> Task -> Validation Task
validateTaskTags tags task =
  case missing of
    []    -> Right task
    (t:_) -> Left (UnknownTag (unTagId t))
  where
    missing =
      [ tid
      | tid <- taskTagIds task
      , findTagById tid tags == Nothing
      ]

validateAllSubtasks :: [Task] -> [Subtask] -> Validation ()
validateAllSubtasks tasks subs = do
  validateUniqueIds "subtarea" subtaskId subs
  mapM_ (validateSubtaskTask tasks) subs

validateAllTimeEntries :: [Task] -> [TimeEntry] -> Validation ()
validateAllTimeEntries tasks entries = do
  validateUniqueIds "registro de tiempo" timeEntryId entries
  mapM_ (validateTimeEntryTask tasks) entries

validateAllSessions :: [Task] -> [StudySession] -> Validation ()
validateAllSessions tasks sessions = do
  validateUniqueIds "sesión" sessionId sessions
  mapM_ (validateSessionTask tasks) sessions

validateAllTags :: [Tag] -> Validation ()
validateAllTags tags = do
  validateUniqueIds "etiqueta" tagId tags
  validateUniqueTagNames tags

validateAllHistory :: [Task] -> [HistoryEntry] -> Validation ()
validateAllHistory tasks entries = do
  validateUniqueIds "historial" historyId entries
  mapM_ (validateHistoryTask tasks) entries

findTask :: TaskId -> [Task] -> Maybe Task
findTask tid =
  foldr (\t acc -> if taskId t == tid then Just t else acc) Nothing
