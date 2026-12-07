{-# LANGUAGE OverloadedStrings #-}

-- | Centro de concentración: temporizador StudySession + TimeEntry.
module UI.FocusView
  ( renderFocus
  ) where

import Control.Concurrent (forkIO, threadDelay)
import Control.Monad (void, when)
import Data.IORef (IORef, newIORef, readIORef, writeIORef)
import Data.Maybe (listToMaybe)
import Data.Text (pack, unpack)
import Data.Time (UTCTime, addUTCTime, getCurrentTime, utctDay)
import qualified Graphics.UI.Threepenny as UI
import Graphics.UI.Threepenny.Core

import Logic.Focus
  ( FocusPhase (..)
  , FocusState (..)
  , accumulateOnPause
  , displayedMinutes
  , displayedSeconds
  , idleFocus
  , progressTowardGoal
  )
import Models.History (HistoryKind (..), mkHistoryEntry)
import Models.StudySession
  ( SessionId (..)
  , SessionStatus (..)
  , SessionType (..)
  , StudySession (..)
  , mkOpenSession
  , mkStudySession
  )
import Models.Task
  ( Task (..)
  , TaskId (..)
  , TaskStatus (..)
  , activeTasks
  , unTaskId
  )
import Models.TimeEntry (mkTimeEntry)
import Models.Validation (formatValidationError)
import Storage.JsonStorage
  ( AppData (..)
  , newHistoryId
  , newSessionId
  , newTimeEntryId
  )
import UI.App (AppEnv (..), flashErr, flashOk, modifyApp, readApp)
import UI.Widgets
  ( clearChildren
  , mkButtonDanger
  , mkButtonGhost
  , mkButtonPrimary
  , mkEmptyState
  , mkInput
  , mkLabel
  , mkMeter
  , mkSectionTitle
  , mkSelect
  )

-- | Vista con modo normal y pantalla de concentración.
renderFocus :: AppEnv -> UI () -> UI Element
renderFocus env refresh = do
  focusRef <- liftIO (newIORef idleFocus)
  tickRef <- liftIO (newIORef (0 :: Int))
  root <- UI.div # set UI.class_ "view focus-root"
  host <- UI.div # set UI.class_ "focus-host"

  let redraw = do
        st <- liftIO (readIORef focusRef)
        app <- readApp env
        clearChildren host
        view <- if focusPhase st == FocusRunning || focusPhase st == FocusPaused
                  then renderFocusMode env focusRef tickRef redraw refresh st app
                  else renderSetup env focusRef tickRef redraw refresh st app
        void $ element host #+ [element view]

  void $ element root #+
    [ mkSectionTitle "Centro de concentracion"
        "Temporizador por reloj de pared. Al finalizar se guarda StudySession y TimeEntry (sin doble conteo efectivo)."
    , element host
    ]
  redraw
  pure root

renderSetup
  :: AppEnv -> IORef FocusState -> IORef Int -> UI () -> UI ()
  -> FocusState -> AppData -> UI Element
renderSetup env focusRef tickRef redraw _refresh _st app = do
  let tasks = activeTasks (appTasks app)
      sessions = reverse (appSessions app)
  taskSel <- mkSelect (taskOptions tasks)
  goalIn <- mkInput "number" "Meta minutos" # set UI.value "25"
  typeSel <- mkSelect [("study", "Estudio"), ("break", "Descanso")]
  btnStart <- mkButtonPrimary "Iniciar sesion"

  on UI.click btnStart $ \_ -> do
    tidStr <- get UI.value taskSel
    goalStr <- get UI.value goalIn
    typStr <- get UI.value typeSel
    case listToMaybe [t | t <- tasks, unpack (unTaskId (taskId t)) == tidStr] of
      Nothing -> flashErr env "Selecciona una actividad."
      Just task -> do
        let goal = parseGoal goalStr
            stype = if typStr == "break" then SessionBreak else SessionStudy
        now <- liftIO getCurrentTime
        sid <- liftIO newSessionId
        case mkOpenSession sid (taskId task) now 0 stype SessionActive of
          Left err -> flashErr env (unpack (formatValidationError err))
          Right sess -> do
            ok <- modifyApp env $ \a ->
              a { appSessions = appSessions a ++ [sess]
                , appTasks = map (bumpInProgress (taskId task)) (appTasks a)
                }
            when ok $ do
              liftIO $ writeIORef focusRef idleFocus
                { focusPhase = FocusRunning
                , focusTaskId = Just (taskId task)
                , focusSessionId = Just (unpack (unSessionId sid))
                , focusSessionType = stype
                , focusSegmentStart = Just now
                , focusAccumSeconds = 0
                , focusGoalMinutes = goal
                }
              startTicker env focusRef tickRef redraw
              flashOk env "Sesion iniciada."
              redraw

  UI.div # set UI.class_ "focus-setup" #+
    [ UI.div # set UI.class_ "form-card form-grid" #+
        [ field "Actividad" taskSel
        , field "Tipo" typeSel
        , field "Meta (min, 0=libre)" goalIn
        , UI.div # set UI.class_ "btn-row form-span" #+ [element btnStart]
        ]
    , UI.h3 # set UI.text "Sesiones anteriores"
    , sessionHistory tasks sessions
    ]

renderFocusMode
  :: AppEnv -> IORef FocusState -> IORef Int -> UI () -> UI ()
  -> FocusState -> AppData -> UI Element
renderFocusMode env focusRef tickRef redraw refresh st app = do
  now <- liftIO getCurrentTime
  let secs = displayedSeconds st now
      mins = displayedMinutes st now
      name = maybe "Actividad"
               (\tid -> maybe (unpack (unTaskId tid)) (unpack . taskName)
                          (listToMaybe [t | t <- appTasks app, taskId t == tid]))
               (focusTaskId st)
      phaseLab = case focusPhase st of
        FocusRunning -> "En curso"
        FocusPaused  -> "Pausada"
        FocusIdle    -> "Inactiva"
      clock = formatClock secs
      mProg = progressTowardGoal st now

  btnPause <- mkButtonGhost (if focusPhase st == FocusPaused then "Reanudar" else "Pausar")
  btnFinish <- mkButtonPrimary "Finalizar"
  btnCancel <- mkButtonDanger "Cancelar"

  on UI.click btnPause $ \_ -> do
    cur <- liftIO (readIORef focusRef)
    now' <- liftIO getCurrentTime
    case focusPhase cur of
      FocusRunning -> do
        let paused = accumulateOnPause cur now'
        liftIO (writeIORef focusRef paused)
        syncOpenSession env paused now'
        redraw
      FocusPaused -> do
        liftIO $ writeIORef focusRef cur
          { focusPhase = FocusRunning
          , focusSegmentStart = Just now'
          }
        startTicker env focusRef tickRef redraw
        redraw
      FocusIdle -> pure ()

  on UI.click btnFinish $ \_ -> finishSession env focusRef tickRef redraw refresh True
  on UI.click btnCancel $ \_ -> finishSession env focusRef tickRef redraw refresh False

  UI.div # set UI.class_ "focus-mode" #+
    [ UI.p # set UI.class_ "focus-phase" # set UI.text phaseLab
    , UI.h2 # set UI.class_ "focus-task" # set UI.text name
    , UI.div # set UI.class_ "focus-clock" # set UI.text clock
    , UI.p # set UI.class_ "muted" # set UI.text
        ("Transcurrido: " ++ show mins ++ " min (" ++ show secs ++ " s)")
    , case mProg of
        Nothing -> UI.p # set UI.class_ "muted" # set UI.text "Cronometro libre (sin meta)."
        Just pct -> mkMeter pct "Progreso hacia la meta"
    , UI.div # set UI.class_ "btn-row" #+
        [ element btnPause, element btnFinish, element btnCancel ]
    ]

finishSession
  :: AppEnv -> IORef FocusState -> IORef Int -> UI () -> UI () -> Bool -> UI ()
finishSession env focusRef tickRef redraw refresh keep = do
  liftIO (writeIORef tickRef . (+ 1) =<< readIORef tickRef) -- invalida ticker
  st <- liftIO (readIORef focusRef)
  now <- liftIO getCurrentTime
  let frozen = case focusPhase st of
        FocusRunning -> accumulateOnPause st now
        _            -> st
      totalSecs = focusAccumSeconds frozen
      totalMins = max 1 (totalSecs `div` 60)  -- mkStudySession exige > 0 si keep
  case (focusTaskId st, focusSessionId st) of
    (Just tid, Just sidStr) ->
      if not keep || totalSecs < 15
        then do
          -- cancelar: marca sesión cancelada o elimina abierta corta
          _ <- modifyApp env $ \a ->
            a { appSessions =
                  map (\s -> if unSessionId (sessionId s) == pack sidStr
                               then s { sessionStatus = SessionCancelled
                                      , sessionEnd = Just now
                                      }
                               else s)
                      (appSessions a)
              }
          liftIO (writeIORef focusRef idleFocus)
          flashOk env (if keep then "Sesion demasiado corta; no se registro tiempo." else "Sesion cancelada.")
          redraw
          refresh
        else do
          let -- Para validar intervalo: start = end - totalMins minutos
              startUTC = addMinutesUTC (-totalMins) now
          case mkStudySession (SessionId (pack sidStr)) tid startUTC (Just now)
                              totalMins (focusSessionType st) SessionCompleted of
            Left err -> flashErr env (unpack (formatValidationError err))
            Right closed -> do
              eid <- liftIO newTimeEntryId
              hid <- liftIO newHistoryId
              let mEntry =
                    if focusSessionType st == SessionStudy
                      then case mkTimeEntry eid tid (utctDay now) totalMins
                                   (Just "Sesion de concentracion") of
                             Right e -> Just e
                             Left _  -> Nothing
                      else Nothing
                  mHist = case mkHistoryEntry hid HistorySessionFinished now (Just tid)
                                   "Sesion finalizada" (Just totalMins) of
                            Right h -> Just h
                            Left _  -> Nothing
              ok <- modifyApp env $ \a ->
                a { appSessions =
                      map (\s -> if unSessionId (sessionId s) == pack sidStr
                                   then closed else s)
                          (appSessions a)
                  , appTimeEntries =
                      case mEntry of
                        Just e -> appTimeEntries a ++ [e]
                        Nothing -> appTimeEntries a
                  , appHistory =
                      case mHist of
                        Just h -> appHistory a ++ [h]
                        Nothing -> appHistory a
                  }
              when ok $ do
                liftIO (writeIORef focusRef idleFocus)
                flashOk env ("Sesion guardada: " ++ show totalMins ++ " min.")
                redraw
                refresh
    _ -> do
      liftIO (writeIORef focusRef idleFocus)
      redraw

-- Helpers

syncOpenSession :: AppEnv -> FocusState -> UTCTime -> UI ()
syncOpenSession env st _now =
  case (focusTaskId st, focusSessionId st) of
    (Just tid, Just sidStr) -> do
      let mins = focusAccumSeconds st `div` 60
      void $ modifyApp env $ \a ->
        a { appSessions =
              map (\s -> if unSessionId (sessionId s) == pack sidStr
                           then s { sessionStatus = SessionPaused
                                  , sessionDurationMinutes = mins
                                  , sessionTaskId = tid
                                  }
                           else s)
                  (appSessions a)
          }
    _ -> pure ()

startTicker
  :: AppEnv -> IORef FocusState -> IORef Int -> UI () -> UI ()
startTicker _env focusRef tickRef redraw = do
  n0 <- liftIO (readIORef tickRef)
  w <- askWindow
  void $ liftIO $ forkIO $ loop w n0
  where
    loop w n0 = do
      threadDelay 1000000
      n <- readIORef tickRef
      st <- readIORef focusRef
      when (n == n0 && focusPhase st == FocusRunning) $ do
        runUI w redraw
        loop w n0

addMinutesUTC :: Int -> UTCTime -> UTCTime
addMinutesUTC m t =
  addUTCTime (fromIntegral (m * 60)) t

bumpInProgress :: TaskId -> Task -> Task
bumpInProgress tid t
  | taskId t == tid && taskStatus t == Pending = t { taskStatus = InProgress }
  | otherwise = t

taskOptions :: [Task] -> [(String, String)]
taskOptions [] = [("", "(Sin actividades activas)")]
taskOptions xs =
  map (\t -> (unpack (unTaskId (taskId t)), unpack (taskName t))) xs

sessionHistory :: [Task] -> [StudySession] -> UI Element
sessionHistory tasks sessions =
  let done = take 12
        [ s | s <- sessions, sessionStatus s == SessionCompleted ]
  in if null done
       then mkEmptyState "Sin sesiones completadas" "Inicia una para ver el historial."
       else UI.ul # set UI.class_ "simple-list" #+ map (histItem tasks) done

histItem :: [Task] -> StudySession -> UI Element
histItem tasks s =
  let name = maybe (unpack (unTaskId (sessionTaskId s))) (unpack . taskName)
               (listToMaybe [t | t <- tasks, taskId t == sessionTaskId s])
      typ = if sessionType s == SessionBreak then "Descanso" else "Estudio"
  in UI.li # set UI.text
       (name ++ " · " ++ typ ++ " · " ++ show (sessionDurationMinutes s) ++ " min")

field :: String -> Element -> UI Element
field lab el = UI.div # set UI.class_ "field" #+ [mkLabel lab, element el]

parseGoal :: String -> Int
parseGoal s = case reads s of
  [(n, "")] | n >= 0 -> n
  _ -> 25

formatClock :: Int -> String
formatClock total =
  let h = total `div` 3600
      m = (total `mod` 3600) `div` 60
      s = total `mod` 60
      pad n = if n < 10 then '0' : show n else show n
  in if h > 0
       then pad h ++ ":" ++ pad m ++ ":" ++ pad s
       else pad m ++ ":" ++ pad s
