-- | Vista de priorización automática.
--
-- Solo presenta resultados de 'Logic.Priority' (puntuación, nivel,
-- explicación). No implementa la fórmula en la capa UI.
module UI.PriorityView
  ( renderPriority
  ) where

import Control.Monad (void)
import Data.Text (unpack)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Priority
  ( PriorityAssessment (..)
  , PriorityLevel (..)
  , assessPendingTasks
  , sortByPriorityDesc
  )
import Models.Task (Task (..), taskName, taskDueDate, difficultyToInt)
import Storage.JsonStorage (AppData (..))
import UI.App (AppEnv (..), readApp)
import UI.Widgets
  ( formatDay
  , mkSectionTitle
  )

-- | Tabla ordenada de pendientes con badge de nivel y razón.
renderPriority :: AppEnv -> UI Element
renderPriority env = do
  app <- readApp env
  let ranked = sortByPriorityDesc (assessPendingTasks (envToday env) (appTasks app))
  root <- UI.div # set UI.class_ "view"
  void $ element root #+
    [ mkSectionTitle "Priorizacion"
        "Clasificacion automatica por urgencia y dificultad. Las completadas no aparecen."
    , UI.p # set UI.class_ "muted" #
        set UI.text "Formula: Prioridad = Urgencia + (Dificultad x 10). Alta 80-100, Media 50-79, Baja <50."
    , if null ranked
        then UI.p # set UI.text "No hay actividades pendientes para priorizar."
        else priorityTable ranked
    ]
  pure root

priorityTable :: [PriorityAssessment] -> UI Element
priorityTable xs = do
  tbl <- UI.table # set UI.class_ "data-table"
  hdr <- UI.tr #+
    [ UI.th # set UI.text "Actividad"
    , UI.th # set UI.text "Entrega"
    , UI.th # set UI.text "Dif."
    , UI.th # set UI.text "Urgencia"
    , UI.th # set UI.text "Puntos"
    , UI.th # set UI.text "Nivel"
    , UI.th # set UI.text "Explicacion"
    ]
  void $ element tbl #+ (element hdr : map mkRow xs)
  pure tbl

mkRow :: PriorityAssessment -> UI Element
mkRow a =
  let task = assessedTask a
      badge = case assessedLevel a of
        High   -> "badge badge-high"
        Medium -> "badge badge-medium"
        Low    -> "badge badge-low"
      levelTxt = case assessedLevel a of
        High   -> "Alta"
        Medium -> "Media"
        Low    -> "Baja"
  in UI.tr #+
       [ UI.td # set UI.text (unpack (taskName task))
       , UI.td # set UI.text (formatDay (taskDueDate task))
       , UI.td # set UI.text (show (difficultyToInt (taskDifficulty task)))
       , UI.td # set UI.text (show (assessedUrgency a))
       , UI.td # set UI.text (show (assessedScore a))
       , UI.td #+ [UI.span # set UI.class_ badge # set UI.text levelTxt]
       , UI.td # set UI.class_ "reason" # set UI.text (unpack (assessedReason a))
       ]
