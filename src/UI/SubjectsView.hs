{-# LANGUAGE OverloadedStrings #-}

-- | Vista CRUD de materias.
--
-- Valida con 'mkSubject' (puro) y persiste vía 'modifyApp'.
-- No elimina materias referenciadas por actividades.
module UI.SubjectsView
  ( renderSubjects
  ) where

import Control.Monad (void, when)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Maybe (fromMaybe)
import Data.Text (Text, pack, strip, unpack)
import qualified Data.Text as T
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Models.Subject
  ( Subject (..)
  , SubjectId (..)
  , mkSubject
  )
import Models.Task (Task (..), taskSubjectId)
import Models.Validation (formatValidationError)
import Storage.JsonStorage (AppData (..), newSubjectId)
import UI.App (AppEnv (..), flashErr, flashOk, modifyApp, readApp)
import UI.Widgets
  ( clearChildren
  , mkButtonDanger
  , mkButtonGhost
  , mkButtonPrimary
  , mkInput
  , mkLabel
  , mkSectionTitle
  , mkTextArea
  )

-- | Renderiza el formulario y la tabla de materias.
--
-- [@refresh@] Callback para redibujar la página tras borrados.
renderSubjects :: AppEnv -> UI () -> UI Element
renderSubjects env refresh = do
  selectedRef <- liftIO (newIORef (Nothing :: Maybe SubjectId))
  root <- UI.div # set UI.class_ "view"
  tableHost <- UI.div # set UI.class_ "table-host"
  nameIn <- mkInput "text" "Nombre de la materia"
  descIn <- mkTextArea "Descripcion opcional"
  btnAdd <- mkButtonPrimary "Registrar"
  btnSave <- mkButtonGhost "Guardar cambios"
  btnClear <- mkButtonGhost "Limpiar"

  let redraw = do
        app <- readApp env
        clearChildren tableHost
        void $ element tableHost #+
          [ subjectsTable env selectedRef nameIn descIn refresh (appSubjects app) ]

  on UI.click btnAdd $ \_ -> do
    name <- pack <$> get UI.value nameIn
    desc <- pack <$> get UI.value descIn
    sid <- liftIO newSubjectId
    case mkSubject sid name (optionalText desc) of
      Left err -> flashErr env (unpack (formatValidationError err))
      Right sub -> do
        ok <- modifyApp env $ \app -> app { appSubjects = appSubjects app ++ [sub] }
        when ok $ do
          flashOk env "Materia registrada."
          void $ element nameIn # set UI.value ""
          void $ element descIn # set UI.value ""
          liftIO (writeIORef selectedRef Nothing)
          redraw

  on UI.click btnSave $ \_ -> do
    mSel <- liftIO (readIORef selectedRef)
    case mSel of
      Nothing -> flashErr env "Selecciona una materia en la tabla para editar."
      Just sid -> do
        name <- pack <$> get UI.value nameIn
        desc <- pack <$> get UI.value descIn
        case mkSubject sid name (optionalText desc) of
          Left err -> flashErr env (unpack (formatValidationError err))
          Right sub -> do
            ok <- modifyApp env $ \app ->
              app { appSubjects =
                      map (\s -> if subjectId s == sid then sub else s) (appSubjects app) }
            when ok $ do
              flashOk env "Materia actualizada."
              redraw

  on UI.click btnClear $ \_ -> do
    liftIO (writeIORef selectedRef Nothing)
    void $ element nameIn # set UI.value ""
    void $ element descIn # set UI.value ""

  void $ element root #+
    [ mkSectionTitle "Materias" "Registra, edita o elimina materias academicas."
    , UI.div # set UI.class_ "form-card" #+
        [ mkLabel "Nombre"
        , element nameIn
        , mkLabel "Descripcion"
        , element descIn
        , UI.div # set UI.class_ "btn-row" #+
            [ element btnAdd, element btnSave, element btnClear ]
        ]
    , UI.h3 # set UI.text "Materias registradas"
    , element tableHost
    ]
  redraw
  pure root

subjectsTable
  :: AppEnv
  -> IORef (Maybe SubjectId)
  -> Element
  -> Element
  -> UI ()
  -> [Subject]
  -> UI Element
subjectsTable env selectedRef nameIn descIn refresh subjects = do
  tbl <- UI.table # set UI.class_ "data-table"
  headRow <- UI.tr #+
    [ UI.th # set UI.text "Nombre"
    , UI.th # set UI.text "Descripcion"
    , UI.th # set UI.text "Acciones"
    ]
  void $ element tbl #+ (element headRow : map (mkRow env selectedRef nameIn descIn refresh) subjects)
  pure tbl

mkRow
  :: AppEnv
  -> IORef (Maybe SubjectId)
  -> Element
  -> Element
  -> UI ()
  -> Subject
  -> UI Element
mkRow env selectedRef nameIn descIn refresh sub = do
  btnEdit <- mkButtonGhost "Editar"
  btnDel <- mkButtonDanger "Eliminar"
  on UI.click btnEdit $ \_ -> do
    liftIO (writeIORef selectedRef (Just (subjectId sub)))
    void $ element nameIn # set UI.value (unpack (subjectName sub))
    void $ element descIn # set UI.value (unpack (fromMaybe "" (subjectDescription sub)))
    flashOk env ("Editando: " ++ unpack (subjectName sub))
  on UI.click btnDel $ \_ -> do
    app <- readApp env
    let sid = subjectId sub
        used = any ((== sid) . taskSubjectId) (appTasks app)
    if used
      then flashErr env "No se puede eliminar: hay actividades asociadas a esta materia."
      else do
        ok <- modifyApp env $ \a ->
          a { appSubjects = filter ((/= sid) . subjectId) (appSubjects a) }
        when ok $ do
          flashOk env "Materia eliminada."
          liftIO (writeIORef selectedRef Nothing)
          refresh
  UI.tr #+
    [ UI.td # set UI.text (unpack (subjectName sub))
    , UI.td # set UI.text (unpack (fromMaybe "-" (subjectDescription sub)))
    , UI.td # set UI.class_ "actions" #+ [element btnEdit, element btnDel]
    ]

optionalText :: Text -> Maybe Text
optionalText t =
  let s = strip t
  in if T.null s then Nothing else Just s
