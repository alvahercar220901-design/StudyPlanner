{-# LANGUAGE OverloadedStrings #-}

module TimeTrackingSpec (tests) where

import Data.Time (UTCTime (..), fromGregorian, secondsToDiffTime)
import Test.Tasty (TestTree, testGroup)
import Test.Tasty.HUnit ((@?=), testCase)

import Logic.TimeTracking
  ( EstimateActual (..)
  , breakMinutesFromSessions
  , effectiveStudiedMinutesForTask
  , estimateVsActual
  , sessionStats
  , sessionStatsBreakMinutes
  , sessionStatsCompletedStudy
  , studiedMinutesFromEntries
  , studiedMinutesFromSessions
  )
import Models.StudySession
  ( SessionId (..)
  , SessionStatus (..)
  , SessionType (..)
  , StudySession (..)
  )
import Models.Subject (SubjectId (..))
import Models.Task
  ( Difficulty (..)
  , Task (..)
  , TaskId (..)
  , TaskStatus (..)
  )
import Models.TimeEntry
  ( TimeEntry (..)
  , TimeEntryId (..)
  )

tests :: TestTree
tests = testGroup "Logic.TimeTracking"
  [ testCase "suma time entries" $
      studiedMinutesFromEntries [e1, e2] @?= 90

  , testCase "sesiones de estudio vs descanso" $ do
      studiedMinutesFromSessions [studySess, breakSess] @?= 40
      breakMinutesFromSessions [studySess, breakSess] @?= 10
      sessionStatsCompletedStudy (sessionStats [studySess, breakSess]) @?= 1
      sessionStatsBreakMinutes (sessionStats [studySess, breakSess]) @?= 10

  , testCase "anti doble conteo prioriza TimeEntry" $
      effectiveStudiedMinutesForTask (TaskId "task-1") [e1] [studySess] @?= 60

  , testCase "sin entries usa sesiones" $
      effectiveStudiedMinutesForTask (TaskId "task-1") [] [studySess] @?= 40

  , testCase "estimado vs real" $
      let ea = estimateVsActual task [e1] []
      in do
        eaEstimatedHours ea @?= 2
        eaActualHours ea @?= 1
        eaDeltaHours ea @?= -1

  , testCase "sesion activa no cuenta" $
      studiedMinutesFromSessions [activeSess] @?= 0
  ]

day = fromGregorian 2026 12 7
t0 = UTCTime day (secondsToDiffTime 0)

task = Task
  { taskId = TaskId "task-1"
  , taskName = "T"
  , taskDescription = ""
  , taskSubjectId = SubjectId "sub-1"
  , taskDueDate = day
  , taskDifficulty = Diff3
  , taskEstimatedHours = 2
  , taskStatus = Pending
  , taskTagIds = []
  }

e1 = TimeEntry (TimeEntryId "e1") (TaskId "task-1") day 60 Nothing
e2 = TimeEntry (TimeEntryId "e2") (TaskId "task-1") day 30 Nothing

studySess = StudySession
  { sessionId = SessionId "s1"
  , sessionTaskId = TaskId "task-1"
  , sessionStart = t0
  , sessionEnd = Nothing
  , sessionDurationMinutes = 40
  , sessionType = SessionStudy
  , sessionStatus = SessionCompleted
  }

breakSess = studySess
  { sessionId = SessionId "s2"
  , sessionDurationMinutes = 10
  , sessionType = SessionBreak
  }

activeSess = studySess
  { sessionId = SessionId "s3"
  , sessionStatus = SessionActive
  , sessionDurationMinutes = 99
  }
