{-# LANGUAGE OverloadedStrings #-}

-- | Vista de replanificación ('Logic.Replanner').
module UI.ReplanView
  ( renderReplan
  ) where

import Control.Monad (void)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Planner (totalScheduledHours)
import Logic.Replanner
  ( ReplanMove (..)
  , ReplanResult (..)
  , UnscheduledInfo (..)
  , replanWeek
  )
import Logic.TimeTracking (effectiveStudiedHoursMap)
import Models.Schedule
  ( DayOfWeek
  , PlannedSlot (..)
  , WeeklyPlan (..)
  )
import Models.Task (Task (..), TaskId, taskId, taskName, unTaskId)
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( dayLabelEs
  , mkCard
  , mkCardAccent
  , mkEmptyState
  , mkSectionTitle
  )

-- | Explica y visualiza la replanificación determinista de la semana.
renderReplan :: AppEnv -> UI Element
renderReplan env = do
  app <- readApp env
  let today = envToday env
      tasks = appTasks app
      studied = effectiveStudiedHoursMap tasks (appTimeEntries app) (appSessions app)
      result = replanWeek today (appAvailability app) tasks studied Nothing
      plan = replanPlan result
      nUn = length (replanUnscheduled result)
      nMoves = length (replanMoves result)

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkSectionTitle "Replanificar"
        "Recalcula la semana con horas restantes (estimado menos tiempo efectivo). Determinista y explicable."
    , UI.div # set UI.class_ "card-grid" #+
        [ mkCard "Horas en plan" (fmt (totalScheduledHours plan))
        , mkCard "Bloques" (show (length (planSlots plan)))
        , mkCardAccent
            (if nUn > 0 then "accent-warn" else "accent-ok")
            "Sin cupo"
            (show nUn)
        , mkCard "Actividades ajustadas"
            (show (length (replanAdjustedTasks result)))
        ]
    , UI.div # set UI.class_ "panel" #+
        [ UI.h3 # set UI.text "Plan propuesto"
        , if null (planSlots plan)
            then mkEmptyState "Sin bloques"
                   "No hay horas restantes que asignar o no hay disponibilidad."
            else UI.div # set UI.class_ "plan-chips" #+
                   map (slotChip (replanAdjustedTasks result)) (planSlots plan)
        ]
    , UI.div # set UI.class_ "panel-grid" #+
        [ unscheduledPanel (replanUnscheduled result)
        , movesPanel (replanMoves result) nMoves
        ]
    ]
  pure root

slotChip :: [Task] -> PlannedSlot -> UI Element
slotChip tasks slot =
  let name = maybe (unpack (unTaskId (slotTaskId slot)))
                   (unpack . taskName)
                   (lookupTask (slotTaskId slot) tasks)
  in UI.div # set UI.class_ "plan-chip" #+
       [ UI.span # set UI.class_ "chip-day" # set UI.text (dayLabelEs (slotDay slot))
       , UI.span # set UI.text (name ++ " · " ++ fmt (slotHours slot) ++ " h")
       ]

unscheduledPanel :: [UnscheduledInfo] -> UI Element
unscheduledPanel xs =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Sin espacio suficiente"
    , if null xs
        then mkEmptyState "Todo cabe" "Todas las horas restantes encontraron hueco."
        else UI.ul # set UI.class_ "simple-list explain-list" #+
               map (\u -> UI.li # set UI.text (unpack (unschedReason u))) xs
    ]

movesPanel :: [ReplanMove] -> Int -> UI Element
movesPanel moves n =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text ("Reubicaciones (" ++ show n ++ ")")
    , if null moves
        then mkEmptyState "Sin reubicaciones"
               "Abre esta vista tras cambiar tiempo o tareas para ver movimientos."
        else UI.ul # set UI.class_ "simple-list explain-list" #+
               map moveItem moves
    ]

moveItem :: ReplanMove -> UI Element
moveItem m =
  UI.li # set UI.text
    (unpack (unTaskId (moveTaskId m)) ++ ": "
     ++ daysTxt (moveFrom m) ++ " → " ++ daysTxt (moveTo m)
     ++ ". " ++ unpack (moveReason m))

daysTxt :: [DayOfWeek] -> String
daysTxt [] = "(ninguno)"
daysTxt ds = unwords (map dayLabelEs ds)

lookupTask :: TaskId -> [Task] -> Maybe Task
lookupTask tid =
  foldr (\t acc -> if taskId t == tid then Just t else acc) Nothing

fmt :: Double -> String
fmt x = show (fromIntegral (round (x * 10) :: Int) / 10)
