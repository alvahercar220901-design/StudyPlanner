{-# LANGUAGE OverloadedStrings #-}

-- | Tablero Kanban: Pendientes / En progreso / Completadas.
module UI.KanbanView
  ( renderKanban
  ) where

import Control.Monad (void, when)
import Data.Maybe (listToMaybe)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Models.Subject (Subject (..), subjectId, subjectName)
import Models.Subtask
  ( Subtask
  , subtaskProgress
  , subtasksForTask
  )
import Models.Tag (Tag (..), findTagById, tagColor, tagName)
import Models.Task
  ( Difficulty
  , Task (..)
  , TaskId
  , TaskStatus (..)
  , completedTasks
  , difficultyToInt
  , inProgressTasks
  , todoTasks
  )
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), flashOk, modifyApp, readApp)
import UI.Widgets
  ( formatDay
  , mkBadge
  , mkButtonGhost
  , mkButtonPrimary
  , mkEmptyState
  , mkSectionTitle
  )

-- | Tablero con columnas y controles convencionales de estado.
renderKanban :: AppEnv -> UI () -> UI Element
renderKanban env refresh = do
  app <- readApp env
  let tasks = appTasks app
      subjects = appSubjects app
      tags = appTags app
      subtasks = appSubtasks app

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkSectionTitle "Tablero Kanban"
        "Mueve actividades entre Pendientes, En progreso y Completadas. Los cambios se guardan."
    , UI.div # set UI.class_ "kanban-board" #+
        [ kanbanColumn env refresh "Pendientes" "kanban-col-todo"
            subjects tags subtasks (todoTasks tasks)
        , kanbanColumn env refresh "En progreso" "kanban-col-progress"
            subjects tags subtasks (inProgressTasks tasks)
        , kanbanColumn env refresh "Completadas" "kanban-col-done"
            subjects tags subtasks (completedTasks tasks)
        ]
    ]
  pure root

kanbanColumn
  :: AppEnv -> UI () -> String -> String
  -> [Subject] -> [Tag] -> [Subtask] -> [Task]
  -> UI Element
kanbanColumn env refresh colTitle cls subjects tags subtasks tasks = do
  body <-
    if null tasks
      then mkEmptyState "Sin actividades" "Nada en esta columna."
      else UI.div # set UI.class_ "kanban-cards" #+
             map (card env refresh subjects tags subtasks) tasks
  UI.div # set UI.class_ ("kanban-col " ++ cls) #+
    [ UI.h3 # set UI.class_ "kanban-col-title"
        # set UI.text (colTitle ++ " (" ++ show (length tasks) ++ ")")
    , element body
    ]

card
  :: AppEnv -> UI () -> [Subject] -> [Tag] -> [Subtask] -> Task -> UI Element
card env refresh subjects tags allSubtasks task = do
  let sid = taskSubjectId task
      subj = maybe "-" (unpack . subjectName)
               (listToMaybe [s | s <- subjects, subjectId s == sid])
      sts = subtasksForTask (taskId task) allSubtasks
      (done, total, pct) = subtaskProgress sts
      taskTags =
        [ t | tid <- taskTagIds task, Just t <- [findTagById tid tags] ]
      prio = show (difficultyToInt (taskDifficulty task :: Difficulty))

  btnPending <- mkButtonGhost "→ Pendiente"
  btnProgress <- mkButtonGhost "→ Progreso"
  btnDone <- mkButtonPrimary "→ Completada"

  on UI.click btnPending $ \_ -> setStatus env refresh (taskId task) Pending
  on UI.click btnProgress $ \_ -> setStatus env refresh (taskId task) InProgress
  on UI.click btnDone $ \_ -> setStatus env refresh (taskId task) Completed

  UI.div # set UI.class_ "kanban-card" #+
    [ UI.div # set UI.class_ "kanban-card-title" # set UI.text (unpack (taskName task))
    , UI.p # set UI.class_ "muted" # set UI.text ("Materia: " ++ subj)
    , UI.p # set UI.class_ "muted" # set UI.text ("Entrega: " ++ formatDay (taskDueDate task))
    , UI.div # set UI.class_ "kanban-meta" #+
        [ mkBadge "badge-info" ("Dif. " ++ prio)
        , mkBadge "badge-info" (show (taskEstimatedHours task) ++ " h")
        ]
    , if total == 0
        then UI.p # set UI.class_ "muted" # set UI.text "Sin subtareas"
        else UI.p # set UI.text
               ("Subtareas: " ++ show done ++ "/" ++ show total
                ++ " (" ++ show (round pct :: Int) ++ "%)")
    , tagRow taskTags
    , UI.div # set UI.class_ "btn-row" #+
        [ element btnPending, element btnProgress, element btnDone ]
    ]

tagRow :: [Tag] -> UI Element
tagRow [] = UI.div # set UI.class_ "tag-row"
tagRow xs = UI.div # set UI.class_ "tag-row" #+ map tagChip xs

tagChip :: Tag -> UI Element
tagChip t =
  UI.span
    # set UI.class_ "tag-chip"
    # set (UI.attr "style") ("background:" ++ unpack (tagColor t))
    # set UI.text (unpack (tagName t))

setStatus :: AppEnv -> UI () -> TaskId -> TaskStatus -> UI ()
setStatus env refresh tid status = do
  ok <- modifyApp env $ \a ->
    a { appTasks =
          map (\t -> if taskId t == tid then t { taskStatus = status } else t)
              (appTasks a)
      }
  when ok $ do
    flashOk env "Estado actualizado."
    refresh
