{-# LANGUAGE OverloadedStrings #-}

-- | Temporizador de concentración basado en reloj de pared (UTC).
--
-- El tiempo visible se calcula con 'diffUTCTime', no con intervalos
-- de UI: tolera suspensión de pestaña y retrasos del navegador.
module Logic.Focus
  ( FocusPhase (..)
  , FocusState (..)
  , idleFocus
  , elapsedSeconds
  , displayedSeconds
  , displayedMinutes
  , accumulateOnPause
  , progressTowardGoal
  ) where

import Data.Time (UTCTime, diffUTCTime)

import Models.StudySession (SessionType (..))
import Models.Task (TaskId)

-- | Fase visible del centro de concentración.
data FocusPhase
  = FocusIdle
  | FocusRunning
  | FocusPaused
  deriving (Eq, Show)

-- | Estado en memoria del temporizador (no sustituye 'StudySession').
data FocusState = FocusState
  { focusPhase        :: FocusPhase
  , focusTaskId       :: Maybe TaskId
  , focusSessionId    :: Maybe String
  , focusSessionType  :: SessionType
  , focusSegmentStart :: Maybe UTCTime
    -- ^ Inicio del tramo activo actual (Nothing si pausado/idle).
  , focusAccumSeconds :: Int
    -- ^ Segundos ya acumulados en tramos anteriores.
  , focusGoalMinutes  :: Int
    -- ^ Meta opcional (0 = cronómetro libre).
  }
  deriving (Eq, Show)

idleFocus :: FocusState
idleFocus = FocusState
  { focusPhase = FocusIdle
  , focusTaskId = Nothing
  , focusSessionId = Nothing
  , focusSessionType = SessionStudy
  , focusSegmentStart = Nothing
  , focusAccumSeconds = 0
  , focusGoalMinutes = 25
  }

-- | Segundos enteros entre dos instantes (0 si end < start).
elapsedSeconds :: UTCTime -> UTCTime -> Int
elapsedSeconds start end =
  max 0 (floor (realToFrac (diffUTCTime end start) :: Double))

-- | Segundos a mostrar: acumulado + tramo activo si corre.
displayedSeconds :: FocusState -> UTCTime -> Int
displayedSeconds st now =
  case (focusPhase st, focusSegmentStart st) of
    (FocusRunning, Just start) ->
      focusAccumSeconds st + elapsedSeconds start now
    _ ->
      focusAccumSeconds st

displayedMinutes :: FocusState -> UTCTime -> Int
displayedMinutes st now = displayedSeconds st now `div` 60

-- | Al pausar: congela el tramo en acumulado.
accumulateOnPause :: FocusState -> UTCTime -> FocusState
accumulateOnPause st now =
  case focusSegmentStart st of
    Nothing -> st { focusPhase = FocusPaused, focusSegmentStart = Nothing }
    Just start ->
      st
        { focusPhase = FocusPaused
        , focusSegmentStart = Nothing
        , focusAccumSeconds =
            focusAccumSeconds st + elapsedSeconds start now
        }

-- | Progreso 0–100 hacia la meta ('Nothing' si meta ≤ 0).
progressTowardGoal :: FocusState -> UTCTime -> Maybe Double
progressTowardGoal st now =
  let goalSecs = focusGoalMinutes st * 60
  in if goalSecs <= 0
       then Nothing
       else
         let pct = (100 * fromIntegral (displayedSeconds st now))
                   / fromIntegral goalSecs
         in Just (min 100 pct)
