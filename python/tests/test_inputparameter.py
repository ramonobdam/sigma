# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the input parameters and distributions"""

import copy
import fractions
import math
import unittest
import uuid
import warnings

import sigma_uncertainty as sigma

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma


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

    def test_copyModule(self):
        # copy.copy() gives the same as copy(): a new object without a project
        x = sigma.InputParameter("X1", 10, 0.1)
        sigma.Project().add(x)
        other = copy.copy(x)
        self.assertEqual(repr(other), repr(x))
        self.assertNotEqual(other.id, x.id)
        project = sigma.Project()
        project.add(other)
        self.assertIn(other, project.inputs)

    def test_repr(self):
        x = sigma.InputParameter("X1", 10, 0.1, unit="m")
        self.assertEqual(
            repr(x),
            "InputParameter('X1', 10.0, 0.1, unit='m', "
            "distribution='normal', dof=inf)",
        )


class TestCalculatedParameter(TestCase):
    # The class methods that calculate the values. The calculations are tested
    # in test_calculations.py.

    def assertProperties(self, parameter, **properties):
        self.assertIsInstance(parameter, sigma.InputParameter)
        for name, value in properties.items():
            with self.subTest(name=name):
                if isinstance(value, float):
                    self.assertAlmostEqual(
                        getattr(parameter, name), value, delta=1e-12
                    )
                else:
                    self.assertEqual(getattr(parameter, name), value)

    def test_fromReadings(self):
        readings = [10.1, 9.9, 10.0, 10.2, 9.8]
        self.assertProperties(
            sigma.InputParameter.from_readings("X1", readings, unit="m"),
            name="X1",
            estimate=10.0,
            standard_uncertainty=math.sqrt(0.025 / 5),
            unit="m",
            distribution="student's t",
            dof=4,
        )
        self.assertProperties(
            sigma.InputParameter.from_readings(
                "X1", readings, distribution="normal"
            ),
            distribution="normal",
            dof=4,
        )

    def test_fromReadings_fewReadings(self):
        # The warning points to the line that calls from_readings()
        for readings in ([1, 2], [1, 2, 3]):
            with self.subTest(readings=readings):
                with self.assertWarns(sigma.SigmaWarning) as context:
                    x = sigma.InputParameter.from_readings("X1", readings)
                self.assertIn("'X1'", str(context.warning))
                self.assertEqual(context.filename, __file__)
                self.assertEqual(x.dof, len(readings) - 1)

        # Not with enough readings or another distribution
        with warnings.catch_warnings():
            warnings.simplefilter("error")
            sigma.InputParameter.from_readings("X1", [1, 2, 3, 4])
            sigma.InputParameter.from_readings(
                "X1", [1, 2], distribution="normal"
            )

    def test_fromHalfWidth(self):
        self.assertProperties(
            sigma.InputParameter.from_half_width(
                "X2", 5, 0.5, distribution="uniform", unit="m"
            ),
            name="X2",
            estimate=5,
            standard_uncertainty=0.5 / math.sqrt(3),
            unit="m",
            distribution="uniform",
            dof=math.inf,
        )
        self.assertProperties(
            sigma.InputParameter.from_half_width(
                "X2", 5, 0.5, distribution=" arcsine ", dof=9
            ),
            distribution="arcsine",
            dof=9,
        )

    def test_fromLimits(self):
        self.assertProperties(
            sigma.InputParameter.from_limits(
                "X3", 4.5, 5.5, distribution="triangular", unit="m", dof=9
            ),
            name="X3",
            estimate=5,
            standard_uncertainty=0.5 / math.sqrt(6),
            unit="m",
            distribution="triangular",
            dof=9,
        )

    def test_distributionRequired(self):
        with self.assertRaises(TypeError):
            sigma.InputParameter.from_half_width("X1", 5, 0.5)
        with self.assertRaises(TypeError):
            sigma.InputParameter.from_limits("X1", 4.5, 5.5)

    def test_fromExpandedUncertainty(self):
        self.assertProperties(
            sigma.InputParameter.from_expanded_uncertainty(
                "X4", 10, 0.075, coverage_factor=3, unit="mm"
            ),
            name="X4",
            estimate=10,
            standard_uncertainty=0.025,
            unit="mm",
            distribution="normal",
            dof=math.inf,
        )
        self.assertProperties(
            sigma.InputParameter.from_expanded_uncertainty(
                "X4",
                10,
                0.1,
                coverage_factor=2,
                distribution="student's t",
                dof=9,
            ),
            distribution="student's t",
            dof=9,
        )
        self.assertProperties(
            sigma.InputParameter.from_expanded_uncertainty(
                "X5", 10, 0.05, confidence=0.95
            ),
            standard_uncertainty=0.05 / 1.959963984540054,
            distribution="normal",
            dof=math.inf,
        )

    def test_fromExpandedUncertainty_confidence(self):
        # Only for the normal distribution with infinite degrees of freedom
        for arguments in ({"distribution": "uniform"}, {"dof": 9}):
            with self.subTest(arguments=arguments):
                with self.assertRaises(ValueError) as context:
                    sigma.InputParameter.from_expanded_uncertainty(
                        "X1", 10, 0.05, confidence=0.95, **arguments
                    )
                self.assertIn("coverage_factor", str(context.exception))

    @requires_sigma
    def test_validate(self):
        # Sigma accepts the values
        sigma.set_executable(SIGMA_EXECUTABLE)
        project = sigma.Project()
        project.add(
            sigma.InputParameter.from_readings("X1", [1.1, 1.2, 1.2, 1.3]),
            sigma.InputParameter.from_half_width(
                "X2", 5, 0.5, distribution="uniform"
            ),
            sigma.InputParameter.from_limits(
                "X3", 4.5, 5.6, distribution="arcsine"
            ),
            sigma.InputParameter.from_expanded_uncertainty(
                "X4", 10, 0.05, confidence=0.95
            ),
        )
        project.validate()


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
