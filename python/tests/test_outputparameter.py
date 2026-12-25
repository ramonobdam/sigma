# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the output parameters"""

import copy
import unittest
import uuid

import sigma_uncertainty as sigma


class TestOutputParameter(unittest.TestCase):

    def test_defaults(self):
        y = sigma.OutputParameter("Y", "X1 + X2")
        self.assertEqual(y.name, "Y")
        self.assertEqual(y.formula, "X1 + X2")
        self.assertEqual(y.unit, "")
        self.assertEqual(y.confidence, 0.95)
        self.assertIsInstance(y.id, uuid.UUID)

    def test_setProperties(self):
        y = sigma.OutputParameter("Y", "X1", unit="m", confidence=0.99)
        self.assertEqual(y.unit, "m")
        self.assertEqual(y.confidence, 0.99)
        for name, value in (
            ("name", "Z"),
            ("formula", "X1^2"),
            ("unit", "mm"),
            ("confidence", 0.9),
        ):
            with self.subTest(name=name):
                setattr(y, name, value)
                self.assertEqual(getattr(y, name), value)

    def test_types(self):
        y = sigma.OutputParameter("Y", "X1")
        for name, value in (
            ("name", 1),
            ("formula", 1),
            ("unit", None),
            ("confidence", "0.95"),
        ):
            with self.subTest(name=name):
                before = getattr(y, name)
                with self.assertRaises(TypeError) as context:
                    setattr(y, name, value)
                self.assertIn(name, str(context.exception))
                self.assertEqual(getattr(y, name), before)

    def test_expression(self):
        # An input parameter can be the whole formula
        x1 = sigma.InputParameter("X1", 10, 0.1)
        for formula, text in ((x1, "X1"), (x1 + 1, "X1 + 1")):
            with self.subTest(text=text):
                y = sigma.OutputParameter("Y", formula)
                self.assertIsInstance(y.formula, sigma.Expression)
                self.assertEqual(str(y.formula), text)
                self.assertIs(y.copy().formula, y.formula)
                self.assertIn(repr(text), repr(y))

    def test_readOnly(self):
        y = sigma.OutputParameter("Y", "X1")
        with self.assertRaises(AttributeError):
            y.id = uuid.uuid4()

    def test_copy(self):
        y = sigma.OutputParameter("Y", "X1", unit="m", confidence=0.9)
        copy = y.copy()
        self.assertIsNot(copy, y)
        self.assertNotEqual(copy.id, y.id)
        for name in ("name", "formula", "unit", "confidence"):
            with self.subTest(name=name):
                self.assertEqual(getattr(copy, name), getattr(y, name))

    def test_copyModule(self):
        # copy.copy() gives the same as copy(): a new object without a project
        y = sigma.OutputParameter("Y", "X1")
        sigma.Project().add(y)
        other = copy.copy(y)
        self.assertEqual(repr(other), repr(y))
        self.assertNotEqual(other.id, y.id)
        project = sigma.Project()
        project.add(other)
        self.assertIn(other, project.outputs)

    def test_noResult(self):
        y = sigma.OutputParameter("Y", "X1")
        self.assertFalse(y.has_result)
        with self.assertRaises(sigma.ResultsNotAvailableError) as context:
            y.result
        self.assertIn("'Y'", str(context.exception))
        for name in ("result", "has_result"):
            with self.subTest(name=name):
                with self.assertRaises(AttributeError):
                    setattr(y, name, None)

    def test_noMonteCarlo(self):
        y = sigma.OutputParameter("Y", "X1")
        self.assertFalse(y.has_monte_carlo)
        with self.assertRaises(sigma.ResultsNotAvailableError) as context:
            y.monte_carlo
        self.assertIn("'Y'", str(context.exception))
        for name in ("monte_carlo", "has_monte_carlo"):
            with self.subTest(name=name):
                with self.assertRaises(AttributeError):
                    setattr(y, name, None)

    def test_runMonteCarlo_noProject(self):
        y = sigma.OutputParameter("Y", "X1")
        with self.assertRaises(ValueError):
            y.run_monte_carlo()

    def test_calculate_noProject(self):
        y = sigma.OutputParameter("Y", "X1")
        with self.assertRaises(ValueError):
            y.calculate()

    def test_repr(self):
        self.assertEqual(
            repr(sigma.OutputParameter("Y", "X1", unit="m")),
            "OutputParameter('Y', 'X1', unit='m', confidence=0.95)",
        )


if __name__ == "__main__":
    unittest.main()
