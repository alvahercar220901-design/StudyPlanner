-- | Layout compartido: sidebar, panel principal y navegación.
--
-- 'setupAppShell' monta la cáscara una vez; 'navigate' limpia
-- 'envContent' y renderiza la vista correspondiente.
module UI.Layout
  ( PageId (..)
  , pageTitle
  , setupAppShell
  ) where

import Control.Monad (void)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import UI.AlertsView (renderAlerts)
import UI.App (AppEnv (..))
import UI.CalendarView (renderCalendar)
import UI.Dashboard (renderDashboard)
import UI.FocusView (renderFocus)
import UI.KanbanView (renderKanban)
import UI.PlannerView (renderPlanner)
import UI.PriorityView (renderPriority)
import UI.ProductivityView (renderProductivity)
import UI.ProgressView (renderProgress)
import UI.ReplanView (renderReplan)
import UI.SubjectsView (renderSubjects)
import UI.TasksView (renderTasks)
import UI.TimeView (renderTime)
import UI.Widgets (clearChildren)
import UI.WorkloadView (renderWorkload)

-- | Identificador de sección de la interfaz.
data PageId
  = PageDashboard
  | PageSubjects
  | PageTasks
  | PageCalendar
  | PageKanban
  | PagePriority
  | PagePlanner
  | PageAlerts
  | PageWorkload
  | PageTime
  | PageReplan
  | PageProgress
  | PageFocus
  | PageProductivity
  deriving (Eq, Show)

-- | Título visible de cada sección.
pageTitle :: PageId -> String
pageTitle page = case page of
  PageDashboard    -> "Dashboard"
  PageSubjects     -> "Materias"
  PageTasks        -> "Actividades"
  PageCalendar     -> "Calendario"
  PageKanban       -> "Kanban"
  PagePriority     -> "Priorizacion"
  PagePlanner      -> "Plan semanal"
  PageAlerts       -> "Alertas"
  PageWorkload     -> "Carga"
  PageTime         -> "Tiempo"
  PageReplan       -> "Replanificar"
  PageProgress     -> "Seguimiento"
  PageFocus        -> "Concentracion"
  PageProductivity -> "Productividad"

-- | Grupos del menú (jerarquía de navegación).
navGroups :: [(String, [PageId])]
navGroups =
  [ ("Organizar"
    , [ PageDashboard, PageSubjects, PageTasks, PageCalendar, PageKanban
      , PagePriority, PagePlanner
      ])
  , ("Inteligencia"
    , [PageAlerts, PageWorkload, PageTime, PageReplan])
  , ("Avance"
    , [PageProgress, PageFocus, PageProductivity])
  ]

setupAppShell :: Window -> AppEnv -> UI ()
setupAppShell window env = do
  void $ return window # set UI.title "StudyPlanner"
  void $ UI.getHead window #+
    [ UI.mkElement "link"
        # set UI.rel "stylesheet"
        # set UI.href "/static/css/style.css"
    ]

  pageRef <- liftIO (newIORef PageDashboard)
  navHost <- UI.ul # set UI.class_ "nav-list"
  sidebar <- UI.div # set UI.class_ "sidebar" #+
    [ UI.div # set UI.class_ "brand-block" #+
        [ UI.h1 # set UI.class_ "brand" # set UI.text "StudyPlanner"
        , UI.p # set UI.class_ "brand-tag" # set UI.text "Planifica. Prioriza. Avanza."
        ]
    , element navHost
    ]

  mainPanel <- UI.div # set UI.class_ "main-panel" #+
    [ element (envFlash env)
    , element (envContent env)
    ]

  let navigate page = do
        liftIO (writeIORef pageRef page)
        rebuildNav navHost pageRef navigate
        clearChildren (envContent env)
        view <- renderPage env navigate page
        void $ element (envContent env) #+ [element view]

  rebuildNav navHost pageRef navigate
  void $ getBody window #+
    [ UI.div # set UI.class_ "app-shell" #+ [element sidebar, element mainPanel] ]
  navigate PageDashboard

rebuildNav :: Element -> IORef PageId -> (PageId -> UI ()) -> UI ()
rebuildNav navHost pageRef navigate = do
  current <- liftIO (readIORef pageRef)
  clearChildren navHost
  void $ element navHost #+ concatMap (groupItems current navigate) navGroups

groupItems :: PageId -> (PageId -> UI ()) -> (String, [PageId]) -> [UI Element]
groupItems current navigate (label, pages) =
  (UI.li # set UI.class_ "nav-group" # set UI.text label)
    : map (navItem current navigate) pages

navItem :: PageId -> (PageId -> UI ()) -> PageId -> UI Element
navItem current navigate page = do
  let cls = if page == current then "nav-item active" else "nav-item"
  link <- UI.a # set UI.class_ cls # set UI.href "#" # set UI.text (pageTitle page)
  on UI.click link $ \_ -> navigate page
  UI.li #+ [element link]

renderPage :: AppEnv -> (PageId -> UI ()) -> PageId -> UI Element
renderPage env navigate page = case page of
  PageDashboard    -> renderDashboard env
  PageSubjects     -> renderSubjects env (navigate PageSubjects)
  PageTasks        -> renderTasks env (navigate PageTasks)
  PageCalendar     -> renderCalendar env
  PageKanban       -> renderKanban env (navigate PageKanban)
  PagePriority     -> renderPriority env
  PagePlanner      -> renderPlanner env (navigate PagePlanner)
  PageAlerts       -> renderAlerts env
  PageWorkload     -> renderWorkload env
  PageTime         -> renderTime env (navigate PageTime)
  PageReplan       -> renderReplan env
  PageProgress     -> renderProgress env
  PageFocus        -> renderFocus env (navigate PageFocus)
  PageProductivity -> renderProductivity env
