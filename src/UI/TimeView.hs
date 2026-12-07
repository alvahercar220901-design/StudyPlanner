{-# LANGUAGE OverloadedStrings #-}

-- | Vista de tiempo de estudio ('Logic.TimeTracking' + alta de TimeEntry).
module UI.TimeView
  ( renderTime
  ) where

import Control.Monad (void)
import Data.Maybe (listToMaybe)
import Data.Text (Text, pack, strip, unpack)
import qualified Data.Text as T
import Data.Time (Day, defaultTimeLocale, parseTimeM)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Planner (buildWeeklyPlan)
import Logic.Statistics (ProductivityStats (..), computeProductivityStats)
import Logic.TimeTracking
  ( EstimateActual (..)
  , PeriodTimeStats (..)
  , SessionStats (..)
  , SubjectTimeStats (..)
  , estimateVsActual
  , periodTimeStats
  , sessionStats
  , subjectTimeStats
  )
import Models.Subject (unSubjectId)
import Models.Task (Task (..), taskId, taskName, unTaskId)
import Models.TimeEntry (TimeEntry (..), mkTimeEntry)
import Models.Validation (formatValidationError)
import Storage.JsonStorage (AppData (..), newTimeEntryId)
import UI.App (AppEnv (..), flashErr, flashOk, modifyApp, readApp)
import UI.Widgets
  ( formatDay
  , mkButtonPrimary
  , mkCard
  , mkCardAccent
  , mkEmptyState
  , mkInput
  , mkLabel
  , mkSectionTitle
  , mkSelect
  )

-- | Panel de tiempo real, comparación estimado/real y formulario de registro.
renderTime :: AppEnv -> UI () -> UI Element
renderTime env refresh = do
  app <- readApp env
  let today = envToday env
      tasks = appTasks app
      entries = appTimeEntries app
      sessions = appSessions app
      plan = buildWeeklyPlan today (appAvailability app) tasks
      prod = computeProductivityStats today plan tasks entries sessions
      period = periodTimeStats today today entries sessions
      sess = sessionStats sessions
      deltas =
        [ estimateVsActual t entries sessions
        | t <- tasks
        , eaActualHours (estimateVsActual t entries sessions) > 0
        ]
      bySub = subjectTimeStats tasks entries sessions

  taskSel <- mkSelect (taskOptions tasks)
  dateIn <- mkInput "date" "" # set UI.value (formatDay today)
  minsIn <- mkInput "number" "Minutos" # set UI.value "25"
  noteIn <- mkInput "text" "Nota opcional"
  btnAdd <- mkButtonPrimary "Registrar tiempo"

  on UI.click btnAdd $ \_ -> do
    tidStr <- get UI.value taskSel
    dateStr <- get UI.value dateIn
    minsStr <- get UI.value minsIn
    noteStr <- get UI.value noteIn
    case parseMins minsStr of
      Nothing -> flashErr env "Indica minutos enteros mayores que 0."
      Just mins -> case parseDay dateStr of
        Nothing -> flashErr env "Fecha invalida."
        Just day ->
          case listToMaybe [ t | t <- tasks, unpack (unTaskId (taskId t)) == tidStr ] of
            Nothing -> flashErr env "Selecciona una actividad."
            Just task -> do
              eid <- liftIO newTimeEntryId
              case mkTimeEntry eid (taskId task) day mins (optionalNote noteStr) of
                Left err -> flashErr env (unpack (formatValidationError err))
                Right entry -> do
                  ok <- modifyApp env $ \a ->
                    a { appTimeEntries = appTimeEntries a ++ [entry] }
                  if ok
                    then do
                      flashOk env "Tiempo registrado."
                      refresh
                    else pure ()

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkSectionTitle "Tiempo de estudio"
        "TimeEntry es la fuente principal. Las sesiones completadas informan ritmo y descansos."
    , UI.div # set UI.class_ "card-grid" #+
        [ mkCardAccent "accent-info" "Estudio hoy (min)"
            (show (periodStudyMinutes period))
        , mkCard "Sesiones estudio" (show (sessionStatsCompletedStudy sess))
        , mkCard "Descanso (min)" (show (sessionStatsBreakMinutes sess))
        , mkCard "Prom. sesion (min)"
            (show (round (sessionStatsAvgStudyMinutes sess) :: Int))
        , mkCard "Cumplimiento semanal %"
            (show (round (prodWeeklyCompliancePct prod) :: Int) ++ "%")
        , mkCard "Sesgo est./real (h)" (fmt1 (prodEstimateBiasHours prod))
        ]
    , UI.div # set UI.class_ "form-card" #+
        [ UI.h3 # set UI.text "Registrar tiempo"
        , UI.div # set UI.class_ "form-grid" #+
            [ field "Actividad" (element taskSel)
            , field "Fecha" (element dateIn)
            , field "Minutos" (element minsIn)
            , field "Nota" (element noteIn)
            ]
        , UI.div # set UI.class_ "btn-row" #+ [element btnAdd]
        ]
    , UI.div # set UI.class_ "panel-grid" #+
        [ entriesPanel entries tasks
        , deltasPanel deltas
        , subjectsPanel bySub
        ]
    ]
  pure root

