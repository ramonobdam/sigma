# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the GUM results, with and without Sigma"""

import dataclasses
import math
import unittest
import uuid

import sigma_uncertainty as sigma
from sigma_uncertainty._result import result_from_data

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma


class TestResultFromData(unittest.TestCase):

    def setUp(self):
        self.input_id = uuid.uuid4()
        self.component = {
            "IdInputParameter": f"{{{self.input_id}}}",
            "sensitivity": 2,
            "component": 0.2,
            "varianceContribution": 0.75,
            "correlationContribution": 0.25,
            "totalContribution": 1,
        }
        self.results = {
            "valid": True,
            "error": "",
            "estimate": 10,
            "standardUncertainty": 0.5,
            "effectiveDOF": 9,
            "coverageFactor": 2,
            "expandedUncertainty": 1,
            "components": [self.component],
        }

    def result(self):
        data = {"confidence": 0.9, "results": self.results}
        return result_from_data(data, {self.input_id: "X1"})

    def test_values(self):
        result = self.result()
        self.assertEqual(result.estimate, 10)
        self.assertEqual(result.standard_uncertainty, 0.5)
        self.assertEqual(result.effective_dof, 9)
        self.assertEqual(result.coverage_factor, 2)
        self.assertEqual(result.expanded_uncertainty, 1)
        self.assertEqual(result.confidence, 0.9)
        self.assertEqual(result.interval, (9, 11))
        component = sigma.BudgetComponent(
            self.input_id, "X1", 2, 0.2, 0.75, 0.25, 1
        )
        self.assertEqual(result.budget, (component,))
        self.assertIs(type(result.estimate), float)

    def test_null(self):
        # Infinite degrees of freedom are null in JSON, as are the undefined
        # ones when the standard uncertainty is null as well
        self.results["effectiveDOF"] = None
        self.assertEqual(self.result().effective_dof, math.inf)
        self.results["standardUncertainty"] = None
        self.assertTrue(math.isnan(self.result().effective_dof))

    def test_readOnly(self):
        result = self.result()
        with self.assertRaises(dataclasses.FrozenInstanceError):
            result.estimate = 1
        with self.assertRaises(dataclasses.FrozenInstanceError):
            result.budget[0].sensitivity = 1


@requires_sigma
class TestResult(TestCase):

    def setUp(self):
        super().setUp()
        sigma.set_executable(SIGMA_EXECUTABLE)

    def calculate(self, formula, *inputs, **settings):
        output = sigma.OutputParameter("Y", formula, confidence=0.99)
        sigma.Project(sigma.Settings(**settings)).add(*inputs, output)
        return output.calculate()

    def test_endGaugeCalibration(self):
        # JCGM 100:2008 H.1, with the values of tst_outputparameter.cpp
        inputs = [
            sigma.InputParameter("l_S", 50000623, 25, dof=18),
            sigma.InputParameter("d", 215, 9.7, dof=25),
            sigma.InputParameter(
                "alpha_S", 1.15e-05, 1.2e-06, distribution="uniform"
            ),
            sigma.InputParameter("theta", -0.1, 0.41),
            sigma.InputParameter(
                "delta_alpha", 0, 5.8e-07, distribution="uniform", dof=50
            ),
            sigma.InputParameter(
                "delta_theta", 0, 0.029, distribution="uniform", dof=2
            ),
        ]
        formula = (
            "l_S + d - l_S * ( delta_alpha * theta + alpha_S * delta_theta )"
        )
        result = self.calculate(formula, *inputs)
        self.assertAlmostEqual(result.estimate, 50000838, delta=1e-6)
        self.assertAlmostEqual(
            result.standard_uncertainty, 31.71062853, delta=1e-4
        )
        self.assertEqual(result.effective_dof, 16)
        self.assertAlmostEqual(
            result.coverage_factor, 2.920781622, delta=1e-4
        )
        self.assertAlmostEqual(
            result.expanded_uncertainty, 92.61982103, delta=1e-3
        )
        self.assertEqual(result.confidence, 0.99)

        budget = {item.name: item for item in result.budget}
        self.assertEqual(set(budget), {item.name for item in inputs})
        for name, sensitivity, delta in (
            ("l_S", 1, 1e-6),
            ("d", 1.000012307, 1e-6),
            ("delta_theta", -575.0060081, 1e-2),
            ("alpha_S", 0, 1e-6),
            # Depends on the sign of theta: -l_S * theta
            ("delta_alpha", 5000062.3, 1),
        ):
            with self.subTest(name=name):
                self.assertAlmostEqual(
                    budget[name].sensitivity, sensitivity, delta=delta
                )
        self.assertEqual(budget["l_S"].input_id, inputs[0].id)
        self.assertAlmostEqual(
            sum(item.total_contribution for item in result.budget), 1
        )

        # The setting is used: the degrees of freedom are not truncated
        inputs = [item.copy() for item in inputs]
        result = self.calculate(formula, *inputs, truncate_dof=False)
        self.assertGreater(result.effective_dof, 16)
        self.assertLess(result.effective_dof, 17)

    def test_correlation(self):
        x1 = sigma.InputParameter("X1", 10, 0.1)
        x2 = sigma.InputParameter("X2", 5, 0.2)
        r = sigma.Correlation(x1, x2, 0.5)
        result = self.calculate("X1 + X2", x1, x2, r)
        self.assertAlmostEqual(result.standard_uncertainty, math.sqrt(0.07))
        self.assertEqual(result.effective_dof, math.inf)
        x1, x2 = result.budget
        self.assertAlmostEqual(x1.variance_contribution, 1 / 7)
        self.assertAlmostEqual(x1.correlation_contribution, 1 / 7)
        self.assertAlmostEqual(x2.total_contribution, 5 / 7)

    def test_undefinedSensitivity(self):
        # Not an error: the estimate is available, the uncertainty is not
        result = self.calculate("sqrt(X1)", sigma.InputParameter("X1", 0, 1))
        self.assertEqual(result.estimate, 0)
        for value in (
            result.standard_uncertainty,
            result.effective_dof,
            result.coverage_factor,
            result.expanded_uncertainty,
            *result.interval,
            result.budget[0].sensitivity,
            result.budget[0].uncertainty,
            result.budget[0].total_contribution,
        ):
            self.assertTrue(math.isnan(value))

    def test_noUncertainty(self):
        result = self.calculate("2 * X1", sigma.InputParameter("X1", 3, 0))
        self.assertEqual(result.standard_uncertainty, 0)
        self.assertEqual(result.effective_dof, math.inf)
        self.assertEqual(result.interval, (6, 6))
        self.assertTrue(math.isnan(result.budget[0].total_contribution))

    def test_noInputParameters(self):
        result = self.calculate("5")
        self.assertEqual(result.estimate, 5)
        self.assertEqual(result.budget, ())


if __name__ == "__main__":
    unittest.main()
