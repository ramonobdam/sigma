# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the functions for expressions, with and without Sigma"""

import builtins
import math
import unittest

import sigma_uncertainty as sigma
from sigma_uncertainty import _functions

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma

# The functions by their number of arguments
ONE_ARGUMENT = (
    "acos",
    "acosh",
    "asin",
    "asinh",
    "atan",
    "atanh",
    "cos",
    "cosh",
    "degrees",
    "erf",
    "erfc",
    "exp",
    "expm1",
    "log",
    "log10",
    "log1p",
    "log2",
    "radians",
    "sin",
    "sinh",
    "sqrt",
    "tan",
    "tanh",
)
TWO_ARGUMENTS = ("atan2", "hypot", "max", "min")

# The functions with another name in Sigma
SIGMA_NAMES = {"degrees": "rad2deg", "radians": "deg2rad"}


class TestFunctions(unittest.TestCase):

    def setUp(self):
        self.x1 = sigma.InputParameter("X1", 10, 0.1)
        self.x2 = sigma.InputParameter("X2", 5, 0.2)

    def test_all(self):
        # Each function is public and in the tests
        names = {
            name
            for name, value in vars(_functions).items()
            if getattr(value, "__module__", None) == _functions.__name__
        }
        self.assertEqual(names, {*ONE_ARGUMENT, *TWO_ARGUMENTS})
        for name in names:
            with self.subTest(name=name):
                self.assertIs(
                    getattr(sigma, name), getattr(_functions, name)
                )

    def test_text(self):
        for name in ONE_ARGUMENT:
            with self.subTest(name=name):
                expression = getattr(sigma, name)(self.x1 + 1)
                self.assertIsInstance(expression, sigma.Expression)
                sigma_name = SIGMA_NAMES.get(name, name)
                self.assertEqual(str(expression), f"{sigma_name}(X1 + 1)")
        for name in TWO_ARGUMENTS:
            with self.subTest(name=name):
                expression = getattr(sigma, name)(self.x1, 2)
                self.assertEqual(str(expression), f"{name}(X1, 2)")

    def test_severalArguments(self):
        self.assertEqual(
            str(sigma.min(self.x1, self.x2, 2)), "min(X1, X2, 2)"
        )
        self.assertEqual(
            str(sigma.max(self.x1, self.x2, 2)), "max(X1, X2, 2)"
        )

    def test_inExpression(self):
        # No extra parentheses around a function
        expression = 2 * sigma.sqrt(self.x1**2 + self.x2**2) ** 3
        self.assertEqual(str(expression), "2 * sqrt(X1^2 + X2^2)^3")

    def test_types(self):
        y = sigma.OutputParameter("Y", "X1")
        for value in ("X1", None, y):
            with self.subTest(value=value):
                with self.assertRaises(TypeError) as context:
                    sigma.sqrt(value)
                self.assertIn(type(value).__name__, str(context.exception))
        with self.assertRaises(ValueError):
            sigma.sqrt(math.inf)


@requires_sigma
class TestCalculatedFunctions(TestCase):

    def test_values(self):
        # The functions have the same meaning as those of Python
        sigma.set_executable(SIGMA_EXECUTABLE)
        project = sigma.Project()
        expected = {}
        for name in (*ONE_ARGUMENT, *TWO_ARGUMENTS):
            # The domain of acosh() starts at 1
            values = [1.5 if name == "acosh" else 0.4]
            if name in TWO_ARGUMENTS:
                values.append(-0.3)
            inputs = [
                sigma.InputParameter(f"{name}_{index}", value, 0.01)
                for index, value in enumerate(values)
            ]
            output = sigma.OutputParameter(
                f"{name}_y", getattr(sigma, name)(*inputs)
            )
            project.add(*inputs, output)
            python = getattr(math, name, None) or getattr(builtins, name)
            expected[output] = python(*values)
        project.calculate()
        for output, value in expected.items():
            with self.subTest(formula=str(output.formula)):
                self.assertTrue(
                    math.isclose(output.result.estimate, value, rel_tol=1e-12)
                )


if __name__ == "__main__":
    unittest.main()
