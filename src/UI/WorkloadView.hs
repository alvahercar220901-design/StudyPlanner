{-# LANGUAGE OverloadedStrings #-}

-- | Vista de carga académica ('Logic.Workload').
module UI.WorkloadView
  ( renderWorkload
  ) where

import Control.Monad (void)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Planner (buildWeeklyPlan)
import Logic.TimeTracking (effectiveStudiedHoursMap)
import Logic.Workload
  ( DayLoad (..)
  , SubjectLoad (..)
  , WorkloadReport (..)
  , analyzeWorkloadWithStudied
  , overloadedDays
  )
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( dayLabelEs
  , mkCard
  , mkCardAccent
  , mkEmptyState
  , mkMeter
  , mkSectionTitle
  )

-- | Resumen de carga estimada vs disponibilidad y materias más pesadas.
renderWorkload :: AppEnv -> UI Element
renderWorkload env = do
  app <- readApp env
  let today = envToday env
      tasks = appTasks app
      plan = buildWeeklyPlan today (appAvailability app) tasks
      studied = effectiveStudiedHoursMap tasks (appTimeEntries app) (appSessions app)
      report = analyzeWorkloadWithStudied today (appAvailability app) plan
                 tasks (appSubjects app) studied
      overs = overloadedDays report
      concPct = workloadConcentration report * 100

  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkSectionTitle "Carga academica"
        "Horas estimadas pendientes frente a disponibilidad. Distinto del tiempo ya estudiado."
    , UI.div # set UI.class_ "card-grid" #+
        [ mkCard "Pendientes (h)" (fmt (workloadPendingHours report))
        , mkCard "Planificadas (h)" (fmt (workloadPlannedHours report))
        , mkCard "Disponibles (h)" (fmt (workloadAvailableHours report))
        , mkCardAccent
            (if workloadWeeklyDeficit report > 0 then "accent-critical" else "accent-ok")
            "Deficit semanal (h)"
            (fmt (workloadWeeklyDeficit report))
        ]
    , mkMeter concPct "Concentracion en el dia pico"
    , UI.div # set UI.class_ "panel" #+
        [ UI.h3 # set UI.text "Carga por dia"
        , UI.div # set UI.class_ "load-day-grid" #+
            map dayLoadCard (workloadDayLoads report)
        ]
    , UI.div # set UI.class_ "panel-grid" #+
        [ overloadPanel overs
        , subjectsPanel (workloadSubjectLoads report)
        ]
    ]
  pure root

dayLoadCard :: DayLoad -> UI Element
dayLoadCard load = do
  let avail = dayLoadAvailable load
      req = dayLoadRequired load
      pct = if avail <= 0
              then if req > 0 then 100 else 0
              else min 100 (100 * req / avail)
      tone = if dayLoadDeficit load > 0 then "load-day overload" else "load-day"
  UI.div # set UI.class_ tone #+
    [ UI.div # set UI.class_ "load-day-name" # set UI.text (dayLabelEs (dayLoadDay load))
    , mkMeter pct (fmt req ++ " / " ++ fmt avail ++ " h")
    , if dayLoadDeficit load > 0
        then UI.p # set UI.class_ "load-deficit"
               # set UI.text ("Exceso: " ++ fmt (dayLoadDeficit load) ++ " h")
        else UI.p # set UI.class_ "muted" # set UI.text "Dentro del cupo"
    ]

overloadPanel :: [DayLoad] -> UI Element
overloadPanel overs =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Dias sobrecargados"
    , if null overs
        then mkEmptyState "Sin sobrecarga" "Ningun dia supera la disponibilidad."
        else UI.ul # set UI.class_ "simple-list" #+
               map (\d -> UI.li # set UI.text
                     (dayLabelEs (dayLoadDay d) ++ ": +" ++ fmt (dayLoadDeficit d) ++ " h"))
                   overs
    ]

subjectsPanel :: [SubjectLoad] -> UI Element
subjectsPanel loads =
  UI.div # set UI.class_ "panel" #+
    [ UI.h3 # set UI.text "Materias con mas carga pendiente"
    , if null loads
        then mkEmptyState "Sin pendientes" "No hay horas estimadas por materia."
        else UI.ul # set UI.class_ "simple-list" #+
               map (\s -> UI.li # set UI.text
                     (unpack (subjectLoadName s) ++ " — "
                      ++ fmt (subjectLoadHours s) ++ " h ("
                      ++ show (subjectLoadTasks s) ++ " act.)"))
                   (take 8 loads)
    ]

fmt :: Double -> String
fmt x = show (fromIntegral (round (x * 10) :: Int) / 10)
