{-# LANGUAGE OverloadedStrings #-}

-- | Vista Dashboard: indicadores, alertas y resumen semanal.
module UI.Dashboard
  ( renderDashboard
  ) where

import Control.Monad (void)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Alerts (Alert (..), AlertSeverity (..), generateAlerts)
import Logic.Priority
  ( PriorityAssessment (..)
  , PriorityLevel (..)
  , assessPendingTasks
  , highPriorityTasks
  , sortByPriorityDesc
  )
import Logic.Planner (buildWeeklyPlan, totalScheduledHours)
import Logic.Statistics
  ( ProductivityStats (..)
  , ProgressStats (..)
  , computeProductivityStats
  , computeProgressStats
  , tasksDueWithin
  )
import Logic.Workload (WorkloadReport (..), analyzeWorkloadWithStudied)
import Logic.TimeTracking (effectiveStudiedHoursMap)
import Models.Schedule (WeeklyPlan (..))
import Models.Task (Task (..), taskDueDate, taskName)
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( formatDay
  , mkCard
  , mkCardAccent
  , mkEmptyState
  , mkHeroBanner
  , mkMeter
  , mkSectionTitle
  )

-- | Construye el árbol DOM del dashboard a partir del 'AppData' actual.
renderDashboard :: AppEnv -> UI Element
renderDashboard env = do
  app <- readApp env
  let today = envToday env
      tasks = appTasks app
      subjects = appSubjects app
      avail = appAvailability app
      stats = computeProgressStats today 7 tasks
      highs = length (highPriorityTasks today tasks)
      dueSoon = tasksDueWithin today 7 tasks
      plan = buildWeeklyPlan today avail tasks
      ranked = take 5 (sortByPriorityDesc (assessPendingTasks today tasks))
      alerts = generateAlerts today 3 avail tasks (Just plan)
      nCrit = length (filter ((== AlertCritical) . alertSeverity) alerts)
      studied = effectiveStudiedHoursMap tasks (appTimeEntries app) (appSessions app)
      workload = analyzeWorkloadWithStudied today avail plan tasks subjects studied
      prod = computeProductivityStats today plan tasks
               (appTimeEntries app) (appSessions app)

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkHeroBanner "Tu semana academica"
        "Prioridades claras, carga visible y alertas que explican el siguiente paso."
    , mkSectionTitle "Dashboard"
        "Resumen, prioridades, alertas y cumplimiento."
    , UI.div # set UI.class_ "card-grid" #+
        [ mkCard "Materias" (show (length subjects))
        , mkCard "Pendientes" (show (statsPending stats))
        , mkCard "Completadas" (show (statsCompleted stats))
        , mkCardAccent "accent-warn" "Prioridad alta" (show highs)
        , mkCard "Avance %" (show (round (statsCompletionPct stats) :: Int) ++ "%")
        , mkCard "Horas planificadas" (fmt (totalScheduledHours plan))
        , mkCardAccent
            (if nCrit > 0 then "accent-critical" else "accent-ok")
            "Alertas criticas"
            (show nCrit)
        , mkCardAccent "accent-info" "Cumplimiento %"
            (show (round (prodWeeklyCompliancePct prod) :: Int) ++ "%")
        ]
    , mkMeter (statsCompletionPct stats) "Progreso de actividades"
    , UI.div # set UI.class_ "panel-grid" #+
        [ alertsPreview (take 4 alerts)
        , upcomingPanel dueSoon
        , priorityPanel ranked
        , weekSummaryPanel plan stats workload
        ]
    ]
  pure root

alertsPreview :: [Alert] -> UI Element
alertsPreview alerts =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Alertas recientes"
    , if null alerts
        then mkEmptyState "Sin alertas urgentes"
               "Revisa la seccion Alertas para el detalle completo."
        else UI.ul # set UI.class_ "simple-list" #+
               map (\a -> UI.li # set UI.text (unpack (alertMessage a))) alerts
    ]

upcomingPanel :: [Task] -> UI Element
upcomingPanel tasks =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Proximas entregas (7 dias)"
    , if null tasks
        then mkEmptyState "Sin entregas proximas" "Buen margen para planificar."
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
        then mkEmptyState "Sin pendientes" "No hay actividades que priorizar."
        else UI.ul # set UI.class_ "simple-list" #+ map priorityItem xs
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

weekSummaryPanel :: WeeklyPlan -> ProgressStats -> WorkloadReport -> UI Element
weekSummaryPanel plan stats workload =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Resumen semanal"
    , UI.p # set UI.text ("Bloques asignados: " ++ show (length (planSlots plan)))
    , UI.p # set UI.text ("Sin programar: " ++ show (length (planUnscheduled plan)))
    , UI.p # set UI.text ("Por vencer pronto: " ++ show (statsDueSoon stats))
    , UI.p # set UI.text
        ("Deficit de carga: " ++ fmt (workloadWeeklyDeficit workload) ++ " h")
    ]

fmt :: Double -> String
fmt x = show (fromIntegral (round (x * 10) :: Int) / 10)
