{-# LANGUAGE OverloadedStrings #-}

-- | Calendario académico: vistas mensual, semanal y diaria + filtros.
module UI.CalendarView
  ( renderCalendar
  ) where

import Control.Monad (void)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Text (pack, unpack)
import Data.Time (Day, addDays, toGregorian)
import Data.Time.Calendar.WeekDate (toWeekDate)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Calendar
  ( DayMarks (..)
  , MonthCell (..)
  , calendarMonth
  , dayMarks
  , tasksOnDay
  , unscheduledPending
  , weekDays
  )
import Logic.Priority
  ( PriorityLevel (..)
  , assessTask
  , assessedLevel
  )
import Logic.TaskFilter
  ( TaskFilter (..)
  , applyTaskFilter
  , emptyTaskFilter
  )
import Logic.TimeTracking
  ( effectiveStudiedMinutesForTask
  , minutesToHours
  )
import Models.Schedule
  ( DayOfWeek (..)
  , WeeklyAvailability
  , hoursFor
  )
import Models.Subject (Subject (..), SubjectId (..), unSubjectId)
import Models.Subtask
  ( Subtask (..)
  , sortSubtasks
  , subtasksForTask
  )
import Models.StudySession (StudySession)
import Models.Tag (Tag (..), TagId (..), unTagId)
import Models.Task
  ( Task (..)
  , TaskStatus (..)
  )
import Models.TimeEntry (TimeEntry)
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( clearChildren
  , dayLabelEs
  , formatDay
  , mkBadge
  , mkButtonGhost
  , mkButtonPrimary
  , mkEmptyState
  , mkLabel
  , mkSectionTitle
  , mkSelect
  )

data CalMode = ModeMonth | ModeWeek | ModeDay
  deriving (Eq, Show)

renderCalendar :: AppEnv -> UI Element
renderCalendar env = do
  modeRef <- liftIO (newIORef ModeMonth)
  dayRef <- liftIO (newIORef (envToday env))
  filterRef <- liftIO (newIORef emptyTaskFilter)

  app0 <- readApp env
  root <- UI.div # set UI.class_ "view"
  host <- UI.div # set UI.class_ "calendar-host"

  subjSel <- mkSelect (("", "Todas las materias") : subjectOpts (appSubjects app0))
  prioSel <- mkSelect
    [ ("", "Todas las prioridades")
    , ("high", "Alta")
    , ("medium", "Media")
    , ("low", "Baja")
    ]
  statusSel <- mkSelect
    [ ("", "Todos los estados")
    , ("pending", "Pendiente")
    , ("in_progress", "En progreso")
    , ("completed", "Completada")
    ]
  tagSel <- mkSelect (("", "Todas las etiquetas") : tagOpts (appTags app0))

  btnMonth <- mkButtonPrimary "Mes"
  btnWeek <- mkButtonGhost "Semana"
  btnDay <- mkButtonGhost "Dia"
  btnPrev <- mkButtonGhost "←"
  btnNext <- mkButtonGhost "→"
  btnToday <- mkButtonGhost "Hoy"
  btnApply <- mkButtonPrimary "Aplicar filtros"

  let redraw = do
        mode <- liftIO (readIORef modeRef)
        day <- liftIO (readIORef dayRef)
        filt <- liftIO (readIORef filterRef)
        app <- readApp env
        let today = envToday env
            filtered = applyTaskFilter today filt (appTasks app)
        clearChildren host
        view <- case mode of
          ModeMonth -> renderMonth dayRef modeRef redraw today day filtered app
          ModeWeek  -> renderWeek dayRef modeRef redraw today day filtered app
          ModeDay   -> renderDayView today day filtered app
        void $ element host #+ [element view]

  let setMode m = do
        liftIO (writeIORef modeRef m)
        redraw

  on UI.click btnMonth $ \_ -> setMode ModeMonth
  on UI.click btnWeek $ \_ -> setMode ModeWeek
  on UI.click btnDay $ \_ -> setMode ModeDay

  on UI.click btnPrev $ \_ -> do
    mode <- liftIO (readIORef modeRef)
    day <- liftIO (readIORef dayRef)
    let delta = case mode of
          ModeMonth -> addDays (-28) day
          ModeWeek  -> addDays (-7) day
          ModeDay   -> addDays (-1) day
    liftIO (writeIORef dayRef delta)
    redraw

  on UI.click btnNext $ \_ -> do
    mode <- liftIO (readIORef modeRef)
    day <- liftIO (readIORef dayRef)
    let delta = case mode of
          ModeMonth -> addDays 28 day
          ModeWeek  -> addDays 7 day
          ModeDay   -> addDays 1 day
    liftIO (writeIORef dayRef delta)
    redraw

  on UI.click btnToday $ \_ -> do
    liftIO (writeIORef dayRef (envToday env))
    redraw

  on UI.click btnApply $ \_ -> do
    s <- get UI.value subjSel
    p <- get UI.value prioSel
    st <- get UI.value statusSel
    tg <- get UI.value tagSel
    liftIO $ writeIORef filterRef TaskFilter
      { tfSubject = if null s then Nothing else Just (SubjectId (pack s))
      , tfPriority = parsePrio p
      , tfStatus = parseStatus st
      , tfTag = if null tg then Nothing else Just (TagId (pack tg))
      }
    redraw

  void $ element root #+
    [ mkSectionTitle "Calendario academico"
        "Vista general mensual, detalle semanal y foco diario. Los filtros reutilizan Logic."
    , UI.div # set UI.class_ "btn-row" #+
        [ element btnMonth, element btnWeek, element btnDay
        , element btnPrev, element btnToday, element btnNext
        ]
    , UI.div # set UI.class_ "form-card form-grid cal-filters" #+
        [ field "Materia" subjSel
        , field "Prioridad" prioSel
        , field "Estado" statusSel
        , field "Etiqueta" tagSel
        , UI.div # set UI.class_ "btn-row form-span" #+ [element btnApply]
        ]
    , element host
    ]
  redraw
  pure root

field :: String -> Element -> UI Element
field lab el = UI.div # set UI.class_ "field" #+ [mkLabel lab, element el]

subjectOpts :: [Subject] -> [(String, String)]
subjectOpts =
  map (\s -> (unpack (unSubjectId (subjectId s)), unpack (subjectName s)))

tagOpts :: [Tag] -> [(String, String)]
tagOpts = map (\t -> (unpack (unTagId (tagId t)), unpack (tagName t)))

parsePrio :: String -> Maybe PriorityLevel
parsePrio "high" = Just High
parsePrio "medium" = Just Medium
parsePrio "low" = Just Low
parsePrio _ = Nothing

parseStatus :: String -> Maybe TaskStatus
parseStatus "pending" = Just Pending
parseStatus "in_progress" = Just InProgress
parseStatus "completed" = Just Completed
parseStatus _ = Nothing

renderMonth
  :: IORef Day -> IORef CalMode -> UI () -> Day -> Day -> [Task] -> AppData
  -> UI Element
renderMonth dayRef modeRef redraw today anchor tasks app = do
  let (y, m, _) = toGregorian anchor
      cells = calendarMonth anchor
      avail = appAvailability app
      subjects = appSubjects app
  detailHost <- UI.div # set UI.class_ "cal-day-detail"
  monthGrid <- UI.div # set UI.class_ "cal-month-grid" #+
    ( map (\lab -> UI.div # set UI.class_ "cal-weekday" # set UI.text lab)
        ["Lun","Mar","Mie","Jue","Vie","Sab","Dom"]
      ++ map (monthCell dayRef modeRef redraw today tasks avail subjects detailHost) cells
    )
  UI.div #+
    [ UI.h3 # set UI.text ("Mes " ++ show m ++ " / " ++ show y)
    , element monthGrid
    , UI.p # set UI.class_ "muted" # set UI.text
        "Puntos: actividad · entrega proxima · vencida · sobrecarga. Clic para detalle o doble accion Ver dia."
    , UI.h3 # set UI.text "Detalle del dia"
    , element detailHost
    ]

monthCell
  :: IORef Day -> IORef CalMode -> UI () -> Day -> [Task]
  -> WeeklyAvailability -> [Subject] -> Element -> MonthCell
  -> UI Element
monthCell dayRef modeRef redraw today tasks avail subjects detailHost cell = do
  let d = cellDay cell
      marks = dayMarks today d avail tasks subjects
      onDay = tasksOnDay d tasks
      cls = unwords
        [ "cal-cell"
        , if cellInMonth cell then "in-month" else "out-month"
        , if d == today then "is-today" else ""
        , if markOverloaded marks then "is-overload" else ""
        ]
      (_, _, dom) = toGregorian d
  btn <- UI.button # set UI.class_ cls #+
    [ UI.span # set UI.class_ "cal-dom" # set UI.text (show dom)
    , indicators marks
    ]
  on UI.click btn $ \_ -> do
    liftIO (writeIORef dayRef d)
    clearChildren detailHost
    openDay <- mkButtonGhost "Abrir vista diaria"
    on UI.click openDay $ \_ -> do
      liftIO (writeIORef modeRef ModeDay)
      redraw
    void $ element detailHost #+ [daySummary d onDay, element openDay]
  pure btn

indicators :: DayMarks -> UI Element
indicators m =
  UI.div # set UI.class_ "cal-dots" #+
    ( [ UI.span # set UI.class_ "dot dot-act" | markActivityCount m > 0 ]
   ++ [ UI.span # set UI.class_ "dot dot-due" | markDueSoon m ]
   ++ [ UI.span # set UI.class_ "dot dot-over" | markOverdue m ]
   ++ [ UI.span # set UI.class_ "dot dot-load" | markOverloaded m ]
    )

daySummary :: Day -> [Task] -> UI Element
daySummary d tasks =
  if null tasks
    then mkEmptyState ("Sin entregas el " ++ formatDay d) "Selecciona otro dia o ajusta filtros."
    else UI.ul # set UI.class_ "simple-list" #+
           map (\t -> UI.li # set UI.text
                  (unpack (taskName t) ++ " · " ++ statusLabel (taskStatus t)))
                tasks

renderWeek
  :: IORef Day -> IORef CalMode -> UI () -> Day -> Day -> [Task] -> AppData
  -> UI Element
renderWeek dayRef modeRef redraw today anchor tasks app = do
  let days = weekDays anchor
      avail = appAvailability app
      unscheduled = unscheduledPending today avail tasks
  cols <- mapM (weekCol dayRef modeRef redraw today tasks avail) days
  let weekLabel = case days of
        (d0:_) -> formatDay d0
        []     -> formatDay anchor
  UI.div #+
    [ UI.h3 # set UI.text ("Semana de " ++ weekLabel)
    , UI.div # set UI.class_ "cal-week-grid" #+ map element cols
    , UI.h3 # set UI.text "Actividades no programadas"
    , if null unscheduled
        then UI.p # set UI.class_ "muted" # set UI.text
               "Todas las pendientes tienen hueco en el plan (o no hay pendientes)."
        else UI.ul # set UI.class_ "simple-list" #+
               map (\t -> UI.li # set UI.text (unpack (taskName t))) unscheduled
    ]

weekCol
  :: IORef Day -> IORef CalMode -> UI () -> Day -> [Task]
  -> WeeklyAvailability -> Day -> UI Element
weekCol dayRef modeRef redraw today tasks avail d = do
  let (_, _, iso) = toWeekDate d
      dow = toEnum (iso - 1) :: DayOfWeek
      freeH = hoursFor dow avail
      onDay = tasksOnDay d tasks
      loadH = sum (map taskEstimatedHours onDay)
      overloaded = loadH > freeH + 1e-9
  btn <- mkButtonGhost "Ver dia"
  on UI.click btn $ \_ -> do
    liftIO (writeIORef dayRef d)
    liftIO (writeIORef modeRef ModeDay)
    redraw
  UI.div # set UI.class_ (if overloaded then "cal-week-day overload" else "cal-week-day") #+
    [ UI.div # set UI.class_ "cal-week-head"
        # set UI.text (dayLabelEs dow ++ " " ++ formatDay d)
    , UI.p # set UI.class_ "muted" # set UI.text
        ("Disponible: " ++ show freeH ++ " h · Demanda entrega: " ++ show loadH ++ " h")
    , if null onDay
        then UI.p # set UI.class_ "muted" # set UI.text "Espacio libre / sin entregas"
        else UI.ul # set UI.class_ "simple-list" #+ map (weekItem today) onDay
    , element btn
    ]

weekItem :: Day -> Task -> UI Element
weekItem today t = do
  let lvl = assessedLevel (assessTask today t)
      badge = case lvl of
        High -> "badge-critical"
        Medium -> "badge-warn"
        Low -> "badge-ok"
      lab = case lvl of
        High -> "Alta"
        Medium -> "Media"
        Low -> "Baja"
  UI.li #+
    [ UI.span # set UI.text
        (unpack (taskName t) ++ " · " ++ show (taskEstimatedHours t) ++ " h ")
    , mkBadge badge lab
    ]

renderDayView :: Day -> Day -> [Task] -> AppData -> UI Element
renderDayView today day tasks app = do
  let onDay = tasksOnDay day tasks
      subtasks = appSubtasks app
      entries = appTimeEntries app
      sessions = appSessions app
  UI.div #+
    [ UI.h3 # set UI.text ("Dia " ++ formatDay day)
    , if null onDay
        then mkEmptyState "Sin actividades este dia" "Cambia de dia o revisa filtros."
        else UI.div # set UI.class_ "cal-day-list" #+
               map (dayCard today subtasks entries sessions) onDay
    ]

dayCard
  :: Day -> [Subtask] -> [TimeEntry] -> [StudySession] -> Task -> UI Element
dayCard today allSub entries sessions t = do
  let sts = sortSubtasks (subtasksForTask (taskId t) allSub)
      mins = effectiveStudiedMinutesForTask (taskId t) entries sessions
      lvl = assessedLevel (assessTask today t)
  UI.div # set UI.class_ "panel" #+
    [ UI.h4 # set UI.text (unpack (taskName t))
    , UI.p # set UI.class_ "muted" # set UI.text
        ("Estado: " ++ statusLabel (taskStatus t)
         ++ " · Prioridad: " ++ showLevel lvl
         ++ " · Estimado: " ++ show (taskEstimatedHours t) ++ " h"
         ++ " · Registrado: " ++ show (minutesToHours mins) ++ " h")
    , if null sts
        then UI.p # set UI.class_ "muted" # set UI.text "Sin subtareas"
        else UI.ul # set UI.class_ "simple-list" #+
               map (\s -> UI.li # set UI.text
                      (unpack (subtaskName s)
                       ++ " [" ++ statusLabel (subtaskStatus s) ++ "]"))
                    sts
    , UI.p # set UI.class_ "muted" # set UI.text
        "Usa Centro de concentracion para temporizar esta actividad."
    ]

statusLabel :: TaskStatus -> String
statusLabel Pending    = "Pendiente"
statusLabel InProgress = "En progreso"
statusLabel Completed  = "Completada"

showLevel :: PriorityLevel -> String
showLevel High   = "Alta"
showLevel Medium = "Media"
showLevel Low    = "Baja"
