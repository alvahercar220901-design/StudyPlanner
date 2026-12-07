-- | Componentes visuales reutilizables (Threepenny).
--
-- Evita duplicar markup/CSS classes en cada vista. No contiene lógica
-- de negocio: solo construcción de 'Element's y utilidades de formato.
module UI.Widgets
  ( mkCard
  , mkCardAccent
  , mkButton
  , mkButtonPrimary
  , mkButtonDanger
  , mkButtonGhost
  , mkInput
  , mkTextArea
  , mkSelect
  , mkLabel
  , mkSectionTitle
  , mkHeroBanner
  , mkFlash
  , setFlash
  , clearChildren
  , formatDay
  , dayLabelEs
  , mkBadge
  , mkEmptyState
  , mkMeter
  ) where

import Control.Monad (void)
import Data.Time (Day, defaultTimeLocale, formatTime)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Models.Schedule (DayOfWeek (..))

-- | Tarjeta de indicador (etiqueta + valor grande).
mkCard :: String -> String -> UI Element
mkCard label displayValue =
  UI.div # set UI.class_ "card" #+
    [ UI.h3 # set UI.text label
    , UI.div # set UI.class_ "value" # set UI.text displayValue
    ]

-- | Tarjeta con acento de color (@accent-critical@, @accent-warn@, @accent-ok@, @accent-info@).
mkCardAccent :: String -> String -> String -> UI Element
mkCardAccent accentClass label displayValue =
  UI.div # set UI.class_ ("card card-accent " ++ accentClass) #+
    [ UI.h3 # set UI.text label
    , UI.div # set UI.class_ "value" # set UI.text displayValue
    ]

-- | Badge compacto (prioridad / severidad).
mkBadge :: String -> String -> UI Element
mkBadge badgeClass label =
  UI.span # set UI.class_ ("badge " ++ badgeClass) # set UI.text label

-- | Estado vacío amable cuando no hay datos.
mkEmptyState :: String -> String -> UI Element
mkEmptyState heading hint =
  UI.div # set UI.class_ "empty-state" #+
    [ UI.p # set UI.class_ "empty-title" # set UI.text heading
    , UI.p # set UI.class_ "muted" # set UI.text hint
    ]

-- | Barra de progreso 0–100 (porcentaje visual).
mkMeter :: Double -> String -> UI Element
mkMeter pct label = do
  let clamped = max 0 (min 100 pct)
      width = show (round clamped :: Int) ++ "%"
  UI.div # set UI.class_ "meter-block" #+
    [ UI.div # set UI.class_ "meter-label" #+
        [ UI.span # set UI.text label
        , UI.span # set UI.class_ "meter-pct" # set UI.text width
        ]
    , UI.div # set UI.class_ "meter-track" #+
        [ UI.div # set UI.class_ "meter-fill"
            # set (UI.attr "style") ("width:" ++ width)
        ]
    ]

-- | Banner introductorio de sección (jerarquía visual).
mkHeroBanner :: String -> String -> UI Element
mkHeroBanner heading subtitle =
  UI.div # set UI.class_ "hero-banner" #+
    [ UI.h2 # set UI.class_ "hero-title" # set UI.text heading
    , UI.p # set UI.class_ "hero-subtitle" # set UI.text subtitle
    ]

-- | Botón genérico con clase CSS arbitraria.
mkButton :: String -> String -> UI Element
mkButton className label =
  UI.button # set UI.class_ className # set UI.text label

-- | Botón de acción principal.
mkButtonPrimary :: String -> UI Element
mkButtonPrimary = mkButton "btn btn-primary"

-- | Botón destructivo (eliminar).
mkButtonDanger :: String -> UI Element
mkButtonDanger = mkButton "btn btn-danger"

-- | Botón secundario / neutro.
mkButtonGhost :: String -> UI Element
mkButtonGhost = mkButton "btn btn-ghost"

-- | Campo de entrada.
--
-- [@inputType@] Valor de @type@ HTML (@text@, @date@, @number@, …).
-- [@placeholder@] Texto guía.
mkInput :: String -> String -> UI Element
mkInput inputType placeholder =
  UI.input
    # set UI.type_ inputType
    # set UI.class_ "input"
    # set (UI.attr "placeholder") placeholder

-- | Área de texto multilínea.
mkTextArea :: String -> UI Element
mkTextArea placeholder =
  UI.textarea
    # set UI.class_ "input textarea"
    # set (UI.attr "placeholder") placeholder
    # set (UI.attr "rows") "3"

-- | Lista desplegable.
--
-- [@options@] Pares @(valorInterno, etiquetaVisible)@.
mkSelect :: [(String, String)] -> UI Element
mkSelect options = do
  sel <- UI.select # set UI.class_ "input"
  void $ element sel #+
    map (\(val, lab) -> UI.option # set UI.value val # set UI.text lab) options
  pure sel

-- | Etiqueta de formulario.
mkLabel :: String -> UI Element
mkLabel txt = UI.label # set UI.class_ "label" # set UI.text txt

-- | Cabecera de sección (título + subtítulo).
mkSectionTitle :: String -> String -> UI Element
mkSectionTitle heading subtitle =
  UI.div # set UI.class_ "section-head" #+
    [ UI.h2 # set UI.class_ "page-title" # set UI.text heading
    , UI.p # set UI.class_ "page-subtitle" # set UI.text subtitle
    ]

-- | Contenedor de mensajes (inicialmente oculto).
mkFlash :: UI Element
mkFlash = UI.div # set UI.class_ "flash hidden" # set UI.text ""

-- | Muestra un mensaje en el flash.
--
-- [@isError@] 'True' → estilo error; 'False' → estilo OK.
setFlash :: Element -> Bool -> String -> UI ()
setFlash el isError msg = do
  let cls = if isError then "flash flash-error" else "flash flash-ok"
  void $ element el # set UI.class_ cls # set UI.text msg

-- | Vacía los hijos de un elemento (antes de redibujar una vista).
clearChildren :: Element -> UI ()
clearChildren el = void $ element el # set UI.children []

-- | Formatea un 'Day' como @YYYY-MM-DD@ (inputs HTML date y tablas).
formatDay :: Day -> String
formatDay = formatTime defaultTimeLocale "%Y-%m-%d"

-- | Etiqueta en español de un 'DayOfWeek' (pattern matching).
dayLabelEs :: DayOfWeek -> String
dayLabelEs day = case day of
  Monday    -> "Lunes"
  Tuesday   -> "Martes"
  Wednesday -> "Miercoles"
  Thursday  -> "Jueves"
  Friday    -> "Viernes"
  Saturday  -> "Sabado"
  Sunday    -> "Domingo"
