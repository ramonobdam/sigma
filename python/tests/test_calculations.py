# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the calculations of the values of an input parameter

The values are the same as in tst_inputcalculator.cpp.
"""

import math
import unittest

from sigma_uncertainty import _calculations


class CalculationTestCase(unittest.TestCase):

    def assertInvalid(self, function, *cases):
        # Each case has the arguments and a part of the message
        for *arguments, message in cases:
            with self.subTest(arguments=arguments):
                with self.assertRaises(ValueError) as context:
                    function(*arguments)
                self.assertIn(message, str(context.exception))

    def assertWrongTypes(self, function, *cases):
        for arguments in cases:
            with self.subTest(arguments=arguments):
                with self.assertRaises(TypeError):
                    function(*arguments)


class TestFromReadings(CalculationTestCase):

    def test_gumExample(self):
        # The temperature readings of JCGM 100:2008 4.4.3 (table 1)
        readings = [
            96.90, 98.18, 98.25, 98.61, 99.03, 99.49, 99.56, 99.74, 99.89,
            100.07, 100.33, 100.42, 100.68, 100.95, 101.11, 101.20, 101.57,
            101.84, 102.36, 102.72,
        ]
        estimate, uncertainty, dof = _calculations.from_readings(readings)
        self.assertAlmostEqual(estimate, 100.145, delta=1e-12)
        self.assertAlmostEqual(uncertainty, 0.333, delta=5e-4)
        self.assertEqual(dof, 19)

    def test_equalReadings(self):
        # Without a rounding error
        self.assertEqual(
            _calculations.from_readings([0.1, 0.1, 0.1]), (0.1, 0, 2)
        )

    def test_largeOffset(self):
        # The same spread as the readings 1, 2 and 3
        estimate, uncertainty, _ = _calculations.from_readings(
            [1e15 + 1, 1e15 + 2, 1e15 + 3]
        )
        self.assertEqual(estimate, 1e15 + 2)
        self.assertAlmostEqual(uncertainty, 1 / math.sqrt(3), delta=1e-15)

    def test_iterables(self):
        # Two readings are enough, in any object with numbers
        for readings in ([1, 3], (1, 3), range(1, 4, 2), iter([1, 3])):
            with self.subTest(readings=readings):
                self.assertEqual(
                    _calculations.from_readings(readings), (2, 1, 1)
                )

    def test_invalid(self):
        self.assertInvalid(
            _calculations.from_readings,
            ([], "At least 2 readings"),
            ([1], "At least 2 readings"),
            ([1, math.nan, 2], "nan"),
            ([1, 2, -math.inf], "-inf"),
            ([1e308, -1e308], "too large"),
            ([1e200, 2e200], "too large"),
        )

    def test_types(self):
        self.assertWrongTypes(
            _calculations.from_readings,
            (None,),
            (1,),
            ("10.1 9.9",),
            ([1, "2"],),
            ([1, None],),
        )


class TestFromHalfWidth(CalculationTestCase):

    def test_distributions(self):
        for distribution, half_width, expected in (
            ("uniform", 0.5, 0.5 / math.sqrt(3)),
            ("triangular", 0.5, 0.5 / math.sqrt(6)),
            ("arcsine", 0.5, 0.5 / math.sqrt(2)),
            ("uniform", 0, 0),
        ):
            with self.subTest(distribution=distribution):
                self.assertAlmostEqual(
                    _calculations.from_half_width(half_width, distribution),
                    expected,
                    delta=1e-15,
                )

    def test_invalid(self):
        self.assertInvalid(
            _calculations.from_half_width,
            (1, "normal", "'normal' has no limits"),
            (1, "student's t", "has no limits"),
            (1, "none", "'none' has no limits"),
            (1, "unknown", "'unknown' has no limits"),
            (-1, "uniform", "0 or higher"),
            (math.nan, "uniform", "0 or higher"),
            (math.inf, "uniform", "too large"),
        )

    def test_types(self):
        self.assertWrongTypes(
            _calculations.from_half_width, ("1", "uniform"), (1, None)
        )


class TestFromLimits(CalculationTestCase):

    def test_distributions(self):
        for lower, upper, distribution, estimate, uncertainty in (
            (18, 22, "uniform", 20, 2 / math.sqrt(3)),
            (18, 22, "triangular", 20, 2 / math.sqrt(6)),
            (-3, 1, "arcsine", -1, 2 / math.sqrt(2)),
            (5, 5, "uniform", 5, 0),
        ):
            with self.subTest(lower=lower, distribution=distribution):
                values = _calculations.from_limits(lower, upper, distribution)
                self.assertEqual(values[0], estimate)
                self.assertAlmostEqual(values[1], uncertainty, delta=1e-15)

    def test_invalid(self):
        self.assertInvalid(
            _calculations.from_limits,
            (2, 1, "uniform", "must not be lower"),
            (math.nan, 1, "uniform", "must not be lower"),
            (1, math.nan, "uniform", "must not be lower"),
            (1, 2, "normal", "'normal' has no limits"),
            (-1.5e308, 1.5e308, "uniform", "too large"),
            (1.5e308, 1.6e308, "uniform", "too large"),
        )

    def test_types(self):
        self.assertWrongTypes(
            _calculations.from_limits,
            ("1", 2, "uniform"),
            (1, None, "uniform"),
            (1, 2, None),
        )


class TestFromExpandedUncertainty(CalculationTestCase):

    def test_coverageFactor(self):
        # The mass standard of JCGM 100:2008 4.3.3: 240 µg with factor 3
        for expanded_uncertainty, coverage_factor, expected in (
            (240, 3, 80),
            (0, 2, 0),
        ):
            with self.subTest(expanded_uncertainty=expanded_uncertainty):
                self.assertEqual(
                    _calculations.from_expanded_uncertainty(
                        expanded_uncertainty, coverage_factor, None
                    ),
                    expected,
                )

    def test_confidence(self):
        # Quantiles of the normal distribution
        for confidence, coverage_factor in (
            (0.5, 0.6744897501960817),
            (0.9, 1.6448536269514722),
            (0.95, 1.959963984540054),
            (0.99, 2.5758293035489004),
            (0.999, 3.2905267314918945),
        ):
            with self.subTest(confidence=confidence):
                self.assertAlmostEqual(
                    _calculations.from_expanded_uncertainty(
                        3, None, confidence
                    ),
                    3 / coverage_factor,
                    delta=1e-12,
                )

    def test_invalid(self):
        self.assertInvalid(
            _calculations.from_expanded_uncertainty,
            (1, None, None, "either"),
            (1, 2, 0.95, "either"),
            (-1, 2, None, "0 or higher"),
            (math.nan, 2, None, "0 or higher"),
            (-1, None, 0.95, "0 or higher"),
            (1, 0, None, "higher than 0"),
            (1, -2, None, "higher than 0"),
            (1, math.nan, None, "higher than 0"),
            (1e308, 1e-10, None, "too large"),
            (1, None, 0, "at most 0.999"),
            (1, None, -0.5, "at most 0.999"),
            (1, None, 0.9991, "at most 0.999"),
            (1, None, 95, "at most 0.999"),
            (1, None, math.nan, "at most 0.999"),
            (1e308, None, 1e-3, "too large"),
            (1, None, 1e-20, "too large"),
        )

    def test_types(self):
        self.assertWrongTypes(
            _calculations.from_expanded_uncertainty,
            ("1", 2, None),
            (1, "2", None),
            (1, None, "0.95"),
        )


if __name__ == "__main__":
    unittest.main()
