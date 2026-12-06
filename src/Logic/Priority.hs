-- | Cálculo puro de prioridades académicas.
--
-- Separado de la UI y del almacenamiento: __ninguna__ función de este
-- módulo realiza I/O. La UI solo consume 'PriorityAssessment'.
--
-- __Fórmula:__
--
-- @
-- Prioridad = Urgencia(fecha) + (Dificultad × 10)
-- @
--
-- __Clasificación:__ ≥80 alta, ≥50 media, resto baja.
--
-- __Conceptos FP:__ composición (@map . filter@), 'sortBy' + 'Down',
-- guards/pattern matching en rangos, ADT 'PriorityLevel'.
module Logic.Priority
  ( PriorityLevel (..)
  , PriorityScore
  , PriorityAssessment (..)
  , urgencyPoints
  , difficultyPoints
  , priorityScore
  , classifyPriority
  , explainPriority
  , assessTask
  , assessPendingTasks
  , sortByPriorityDesc
  , highPriorityTasks
  ) where

import Data.List (sortBy)
import Data.Ord (comparing, Down (..))
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (Day, diffDays)

import Models.Task
  ( Task (..)
  , difficultyToInt
  , pendingTasks
  )

-- | Clasificación de prioridad según la puntuación total.
data PriorityLevel
  = High    -- ^ 80–100 puntos.
  | Medium  -- ^ 50–79 puntos.
  | Low     -- ^ Menos de 50 puntos.
  deriving (Eq, Ord, Show)

-- | Puntuación numérica de prioridad (típicamente entre 20 y 100
-- con la fórmula actual: urgencia 10–50 + dificultad 10–50).
type PriorityScore = Int

-- | Resultado completo del análisis de una actividad.
--
-- Agrupa puntuaciones parciales y una explicación textual para la UI
-- de priorización, sin recalcular en la vista.
data PriorityAssessment = PriorityAssessment
  { assessedTask             :: Task
    -- ^ Actividad evaluada.
  , assessedUrgency          :: Int
    -- ^ Puntos solo de urgencia (10–50).
  , assessedDifficultyPoints :: Int
    -- ^ Dificultad × 10 (10–50).
  , assessedScore            :: PriorityScore
    -- ^ Suma total.
  , assessedLevel            :: PriorityLevel
  , assessedReason           :: Text
    -- ^ Frase explicativa generada por 'explainPriority'.
  }
  deriving (Eq, Show)

-- | Calcula los puntos de urgencia según la proximidad a la entrega.
--
-- [@today@] Fecha de referencia (normalmente el día actual del sistema).
-- [@due@] Fecha de entrega de la actividad.
--
-- Se usa @diffDays due today@: negativo o cero implica vencida/hoy.
--
-- Tabla de rangos (acordada en el enunciado del proyecto):
--
-- * @daysLeft ≤ 0@  → 50 (vencida o hoy)
-- * @1..2@          → 40
-- * @3..7@          → 30
-- * @8..14@         → 20
-- * @> 14@          → 10
urgencyPoints :: Day -> Day -> Int
urgencyPoints today due =
  let daysLeft = diffDays due today
  -- Guards encadenados: el primer predicado cierto define el tramo.
  in case () of
       _ | daysLeft <= 0  -> 50
         | daysLeft <= 2  -> 40
         | daysLeft <= 7  -> 30
         | daysLeft <= 14 -> 20
         | otherwise      -> 10

-- | Puntos por dificultad: @nivel × 10@.
difficultyPoints :: Task -> Int
difficultyPoints task = difficultyToInt (taskDifficulty task) * 10

-- | Prioridad total = urgencia + dificultad×10.
--
-- Función __compuesta__ a partir de 'urgencyPoints' y 'difficultyPoints'.
priorityScore :: Day -> Task -> PriorityScore
priorityScore today task =
  urgencyPoints today (taskDueDate task) + difficultyPoints task

-- | Clasifica una puntuación en 'High' / 'Medium' / 'Low'.
classifyPriority :: PriorityScore -> PriorityLevel
classifyPriority score
  | score >= 80 = High
  | score >= 50 = Medium
  | otherwise   = Low

-- | Explicación breve (pura) de por qué se asignó esa prioridad.
--
-- Pensada para mostrarse en la tabla de priorización de la UI.
explainPriority :: Day -> Task -> Text
explainPriority today task =
  let due = taskDueDate task
      daysLeft = diffDays due today
      urg = urgencyPoints today due
      diffPts = difficultyPoints task
      score = urg + diffPts
      level = classifyPriority score
      urgencyText = case () of
        _ | daysLeft < 0  -> "ya esta vencida"
          | daysLeft == 0 -> "vence hoy"
          | daysLeft <= 2 -> "vence en " <> T.pack (show daysLeft) <> " dia(s)"
          | daysLeft <= 7 -> "vence en " <> T.pack (show daysLeft) <> " dias"
          | daysLeft <= 14 -> "vence en " <> T.pack (show daysLeft) <> " dias"
          | otherwise     -> "vence dentro de mas de 14 dias"
      levelText = case level of
        High   -> "alta"
        Medium -> "media"
        Low    -> "baja"
  in "Prioridad " <> levelText
       <> " (" <> T.pack (show score) <> " pts): "
       <> urgencyText <> " (" <> T.pack (show urg) <> " urgencia) + "
       <> "dificultad " <> T.pack (show (difficultyToInt (taskDifficulty task)))
       <> " (" <> T.pack (show diffPts) <> " pts)."

-- | Evalúa una actividad individual (pendiente o no).
--
-- Para excluir completadas use 'assessPendingTasks'.
assessTask :: Day -> Task -> PriorityAssessment
assessTask today task =
  let urg = urgencyPoints today (taskDueDate task)
      diffPts = difficultyPoints task
      score = urg + diffPts
  in PriorityAssessment
       { assessedTask = task
       , assessedUrgency = urg
       , assessedDifficultyPoints = diffPts
       , assessedScore = score
       , assessedLevel = classifyPriority score
       , assessedReason = explainPriority today task
       }

-- | Evalúa solo actividades pendientes.
--
-- Composición: @map (assessTask today) . pendingTasks@.
assessPendingTasks :: Day -> [Task] -> [PriorityAssessment]
assessPendingTasks today =
  map (assessTask today) . pendingTasks

-- | Ordena evaluaciones de mayor a menor puntuación.
--
-- @Down@ invierte el orden natural de 'Ord' sobre la puntuación.
sortByPriorityDesc :: [PriorityAssessment] -> [PriorityAssessment]
sortByPriorityDesc = sortBy (comparing (Down . assessedScore))

-- | Obtiene las tareas pendientes clasificadas como 'High'.
--
-- Pipeline: evaluar → filtrar nivel → recuperar 'Task'.
highPriorityTasks :: Day -> [Task] -> [Task]
highPriorityTasks today =
  map assessedTask
    . filter ((== High) . assessedLevel)
    . assessPendingTasks today
