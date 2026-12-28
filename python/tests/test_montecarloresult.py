# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the Monte Carlo results, with and without Sigma"""

import dataclasses
import math
import unittest

import sigma_uncertainty as sigma
from sigma_uncertainty._montecarloresult import monte_carlo_result_from_data

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma


class TestMonteCarloResultFromData(unittest.TestCase):

    def setUp(self):
        self.data = {
            "valid": True,
            "status": "Converged",
            "mean": 10,
            "stdDeviation": 0.5,
            "lowerBound": 9,
            "higherBound": 11.5,
            "numericalTolerance": 0.05,
            "histogramValues": [0.25, 0.5, 0.125, 0.125],
            "histogramXMin": 8,
            "histogramXMax": 12,
            "histogramYMax": 0.5,
            "histogramLowerIndex": 1,
            "histogramHigherIndex": 3,
        }

    def result(self):
        return monte_carlo_result_from_data(self.data, 0.9)

    def test_values(self):
        result = self.result()
        self.assertEqual(
            result,
            sigma.MonteCarloResult(
                estimate=10,
                standard_uncertainty=0.5,
                interval=(9, 11.5),
                confidence=0.9,
                numerical_tolerance=0.05,
                status="Converged",
                histogram=sigma.Histogram(
                    values=(0.25, 0.5, 0.125, 0.125),
                    edges=(8, 9, 10, 11, 12),
                ),
            ),
        )
        self.assertIs(type(result.estimate), float)

    def test_expandedUncertainty(self):
        # Asymmetric, with the signs that Sigma shows
        self.assertEqual(self.result().expanded_uncertainty, (-1, 1.5))

    def test_lastEdge(self):
        # Exactly the maximum, without a rounding error
        self.data["histogramXMin"] = 0.1
        self.data["histogramXMax"] = 0.7
        edges = self.result().histogram.edges
        self.assertEqual((edges[0], edges[-1]), (0.1, 0.7))

    def test_noHistogram(self):
        # Possible in a project file that was changed by the user
        self.data["histogramValues"] = []
        histogram = self.result().histogram
        self.assertEqual(histogram.values, ())
        self.assertEqual(len(histogram.edges), 1)

    def test_readOnly(self):
        result = self.result()
        with self.assertRaises(dataclasses.FrozenInstanceError):
            result.estimate = 1
        with self.assertRaises(dataclasses.FrozenInstanceError):
            result.histogram.values = ()

    def test_repr(self):
        # Without the long histogram
        text = repr(self.result())
        self.assertIn("estimate=10.0", text)
        self.assertNotIn("histogram", text)


@requires_sigma
class TestMonteCarloResult(TestCase):

    def setUp(self):
        super().setUp()
        sigma.set_executable(SIGMA_EXECUTABLE)

    def simulate(self, formula, *inputs, confidence=0.95):
        output = sigma.OutputParameter("Y", formula, confidence=confidence)
        sigma.Project().add(*inputs, output)
        return output.run_monte_carlo(batch_size=10_000)

    def test_normal(self):
        # The sum of two normal distributions is a normal distribution
        result = self.simulate(
            "X1 + X2",
            sigma.InputParameter("X1", 10, 3),
            sigma.InputParameter("X2", 5, 4),
        )
        self.assertAlmostEqual(result.estimate, 15, delta=0.1)
        self.assertAlmostEqual(result.standard_uncertainty, 5, delta=0.1)
        lower, upper = result.interval
        self.assertAlmostEqual(lower, 15 - 1.96 * 5, delta=0.3)
        self.assertAlmostEqual(upper, 15 + 1.96 * 5, delta=0.3)
        self.assertGreater(result.numerical_tolerance, 0)
        self.assertIn("Converged", result.status)

        histogram = result.histogram
        self.assertEqual(len(histogram.edges), len(histogram.values) + 1)
        self.assertAlmostEqual(sum(histogram.values), 1)
        self.assertEqual(list(histogram.edges), sorted(histogram.edges))
        self.assertLess(histogram.edges[0], lower)
        self.assertGreater(histogram.edges[-1], upper)

    def test_confidence(self):
        # A uniform distribution, with a half-width of 1
        x1 = sigma.InputParameter(
            "X1", 0, 1 / math.sqrt(3), distribution="uniform"
        )
        result = self.simulate("X1", x1, confidence=0.5)
        self.assertEqual(result.confidence, 0.5)
        lower, upper = result.interval
        self.assertAlmostEqual(upper - lower, 1, delta=0.05)

    def test_noUncertainty(self):
        result = self.simulate("2 * X1", sigma.InputParameter("X1", 3, 0))
        self.assertEqual(result.estimate, 6)
        self.assertEqual(result.standard_uncertainty, 0)
        self.assertEqual(result.interval, (6, 6))


if __name__ == "__main__":
    unittest.main()
