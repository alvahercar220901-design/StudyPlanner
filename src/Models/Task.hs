{-# LANGUAGE DeriveGeneric #-}

-- | Modelo de actividad / tarea académica.
--
-- Incluye los ADTs 'TaskStatus' y 'Difficulty' (evitan representar
-- estados o niveles como cadenas libres), el registro 'Task' y
-- constructores/filtros puros.
--
-- __Conceptos FP:__ ADTs + 'Enum', composición @filter . (==) . field@,
-- validación con 'Either', pattern matching en JSON/'mkDifficulty'.
module Models.Task
  ( TaskId (..)
  , TaskStatus (..)
  , Difficulty (..)
  , Task (..)
  , mkTaskId
  , mkDifficulty
  , difficultyToInt
  , mkTask
  , mkTaskWithTags
  , validateTaskSubject
  , pendingTasks
  , todoTasks
  , inProgressTasks
  , completedTasks
  , activeTasks
  ) where

import Data.Aeson
  ( FromJSON (..)
  , ToJSON (..)
  , object
  , parseJSON
  , withObject
  , withText
  , (.:)
  , (.:?)
  , (.=)
  , (.!=)
  )
import Data.Text (Text)
import qualified Data.Text as T
import Data.Time (Day)
import GHC.Generics (Generic)

import Models.Subject (Subject (..), SubjectId (..), findSubjectById)
import Models.Tag (TagId)
import Models.Validation
  ( Validation
  , ValidationError (..)
  , validateNonEmptyText
  )

-- | Identificador único de una actividad.
newtype TaskId = TaskId
  { unTaskId :: Text
    -- ^ Valor textual del ID.
  }
  deriving (Eq, Ord, Show, Generic)

instance ToJSON TaskId where
  toJSON (TaskId t) = toJSON t

instance FromJSON TaskId where
  parseJSON = withText "TaskId" $ \t ->
    if T.null (T.strip t)
      then fail "TaskId vacío"
      else pure (TaskId t)

-- | Estado de una actividad (ADT; no se usa 'String' para el estado).
--
-- [@Pending@] Pendiente de realización.
-- [@InProgress@] En curso (Kanban / concentración).
-- [@Completed@] Finalizada; no entra en priorización ni planificación.
--
-- JSON: @pending@ / @in_progress@ / @completed@ (compatible con 1.0).
data TaskStatus
  = Pending
  | InProgress
  | Completed
  deriving (Eq, Ord, Show, Generic)

instance ToJSON TaskStatus where
  toJSON Pending    = "pending"
  toJSON InProgress = "in_progress"
  toJSON Completed  = "completed"

instance FromJSON TaskStatus where
  parseJSON = withText "TaskStatus" $ \t -> case t of
    "pending"     -> pure Pending
    "in_progress" -> pure InProgress
    "completed"   -> pure Completed
    _             -> fail $ "TaskStatus desconocido: " ++ T.unpack t

-- | Dificultad discreta del 1 al 5.
--
-- Representar el nivel como ADT (en lugar de 'Int' libre) garantiza
-- en tiempo de compilación que solo existen cinco valores válidos
-- una vez construido el dato.
data Difficulty
  = Diff1  -- ^ Muy fácil (1).
  | Diff2  -- ^ Fácil (2).
  | Diff3  -- ^ Media (3).
  | Diff4  -- ^ Difícil (4).
  | Diff5  -- ^ Muy difícil (5).
  deriving (Eq, Ord, Show, Enum, Bounded, Generic)

-- | Convierte 'Difficulty' al entero 1–5 usado en la fórmula de prioridad.
--
-- @difficultyToInt d = fromEnum d + 1@
difficultyToInt :: Difficulty -> Int
difficultyToInt d = fromEnum d + 1

-- | Intenta construir 'Difficulty' desde un entero.
--
-- [@n@] Debe cumplir @1 ≤ n ≤ 5@; en otro caso 'DifficultyOutOfRange'.
mkDifficulty :: Int -> Validation Difficulty
mkDifficulty n
  | n >= 1 && n <= 5 = Right (toEnum (n - 1))
  | otherwise        = Left (DifficultyOutOfRange n)

instance ToJSON Difficulty where
  toJSON d = toJSON (difficultyToInt d)

instance FromJSON Difficulty where
  parseJSON value = do
    n <- parseJSON value
    case mkDifficulty n of
      Right d -> pure d
      Left _  -> fail $ "Difficulty fuera de rango: " ++ show (n :: Int)

-- | Actividad académica completa.
--
-- [@taskEstimatedHours@] Debe ser > 0 (validado por 'mkTask').
-- [@taskSubjectId@] Debe existir en el catálogo (véase 'validateTaskSubject').
-- [@taskTagIds@] Etiquetas opcionales (esquema ≥ 2). Ausente en JSON 1.0 ⇒ @[].
data Task = Task
  { taskId             :: TaskId
  , taskName           :: Text
  , taskDescription    :: Text
  , taskSubjectId      :: SubjectId
  , taskDueDate        :: Day
  , taskDifficulty     :: Difficulty
  , taskEstimatedHours :: Double
  , taskStatus         :: TaskStatus
  , taskTagIds         :: [TagId]
  }
  deriving (Eq, Show, Generic)

instance ToJSON Task where
  toJSON t = object
    [ "taskId"             .= taskId t
    , "taskName"           .= taskName t
    , "taskDescription"    .= taskDescription t
    , "taskSubjectId"      .= taskSubjectId t
    , "taskDueDate"        .= taskDueDate t
    , "taskDifficulty"     .= taskDifficulty t
    , "taskEstimatedHours" .= taskEstimatedHours t
    , "taskStatus"         .= taskStatus t
    , "taskTagIds"         .= taskTagIds t
    ]

instance FromJSON Task where
  parseJSON = withObject "Task" $ \o -> Task
    <$> o .: "taskId"
    <*> o .: "taskName"
    <*> o .: "taskDescription"
    <*> o .: "taskSubjectId"
    <*> o .: "taskDueDate"
    <*> o .: "taskDifficulty"
    <*> o .: "taskEstimatedHours"
    <*> o .: "taskStatus"
    <*> o .:? "taskTagIds" .!= []

-- | Construye un 'TaskId' no vacío.
mkTaskId :: Text -> Validation TaskId
mkTaskId raw =
  let trimmed = T.strip raw
  in if T.null trimmed
       then Left (EmptyName "identificador de actividad")
       else Right (TaskId trimmed)

-- | Constructor seguro de actividad (validaciones locales).
--
-- Valida nombre no vacío y duración estrictamente positiva.
-- No comprueba la existencia de la materia: use 'validateTaskSubject'.
mkTask
  :: TaskId
  -> Text          -- ^ Nombre.
  -> Text          -- ^ Descripción (se recorta; puede quedar vacía).
  -> SubjectId
  -> Day           -- ^ Fecha de entrega.
  -> Difficulty
  -> Double        -- ^ Horas estimadas (> 0).
  -> TaskStatus
  -> Validation Task
mkTask tid name desc sid due diff hours status =
  mkTaskWithTags tid name desc sid due diff hours status []

-- | Como 'mkTask', permitiendo etiquetas iniciales.
mkTaskWithTags
  :: TaskId
  -> Text
  -> Text
  -> SubjectId
  -> Day
  -> Difficulty
  -> Double
  -> TaskStatus
  -> [TagId]
  -> Validation Task
mkTaskWithTags tid name desc sid due diff hours status tagIds = do
  validName <- validateNonEmptyText "la actividad" name
  validHours <- validatePositiveHours hours
  pure Task
    { taskId             = tid
    , taskName           = validName
    , taskDescription    = T.strip desc
    , taskSubjectId      = sid
    , taskDueDate        = due
    , taskDifficulty     = diff
    , taskEstimatedHours = validHours
    , taskStatus         = status
    , taskTagIds         = tagIds
    }

-- | Exige duración estrictamente positiva.
validatePositiveHours :: Double -> Validation Double
validatePositiveHours h
  | h > 0     = Right h
  | otherwise = Left (NonPositiveDuration h)

-- | Comprueba que la materia asociada exista en el catálogo.
--
-- [@subjects@] Catálogo actual.
-- [@task@] Actividad ya construida.
--
-- __Resultado:__ la misma tarea o 'UnknownSubject'.
validateTaskSubject :: [Subject] -> Task -> Validation Task
validateTaskSubject subjects task =
  case findSubjectById (taskSubjectId task) subjects of
    Just _  -> Right task
    Nothing -> Left (UnknownSubject (unSubjectId (taskSubjectId task)))

-- | Actividades aún no terminadas (pendientes o en progreso).
--
-- Usado por priorización y planificación: todo lo que no está 'Completed'.
pendingTasks :: [Task] -> [Task]
pendingTasks = activeTasks

-- | Solo estado 'Pending' (columna Kanban).
todoTasks :: [Task] -> [Task]
todoTasks = filter ((== Pending) . taskStatus)

-- | Actividades en curso.
inProgressTasks :: [Task] -> [Task]
inProgressTasks = filter ((== InProgress) . taskStatus)

-- | Sinónimo de 'pendingTasks': no completadas.
activeTasks :: [Task] -> [Task]
activeTasks = filter ((/= Completed) . taskStatus)

-- | Selecciona actividades completadas.
completedTasks :: [Task] -> [Task]
completedTasks = filter ((== Completed) . taskStatus)
