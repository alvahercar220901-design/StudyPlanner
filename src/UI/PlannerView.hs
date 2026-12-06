{-# LANGUAGE OverloadedStrings #-}

-- | Vista de planificación semanal y disponibilidad.
--
-- Permite editar horas/día, validar, persistir y mostrar el
-- 'WeeklyPlan' generado por 'Logic.Planner.buildWeeklyPlan'.
module UI.PlannerView
  ( renderPlanner
  ) where

import Control.Monad (forM, void, when)
import Data.Maybe (listToMaybe)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Planner (buildWeeklyPlan, totalScheduledHours)
import Models.Schedule
  ( DayOfWeek (..)
  , PlannedSlot (..)
  , WeeklyPlan (..)
  , emptyAvailability
  , hoursFor
  , setHours
  , validateAvailability
  )
import Models.Task (Task (..), TaskId (..), taskEstimatedHours, taskId, taskName)
import Models.Validation (formatValidationError)
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), flashErr, flashOk, modifyApp, readApp)
import UI.Widgets
  ( clearChildren
  , dayLabelEs
  , mkButtonPrimary
  , mkInput
  , mkLabel
  , mkSectionTitle
  )

-- | Formulario de disponibilidad + agenda / no programadas.
renderPlanner :: AppEnv -> UI () -> UI Element
renderPlanner env refresh = do
  app0 <- readApp env
  root <- UI.div # set UI.class_ "view"
  planHost <- UI.div # set UI.class_ "plan-host"
  inputs <- forM [minBound .. maxBound] $ \day -> do
    inp <- mkInput "number" "0"
    void $ element inp
      # set (UI.attr "min") "0"
      # set (UI.attr "step") "0.5"
      # set UI.value (show (hoursFor day (appAvailability app0)))
    pure (day, inp)

  btnSave <- mkButtonPrimary "Guardar disponibilidad y generar plan"

  let redrawPlan = do
        app <- readApp env
        let plan = buildWeeklyPlan (envToday env) (appAvailability app) (appTasks app)
        clearChildren planHost
        void $ element planHost #+ [planPanels (appTasks app) plan]

  on UI.click btnSave $ \_ -> do
    pairs <- mapM readDay inputs
    case sequence pairs of
      Left msg -> flashErr env msg
      Right dayHours ->
        let avail = foldr (\(d, h) acc -> setHours d h acc) emptyAvailability dayHours
        in case validateAvailability avail of
          Left err -> flashErr env (unpack (formatValidationError err))
          Right okAvail -> do
            ok <- modifyApp env $ \a -> a { appAvailability = okAvail }
            when ok $ do
              flashOk env "Disponibilidad guardada. Plan regenerado."
              redrawPlan
              refresh

  void $ element root #+
    [ mkSectionTitle "Planificacion semanal"
        "Define horas disponibles por dia y genera la distribucion por prioridad."
    , UI.div # set UI.class_ "form-card" #+
        [ UI.h3 # set UI.text "Horas disponibles"
        , UI.div # set UI.class_ "avail-grid" #+
            map (\(d, inp) ->
                  UI.div # set UI.class_ "field" #+
                    [ mkLabel (dayLabelEs d)
                    , element inp
                    ]) inputs
        , element btnSave
        ]
    , element planHost
    ]
  redrawPlan
  pure root

readDay :: (DayOfWeek, Element) -> UI (Either String (DayOfWeek, Double))
readDay (day, inp) = do
  raw <- get UI.value inp
  pure $ case reads raw of
    [(n, "")] | n >= 0 -> Right (day, n)
    _ -> Left ("Horas invalidas para " ++ dayLabelEs day)

planPanels :: [Task] -> WeeklyPlan -> UI Element
planPanels tasks plan = do
  wrap <- UI.div # set UI.class_ "panel-grid"
  void $ element wrap #+
    [ UI.div # set UI.class_ "panel" #+
        [ UI.h3 # set UI.text "Agenda semanal"
        , UI.p # set UI.text ("Horas totales asignadas: " ++ show (totalScheduledHours plan))
        , scheduleTable tasks (planSlots plan)
        ]
    , UI.div # set UI.class_ "panel" #+
        [ UI.h3 # set UI.text "No programadas"
        , unscheduledList tasks (planUnscheduled plan)
        ]
    ]
  pure wrap

scheduleTable :: [Task] -> [PlannedSlot] -> UI Element
scheduleTable tasks slots
  | null slots =
      UI.p # set UI.class_ "muted" # set UI.text "No hay bloques asignados."
  | otherwise = do
      tbl <- UI.table # set UI.class_ "data-table"
      hdr <- UI.tr #+
        [ UI.th # set UI.text "Dia"
        , UI.th # set UI.text "Actividad"
        , UI.th # set UI.text "Horas"
        ]
      void $ element tbl #+ (element hdr : map (slotRow tasks) slots)
      pure tbl

slotRow :: [Task] -> PlannedSlot -> UI Element
slotRow tasks slot =
  let name = maybe (unpack (unTaskId (slotTaskId slot)))
                   (unpack . taskName)
                   (findTask (slotTaskId slot) tasks)
  in UI.tr #+
       [ UI.td # set UI.text (dayLabelEs (slotDay slot))
       , UI.td # set UI.text name
       , UI.td # set UI.text (show (slotHours slot))
       ]

unscheduledList :: [Task] -> [TaskId] -> UI Element
unscheduledList tasks ids
  | null ids =
      UI.p # set UI.class_ "muted" # set UI.text "Todas las pendientes caben en la semana."
  | otherwise =
      UI.ul # set UI.class_ "simple-list" #+
        map (\tid ->
              let t = findTask tid tasks
                  label = maybe (unpack (unTaskId tid))
                                (\x -> unpack (taskName x)
                                       ++ " (faltan horas; estimado "
                                       ++ show (taskEstimatedHours x) ++ "h)")
                                t
              in UI.li # set UI.text label) ids

findTask :: TaskId -> [Task] -> Maybe Task
findTask tid = listToMaybe . filter ((== tid) . taskId)