field :: String -> UI Element -> UI Element
field lab child =
  UI.div # set UI.class_ "field" #+ [mkLabel lab, child]

taskOptions :: [Task] -> [(String, String)]
taskOptions [] = [("", "(sin actividades)")]
taskOptions ts =
  [ (unpack (unTaskId (taskId t)), unpack (taskName t)) | t <- ts ]

entriesPanel :: [TimeEntry] -> [Task] -> UI Element
entriesPanel entries tasks =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Registros recientes"
    , if null entries
        then mkEmptyState "Sin registros"
               "Usa el formulario para anotar minutos reales de estudio."
        else UI.ul # set UI.class_ "simple-list" #+
               map (entryItem tasks) (take 12 (reverse entries))
    ]

entryItem :: [Task] -> TimeEntry -> UI Element
entryItem tasks e =
  let name = maybe (unpack (unTaskId (timeEntryTaskId e)))
                   (unpack . taskName)
                   (listToMaybe [ t | t <- tasks, taskId t == timeEntryTaskId e ])
  in UI.li # set UI.text
       (formatDay (timeEntryDate e) ++ " — " ++ name ++ ": "
        ++ show (timeEntryDurationMinutes e) ++ " min")

deltasPanel :: [EstimateActual] -> UI Element
deltasPanel deltas =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Estimado vs real"
    , if null deltas
        then mkEmptyState "Sin comparaciones"
               "Aparecen cuando una actividad tiene tiempo registrado."
        else UI.ul # set UI.class_ "simple-list" #+
               map (\d -> UI.li # set UI.text
                     (unpack (unTaskId (eaTaskId d)) ++ ": est "
                      ++ fmt1 (eaEstimatedHours d) ++ " h / real "
                      ++ fmt1 (eaActualHours d) ++ " h (delta "
                      ++ fmt1 (eaDeltaHours d) ++ ")"))
                   (take 10 deltas)
    ]

subjectsPanel :: [SubjectTimeStats] -> UI Element
subjectsPanel loads =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Tiempo por materia (min efectivos)"
    , if null loads
        then mkEmptyState "Sin tiempo por materia" "Registra estudio para ver el reparto."
        else UI.ul # set UI.class_ "simple-list" #+
               map (\s -> UI.li # set UI.text
                     (unpack (unSubjectId (subjectTimeId s)) ++ ": "
                      ++ show (subjectTimeMinutes s) ++ " min"))
                   loads
    ]

optionalNote :: String -> Maybe Text
optionalNote s =
  let t = strip (pack s)
  in if T.null t then Nothing else Just t

parseMins :: String -> Maybe Int
parseMins s = case reads s of
  [(n, "")] | n > 0 -> Just n
  _ -> Nothing

parseDay :: String -> Maybe Day
parseDay = parseTimeM True defaultTimeLocale "%Y-%m-%d"

fmt1 :: Double -> String
fmt1 x = show (fromIntegral (round (x * 10) :: Int) / 10)
