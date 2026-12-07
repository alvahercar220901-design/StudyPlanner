{-# LANGUAGE OverloadedStrings #-}

-- | Estadísticas visuales de productividad (Logic.Statistics + TimeTracking).
module UI.ProductivityView
  ( renderProductivity
  ) where

import Control.Monad (void)
import Data.Maybe (listToMaybe)
import Data.Text (unpack)
import Data.Time (Day, addDays)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Planner (buildWeeklyPlan)
import Logic.Statistics
  ( HistoryTrend (..)
  , ProductivityStats (..)
  , ProgressStats (..)
  , computeProductivityStats
  , computeProgressStats
  , historyTrends
  )
import Logic.TimeTracking
  ( EstimateActual (..)
  , SubjectTimeStats (..)
  , sessionStats
  , sessionStatsAvgStudyMinutes
  )
import Models.History (HistoryKind (..))
import Models.Subject (Subject (..), subjectId, subjectName, unSubjectId)
import Models.Task (Task (..), taskId, taskName, unTaskId)
import Models.TimeEntry (TimeEntry (..), timeEntryDate, timeEntryDurationMinutes)
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( formatDay
  , mkCard
  , mkCardAccent
  , mkEmptyState
  , mkMeter
  , mkSectionTitle
  )

-- | Panel visual; no inventa productividad ante ausencia de datos.
renderProductivity :: AppEnv -> UI Element
renderProductivity env = do
  app <- readApp env
  let today = envToday env
      tasks = appTasks app
      entries = appTimeEntries app
      sessions = appSessions app
      subjects = appSubjects app
      plan = buildWeeklyPlan today (appAvailability app) tasks
      prod = computeProductivityStats today plan tasks entries sessions
      progress = computeProgressStats today 7 tasks
      weekFrom = addDays (-6) today
      daySeries = dailyMinutes weekFrom today entries
      hasTime = any ((> 0) . snd) daySeries
        || prodRealStudyHours prod > 0
        || not (null (prodEstimateDeltas prod))
      avgSess = sessionStatsAvgStudyMinutes (sessionStats sessions)
      trends = historyTrends (appHistory app)

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    ( [ mkSectionTitle "Productividad"
          "Metricas derivadas de TimeEntry, sesiones y el plan. Sin datos no se muestra cero como logro."
      ]
      ++ if not hasTime && statsCompleted progress == 0
           then [ mkEmptyState "Aun no hay productividad que mostrar"
                    "Registra tiempo, completa sesiones o finaliza actividades." ]
           else
             [ UI.div # set UI.class_ "card-grid" #+
                 [ mkCardAccent "accent-info" "Estudio (7 dias)"
                     (fmtHours (prodRealStudyHours prod))
                 , mkCard "Planificado" (fmtHours (prodPlannedHours prod))
                 , complianceCard prod
                 , mkCard "Completadas" (show (statsCompleted progress))
                 , avgSessionCard avgSess
                 , mkCard "Avance global"
                     (show (round (statsCompletionPct progress) :: Int) ++ "%")
                 ]
             , mkMeter (statsCompletionPct progress) "Cumplimiento de actividades (completadas/total)"
             , sectionTitle "Tiempo de estudio por dia (ultima semana)"
                 "Barras proporcionales a minutos de TimeEntry por fecha. Dias sin registro se omiten o se marcan vacios."
             , dailyChart daySeries
             , sectionTitle "Distribucion por materia"
                 "Minutos efectivos (TimeEntry preferente; si no hay, sesiones de estudio)."
             , subjectChart subjects (prodBySubject prod)
             , sectionTitle "Estimado vs real"
                 "Solo actividades con tiempo registrado. Delta = real − estimado (horas)."
             , estimateTable tasks (prodEstimateDeltas prod)
             , sectionTitle "Evolucion historica"
                 "Conteo de eventos persistidos (no es una serie temporal inventada)."
             , historyPanel trends
             ]
      )
  pure root

complianceCard :: ProductivityStats -> UI Element
complianceCard prod =
  if prodPlannedHours prod <= 1e-9
    then mkCardAccent "accent-warn" "Cumplimiento semanal" "Sin plan"
    else mkCardAccent "accent-ok" "Cumplimiento semanal"
           (show (round (prodWeeklyCompliancePct prod) :: Int) ++ "%")

avgSessionCard :: Double -> UI Element
avgSessionCard avg =
  if avg <= 0
    then mkCard "Duracion media sesion" "Sin sesiones"
    else mkCard "Duracion media sesion" (show (round avg :: Int) ++ " min")

sectionTitle :: String -> String -> UI Element
sectionTitle h s =
  UI.div # set UI.class_ "prod-section" #+
    [ UI.h3 # set UI.text h
    , UI.p # set UI.class_ "muted" # set UI.text s
    ]

dailyMinutes :: Day -> Day -> [TimeEntry] -> [(Day, Int)]
dailyMinutes fromDay toDay entries =
  [ (d, sum [ timeEntryDurationMinutes e
            | e <- entries
            , timeEntryDate e == d
            ])
  | d <- [fromDay .. toDay]
  ]

dailyChart :: [(Day, Int)] -> UI Element
dailyChart series =
  let maxM = maximum (0 : map snd series)
      bars =
        if maxM <= 0
          then [mkEmptyState "Sin TimeEntry en la semana" "Registra tiempo en la vista Tiempo o finaliza sesiones de estudio."]
          else map (dayBar maxM) series
  in UI.div # set UI.class_ "bar-chart" #+ bars

dayBar :: Int -> (Day, Int) -> UI Element
dayBar maxM (d, mins) = do
  let pct = if maxM == 0 then 0 else (100 * mins) `div` maxM
      h = show (max 4 pct) ++ "%"
  UI.div # set UI.class_ "bar-item" #+
    [ UI.div # set UI.class_ "bar-track" #+
        [ UI.div # set UI.class_ "bar-fill"
            # set (UI.attr "style") ("height:" ++ h)
            # set (UI.attr "title") (show mins ++ " min")
        ]
    , UI.div # set UI.class_ "bar-label" # set UI.text (drop 5 (formatDay d))
    , UI.div # set UI.class_ "bar-value" # set UI.text
        (if mins == 0 then "—" else show mins ++ "m")
    ]

subjectChart :: [Subject] -> [SubjectTimeStats] -> UI Element
subjectChart subjects rows =
  if null rows
    then mkEmptyState "Sin distribucion por materia" "No hay minutos efectivos registrados."
    else do
      let maxM = maximum (map subjectTimeMinutes rows)
      UI.div # set UI.class_ "hbar-chart" #+ map (subjBar subjects maxM) rows

subjBar :: [Subject] -> Int -> SubjectTimeStats -> UI Element
subjBar subjects maxM statsRow = do
  let name = maybe (unpack (unSubjectId (subjectTimeId statsRow))) (unpack . subjectName)
               (listToMaybe [s | s <- subjects, subjectId s == subjectTimeId statsRow])
      pct = if maxM == 0 then 0 else (100 * subjectTimeMinutes statsRow) `div` maxM
  UI.div # set UI.class_ "hbar-row" #+
    [ UI.div # set UI.class_ "hbar-name" # set UI.text name
    , UI.div # set UI.class_ "hbar-track" #+
        [ UI.div # set UI.class_ "hbar-fill"
            # set (UI.attr "style") ("width:" ++ show pct ++ "%")
        ]
    , UI.div # set UI.class_ "hbar-val"
        # set UI.text (show (subjectTimeMinutes statsRow) ++ " min")
    ]

estimateTable :: [Task] -> [EstimateActual] -> UI Element
estimateTable _ [] =
  mkEmptyState "Sin comparaciones" "Cuando haya tiempo real se mostrara estimado vs actual."
estimateTable tasks deltas =
  UI.table # set UI.class_ "data-table" #+
    ( (UI.tr #+
        [ UI.th # set UI.text "Actividad"
        , UI.th # set UI.text "Estimado (h)"
        , UI.th # set UI.text "Real (h)"
        , UI.th # set UI.text "Delta"
        ])
    : map (estRow tasks) deltas
    )

estRow :: [Task] -> EstimateActual -> UI Element
estRow tasks ea =
  let name = maybe (unpack (unTaskId (eaTaskId ea))) (unpack . taskName)
               (listToMaybe [t | t <- tasks, taskId t == eaTaskId ea])
  in UI.tr #+
       [ UI.td # set UI.text name
       , UI.td # set UI.text (fmtHours (eaEstimatedHours ea))
       , UI.td # set UI.text (fmtHours (eaActualHours ea))
       , UI.td # set UI.text (fmtHours (eaDeltaHours ea))
       ]

historyPanel :: [HistoryTrend] -> UI Element
historyPanel trends =
  if all ((== 0) . trendCount) trends
    then mkEmptyState "Historial vacio" "Los eventos apareceran al completar sesiones o registrar tiempo."
    else UI.div # set UI.class_ "card-grid" #+ map trendCard trends

trendCard :: HistoryTrend -> UI Element
trendCard t =
  mkCard (kindLabel (trendKind t)) (show (trendCount t))

kindLabel :: HistoryKind -> String
kindLabel HistoryTaskCompleted   = "Completadas (hist)"
kindLabel HistoryTaskReopened    = "Reabiertas"
kindLabel HistoryTimeLogged      = "Tiempo registrado"
kindLabel HistorySessionFinished = "Sesiones finalizadas"

fmtHours :: Double -> String
fmtHours h =
  let r = fromIntegral (round (h * 10) :: Int) / 10 :: Double
  in show r ++ " h"
