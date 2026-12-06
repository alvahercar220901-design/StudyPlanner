-- | Estadísticas puras de avance académico.
--
-- Agrega conteos y porcentajes a partir de listas de 'Task' y de
-- evaluaciones de 'Logic.Priority'. Sin I/O.
--
-- __Conceptos FP:__ 'filter', 'foldl', composición con 'pendingTasks'.
module Logic.Statistics
  ( ProgressStats (..)
  , computeProgressStats
  , completionPercentage
  , tasksDueWithin
  , countByPriorityLevel
  ) where

import Data.Time (Day, diffDays)

import Logic.Priority
  ( PriorityAssessment (..)
  , PriorityLevel (..)
  , assessPendingTasks
  )
import Models.Task
  ( Task (..)
  , completedTasks
  , pendingTasks
  )

-- | Resumen cuantitativo del estado académico (pensado para Dashboard
-- y Seguimiento).
data ProgressStats = ProgressStats
  { statsTotalTasks     :: Int     -- ^ Total de actividades.
  , statsPending        :: Int     -- ^ Pendientes.
  , statsCompleted      :: Int     -- ^ Completadas.
  , statsHighPriority   :: Int     -- ^ Pendientes de prioridad alta.
  , statsMediumPriority :: Int
  , statsLowPriority    :: Int
  , statsCompletionPct  :: Double  -- ^ Avance 0–100.
  , statsDueSoon        :: Int     -- ^ Pendientes que vencen en la ventana.
  }
  deriving (Eq, Show)

-- | Porcentaje de avance (0–100). Lista vacía ⇒ 0 (evita división por cero).
completionPercentage :: [Task] -> Double
completionPercentage tasks =
  let total = length tasks
      done  = length (completedTasks tasks)
  in if total == 0
       then 0
       else (fromIntegral done * 100) / fromIntegral total

-- | Actividades pendientes que vencen dentro de @n@ días.
--
-- Incluye las ya vencidas y las que vencen hoy (@diffDays ≤ n@).
--
-- [@today@] Fecha de referencia.
-- [@n@] Ventana en días (p. ej. 3 o 7).
tasksDueWithin :: Day -> Integer -> [Task] -> [Task]
tasksDueWithin today n =
  filter dueSoon . pendingTasks
  where
    dueSoon task =
      let daysLeft = diffDays (taskDueDate task) today
      in daysLeft <= n

-- | Cuenta cuántas evaluaciones tienen un nivel dado ('foldl').
countByPriorityLevel :: PriorityLevel -> [PriorityAssessment] -> Int
countByPriorityLevel level =
  foldl (\acc a -> if assessedLevel a == level then acc + 1 else acc) 0

-- | Calcula el panel de estadísticas a partir del catálogo completo.
--
-- [@today@] Fecha de referencia para prioridades y vencimientos.
-- [@dueSoonDays@] Ventana para 'statsDueSoon'.
-- [@tasks@] Todas las actividades (pendientes + completadas).
computeProgressStats :: Day -> Integer -> [Task] -> ProgressStats
computeProgressStats today dueSoonDays tasks =
  let pending = pendingTasks tasks
      done = completedTasks tasks
      assessments = assessPendingTasks today tasks
  in ProgressStats
       { statsTotalTasks     = length tasks
       , statsPending        = length pending
       , statsCompleted      = length done
       , statsHighPriority   = countByPriorityLevel High assessments
       , statsMediumPriority = countByPriorityLevel Medium assessments
       , statsLowPriority    = countByPriorityLevel Low assessments
       , statsCompletionPct  = completionPercentage tasks
       , statsDueSoon        = length (tasksDueWithin today dueSoonDays tasks)
       }
