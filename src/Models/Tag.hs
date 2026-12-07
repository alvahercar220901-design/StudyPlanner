{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}

-- | Etiquetas para clasificar actividades académicas.
--
-- Un 'Tag' es un catálogo independiente; la asociación con actividades
-- vive en 'Models.Task.taskTagIds' (lista opcional, compatible con JSON 1.0).
--
-- __Conceptos FP:__ newtypes, ADTs, validación con 'Either', sin I/O.
module Models.Tag
  ( TagId (..)
  , Tag (..)
  , mkTagId
  , mkTag
  , findTagById
  , findTagByName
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

-- | Identificador único de etiqueta.
newtype TagId = TagId
  { unTagId :: Text
  }
  deriving (Eq, Ord, Show, Generic)

instance ToJSON TagId where
  toJSON (TagId t) = toJSON t

instance FromJSON TagId where
  parseJSON = withText "TagId" $ \t ->
    if T.null (T.strip t)
      then fail "TagId vacío"
      else pure (TagId t)

-- | Etiqueta de clasificación.
--
-- [@tagColor@] Cadena no vacía (p. ej. @\"#2F6FED\"@); no se impone
--   un catálogo cerrado de colores para no acoplar el dominio a la UI.
data Tag = Tag
  { tagId          :: TagId
  , tagName        :: Text
  , tagColor       :: Text
  , tagDescription :: Maybe Text
  }
  deriving (Eq, Show, Generic)

instance ToJSON Tag
instance FromJSON Tag

-- | Construye un 'TagId' no vacío.
mkTagId :: Text -> Validation TagId
mkTagId raw =
  let trimmed = T.strip raw
  in if T.null trimmed
       then Left (EmptyName "identificador de etiqueta")
       else Right (TagId trimmed)

-- | Constructor seguro de 'Tag'.
--
-- Valida nombre y color no vacíos. La descripción vacía se normaliza a 'Nothing'.
mkTag
  :: TagId
  -> Text          -- ^ Nombre.
  -> Text          -- ^ Color.
  -> Maybe Text    -- ^ Descripción opcional.
  -> Validation Tag
mkTag tid name color mDesc = do
  validName  <- validateNonEmptyText "la etiqueta" name
  validColor <- validateNonEmptyText "el color de la etiqueta" color
  pure Tag
    { tagId          = tid
    , tagName        = validName
    , tagColor       = validColor
    , tagDescription = normalizeOptional mDesc
    }

normalizeOptional :: Maybe Text -> Maybe Text
normalizeOptional Nothing = Nothing
normalizeOptional (Just t) =
  let s = T.strip t
  in if T.null s then Nothing else Just s

-- | Busca una etiqueta por identificador (recorrido puro).
findTagById :: TagId -> [Tag] -> Maybe Tag
findTagById tid = foldr (\t acc -> if tagId t == tid then Just t else acc) Nothing

-- | Busca una etiqueta por nombre (comparación exacta tras construcción).
findTagByName :: Text -> [Tag] -> Maybe Tag
findTagByName name = foldr (\t acc -> if tagName t == name then Just t else acc) Nothing
