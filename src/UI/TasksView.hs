{-# LANGUAGE OverloadedStrings #-}

-- | Vista CRUD de actividades académicas.
--
-- Formularios con validación de dominio ('mkTask') y acciones
-- Editar / Completar / Eliminar conectadas a JSON.
module UI.TasksView
  ( renderTasks
  ) where

import Control.Monad (void, when)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Maybe (listToMaybe)
import Data.Text (pack, unpack)
import Data.Time (Day, defaultTimeLocale, parseTimeM)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Models.Subject (Subject (..), SubjectId (..), unSubjectId)
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  , difficultyToInt
  , mkDifficulty
  , mkTask
  )
import Models.Validation (formatValidationError)
import Storage.JsonStorage (AppData (..), newTaskId)
import UI.App (AppEnv (..), flashErr, flashOk, modifyApp, readApp)
import UI.Widgets
  ( clearChildren
  , formatDay
  , mkButtonDanger
  , mkButtonGhost
  , mkButtonPrimary
  , mkInput
  , mkLabel
  , mkSectionTitle
  , mkSelect
  , mkTextArea
  )

-- | Renderiza el formulario y el listado de actividades.
renderTasks :: AppEnv -> UI () -> UI Element
renderTasks env refresh = do
  selectedRef <- liftIO (newIORef (Nothing :: Maybe TaskId))
  root <- UI.div # set UI.class_ "view"
  tableHost <- UI.div # set UI.class_ "table-host"

  nameIn <- mkInput "text" "Nombre de la actividad"
  descIn <- mkTextArea "Descripcion"
  dueIn <- mkInput "date" ""
  hoursIn <- mkInput "number" "Horas estimadas"
  void $ element hoursIn # set (UI.attr "min") "0.1" # set (UI.attr "step") "0.5"
  diffSel <- mkSelect [(show n, show n) | n <- [1..5 :: Int]]
  statusSel <- mkSelect
    [ ("pending", "Pendiente")
    , ("completed", "Completada")
    ]

  app0 <- readApp env
  subjSel <- mkSelect (subjectOptions (appSubjects app0))

  btnAdd <- mkButtonPrimary "Registrar"
  btnSave <- mkButtonGhost "Guardar cambios"
  btnClear <- mkButtonGhost "Limpiar"

  let redraw = do
        app <- readApp env
        clearChildren tableHost
        -- refrescar opciones de materia
        clearChildren subjSel
        void $ element subjSel #+
          map (\(v,l) -> UI.option # set UI.value v # set UI.text l)
              (subjectOptions (appSubjects app))
        void $ element tableHost #+
          [ tasksTable env selectedRef nameIn descIn dueIn hoursIn diffSel statusSel subjSel refresh (appTasks app) (appSubjects app) ]

  on UI.click btnAdd $ \_ ->
    createOrUpdate env selectedRef False nameIn descIn dueIn hoursIn diffSel statusSel subjSel redraw refresh

  on UI.click btnSave $ \_ ->
    createOrUpdate env selectedRef True nameIn descIn dueIn hoursIn diffSel statusSel subjSel redraw refresh

  on UI.click btnClear $ \_ -> do
    liftIO (writeIORef selectedRef Nothing)
    clearForm nameIn descIn dueIn hoursIn

  void $ element root #+
    [ mkSectionTitle "Actividades" "Gestiona tareas, fechas, dificultad y estado."
    , UI.div # set UI.class_ "form-card form-grid" #+
        [ labeled "Nombre" nameIn
        , labeled "Descripcion" descIn
        , labeled "Materia" subjSel
        , labeled "Fecha de entrega" dueIn
        , labeled "Dificultad (1-5)" diffSel
        , labeled "Horas estimadas" hoursIn
        , labeled "Estado" statusSel
        , UI.div # set UI.class_ "btn-row form-span" #+
            [ element btnAdd, element btnSave, element btnClear ]
        ]
    , UI.h3 # set UI.text "Listado de actividades"
    , element tableHost
    ]
  redraw
  pure root

labeled :: String -> Element -> UI Element
labeled lab el =
  UI.div # set UI.class_ "field" #+ [mkLabel lab, element el]

createOrUpdate
  :: AppEnv
  -> IORef (Maybe TaskId)
  -> Bool
  -> Element -> Element -> Element -> Element
  -> Element -> Element -> Element
  -> UI () -> UI ()
  -> UI ()
createOrUpdate env selectedRef isEdit nameIn descIn dueIn hoursIn diffSel statusSel subjSel redraw refresh = do
  name <- pack <$> get UI.value nameIn
  desc <- pack <$> get UI.value descIn
  dueStr <- get UI.value dueIn
  hoursStr <- get UI.value hoursIn
  diffStr <- get UI.value diffSel
  statusStr <- get UI.value statusSel
  subjStr <- get UI.value subjSel
  mSel <- liftIO (readIORef selectedRef)

  case (parseDay dueStr, parseHours hoursStr, parseDiff diffStr, parseStatus statusStr) of
    (Nothing, _, _, _) -> flashErr env "Fecha invalida. Usa el formato AAAA-MM-DD."
    (_, Nothing, _, _) -> flashErr env "Duracion invalida: debe ser un numero mayor que 0."
    (_, _, Nothing, _) -> flashErr env "Dificultad invalida (1-5)."
    (_, _, _, Nothing) -> flashErr env "Estado invalido."
    (Just due, Just hours, Just diff, Just status) -> do
      if null subjStr
        then flashErr env "Debes seleccionar una materia."
        else do
          tid <- case (isEdit, mSel) of
            (True, Just existing) -> pure existing
            (True, Nothing) -> do
              flashErr env "Selecciona una actividad para editar."
              pure (TaskId "")
            (False, _) -> liftIO newTaskId
          if unTaskId tid == ""
            then pure ()
            else case mkTask tid name desc (SubjectId (pack subjStr)) due diff hours status of
              Left err -> flashErr env (unpack (formatValidationError err))
              Right task -> do
                app <- readApp env
                let subjects = appSubjects app
                case validateSubjectExists subjects task of
                  Left msg -> flashErr env msg
                  Right task' -> do
                    ok <- modifyApp env $ \a ->
                      if isEdit
                        then a { appTasks = map (\t -> if taskId t == tid then task' else t) (appTasks a) }
                        else a { appTasks = appTasks a ++ [task'] }
                    when ok $ do
                      flashOk env (if isEdit then "Actividad actualizada." else "Actividad registrada.")
                      liftIO (writeIORef selectedRef Nothing)
                      clearForm nameIn descIn dueIn hoursIn
                      redraw
                      refresh

validateSubjectExists :: [Subject] -> Task -> Either String Task
validateSubjectExists subjects task =
  if any ((== taskSubjectId task) . subjectId) subjects
    then Right task
    else Left "La materia asociada no existe."

tasksTable
  :: AppEnv
  -> IORef (Maybe TaskId)
  -> Element -> Element -> Element -> Element
  -> Element -> Element -> Element
  -> UI ()
  -> [Task] -> [Subject]
  -> UI Element
tasksTable env selectedRef nameIn descIn dueIn hoursIn diffSel statusSel subjSel refresh tasks subjects = do
  tbl <- UI.table # set UI.class_ "data-table"
  hdr <- UI.tr #+
    [ UI.th # set UI.text "Nombre"
    , UI.th # set UI.text "Materia"
    , UI.th # set UI.text "Entrega"
    , UI.th # set UI.text "Dif."
    , UI.th # set UI.text "Horas"
    , UI.th # set UI.text "Estado"
    , UI.th # set UI.text "Acciones"
    ]
  void $ element tbl #+
    (element hdr : map (mkRow env selectedRef nameIn descIn dueIn hoursIn diffSel statusSel subjSel refresh subjects) tasks)
  pure tbl

mkRow
  :: AppEnv
  -> IORef (Maybe TaskId)
  -> Element -> Element -> Element -> Element
  -> Element -> Element -> Element
  -> UI ()
  -> [Subject]
  -> Task
  -> UI Element
mkRow env selectedRef nameIn descIn dueIn hoursIn diffSel statusSel subjSel refresh subjects task = do
  btnEdit <- mkButtonGhost "Editar"
  btnDone <- mkButtonPrimary "Completar"
  btnDel <- mkButtonDanger "Eliminar"

  on UI.click btnEdit $ \_ -> do
    liftIO (writeIORef selectedRef (Just (taskId task)))
    void $ element nameIn # set UI.value (unpack (taskName task))
    void $ element descIn # set UI.value (unpack (taskDescription task))
    void $ element dueIn # set UI.value (formatDay (taskDueDate task))
    void $ element hoursIn # set UI.value (show (taskEstimatedHours task))
    void $ element diffSel # set UI.value (show (difficultyToInt (taskDifficulty task)))
    void $ element statusSel # set UI.value (statusToValue (taskStatus task))
    void $ element subjSel # set UI.value (unpack (unSubjectId (taskSubjectId task)))
    flashOk env ("Editando: " ++ unpack (taskName task))

  on UI.click btnDone $ \_ -> do
    let tid = taskId task
    ok <- modifyApp env $ \a ->
      a { appTasks = map (\t -> if taskId t == tid then t { taskStatus = Completed } else t) (appTasks a) }
    when ok $ do
      flashOk env "Actividad marcada como completada."
      refresh

  on UI.click btnDel $ \_ -> do
    let tid = taskId task
    ok <- modifyApp env $ \a ->
      a { appTasks = filter ((/= tid) . taskId) (appTasks a) }
    when ok $ do
      flashOk env "Actividad eliminada."
      refresh

  let subjName = maybe "-" (unpack . subjectName)
                   (listToMaybe [s | s <- subjects, subjectId s == taskSubjectId task])
  UI.tr #+
    [ UI.td # set UI.text (unpack (taskName task))
    , UI.td # set UI.text subjName
    , UI.td # set UI.text (formatDay (taskDueDate task))
    , UI.td # set UI.text (show (difficultyToInt (taskDifficulty task)))
    , UI.td # set UI.text (show (taskEstimatedHours task))
    , UI.td # set UI.text (statusLabel (taskStatus task))
    , UI.td # set UI.class_ "actions" #+ [element btnEdit, element btnDone, element btnDel]
    ]

subjectOptions :: [Subject] -> [(String, String)]
subjectOptions [] = [("", "(Sin materias - crea una primero)")]
subjectOptions xs =
  map (\s -> (unpack (unSubjectId (subjectId s)), unpack (subjectName s))) xs

clearForm :: Element -> Element -> Element -> Element -> UI ()
clearForm nameIn descIn dueIn hoursIn = do
  void $ element nameIn # set UI.value ""
  void $ element descIn # set UI.value ""
  void $ element dueIn # set UI.value ""
  void $ element hoursIn # set UI.value ""

parseDay :: String -> Maybe Day
parseDay s = parseTimeM True defaultTimeLocale "%Y-%m-%d" s

parseHours :: String -> Maybe Double
parseHours s = case reads s of
  [(n, "")] | n > 0 -> Just n
  _                 -> Nothing

parseDiff :: String -> Maybe Difficulty
parseDiff s = case reads s of
  [(n, "")] -> case mkDifficulty n of
    Right d -> Just d
    Left _  -> Nothing
  _ -> Nothing

parseStatus :: String -> Maybe TaskStatus
parseStatus "pending"   = Just Pending
parseStatus "completed" = Just Completed
parseStatus _           = Nothing

statusToValue :: TaskStatus -> String
statusToValue Pending   = "pending"
statusToValue Completed = "completed"

statusLabel :: TaskStatus -> String
statusLabel Pending   = "Pendiente"
statusLabel Completed = "Completada"
