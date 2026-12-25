# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the correlations"""

import copy
import unittest
import uuid

import sigma_uncertainty as sigma


class TestCorrelation(unittest.TestCase):

    def setUp(self):
        self.x1 = sigma.InputParameter("X1")
        self.x2 = sigma.InputParameter("X2")

    def test_arguments(self):
        r = sigma.Correlation(self.x1, self.x2, 0.5)
        self.assertIs(r.input_a, self.x1)
        self.assertIs(r.input_b, self.x2)
        self.assertEqual(r.coefficient, 0.5)
        self.assertIsInstance(r.id, uuid.UUID)

    def test_types(self):
        # Both must be input parameters, not e.g. their names
        y = sigma.OutputParameter("Y", "X1")
        for value in ("X1", y, None):
            with self.subTest(value=value):
                with self.assertRaises(TypeError):
                    sigma.Correlation(value, self.x2, 0.5)
                with self.assertRaises(TypeError):
                    sigma.Correlation(self.x1, value, 0.5)

    def test_coefficient(self):
        r = sigma.Correlation(self.x1, self.x2, 0.5)
        r.coefficient = -1
        self.assertEqual(r.coefficient, -1)
        self.assertIs(type(r.coefficient), float)
        with self.assertRaises(TypeError):
            r.coefficient = "0.5"
        self.assertEqual(r.coefficient, -1)

    def test_readOnly(self):
        r = sigma.Correlation(self.x1, self.x2, 0.5)
        for name in ("id", "input_a", "input_b"):
            with self.subTest(name=name):
                with self.assertRaises(AttributeError):
                    setattr(r, name, getattr(r, name))

    def test_copy(self):
        r = sigma.Correlation(self.x1, self.x2, 0.5)
        with self.assertRaises(TypeError) as context:
            copy.copy(r)
        self.assertIn("new Correlation", str(context.exception))

    def test_rename(self):
        # The correlation refers to the object, not to its name
        r = sigma.Correlation(self.x1, self.x2, 0.5)
        self.x1.name = "Length"
        self.assertEqual(r.input_a.name, "Length")
        self.assertEqual(repr(r), "Correlation('Length', 'X2', 0.5)")


if __name__ == "__main__":
    unittest.main()
