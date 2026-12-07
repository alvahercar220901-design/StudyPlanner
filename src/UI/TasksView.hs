{-# LANGUAGE OverloadedStrings #-}

-- | Vista CRUD de actividades + subtareas y etiquetas.
module UI.TasksView
  ( renderTasks
  ) where

import Control.Monad (void, when)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.List (nub)
import Data.Maybe (listToMaybe)
import Data.Text (pack, unpack)
import Data.Time (Day, defaultTimeLocale, parseTimeM)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Models.Subject (Subject (..), SubjectId (..), unSubjectId)
import Models.Subtask
  ( Subtask (..)
  , mkSubtask
  , sortSubtasks
  , subtaskProgress
  , subtasksForTask
  )
import Models.Tag
  ( Tag (..)
  , TagId (..)
  , findTagById
  , mkTag
  , unTagId
  )
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  , difficultyToInt
  , mkDifficulty
  , mkTaskWithTags
  )
import Models.Validation (formatValidationError)
import Storage.JsonStorage
  ( AppData (..)
  , newSubtaskId
  , newTagId
  , newTaskId
  )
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

renderTasks :: AppEnv -> UI () -> UI Element
renderTasks env refresh = do
  selectedRef <- liftIO (newIORef (Nothing :: Maybe TaskId))
  root <- UI.div # set UI.class_ "view"
  tableHost <- UI.div # set UI.class_ "table-host"
  detailHost <- UI.div # set UI.class_ "task-detail-host"

  nameIn <- mkInput "text" "Nombre de la actividad"
  descIn <- mkTextArea "Descripcion"
  dueIn <- mkInput "date" ""
  hoursIn <- mkInput "number" "Horas estimadas"
  void $ element hoursIn # set (UI.attr "min") "0.1" # set (UI.attr "step") "0.5"
  diffSel <- mkSelect [(show n, show n) | n <- [1..5 :: Int]]
  statusSel <- mkSelect
    [ ("pending", "Pendiente")
    , ("in_progress", "En progreso")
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
        clearChildren detailHost
        clearChildren subjSel
        void $ element subjSel #+
          map (\(v,l) -> UI.option # set UI.value v # set UI.text l)
              (subjectOptions (appSubjects app))
        void $ element tableHost #+
          [ tasksTable env selectedRef nameIn descIn dueIn hoursIn
              diffSel statusSel subjSel redraw refresh detailHost
              (appTasks app) (appSubjects app) (appTags app) (appSubtasks app)
          ]
        mSel <- liftIO (readIORef selectedRef)
        case mSel of
          Nothing ->
            void $ element detailHost #+
              [ UI.p # set UI.class_ "muted"
                  # set UI.text "Selecciona Editar para gestionar subtareas y etiquetas." ]
          Just tid ->
            case listToMaybe [t | t <- appTasks app, taskId t == tid] of
              Nothing -> pure ()
              Just task -> do
                panel <- detailPanel env selectedRef redraw refresh task app
                void $ element detailHost #+ [element panel]

  on UI.click btnAdd $ \_ ->
    createOrUpdate env selectedRef False nameIn descIn dueIn hoursIn
      diffSel statusSel subjSel redraw refresh

  on UI.click btnSave $ \_ ->
    createOrUpdate env selectedRef True nameIn descIn dueIn hoursIn
      diffSel statusSel subjSel redraw refresh

  on UI.click btnClear $ \_ -> do
    liftIO (writeIORef selectedRef Nothing)
    clearForm nameIn descIn dueIn hoursIn
    redraw

  void $ element root #+
    [ mkSectionTitle "Actividades"
        "Gestiona tareas, fechas, dificultad, estado, subtareas y etiquetas."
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
    , UI.h3 # set UI.text "Subtareas y etiquetas"
    , element detailHost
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
createOrUpdate env selectedRef isEdit nameIn descIn dueIn hoursIn
               diffSel statusSel subjSel redraw refresh = do
  name <- pack <$> get UI.value nameIn
  desc <- pack <$> get UI.value descIn
  dueStr <- get UI.value dueIn
  hoursStr <- get UI.value hoursIn
  diffStr <- get UI.value diffSel
  statusStr <- get UI.value statusSel
  subjStr <- get UI.value subjSel
  mSel <- liftIO (readIORef selectedRef)
  app <- readApp env
  let keepTags = case mSel of
        Just tid -> maybe [] taskTagIds
                      (listToMaybe [t | t <- appTasks app, taskId t == tid])
        Nothing -> []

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
            else case mkTaskWithTags tid name desc (SubjectId (pack subjStr))
                                       due diff hours status keepTags of
              Left err -> flashErr env (unpack (formatValidationError err))
              Right task -> do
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
                      when (not isEdit) $ liftIO (writeIORef selectedRef Nothing)
                      when (not isEdit) $ clearForm nameIn descIn dueIn hoursIn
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
  -> UI () -> UI () -> Element
  -> [Task] -> [Subject] -> [Tag] -> [Subtask]
  -> UI Element
tasksTable env selectedRef nameIn descIn dueIn hoursIn diffSel statusSel subjSel
           redraw refresh _detailHost tasks subjects _tags subtasks = do
  tbl <- UI.table # set UI.class_ "data-table"
  hdr <- UI.tr #+
    [ UI.th # set UI.text "Nombre"
    , UI.th # set UI.text "Materia"
    , UI.th # set UI.text "Entrega"
    , UI.th # set UI.text "Dif."
    , UI.th # set UI.text "Horas"
    , UI.th # set UI.text "Estado"
    , UI.th # set UI.text "Subtareas"
    , UI.th # set UI.text "Acciones"
    ]
  void $ element tbl #+
    (element hdr : map (mkRow env selectedRef nameIn descIn dueIn hoursIn
                          diffSel statusSel subjSel redraw refresh subjects subtasks) tasks)
  pure tbl

mkRow
  :: AppEnv
  -> IORef (Maybe TaskId)
  -> Element -> Element -> Element -> Element
  -> Element -> Element -> Element
  -> UI () -> UI ()
  -> [Subject] -> [Subtask]
  -> Task
  -> UI Element
mkRow env selectedRef nameIn descIn dueIn hoursIn diffSel statusSel subjSel
      redraw refresh subjects allSubtasks task = do
  btnEdit <- mkButtonGhost "Editar"
  btnDone <- mkButtonPrimary "Completar"
  btnDel <- mkButtonDanger "Eliminar"
  let (done, total, pct) = subtaskProgress (subtasksForTask (taskId task) allSubtasks)
      progTxt = if total == 0 then "—" else show done ++ "/" ++ show total ++ " (" ++ show (round pct :: Int) ++ "%)"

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
    redraw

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
      a { appTasks = filter ((/= tid) . taskId) (appTasks a)
        , appSubtasks = filter ((/= tid) . subtaskTaskId) (appSubtasks a)
        }
    when ok $ do
      liftIO (writeIORef selectedRef Nothing)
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
    , UI.td # set UI.text progTxt
    , UI.td # set UI.class_ "actions" #+ [element btnEdit, element btnDone, element btnDel]
    ]

detailPanel
  :: AppEnv -> IORef (Maybe TaskId) -> UI () -> UI () -> Task -> AppData -> UI Element
detailPanel env _selectedRef redraw refresh task app = do
  let tid = taskId task
      sts = sortSubtasks (subtasksForTask tid (appSubtasks app))
      tags = appTags app
      assigned = [ t | i <- taskTagIds task, Just t <- [findTagById i tags] ]
      (done, total, pct) = subtaskProgress sts

  subNameIn <- mkInput "text" "Nueva subtarea"
  btnAddSub <- mkButtonPrimary "Anadir subtarea"
  tagNameIn <- mkInput "text" "Nueva etiqueta"
  tagColorIn <- mkInput "text" "#2f6ea5" # set UI.value "#2f6ea5"
  btnAddTag <- mkButtonPrimary "Crear y asignar"
  tagSel <- mkSelect (("", "Asignar existente…") :
    [ (unpack (unTagId (tagId t)), unpack (tagName t))
    | t <- tags, tagId t `notElem` taskTagIds task ])
  btnAssign <- mkButtonGhost "Asignar etiqueta"

  on UI.click btnAddSub $ \_ -> do
    raw <- pack <$> get UI.value subNameIn
    sid <- liftIO newSubtaskId
    let order = length sts
    case mkSubtask sid raw Nothing Pending order tid of
      Left err -> flashErr env (unpack (formatValidationError err))
      Right sub -> do
        ok <- modifyApp env $ \a -> a { appSubtasks = appSubtasks a ++ [sub] }
        when ok $ do
          flashOk env "Subtarea creada."
          redraw
          refresh

  on UI.click btnAddTag $ \_ -> do
    n <- pack <$> get UI.value tagNameIn
    c <- pack <$> get UI.value tagColorIn
    nid <- liftIO newTagId
    case mkTag nid n c Nothing of
      Left err -> flashErr env (unpack (formatValidationError err))
      Right tag -> do
        ok <- modifyApp env $ \a ->
          a { appTags = appTags a ++ [tag]
            , appTasks = map (\t -> if taskId t == tid
                                      then t { taskTagIds = nub (tagId tag : taskTagIds t) }
                                      else t)
                             (appTasks a)
            }
        when ok $ do
          flashOk env "Etiqueta creada y asignada."
          redraw
          refresh

  on UI.click btnAssign $ \_ -> do
    v <- get UI.value tagSel
    if null v
      then flashErr env "Elige una etiqueta."
      else do
        let gid = TagId (pack v)
        ok <- modifyApp env $ \a ->
          a { appTasks = map (\t -> if taskId t == tid
                                      then t { taskTagIds = nub (gid : taskTagIds t) }
                                      else t)
                             (appTasks a)
            }
        when ok $ do
          flashOk env "Etiqueta asignada."
          redraw
          refresh

  subList <-
    if null sts
      then UI.p # set UI.class_ "muted" # set UI.text "Sin subtareas."
      else UI.ul # set UI.class_ "simple-list" #+ map (subRow env redraw refresh) sts

  tagList <-
    if null assigned
      then UI.p # set UI.class_ "muted" # set UI.text "Sin etiquetas."
      else UI.div # set UI.class_ "tag-row" #+
             map (assignedTag env tid redraw refresh) assigned

  UI.div # set UI.class_ "panel" #+
    [ UI.h4 # set UI.text ("Editando: " ++ unpack (taskName task))
    , UI.p # set UI.text
        ("Avance subtareas: " ++ show done ++ "/" ++ show total
         ++ if total == 0 then "" else " (" ++ show (round pct :: Int) ++ "%)")
    , element subList
    , UI.div # set UI.class_ "form-grid" #+
        [ labeled "Subtarea" subNameIn
        , UI.div # set UI.class_ "btn-row form-span" #+ [element btnAddSub]
        ]
    , UI.h4 # set UI.text "Etiquetas"
    , element tagList
    , UI.div # set UI.class_ "form-grid" #+
        [ labeled "Asignar" tagSel
        , UI.div # set UI.class_ "btn-row form-span" #+ [element btnAssign]
        , labeled "Nombre nueva" tagNameIn
        , labeled "Color" tagColorIn
        , UI.div # set UI.class_ "btn-row form-span" #+ [element btnAddTag]
        ]
    ]

subRow :: AppEnv -> UI () -> UI () -> Subtask -> UI Element
subRow env redraw refresh sub = do
  btnToggle <- mkButtonGhost (if subtaskStatus sub == Completed then "Reabrir" else "Completar")
  btnDel <- mkButtonDanger "Eliminar"
  nameIn <- mkInput "text" "" # set UI.value (unpack (subtaskName sub))
  btnSave <- mkButtonGhost "Guardar"

  on UI.click btnToggle $ \_ -> do
    let newSt = if subtaskStatus sub == Completed then Pending else Completed
    ok <- modifyApp env $ \a ->
      a { appSubtasks = map (\s -> if subtaskId s == subtaskId sub
                                     then s { subtaskStatus = newSt } else s)
                            (appSubtasks a)
        }
    when ok $ do
      flashOk env "Subtarea actualizada."
      redraw
      refresh

  on UI.click btnSave $ \_ -> do
    raw <- pack <$> get UI.value nameIn
    case mkSubtask (subtaskId sub) raw (subtaskDescription sub)
                   (subtaskStatus sub) (subtaskOrder sub) (subtaskTaskId sub) of
      Left err -> flashErr env (unpack (formatValidationError err))
      Right updated -> do
        ok <- modifyApp env $ \a ->
          a { appSubtasks = map (\s -> if subtaskId s == subtaskId sub then updated else s)
                                (appSubtasks a)
            }
        when ok $ do
          flashOk env "Nombre de subtarea guardado."
          redraw
          refresh

  on UI.click btnDel $ \_ -> do
    ok <- modifyApp env $ \a ->
      a { appSubtasks = filter ((/= subtaskId sub) . subtaskId) (appSubtasks a) }
    when ok $ do
      flashOk env "Subtarea eliminada."
      redraw
      refresh

  UI.li # set UI.class_ "subtask-row" #+
    [ element nameIn
    , UI.span # set UI.text (" [" ++ statusLabel (subtaskStatus sub) ++ "] ")
    , element btnToggle, element btnSave, element btnDel
    ]

assignedTag :: AppEnv -> TaskId -> UI () -> UI () -> Tag -> UI Element
assignedTag env tid redraw refresh tag = do
  btn <- mkButtonGhost "Quitar"
  on UI.click btn $ \_ -> do
    ok <- modifyApp env $ \a ->
      a { appTasks = map (\t -> if taskId t == tid
                                  then t { taskTagIds = filter (/= tagId tag) (taskTagIds t) }
                                  else t)
                         (appTasks a)
        }
    when ok $ do
      flashOk env "Etiqueta quitada."
      redraw
      refresh
  UI.span # set UI.class_ "tag-chip-wrap" #+
    [ UI.span # set UI.class_ "tag-chip"
        # set (UI.attr "style") ("background:" ++ unpack (tagColor tag))
        # set UI.text (unpack (tagName tag))
    , element btn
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
parseStatus "pending"     = Just Pending
parseStatus "in_progress" = Just InProgress
parseStatus "completed"   = Just Completed
parseStatus _             = Nothing

statusToValue :: TaskStatus -> String
statusToValue Pending    = "pending"
statusToValue InProgress = "in_progress"
statusToValue Completed  = "completed"

statusLabel :: TaskStatus -> String
statusLabel Pending    = "Pendiente"
statusLabel InProgress = "En progreso"
statusLabel Completed  = "Completada"
