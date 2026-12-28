# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the expressions, with and without Sigma"""

import math
import operator
import unittest

import sigma_uncertainty as sigma

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma


class TestExpression(unittest.TestCase):

    def setUp(self):
        self.x1 = sigma.InputParameter("X1", 10, 0.1)
        self.x2 = sigma.InputParameter("X2", 5, 0.2)
        self.x3 = sigma.InputParameter("X3", 2, 0.1)

    def assertTexts(self, *expressions):
        for expression, text in expressions:
            with self.subTest(text=text):
                self.assertIsInstance(expression, sigma.Expression)
                self.assertEqual(str(expression), text)

    def test_operators(self):
        x1, x2 = self.x1, self.x2
        self.assertTexts(
            (x1 + x2, "X1 + X2"),
            (x1 - x2, "X1 - X2"),
            (x1 * x2, "X1 * X2"),
            (x1 / x2, "X1 / X2"),
            (x1**x2, "X1^X2"),
            (-x1, "-X1"),
            (+x1, "X1"),
            (abs(x1), "abs(X1)"),
        )

    def test_numbers(self):
        # A number can be on both sides
        x1 = self.x1
        self.assertTexts(
            (x1 + 2, "X1 + 2"),
            (2 + x1, "2 + X1"),
            (x1 - 2, "X1 - 2"),
            (2 - x1, "2 - X1"),
            (x1 * 2, "X1 * 2"),
            (2 * x1, "2 * X1"),
            (x1 / 2, "X1 / 2"),
            (2 / x1, "2 / X1"),
            (x1**2, "X1^2"),
            (2**x1, "2^X1"),
        )

    def test_numbers_format(self):
        # All digits, and negative numbers in parentheses if needed
        x1 = self.x1
        self.assertTexts(
            (x1 * math.pi, "X1 * 3.141592653589793"),
            (x1 * 2.0, "X1 * 2"),
            (x1 * 0.1, "X1 * 0.1"),
            (x1 * 1e-6, "X1 * 1e-06"),
            (x1 * 1e30, "X1 * 1e+30"),
            (x1 * -2, "X1 * (-2)"),
            (-2 * x1, "-2 * X1"),
            (x1**-2, "X1^(-2)"),
            ((-2) ** x1, "(-2)^X1"),
            (x1 + -0.0, "X1 + 0"),
        )

    def test_parentheses(self):
        x1, x2, x3 = self.x1, self.x2, self.x3
        self.assertTexts(
            ((x1 + x2) * x3, "(X1 + X2) * X3"),
            (x1 + x2 * x3, "X1 + X2 * X3"),
            (x1 - x2 - x3, "X1 - X2 - X3"),
            (x1 - (x2 - x3), "X1 - (X2 - X3)"),
            (x1 / x2 / x3, "X1 / X2 / X3"),
            (x1 / (x2 * x3), "X1 / (X2 * X3)"),
            (x1 - -x2, "X1 - (-X2)"),
            (-(x1**2), "-X1^2"),
            ((-x1) ** 2, "(-X1)^2"),
            (-(x1 + x2), "-(X1 + X2)"),
            (-(-x1), "-(-X1)"),
            ((x1 * x2) ** 2, "(X1 * X2)^2"),
            ((x1**x2) ** x3, "(X1^X2)^X3"),
            (x1**x2**x3, "X1^(X2^X3)"),
            (abs(x1 - x2) / 2, "abs(X1 - X2) / 2"),
        )

    def test_sum(self):
        x1, x2, x3 = self.x1, self.x2, self.x3
        self.assertTexts(
            (sum([x1, x2, x3]) / 3, "(X1 + X2 + X3) / 3"),
        )

    def test_reuse(self):
        # An operation doesn't change its operands
        total = self.x1 + self.x2
        mean = total / 2
        total += self.x3
        self.assertTexts(
            (mean, "(X1 + X2) / 2"),
            (total, "X1 + X2 + X3"),
        )

    def test_rename(self):
        expression = self.x1 * self.x2
        self.x1.name = "Length"
        self.assertEqual(str(expression), "Length * X2")

    def test_repr(self):
        self.assertEqual(repr(self.x1 + 1), "<Expression X1 + 1>")

    def test_types(self):
        y = sigma.OutputParameter("Y", "X1")
        for value in ("X2", None, y, [1]):
            for calculate in (operator.add, operator.truediv, operator.pow):
                with self.subTest(value=value, calculate=calculate):
                    with self.assertRaises(TypeError):
                        calculate(self.x1, value)
                    with self.assertRaises(TypeError):
                        calculate(value, self.x1 + 1)

    def test_notFinite(self):
        for value in (math.nan, math.inf, -math.inf):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    self.x1 * value

    def test_noValue(self):
        for calculate in (float, math.sqrt):
            with self.subTest(calculate=calculate):
                with self.assertRaises(TypeError):
                    calculate(self.x1 + 1)


@requires_sigma
class TestCalculatedExpression(TestCase):

    def test_operators(self):
        # Sigma applies the operators in the same order as Python, for all
        # combinations of two operators and a negative sign
        sigma.set_executable(SIGMA_EXECUTABLE)
        operators = (
            operator.add,
            operator.sub,
            operator.mul,
            operator.truediv,
            operator.pow,
        )
        signs = (operator.pos, operator.neg)

        def combinations(a, b, c):
            for first in operators:
                for second in operators:
                    for sign in signs:
                        yield lambda: second(sign(first(a, b)), c)
                        yield lambda: second(first(sign(a), b), c)
                        yield lambda: second(first(a, sign(b)), c)
                        yield lambda: first(a, sign(second(b, c)))
                        yield lambda: first(a, second(sign(b), c))
                        yield lambda: sign(first(a, second(b, c)))

        values = (3, 2, 4)
        inputs = [
            sigma.InputParameter(f"X{index}", value, 0.01)
            for index, value in enumerate(values, 1)
        ]
        project = sigma.Project()
        project.add(*inputs)
        expected = {}
        for number, expression in zip(
            combinations(*values), combinations(*inputs)
        ):
            output = sigma.OutputParameter(f"Y{len(expected)}", expression())
            expected[output] = number()
        project.add(*expected)
        project.calculate()
        self.assertEqual(len(expected), 300)
        for output, value in expected.items():
            with self.subTest(formula=str(output.formula)):
                self.assertTrue(
                    math.isclose(output.result.estimate, value, rel_tol=1e-12)
                )


if __name__ == "__main__":
    unittest.main()
