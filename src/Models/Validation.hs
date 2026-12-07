-- | Errores de validación de dominio.
--
-- Todas las funciones de este módulo son __puras__ (sin I/O). No importa
-- otros módulos de @Models@ para evitar dependencias circulares: los
-- mensajes usan 'Text' en lugar de tipos como 'SubjectId'.
--
-- __Conceptos FP:__ tipos algebraicos, pattern matching en
-- 'formatValidationError', inmutabilidad de valores 'Either'.
module Models.Validation
  ( ValidationError (..)
  , Validation
  , validateNonEmptyText
  , validatePositiveDuration
  , formatValidationError
  ) where

import Data.Text (Text)
import qualified Data.Text as T

-- | Sinónimo de 'Either' orientado al dominio.
--
-- [@Left@] error de validación.
-- [@Right@] valor aceptado.
type Validation a = Either ValidationError a

-- | Errores posibles al construir o comprobar datos del dominio.
--
-- Cada constructor captura el contexto necesario para generar un mensaje
-- claro sin acoplarse a la interfaz gráfica.
data ValidationError
  = EmptyName Text
    -- ^ Nombre vacío. El 'Text' indica el contexto
    --   (p. ej. @\"la materia\"@, @\"la actividad\"@).
  | DifficultyOutOfRange Int
    -- ^ Entero fuera del rango 1–5 (se guarda el valor recibido).
  | NonPositiveDuration Double
    -- ^ Duración ≤ 0 (horas o minutos según el contexto).
  | NegativeAvailability Text Double
    -- ^ Disponibilidad diaria negativa: día (texto) y horas.
  | UnknownSubject Text
    -- ^ Identificador de materia inexistente (como texto).
  | UnknownTask Text
    -- ^ Identificador de actividad inexistente.
  | UnknownTag Text
    -- ^ Identificador de etiqueta inexistente.
  | InvalidDifficultyValue Int
    -- ^ Valor de dificultad no interpretable.
  | InvalidOrder Int
    -- ^ Orden de subtarea negativo.
  | InvalidTimeRange Text
    -- ^ Intervalo temporal inválido (mensaje de contexto).
  | DuplicateId Text
    -- ^ Identificador duplicado en una colección (contexto).
  | DuplicateTagName
    -- ^ Nombre de etiqueta repetido.
  deriving (Eq, Show)

-- | Traduce un 'ValidationError' a un mensaje legible para el usuario.
--
-- Usa __pattern matching__ exhaustivo sobre el ADT.
formatValidationError :: ValidationError -> Text
formatValidationError err = case err of
  EmptyName ctx ->
    "El nombre de " <> ctx <> " no puede estar vacío."
  DifficultyOutOfRange n ->
    "La dificultad debe estar entre 1 y 5 (recibido: " <> T.pack (show n) <> ")."
  NonPositiveDuration h ->
    "La duración debe ser mayor que 0 (recibido: " <> T.pack (show h) <> ")."
  NegativeAvailability day hrs ->
    "La disponibilidad de " <> day
      <> " no puede ser negativa (recibido: " <> T.pack (show hrs) <> ")."
  UnknownSubject sid ->
    "La materia asociada no existe (" <> sid <> ")."
  UnknownTask tid ->
    "La actividad asociada no existe (" <> tid <> ")."
  UnknownTag tid ->
    "La etiqueta asociada no existe (" <> tid <> ")."
  InvalidDifficultyValue n ->
    "Valor de dificultad inválido: " <> T.pack (show n) <> "."
  InvalidOrder n ->
    "El orden debe ser mayor o igual que 0 (recibido: " <> T.pack (show n) <> ")."
  InvalidTimeRange ctx ->
    "Intervalo temporal inválido: " <> ctx <> "."
  DuplicateId ctx ->
    "Hay identificadores duplicados en " <> ctx <> "."
  DuplicateTagName ->
    "Ya existe una etiqueta con ese nombre."

-- | Rechaza texto vacío o compuesto solo por espacios.
--
-- [@context@] Fragmento para el mensaje de error (\"la materia\", etc.).
-- [@txt@] Texto a validar.
--
-- __Resultado:__ 'Right' con el texto recortado, o 'Left' 'EmptyName'.
validateNonEmptyText :: Text -> Text -> Validation Text
validateNonEmptyText context txt =
  let trimmed = T.strip txt
  in if T.null trimmed
       then Left (EmptyName context)
       else Right trimmed

-- | Exige una duración entera estrictamente positiva (p. ej. minutos).
validatePositiveDuration :: Int -> Validation Int
validatePositiveDuration n
  | n > 0     = Right n
  | otherwise = Left (NonPositiveDuration (fromIntegral n))
