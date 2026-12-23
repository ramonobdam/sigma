# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the input parameters and distributions"""

import fractions
import math
import unittest
import uuid

import sigma_uncertainty as sigma


class TestInputParameter(unittest.TestCase):

    def test_defaults(self):
        x = sigma.InputParameter("X1")
        self.assertEqual(x.name, "X1")
        self.assertEqual(x.estimate, 0)
        self.assertEqual(x.standard_uncertainty, 1)
        self.assertEqual(x.unit, "")
        self.assertEqual(x.distribution, "normal")
        self.assertEqual(x.dof, math.inf)

    def test_arguments(self):
        x = sigma.InputParameter(
            "α_S", 11.5e-6, 1.2e-6, unit="°C⁻¹", distribution="uniform", dof=9
        )
        self.assertEqual(x.name, "α_S")
        self.assertEqual(x.estimate, 11.5e-6)
        self.assertEqual(x.standard_uncertainty, 1.2e-6)
        self.assertEqual(x.unit, "°C⁻¹")
        self.assertEqual(x.distribution, "uniform")
        self.assertEqual(x.dof, 9)

    def test_setProperties(self):
        x = sigma.InputParameter("X1")
        for name, value in (
            ("name", "X2"),
            ("estimate", 10.5),
            ("standard_uncertainty", 0.1),
            ("unit", "m"),
            ("distribution", sigma.Distribution.ARCSINE),
            ("dof", 5),
        ):
            with self.subTest(name=name):
                setattr(x, name, value)
                self.assertEqual(getattr(x, name), value)

    def test_id(self):
        x = sigma.InputParameter("X1")
        self.assertIsInstance(x.id, uuid.UUID)
        self.assertNotEqual(x.id, sigma.InputParameter("X1").id)
        with self.assertRaises(AttributeError):
            x.id = uuid.uuid4()

    def test_unknownProperty(self):
        # A typing error in a property is not ignored
        x = sigma.InputParameter("X1")
        with self.assertRaises(AttributeError):
            x.standard_uncertanty = 0.1

    def test_text(self):
        x = sigma.InputParameter("X1")
        for name in ("name", "unit", "distribution"):
            for value in (1, None, b"text"):
                with self.subTest(name=name, value=value):
                    before = getattr(x, name)
                    with self.assertRaises(TypeError) as context:
                        setattr(x, name, value)
                    self.assertIn(name, str(context.exception))
                    self.assertEqual(getattr(x, name), before)

    def test_whitespace(self):
        # Removed at the start and end, as in Sigma
        x = sigma.InputParameter(" X1\n", unit=" m ", distribution=" none ")
        self.assertEqual(x.name, "X1")
        self.assertEqual(x.unit, "m")
        self.assertEqual(x.distribution, "none")

    def test_numbers(self):
        # All numbers are converted to float, text is not
        x = sigma.InputParameter("X1")
        for name in ("estimate", "standard_uncertainty", "dof"):
            for value in (2, fractions.Fraction(5, 2)):
                with self.subTest(name=name, value=value):
                    setattr(x, name, value)
                    self.assertEqual(getattr(x, name), value)
                    self.assertIs(type(getattr(x, name)), float)
            for value in ("2", b"2", None, 1j, [2]):
                with self.subTest(name=name, value=value):
                    before = getattr(x, name)
                    with self.assertRaises(TypeError) as context:
                        setattr(x, name, value)
                    self.assertIn(name, str(context.exception))
                    self.assertEqual(getattr(x, name), before)

    def test_notValidated(self):
        # The contents are checked by Sigma, not when the object is created
        x = sigma.InputParameter("1 X", math.nan, -1, distribution="?", dof=0)
        self.assertEqual(x.name, "1 X")
        self.assertTrue(math.isnan(x.estimate))
        self.assertEqual(x.standard_uncertainty, -1)
        self.assertEqual(x.distribution, "?")
        self.assertEqual(x.dof, 0)

    def test_equality(self):
        # Two objects with the same data are not equal
        x = sigma.InputParameter("X1")
        self.assertEqual(x, x)
        self.assertNotEqual(x, sigma.InputParameter("X1"))

    def test_copy(self):
        x = sigma.InputParameter(
            "X1", 10, 0.1, unit="m", distribution="triangular", dof=5
        )
        copy = x.copy()
        self.assertIsNot(copy, x)
        self.assertNotEqual(copy.id, x.id)
        for name in (
            "name",
            "estimate",
            "standard_uncertainty",
            "unit",
            "distribution",
            "dof",
        ):
            with self.subTest(name=name):
                self.assertEqual(getattr(copy, name), getattr(x, name))

        # Changing the copy doesn't change the original
        copy.estimate = 20
        self.assertEqual(x.estimate, 10)

    def test_repr(self):
        x = sigma.InputParameter("X1", 10, 0.1, unit="m")
        self.assertEqual(
            repr(x),
            "InputParameter('X1', 10.0, 0.1, unit='m', "
            "distribution='normal', dof=inf)",
        )


class TestDistribution(unittest.TestCase):

    def test_names(self):
        # The names that Sigma uses (src/distribution.cpp)
        self.assertEqual(sigma.Distribution.NORMAL, "normal")
        self.assertEqual(sigma.Distribution.UNIFORM, "uniform")
        self.assertEqual(sigma.Distribution.TRIANGULAR, "triangular")
        self.assertEqual(sigma.Distribution.ARCSINE, "arcsine")
        self.assertEqual(sigma.Distribution.STUDENT_T, "student's t")
        self.assertEqual(sigma.Distribution.NONE, "none")


if __name__ == "__main__":
    unittest.main()
