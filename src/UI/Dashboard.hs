-- | Vista Dashboard: indicadores, próximas entregas y resumen semanal.
--
-- Consume funciones puras de 'Logic.Priority', 'Logic.Planner' y
-- 'Logic.Statistics'; no recalcula reglas en la capa visual.
module UI.Dashboard
  ( renderDashboard
  ) where

import Control.Monad (void)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Priority
  ( PriorityAssessment (..)
  , PriorityLevel (..)
  , assessPendingTasks
  , highPriorityTasks
  , sortByPriorityDesc
  )
import Logic.Planner (buildWeeklyPlan, totalScheduledHours)
import Logic.Statistics (ProgressStats (..), computeProgressStats, tasksDueWithin)
import Models.Schedule (WeeklyPlan (..))
import Models.Task (Task (..), taskName, taskDueDate)
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( formatDay
  , mkCard
  , mkSectionTitle
  )

-- | Construye el árbol DOM del dashboard a partir del 'AppData' actual.
renderDashboard :: AppEnv -> UI Element
renderDashboard env = do
  app <- readApp env
  let today = envToday env
      tasks = appTasks app
      subjects = appSubjects app
      stats = computeProgressStats today 7 tasks
      highs = length (highPriorityTasks today tasks)
      dueSoon = tasksDueWithin today 7 tasks
      plan = buildWeeklyPlan today (appAvailability app) tasks
      ranked = take 5 (sortByPriorityDesc (assessPendingTasks today tasks))

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkSectionTitle "Dashboard"
        "Resumen academico, prioridades y plan de la semana."
    , UI.div # set UI.class_ "card-grid" #+
        [ mkCard "Materias" (show (length subjects))
        , mkCard "Pendientes" (show (statsPending stats))
        , mkCard "Completadas" (show (statsCompleted stats))
        , mkCard "Prioridad alta" (show highs)
        , mkCard "Avance %" (show (round (statsCompletionPct stats) :: Int) ++ "%")
        , mkCard "Horas planificadas" (show (totalScheduledHours plan))
        ]
    , UI.div # set UI.class_ "panel-grid" #+
        [ upcomingPanel dueSoon
        , priorityPanel ranked
        , weekSummaryPanel plan stats
        ]
    ]
  pure root

upcomingPanel :: [Task] -> UI Element
upcomingPanel tasks =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Proximas entregas (7 dias)"
    , if null tasks
        then UI.p # set UI.class_ "muted" # set UI.text "No hay entregas proximas."
        else UI.ul # set UI.class_ "simple-list" #+
               map (\t -> UI.li # set UI.text
                     (unpack (taskName t) ++ " - " ++ formatDay (taskDueDate t)))
                   tasks
    ]

priorityPanel :: [PriorityAssessment] -> UI Element
priorityPanel xs =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Top prioridades"
    , if null xs
        then UI.p # set UI.class_ "muted" # set UI.text "Sin pendientes."
        else UI.ul # set UI.class_ "simple-list" #+
               map priorityItem xs
    ]
  where
    priorityItem a =
      let lvl = case assessedLevel a of
            High   -> "ALTA"
            Medium -> "MEDIA"
            Low    -> "BAJA"
      in UI.li # set UI.text
           (lvl ++ " (" ++ show (assessedScore a) ++ ") - "
            ++ unpack (taskName (assessedTask a)))

weekSummaryPanel :: WeeklyPlan -> ProgressStats -> UI Element
weekSummaryPanel plan stats =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Resumen semanal"
    , UI.p # set UI.text ("Bloques asignados: " ++ show (length (planSlots plan)))
    , UI.p # set UI.text ("Sin programar: " ++ show (length (planUnscheduled plan)))
    , UI.p # set UI.text ("Por vencer pronto: " ++ show (statsDueSoon stats))
    ]
