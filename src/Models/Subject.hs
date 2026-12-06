{-# LANGUAGE DeriveGeneric #-}

-- | Modelo de materia académica.
--
-- Define el ADT 'Subject', el newtype 'SubjectId' y constructores
-- __seguros__ ('mkSubject', 'mkSubjectId') que validan invariantes
-- antes de crear valores. Toda la lógica es pura.
--
-- __Conceptos FP:__ newtypes, ADTs, monada 'Either' (do-notation),
-- fold derecho en 'findSubjectById'.
module Models.Subject
  ( SubjectId (..)
  , Subject (..)
  , mkSubject
  , mkSubjectId
  , findSubjectById
  ) where

import Data.Aeson (FromJSON (..), ToJSON (..), withText)
import Data.Text (Text)
import qualified Data.Text as T
import GHC.Generics (Generic)

import Models.Validation
  ( Validation
  , ValidationError (..)
  , validateNonEmptyText
  )

-- | Identificador único de una materia.
--
-- Se usa 'newtype' (no un alias a 'String') para que el tipado
-- impida mezclar IDs de materias con IDs de actividades.
newtype SubjectId = SubjectId
  { unSubjectId :: Text
    -- ^ Representación textual del identificador.
  }
  deriving (Eq, Ord, Show, Generic)

instance ToJSON SubjectId where
  toJSON (SubjectId t) = toJSON t

instance FromJSON SubjectId where
  parseJSON = withText "SubjectId" $ \t ->
    if T.null (T.strip t)
      then fail "SubjectId vacío"
      else pure (SubjectId t)

-- | Materia registrada por el estudiante.
--
-- [@subjectId@] Identificador único.
-- [@subjectName@] Nombre obligatorio (no vacío tras validar).
-- [@subjectDescription@] Descripción opcional; 'Nothing' si no hay texto.
data Subject = Subject
  { subjectId          :: SubjectId
  , subjectName        :: Text
  , subjectDescription :: Maybe Text
  }
  deriving (Eq, Show, Generic)

instance ToJSON Subject
instance FromJSON Subject

-- | Construye un 'SubjectId' a partir de texto no vacío.
--
-- Falla con 'EmptyName' si @raw@ solo contiene espacios.
mkSubjectId :: Text -> Validation SubjectId
mkSubjectId raw =
  let trimmed = T.strip raw
  in if T.null trimmed
       then Left (EmptyName "identificador de materia")
       else Right (SubjectId trimmed)

-- | Constructor seguro de 'Subject'.
--
-- [@sid@] Identificador ya creado (p. ej. vía 'Storage.JsonStorage.newSubjectId').
-- [@name@] Nombre; se valida no vacío.
-- [@mDesc@] Descripción opcional; se normaliza a 'Nothing' si queda vacía.
--
-- __Resultado:__ 'Validation' 'Subject'. No realiza I/O.
mkSubject :: SubjectId -> Text -> Maybe Text -> Validation Subject
mkSubject sid name mDesc = do
  validName <- validateNonEmptyText "la materia" name
  let desc = normalizeOptional mDesc
  pure Subject
    { subjectId          = sid
    , subjectName        = validName
    , subjectDescription = desc
    }

-- | Normaliza descripciones opcionales: cadena vacía → 'Nothing'.
-- Función auxiliar pura (pattern matching sobre 'Maybe').
normalizeOptional :: Maybe Text -> Maybe Text
normalizeOptional Nothing = Nothing
normalizeOptional (Just t) =
  let trimmed = T.strip t
  in if T.null trimmed then Nothing else Just trimmed

-- | Busca una materia por identificador.
--
-- Implementada con 'foldr' (recorrido funcional de la lista).
-- Devuelve la primera coincidencia o 'Nothing'.
findSubjectById :: SubjectId -> [Subject] -> Maybe Subject
findSubjectById sid = foldr step Nothing
  where
    step s acc
      | subjectId s == sid = Just s
      | otherwise          = acc
