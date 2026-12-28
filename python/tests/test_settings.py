# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the settings"""

import unittest

import sigma_uncertainty as sigma
from sigma_uncertainty import _settings

NUMBERS = ("mc_digits", "mc_batch_size", "mc_max_batches")


class TestSettings(unittest.TestCase):

    def test_defaults(self):
        # The defaults of Sigma (src/settings.h)
        settings = sigma.Settings()
        self.assertIs(settings.truncate_dof, True)
        self.assertEqual(settings.mc_digits, 2)
        self.assertEqual(settings.mc_batch_size, 100_000)
        self.assertEqual(settings.mc_max_batches, 1_000)

    def test_arguments(self):
        settings = sigma.Settings(
            truncate_dof=False,
            mc_digits=1,
            mc_batch_size=10_000,
            mc_max_batches=100,
        )
        self.assertIs(settings.truncate_dof, False)
        self.assertEqual(settings.mc_digits, 1)
        self.assertEqual(settings.mc_batch_size, 10_000)
        self.assertEqual(settings.mc_max_batches, 100)

    def test_wholeNumbers(self):
        settings = sigma.Settings()
        for name in NUMBERS:
            with self.subTest(name=name):
                setattr(settings, name, 1e6)
                self.assertEqual(getattr(settings, name), 1_000_000)
                self.assertIs(type(getattr(settings, name)), int)
            for value in (1.5, float("inf"), float("nan"), "2", None):
                with self.subTest(name=name, value=value):
                    with self.assertRaises(TypeError) as context:
                        setattr(settings, name, value)
                    self.assertIn(name, str(context.exception))
                    self.assertEqual(getattr(settings, name), 1_000_000)

    def test_truncateDof(self):
        settings = sigma.Settings()
        for value in ("false", 0, None):
            with self.subTest(value=value):
                with self.assertRaises(TypeError):
                    settings.truncate_dof = value
                self.assertIs(settings.truncate_dof, True)

    def test_options(self):
        settings = sigma.Settings()
        self.assertEqual(
            _settings.setting_options(settings),
            [
                "--truncatedof",
                "true",
                "--mcdigits",
                "2",
                "--mcbatchsize",
                "100000",
                "--mcmaxbatches",
                "1000",
            ],
        )
        settings.truncate_dof = False
        self.assertEqual(_settings.setting_options(settings)[1], "false")

    def test_monteCarloSettings(self):
        # None keeps the value of the settings, which don't change
        settings = sigma.Settings(truncate_dof=False, mc_batch_size=500)
        other = _settings.monte_carlo_settings(settings, 1, None, 20)
        self.assertIs(other.truncate_dof, False)
        self.assertEqual(other.mc_digits, 1)
        self.assertEqual(other.mc_batch_size, 500)
        self.assertEqual(other.mc_max_batches, 20)
        self.assertEqual(settings.mc_digits, 2)

        # Not None, so not ignored
        other = _settings.monte_carlo_settings(settings, 0, None, None)
        self.assertEqual(other.mc_digits, 0)

    def test_unknownSetting(self):
        # A typing error in a setting is not ignored
        settings = sigma.Settings()
        with self.assertRaises(AttributeError):
            settings.mc_digit = 1


if __name__ == "__main__":
    unittest.main()
