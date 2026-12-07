-- | Vista de seguimiento y avance.
--
-- Muestra pendientes, completadas, porcentaje y vencimientos próximos
-- usando 'Logic.Statistics'.
module UI.ProgressView
  ( renderProgress
  ) where

import Control.Monad (void)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Statistics
  ( ProgressStats (..)
  , computeProgressStats
  , tasksDueWithin
  )
import Models.Task
  ( Task (..)
  , TaskStatus (..)
  , completedTasks
  , pendingTasks
  , taskDueDate
  , taskName
  , taskStatus
  )
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( formatDay
  , mkCard
  , mkMeter
  , mkSectionTitle
  )

-- | Panel de seguimiento a partir del estado actual.
renderProgress :: AppEnv -> UI Element
renderProgress env = do
  app <- readApp env
  let today = envToday env
      tasks = appTasks app
      stats = computeProgressStats today 7 tasks
      pending = pendingTasks tasks
      done = completedTasks tasks
      dueSoon = tasksDueWithin today 3 tasks

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkSectionTitle "Seguimiento"
        "Pendientes, completadas, avance y proximos vencimientos."
    , UI.div # set UI.class_ "card-grid" #+
        [ mkCard "Total" (show (statsTotalTasks stats))
        , mkCard "Pendientes" (show (statsPending stats))
        , mkCard "Completadas" (show (statsCompleted stats))
        , mkCard "Avance" (show (round (statsCompletionPct stats) :: Int) ++ "%")
        , mkCard "Alta prioridad" (show (statsHighPriority stats))
        , mkCard "Vencen en 3 dias" (show (length dueSoon))
        ]
    , mkMeter (statsCompletionPct stats) "Avance global"
    , UI.div # set UI.class_ "panel-grid" #+
        [ taskListPanel "Actividades pendientes" pending
        , taskListPanel "Historial completadas" done
        , taskListPanel "Proximas a vencer (3 dias)" dueSoon
        ]
    ]
  pure root

taskListPanel :: String -> [Task] -> UI Element
taskListPanel heading tasks =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text heading
    , if null tasks
        then UI.p # set UI.class_ "muted" # set UI.text "Sin elementos."
        else UI.ul # set UI.class_ "simple-list" #+ map item tasks
    ]
  where
    item t =
      UI.li # set UI.text
        (unpack (taskName t)
         ++ " | entrega " ++ formatDay (taskDueDate t)
         ++ " | " ++ statusLabel (taskStatus t))

statusLabel :: TaskStatus -> String
statusLabel Pending    = "Pendiente"
statusLabel InProgress = "En progreso"
statusLabel Completed  = "Completada"
