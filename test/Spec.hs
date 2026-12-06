-- | Suite de pruebas de StudyPlanner.
module Main (main) where

import Test.Tasty (defaultMain, testGroup)

import qualified ModelsSpec
import qualified PathsSpec
import qualified PlannerSpec
import qualified PrioritySpec
import qualified StatisticsSpec
import qualified StorageSpec

main :: IO ()
main = defaultMain $ testGroup "StudyPlanner"
  [ ModelsSpec.tests
  , StorageSpec.tests
  , PathsSpec.tests
  , PrioritySpec.tests
  , PlannerSpec.tests
  , StatisticsSpec.tests
  ]
