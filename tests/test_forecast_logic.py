"""Offline regression tests for forecast learning and service-update wiring (stdlib only)."""
from __future__ import annotations

from datetime import date
import os
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
sys.path.insert(0, os.path.join(ROOT, "forecast"))

import auto_update  # noqa: E402
import forecaster  # noqa: E402
from local_forecast.forecast import Forecaster  # noqa: E402


class DailyLearningTests(unittest.TestCase):
    def test_verify_day_learns_high_low_and_wet_for_both_ranges(self):
        f = Forecaster(None, 50.0, -5.0, 100.0)
        f._day_snaps[(740000, 1)] = (10.0, {"tmax": 5.0, "tmin": -2.0, "wetday": 0.2})
        f._day_snaps[(740000, 2)] = (10.0, {"tmax": 6.0, "tmin": -1.0, "wetday": 0.3})
        self.assertEqual(f.recal.day_shift["tmax"], [0.0, 0.0])
        f.verify_day(740000, high=14.0, low=6.0, wet=1.0)
        # Forecasts were too warm/high and too high on the low side; corrections should be negative.
        self.assertLess(f.recal.day_shift["tmax"][0], 0)
        self.assertLess(f.recal.day_shift["tmin"][0], 0)
        self.assertLess(f.recal.day_shift["tmax"][1], 0)
        self.assertLess(f.recal.day_shift["tmin"][1], 0)
        # A wet day when the model was unsure should raise the wet-day logit.
        self.assertGreater(f.recal.day_logit[0], 0)
        self.assertGreater(f.recal.day_logit[1], 0)
        # Snapshots are consumed once; repeating the call must not learn twice.
        snapshot = (
            list(f.recal.day_shift["tmax"]),
            list(f.recal.day_shift["tmin"]),
            list(f.recal.day_logit),
        )
        f.verify_day(740000, high=14.0, low=6.0, wet=1.0)
        self.assertEqual(f.recal.day_shift["tmax"], snapshot[0])
        self.assertEqual(f.recal.day_shift["tmin"], snapshot[1])
        self.assertEqual(f.recal.day_logit, snapshot[2])

    def test_learn_finished_day_reads_yesterday(self):
        class FakeHist:
            def observed(self, start, end):
                return [(start + i * 3600, 4.0 + i * 0.25, 0.05) for i in range(24)]

        class FakeForecaster:
            def __init__(self):
                self.calls = []

            def verify_day(self, local_date, high, low, wet):
                self.calls.append((local_date, high, low, wet))

        fake = FakeForecaster()
        today = date(2026, 12, 31).toordinal()
        forecaster.learn_finished_day(FakeHist(), fake, today)
        self.assertEqual(len(fake.calls), 1)
        day, high, low, wet = fake.calls[0]
        self.assertEqual(day, date(2026, 12, 30).toordinal())
        self.assertAlmostEqual(high, 9.75)
        self.assertAlmostEqual(low, 4.0)
        self.assertEqual(wet, 1.0)

    def test_learn_finished_day_skips_incomplete_days(self):
        class ShortHist:
            def observed(self, start, end):
                return [(start, 5.0, 0.0)] * 10

        class FakeForecaster:
            calls = 0

            def verify_day(self, *args):
                self.calls += 1

        fake = FakeForecaster()
        forecaster.learn_finished_day(ShortHist(), fake, date(2026, 12, 31).toordinal())
        self.assertEqual(fake.calls, 0)

    def test_issue_loop_calls_daily_learning(self):
        with open(os.path.join(ROOT, "forecaster.py"), encoding="utf-8") as fh:
            source = fh.read()
        self.assertIn("learn_finished_day(hist, forecaster, local_date)", source)
        self.assertLess(source.index("learn_finished_day(hist, forecaster, local_date)"),
                        source.index("forecaster.run_issue("))


class AutoUpdateTests(unittest.TestCase):
    def test_restart_mapping(self):
        self.assertEqual(auto_update.restarts_for({"logger.py"}), {"ecowitt-logger"})
        self.assertEqual(auto_update.restarts_for({"api.py"}), {"ecowitt-api"})
        self.assertEqual(auto_update.restarts_for({"forecaster.py"}), {"ecowitt-forecast"})
        self.assertEqual(auto_update.restarts_for({"forecast/local_forecast/forecast.py"}),
                         {"ecowitt-forecast", "ecowitt-api"})
        self.assertEqual(auto_update.restarts_for({"README.md"}), set())
        self.assertEqual(auto_update.restarts_for({"ecowitt-backup.timer"}), set())
        self.assertEqual(auto_update.changed_units({"ecowitt-backup.timer", "api.py"}),
                         {"ecowitt-backup.timer"})

    def test_store_error_does_not_shadow_caught_error(self):
        with open(os.path.join(ROOT, "app", "Sources", "Store.swift"), encoding="utf-8") as fh:
            source = fh.read()
        # Inside catch blocks, `error` is the caught Error; checking `error == nil` is always false.
        self.assertIn("if history == nil && self.error == nil", source)
        self.assertIn("if forecast == nil && self.error == nil", source)
        self.assertIn("if stats == nil && self.error == nil", source)


if __name__ == "__main__":
    unittest.main()
