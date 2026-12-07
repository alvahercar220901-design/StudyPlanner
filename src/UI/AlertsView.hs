{-# LANGUAGE OverloadedStrings #-}

-- | Vista de alertas académicas (derivadas de 'Logic.Alerts').
module UI.AlertsView
  ( renderAlerts
  ) where

import Control.Monad (void)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Alerts
  ( Alert (..)
  , AlertSeverity (..)
  , AlertType (..)
  , generateAlerts
  )
import Logic.Planner (buildWeeklyPlan)
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( mkBadge
  , mkCardAccent
  , mkEmptyState
  , mkSectionTitle
  )

-- | Lista alertas actuales con severidad y mensaje explicable.
renderAlerts :: AppEnv -> UI Element
renderAlerts env = do
  app <- readApp env
  let today = envToday env
      plan = buildWeeklyPlan today (appAvailability app) (appTasks app)
      alerts = generateAlerts today 3 (appAvailability app) (appTasks app) (Just plan)
      nCrit = length (filter ((== AlertCritical) . alertSeverity) alerts)
      nWarn = length (filter ((== AlertWarning) . alertSeverity) alerts)
      nInfo = length (filter ((== AlertInfo) . alertSeverity) alerts)

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkSectionTitle "Alertas"
        "Avisos derivados de vencimientos, prioridad, plan y carga. No se almacenan: se recalculan al abrir."
    , UI.div # set UI.class_ "card-grid" #+
        [ mkCardAccent "accent-critical" "Criticas" (show nCrit)
        , mkCardAccent "accent-warn" "Advertencias" (show nWarn)
        , mkCardAccent "accent-info" "Informativas" (show nInfo)
        , mkCardAccent "accent-ok" "Total" (show (length alerts))
        ]
    , if null alerts
        then mkEmptyState "Todo en orden"
               "No hay alertas con la ventana de 3 dias. Sigue asi."
        else UI.div # set UI.class_ "alert-list" #+ map alertCard alerts
    ]
  pure root

alertCard :: Alert -> UI Element
alertCard a = do
  let (sevClass, sevLabel) = case alertSeverity a of
        AlertCritical -> ("badge-critical", "Critica")
        AlertWarning  -> ("badge-warn", "Advertencia")
        AlertInfo     -> ("badge-info", "Info")
      typeLabel = case alertType a of
        AlertOverdue          -> "Vencida"
        AlertDueSoon          -> "Proxima"
        AlertHighPriority     -> "Prioridad alta"
        AlertUnscheduled      -> "Sin programar"
        AlertInsufficientTime -> "Tiempo insuficiente"
        AlertPlanConflict     -> "Conflicto de plan"
  UI.div # set UI.class_ ("alert-card " ++ sevClass) #+
    [ UI.div # set UI.class_ "alert-card-head" #+
        [ mkBadge sevClass sevLabel
        , UI.span # set UI.class_ "alert-type" # set UI.text typeLabel
        ]
    , UI.p # set UI.class_ "alert-msg" # set UI.text (unpack (alertMessage a))
    ]
