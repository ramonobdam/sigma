# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the project"""

import copy
import csv
import json
import math
import os
import pathlib
import unicodedata
import unittest
import warnings
from unittest import mock

import sigma_uncertainty as sigma

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma

DEMO_PROJECTS = pathlib.Path(__file__).parents[2] / "demo_projects"


class ProjectTestCase(TestCase):
    # A project and objects that are not added yet

    def setUp(self):
        super().setUp()
        self.x1 = sigma.InputParameter("X1", 10, 0.1)
        self.x2 = sigma.InputParameter("X2", 5, 0.2)
        self.r = sigma.Correlation(self.x1, self.x2, 0.5)
        self.y = sigma.OutputParameter("Y", "X1 + X2")
        self.project = sigma.Project()

    def assertContents(self, inputs=(), correlations=(), outputs=()):
        # The objects are compared by identity
        self.assertEqual(self.project.inputs, tuple(inputs))
        self.assertEqual(self.project.correlations, tuple(correlations))
        self.assertEqual(self.project.outputs, tuple(outputs))


class TestAdd(ProjectTestCase):

    def test_empty(self):
        self.assertContents()
        self.project.add()
        self.assertContents()

    def test_order(self):
        # In any order, also a correlation before its input parameters. Each
        # type keeps its order.
        self.project.add(self.r, self.y, self.x2, self.x1)
        self.assertContents([self.x2, self.x1], [self.r], [self.y])
        x3 = sigma.InputParameter("X3")
        self.project.add(x3)
        self.assertContents([self.x2, self.x1, x3], [self.r], [self.y])

    def test_type(self):
        for value in ("X1", None, [self.x1], sigma.Project()):
            with self.subTest(type=type(value).__name__):
                with self.assertRaises(TypeError):
                    self.project.add(self.x1, value)
                self.assertContents()

    def test_alreadyAdded(self):
        self.project.add(self.x1)
        with self.assertRaises(ValueError):
            self.project.add(self.x2, self.x1)
        self.assertContents([self.x1])

    def test_twice(self):
        with self.assertRaises(ValueError):
            self.project.add(self.x1, self.x1)
        self.assertContents()

    def test_otherProject(self):
        other = sigma.Project()
        other.add(self.x1)
        with self.assertRaises(ValueError) as context:
            self.project.add(self.x2, self.x1)
        self.assertIn("another project", str(context.exception))
        self.assertContents()

        # A copy can be added
        copy = self.x1.copy()
        self.project.add(copy)
        self.assertContents([copy])

    def test_correlation(self):
        # One input parameter is in the project, the other in the same call
        self.project.add(self.x1)
        self.project.add(self.r, self.x2)
        self.assertContents([self.x1, self.x2], [self.r])

    def test_correlation_missing(self):
        # Both input parameters are checked
        for added, missing in ((self.x1, "X2"), (self.x2, "X1")):
            with self.subTest(missing=missing):
                with self.assertRaises(ValueError) as context:
                    self.project.add(added, self.r)
                self.assertIn(repr(missing), str(context.exception))
                self.assertContents()

    def test_correlation_otherProject(self):
        sigma.Project().add(self.x1)
        with self.assertRaises(ValueError):
            self.project.add(self.x2, self.r)
        self.assertContents()

    def test_notValidated(self):
        # Sigma checks e.g. duplicate names, later
        duplicate = self.x1.copy()
        self.project.add(self.x1, duplicate)
        self.assertContents([self.x1, duplicate])


class TestRemove(ProjectTestCase):

    def setUp(self):
        super().setUp()
        self.x3 = sigma.InputParameter("X3")
        self.r23 = sigma.Correlation(self.x2, self.x3, 0.1)
        self.project.add(
            self.x1, self.x2, self.x3, self.r, self.r23, self.y
        )

    def assertUnchanged(self):
        self.assertContents(
            [self.x1, self.x2, self.x3], [self.r, self.r23], [self.y]
        )

    def test_correlations(self):
        # Only the correlations of the input parameter are removed. The
        # formula of the output parameter doesn't change.
        self.project.remove(self.x1)
        self.assertContents([self.x2, self.x3], [self.r23], [self.y])
        self.assertEqual(self.y.formula, "X1 + X2")

    def test_inputB(self):
        self.project.remove(self.x3)
        self.assertContents([self.x1, self.x2], [self.r], [self.y])

    def test_several(self):
        # A correlation that is given as well is removed once
        self.project.remove(self.r, self.x1, self.x2, self.y)
        self.assertContents([self.x3])

    def test_addAgain(self):
        # The objects no longer belong to the project, including the
        # correlation that was removed with its input parameter
        self.project.remove(self.x1)
        other = sigma.Project()
        other.add(self.x1)
        self.assertIs(other.inputs[0], self.x1)
        self.project.remove(self.x2)
        self.project.add(self.x2, self.r23)
        self.assertContents([self.x3, self.x2], [self.r23], [self.y])

    def test_type(self):
        for value in ("X1", None):
            with self.subTest(value=value):
                with self.assertRaises(TypeError):
                    self.project.remove(self.x1, value)
                self.assertUnchanged()

    def test_notInProject(self):
        other = self.x1.copy()
        with self.assertRaises(ValueError):
            self.project.remove(self.x1, other)
        self.assertUnchanged()
        sigma.Project().add(other)
        with self.assertRaises(ValueError):
            self.project.remove(self.x1, other)
        self.assertUnchanged()

    def test_twice(self):
        with self.assertRaises(ValueError):
            self.project.remove(self.x1, self.x1)
        self.assertUnchanged()


class TestObjects(ProjectTestCase):

    def setUp(self):
        super().setUp()
        self.project.add(self.x1, self.x2, self.r, self.y)

    def test_name(self):
        self.assertIs(self.project.inputs["X1"], self.x1)
        self.assertIs(self.project.inputs["x2"], self.x2)
        self.assertIs(self.project.outputs["y"], self.y)

        # Input and output parameters are separate
        for objects, name in (
            (self.project.inputs, "Y"),
            (self.project.outputs, "X1"),
        ):
            with self.subTest(name=name):
                with self.assertRaises(KeyError):
                    objects[name]

    def test_name_nonAscii(self):
        theta = sigma.InputParameter("Θ")
        self.project.add(theta)
        self.assertIs(self.project.inputs["θ"], theta)

    def test_rename(self):
        self.x1.name = "Length"
        self.assertIs(self.project.inputs["length"], self.x1)
        with self.assertRaises(KeyError):
            self.project.inputs["X1"]

    def test_index(self):
        self.assertIs(self.project.inputs[0], self.x1)
        self.assertIs(self.project.inputs[-1], self.x2)
        self.assertEqual(self.project.inputs[1:], (self.x2,))
        self.assertIs(self.project.correlations[0], self.r)
        with self.assertRaises(IndexError):
            self.project.inputs[2]

    def test_contains(self):
        self.assertIn(self.x1, self.project.inputs)
        self.assertIn("x1", self.project.inputs)
        self.assertNotIn(self.x1.copy(), self.project.inputs)
        self.assertNotIn("X3", self.project.inputs)

    def test_removeInLoop(self):
        # The objects are the ones at the start of the loop
        for parameter in self.project.inputs:
            self.project.remove(parameter)
        self.assertContents(outputs=[self.y])

    def test_change(self):
        # The project uses the object itself
        self.x1.standard_uncertainty = 0.2
        self.assertEqual(self.project.inputs["X1"].standard_uncertainty, 0.2)

    def test_readOnly(self):
        for name in ("inputs", "correlations", "outputs"):
            with self.subTest(name=name):
                with self.assertRaises(AttributeError):
                    setattr(self.project, name, ())


class TestCopy(ProjectTestCase):

    def setUp(self):
        super().setUp()
        self.y.formula = self.x1 + 2 * self.x2
        self.project.add(self.x1, self.x2, self.r, self.y)
        self.project.settings.mc_digits = 1

    def test_copy(self):
        for function in (sigma.Project.copy, copy.copy, copy.deepcopy):
            with self.subTest(function=function):
                other = function(self.project)
                self.assertIsInstance(other, sigma.Project)
                for name in ("inputs", "correlations", "outputs"):
                    items = getattr(self.project, name)
                    copies = getattr(other, name)
                    self.assertEqual(
                        [repr(item) for item in copies],
                        [repr(item) for item in items],
                    )
                    self.assertEqual(
                        [item.id for item in copies],
                        [item.id for item in items],
                    )
                    self.assertFalse(set(copies) & set(items))
                self.assertEqual(other.settings.mc_digits, 1)

    def test_independent(self):
        # The correlation and expression refer to the copied input parameters
        other = self.project.copy()
        x1 = other.inputs["X1"]
        self.assertIs(other.correlations[0].input_a, x1)
        x1.name = "Length"
        self.assertEqual(str(other.outputs[0].formula), "Length + 2 * X2")
        other.settings.mc_digits = 3
        other.add(sigma.InputParameter("X3"))
        other.remove(x1)
        self.assertEqual(self.x1.name, "X1")
        self.assertEqual(str(self.y.formula), "X1 + 2 * X2")
        self.assertEqual(self.project.settings.mc_digits, 1)
        self.assertContents([self.x1, self.x2], [self.r], [self.y])

    def test_foreignInput(self):
        # An input parameter of another project is not copied
        x3 = sigma.InputParameter("X3")
        sigma.Project().add(x3)
        self.y.formula = self.x1 + x3
        other = self.project.copy()
        self.assertEqual(other.outputs[0]._foreign_inputs(), (x3,))


class TestSettings(unittest.TestCase):

    def test_default(self):
        # Each project has its own settings
        project = sigma.Project()
        project.settings.mc_digits = 1
        self.assertEqual(sigma.Project().settings.mc_digits, 2)

    def test_settings(self):
        settings = sigma.Settings(mc_digits=1)
        self.assertIs(sigma.Project(settings).settings, settings)
        self.assertIs(sigma.Project(settings=settings).settings, settings)
        project = sigma.Project()
        project.settings = settings
        self.assertIs(project.settings, settings)

    def test_type(self):
        with self.assertRaises(TypeError):
            sigma.Project({"mc_digits": 1})
        project = sigma.Project()
        with self.assertRaises(TypeError):
            project.settings = None


class SigmaTestCase(ProjectTestCase):
    # A project with its objects, for the tests that run Sigma

    def setUp(self):
        super().setUp()
        sigma.set_executable(SIGMA_EXECUTABLE)
        self.project.add(self.x1, self.x2, self.r, self.y)


@requires_sigma
class TestValidate(SigmaTestCase):

    def assertInvalid(self, *objects):
        with self.assertRaises(sigma.ValidationError) as context:
            self.project.validate()
        self.assertEqual(context.exception.objects, objects)
        return context.exception

    def test_valid(self):
        self.assertIsNone(self.project.validate())
        self.assertIsNone(sigma.Project().validate())

    def test_allDistributions(self):
        for name in (
            "NORMAL",
            "UNIFORM",
            "TRIANGULAR",
            "ARCSINE",
            "STUDENT_T",
            "NONE",
        ):
            self.project.add(
                sigma.InputParameter(
                    f"X_{name}",
                    distribution=getattr(sigma.Distribution, name),
                )
            )
        self.project.validate()

    def test_precision(self):
        # The values are not rounded
        self.x1.estimate = 0.1 + 0.2
        self.x1.standard_uncertainty = 5e-324
        self.x2.estimate = -1.7976931348623157e308
        self.x2.dof = 1_000_000
        self.r.coefficient = 1 / 3
        self.project.validate()

    def test_text(self):
        # Special characters in the texts
        self.x1.unit = "°C⁻¹ \"\\\n\u2028 😀"
        self.y.formula = "X1 +\n X2"
        self.project.validate()

    def test_skippedInput(self):
        # Its correlation is then skipped as well
        for name in ("1 X", "sin", "", "X2"):
            with self.subTest(name=name):
                self.x1.name = name
                invalid = self.x2 if name == "X2" else self.x1
                error = self.assertInvalid(invalid, self.r)
                self.assertTrue(error.messages)
                for message in error.messages:
                    self.assertIn(message, str(error))
                # The objects don't change
                self.assertEqual(self.x1.name, name)

    def test_skippedCorrelation(self):
        self.r.coefficient = 1.1
        self.assertInvalid(self.r)
        self.r.coefficient = 1
        self.project.validate()
        duplicate = sigma.Correlation(self.x2, self.x1, 0.5)
        self.project.add(duplicate)
        self.assertInvalid(duplicate)
        self.project.remove(duplicate)
        same = sigma.Correlation(self.x1, self.x1, 0.5)
        self.project.add(same)
        self.assertInvalid(same)

    def test_skippedOutput(self):
        duplicate = self.y.copy()
        duplicate.name = "y"
        self.project.add(duplicate)
        self.assertInvalid(duplicate)

    def test_corrected(self):
        for item, name, value in (
            (self.x1, "standard_uncertainty", -0.1),
            (self.x1, "distribution", "Uniform"),
            (self.x1, "dof", 0),
            (self.x1, "dof", 1_000_001),
            (self.x1, "dof", 1e300),
            (self.y, "confidence", 1),
            (self.y, "confidence", -0.1),
        ):
            with self.subTest(name=name, value=value):
                before = getattr(item, name)
                setattr(item, name, value)
                error = self.assertInvalid(item)
                self.assertIn(name, str(error))
                self.assertEqual(getattr(item, name), value)
                setattr(item, name, before)

    def test_notFinite(self):
        self.x1.estimate = math.nan
        self.assertInvalid(self.x1)

    def test_invalidFormula(self):
        # Not a validation error: Sigma can load and save it
        for formula in ("", "X1 +", "X3"):
            with self.subTest(formula=formula):
                self.y.formula = formula
                self.project.validate()

    def test_settings(self):
        for name, value in (
            ("mc_digits", 4),
            ("mc_batch_size", 99),
            ("mc_max_batches", 100_001),
        ):
            with self.subTest(name=name):
                self.project.settings = sigma.Settings(**{name: value})
                error = self.assertInvalid()
                self.assertEqual(error.exit_code, 1)
                self.assertIn(str(value), str(error))


@requires_sigma
class TestCalculate(SigmaTestCase):

    def setUp(self):
        super().setUp()
        self.z = sigma.OutputParameter("Z", "X1 - X2")
        self.project.add(self.z)

    def assertOutdated(self, *outputs):
        for output in outputs:
            self.assertFalse(output.has_result)
            with self.assertRaises(sigma.ResultsNotAvailableError):
                output.result

    def test_project(self):
        self.assertOutdated(self.y, self.z)
        self.assertIsNone(self.project.calculate())
        self.assertTrue(self.y.has_result)
        self.assertEqual(self.y.result.estimate, 15)
        self.assertEqual(self.z.result.estimate, 5)

    def test_output(self):
        # Returns its own result, and also calculates the others
        result = self.y.calculate()
        self.assertEqual(result.estimate, 15)
        self.assertIs(self.y.result, result)
        self.assertEqual(self.z.result.estimate, 5)

    def test_empty(self):
        sigma.Project().calculate()

    def test_invalidFormula(self):
        # The error contains all invalid formulas, and the results of the
        # valid ones are available
        invalid = sigma.OutputParameter("Y2", "X9")
        self.project.add(invalid)
        self.z.formula = ""
        with self.assertRaises(sigma.FormulaError) as context:
            self.project.calculate()
        self.assertEqual(set(context.exception.errors), {self.z, invalid})
        self.assertIn("X9", context.exception.errors[invalid])
        self.assertEqual(self.y.result.estimate, 15)
        self.assertOutdated(self.z, invalid)

    def test_invalidFormula_output(self):
        # Only the formula of the output parameter itself raises an error
        self.z.formula = "X9"
        self.assertEqual(self.y.calculate().estimate, 15)
        with self.assertRaises(sigma.FormulaError) as context:
            self.z.calculate()
        self.assertEqual(set(context.exception.errors), {self.z})
        self.assertTrue(self.y.has_result)

    def test_invalidData(self):
        self.x1.standard_uncertainty = -1
        with self.assertRaises(sigma.ValidationError):
            self.y.calculate()
        self.assertOutdated(self.y, self.z)

    def test_outdated(self):
        # Each change of the data that affects Y: only its results are
        # outdated when Z doesn't use the data
        self.z.formula = "X2"
        for item, name, value, both in (
            (self.x1, "name", "X3", False),
            (self.x1, "estimate", 11, False),
            (self.x1, "standard_uncertainty", 0.3, False),
            (self.x1, "distribution", "uniform", False),
            (self.x1, "dof", 5, False),
            (self.x2, "estimate", 11, True),
            (self.r, "coefficient", 0.1, False),
            (self.y, "formula", "X1", False),
            (self.y, "confidence", 0.9, False),
            (self.project.settings, "truncate_dof", False, True),
            (
                self.project,
                "settings",
                sigma.Settings(truncate_dof=False),
                True,
            ),
        ):
            with self.subTest(item=item, name=name):
                self.project.calculate()
                before = getattr(item, name)
                setattr(item, name, value)
                self.assertOutdated(self.y)
                self.assertEqual(self.z.has_result, not both)

                # The data is the same as when the results were calculated
                setattr(item, name, before)
                self.assertTrue(self.y.has_result)
                self.assertTrue(self.z.has_result)

    def test_notOutdated(self):
        # These have no effect on the GUM results
        self.project.calculate()
        self.x1.unit = "m"
        self.y.unit = "m"
        self.y.name = "Y2"
        self.project.settings.mc_digits = 1
        self.project.settings.mc_batch_size = 1000
        self.project.settings.mc_max_batches = 100
        self.assertTrue(self.y.has_result)

        # Another input parameter, correlation and output parameter
        x3 = sigma.InputParameter("X3")
        r3 = sigma.Correlation(self.x1, x3, 0.5)
        output = sigma.OutputParameter("Y3", "X3")
        self.project.add(x3, r3, output)
        x3.estimate = 2
        self.assertTrue(self.y.has_result)
        self.assertFalse(output.has_result)
        self.project.remove(x3, output)
        self.assertTrue(self.y.has_result)

    def test_outdated_withoutEffect(self):
        # Input parameters in the formula that don't contribute to the
        # uncertainty can still affect the estimate
        for formula, changes in (
            ("X1 + X2", {"distribution": "none"}),
            ("X1 + X2", {"standard_uncertainty": 0}),
            ("X2 + 0 * X1", {}),
            ("if( X2 > 0, X2, X1 )", {}),
        ):
            with self.subTest(formula=formula, changes=changes):
                self.x1.distribution = "normal"
                self.x1.standard_uncertainty = 0.1
                for name, value in changes.items():
                    setattr(self.x1, name, value)
                self.y.formula = formula
                self.y.calculate()
                self.x1.estimate += 1
                self.assertOutdated(self.y)

    def test_removeAndAdd(self):
        # The order of the objects has no effect
        self.project.calculate()
        self.project.remove(self.r)
        self.assertOutdated(self.y)
        self.project.remove(self.x1)
        self.assertOutdated(self.y)
        self.project.add(self.x1, sigma.Correlation(self.x2, self.x1, 0.5))
        self.assertTrue(self.y.has_result)

    def test_removedOutput(self):
        # A removed output parameter loses its results
        self.project.calculate()
        self.project.remove(self.y)
        self.assertOutdated(self.y)
        self.project.add(self.y)
        self.assertOutdated(self.y)

    def test_resultDoesNotChange(self):
        # A stored result remains readable after a change
        result = self.y.calculate()
        self.x1.estimate = 20
        self.x1.name = "Length"
        self.y.formula = "Length + X2"
        self.assertEqual(self.y.calculate().estimate, 25)
        self.assertEqual(result.estimate, 15)
        self.assertEqual(result.budget[0].name, "X1")

    def test_copy(self):
        self.project.calculate()
        self.assertOutdated(self.y.copy())


@requires_sigma
class TestMonteCarlo(SigmaTestCase):

    def setUp(self):
        super().setUp()
        # The simulations of Y and Z converge after 100,000 evaluations
        self.project.settings = sigma.Settings(
            mc_digits=1, mc_batch_size=10_000, mc_max_batches=100
        )
        self.z = sigma.OutputParameter("Z", "X2")
        self.project.add(self.z)

    def add_failing(self):
        # Adds an output parameter with a valid formula, but the square root
        # of about half of the samples is undefined
        output = sigma.OutputParameter("Root", "sqrt( X3 )")
        self.project.add(sigma.InputParameter("X3", 1, 5), output)
        return output

    def assertNoResults(self, *outputs):
        for output in outputs:
            self.assertFalse(output.has_monte_carlo)
            with self.assertRaises(sigma.ResultsNotAvailableError):
                output.monte_carlo

    def test_project(self):
        self.assertNoResults(self.y, self.z)
        self.assertIsNone(self.project.run_monte_carlo())
        self.assertAlmostEqual(self.y.monte_carlo.estimate, 15, delta=0.1)
        self.assertAlmostEqual(self.z.monte_carlo.estimate, 5, delta=0.1)

        # The GUM results are also calculated
        self.assertEqual(self.y.result.estimate, 15)

    def test_output(self):
        # Only the simulation of this output parameter
        result = self.y.run_monte_carlo()
        self.assertIs(self.y.monte_carlo, result)
        self.assertNoResults(self.z)
        self.assertTrue(self.y.has_result)
        self.assertTrue(self.z.has_result)

        # The results of the other one are kept
        self.z.run_monte_carlo()
        self.assertIs(self.y.monte_carlo, result)

    def test_output_name(self):
        for name in ("α_S", "y1"):
            with self.subTest(name=name):
                self.y.name = name
                result = self.y.run_monte_carlo()
                self.assertAlmostEqual(result.estimate, 15, delta=0.1)

    def test_empty(self):
        sigma.Project().run_monte_carlo()

    def test_correlation(self):
        # The variance is 0.1^2 + 0.2^2 + 2 * 0.5 * 0.1 * 0.2
        result = self.y.run_monte_carlo(digits=2)
        self.assertAlmostEqual(
            result.standard_uncertainty, math.sqrt(0.07), delta=0.01
        )

    def test_settings(self):
        # The arguments replace the settings, which don't change
        for run in (
            self.y.run_monte_carlo,
            self.project.run_monte_carlo,
        ):
            with self.subTest(run=run):
                run()
                before = self.y.monte_carlo
                run(digits=2, batch_size=20_000, max_batches=1_000)
                self.assertNotEqual(self.y.monte_carlo, before)
                self.assertLess(
                    self.y.monte_carlo.numerical_tolerance,
                    before.numerical_tolerance,
                )
                self.assertEqual(self.project.settings.mc_digits, 1)
                self.assertEqual(self.project.settings.mc_batch_size, 10_000)
                self.assertEqual(self.project.settings.mc_max_batches, 100)

    def test_settings_invalid(self):
        for run in (
            self.y.run_monte_carlo,
            self.project.run_monte_carlo,
        ):
            with self.subTest(run=run):
                with self.assertRaises(sigma.ValidationError):
                    run(digits=4)
                with self.assertRaises(TypeError):
                    run(batch_size="1000")
                with self.assertRaises(TypeError):
                    run(1)  # Only by name

    def test_failed(self):
        # The other simulations still run
        root = self.add_failing()
        with self.assertRaises(sigma.SimulationError) as context:
            self.project.run_monte_carlo()
        error = context.exception
        self.assertEqual(set(error.errors), {root})
        self.assertIn("X3", error.errors[root])
        self.assertEqual(error.convergence_factors, {})
        self.assertIn("'Root'", str(error))
        self.assertEqual(error.exit_code, 4)
        self.assertNoResults(root)
        self.assertTrue(root.has_result)
        self.assertTrue(self.y.has_monte_carlo)
        self.assertTrue(self.z.has_monte_carlo)

        with self.assertRaises(sigma.SimulationError) as context:
            root.run_monte_carlo()
        self.assertEqual(set(context.exception.errors), {root})

    def test_notConverged(self):
        # The message has the number of evaluations and the convergence factor,
        # and the earlier results are removed, as in Sigma
        self.y.run_monte_carlo()
        with self.assertRaises(sigma.SimulationError) as context:
            self.y.run_monte_carlo(digits=3, batch_size=100, max_batches=10)
        error = context.exception
        self.assertEqual(set(error.convergence_factors), {self.y})
        factor = error.convergence_factors[self.y]
        self.assertGreater(factor, 0)
        self.assertLess(factor, 1)
        message = error.errors[self.y]
        self.assertRegex(message, "Not converged after [0-9,]+")
        self.assertIn(f"convergence factor: {factor:#.2g}", message)
        self.assertNoResults(self.y)

    def test_failed_afterSomeBatches(self):
        # Sigma reports the convergence that was reached before the failure,
        # which has no meaning: more batches don't help
        self.x1.estimate = 4.5
        self.x1.standard_uncertainty = 1
        self.x1.distribution = "normal"
        self.y.formula = "sqrt( X1 )"
        with self.assertRaises(sigma.SimulationError) as context:
            self.y.run_monte_carlo(digits=3)
        error = context.exception
        self.assertIn("X1", error.errors[self.y])
        self.assertEqual(error.convergence_factors, {})

    def test_invalidFormula(self):
        # The error contains the invalid formulas and the failed simulations,
        # and the other results are available
        root = self.add_failing()
        self.z.formula = "X9"
        with self.assertRaises(sigma.FormulaError) as context:
            self.project.run_monte_carlo()
        errors = context.exception.errors
        self.assertEqual(set(errors), {self.z, root})
        self.assertIn("X9", errors[self.z])
        self.assertTrue(self.y.has_monte_carlo)
        self.assertNoResults(self.z, root)

    def test_invalidFormula_output(self):
        # Only its own formula raises an error, before the simulation starts
        self.z.formula = "X9"
        self.y.run_monte_carlo()
        with mock.patch.object(self.project, "_run_monte_carlo") as run:
            with self.assertRaises(sigma.FormulaError) as context:
                self.z.run_monte_carlo()
        run.assert_not_called()
        self.assertEqual(set(context.exception.errors), {self.z})

    def test_invalidData(self):
        # Reported before a simulation starts
        self.x1.standard_uncertainty = -1
        with mock.patch.object(self.project, "_run_monte_carlo") as run:
            with self.assertRaises(sigma.ValidationError):
                self.y.run_monte_carlo()
            with self.assertRaises(sigma.ValidationError):
                self.project.run_monte_carlo()
        run.assert_not_called()

    def test_timeout(self):
        # The earlier results are kept, also those of the GUM
        self.project.run_monte_carlo(timeout=60)
        before = self.y.monte_carlo
        for run in (
            self.y.run_monte_carlo,
            self.project.run_monte_carlo,
        ):
            with self.subTest(run=run):
                with self.assertRaises(TimeoutError):
                    # Too short for the first start of Sigma
                    run(timeout=0.001)
                self.assertIs(self.y.monte_carlo, before)
                self.assertTrue(self.y.has_result)
                with self.assertRaises(ValueError):
                    run(timeout=0)

    def test_outdated(self):
        # Only the results that are affected by the change
        self.project.run_monte_carlo()
        for item, name, value, z_outdated in (
            (self.x1, "estimate", 11, False),
            (self.x1, "distribution", "uniform", False),
            (self.x2, "standard_uncertainty", 0.3, True),
            (self.r, "coefficient", 0.1, False),
            (self.y, "formula", "X1", False),
            (self.y, "confidence", 0.9, False),
        ):
            with self.subTest(item=item, name=name):
                before = getattr(item, name)
                setattr(item, name, value)
                self.assertNoResults(self.y)
                self.assertEqual(self.z.has_monte_carlo, not z_outdated)
                setattr(item, name, before)
                self.assertTrue(self.y.has_monte_carlo)

    def test_notOutdated(self):
        # A simulation doesn't use truncate_dof, unlike the GUM results
        self.project.run_monte_carlo()
        self.y.name = "Y2"
        self.y.unit = "m"
        self.project.settings = sigma.Settings(truncate_dof=False)
        self.project.calculate()
        self.assertTrue(self.y.has_monte_carlo)

    def test_removedOutput(self):
        result = self.y.run_monte_carlo()
        self.assertNoResults(self.y.copy())
        self.project.remove(self.y)
        self.assertNoResults(self.y)
        self.project.add(self.y)
        self.assertNoResults(self.y)

        # A stored result remains readable
        self.assertAlmostEqual(result.estimate, 15, delta=0.1)

    def test_json(self):
        # The results are restored, with the same values
        self.y.run_monte_carlo()
        other = sigma.Project.from_json(self.project.to_json())
        y, z = other.outputs
        self.assertEqual(y.monte_carlo, self.y.monte_carlo)
        self.assertNoResults(z)
        self.assertEqual(y.result, self.y.result)
        self.assertEqual(
            json.loads(other.to_json()), json.loads(self.project.to_json())
        )

        # And outdated by the same changes
        other.inputs["X1"].unit = "m"
        self.assertTrue(y.has_monte_carlo)
        other.inputs["X1"].estimate = 11
        self.assertNoResults(y)

    def test_json_outdated(self):
        # Outdated results are not included. The status is that of Sigma before
        # a simulation, also when there were no results at all.
        def monte_carlo(text):
            return json.loads(text)["outputParameters"][0]["monteCarlo"]

        with warnings.catch_warnings():
            warnings.simplefilter("error")
            before = monte_carlo(self.project.to_json())
            self.assertFalse(before["valid"])
            self.assertIn("Click 'Start'", before["status"])
            self.y.run_monte_carlo()
            self.assertTrue(monte_carlo(self.project.to_json())["valid"])
        self.x1.estimate = 11
        with self.assertWarns(sigma.SigmaWarning) as context:
            text = self.project.to_json()
        self.assertEqual(monte_carlo(text), before)
        self.assertIn("'Y'", str(context.warning))
        self.assertEqual(context.filename, __file__)

    def test_json_invalidFormula(self):
        # Results that don't belong to the formula are not restored
        self.y.run_monte_carlo()
        data = json.loads(self.project.to_json())
        data["outputParameters"][0]["formula"] = "X9"
        project = sigma.Project.from_json(json.dumps(data))
        self.assertNoResults(project.outputs["Y"])

    def test_json_duplicateId(self):
        # X2 gets a new id, which the results do not depend on
        self.y.run_monte_carlo()
        data = json.loads(self.project.to_json())
        data["correlations"] = []
        first, second = data["inputParameters"]
        second["Id"] = first["Id"]
        with self.assertWarns(sigma.SigmaWarning):
            project = sigma.Project.from_json(json.dumps(data))
        self.assertTrue(project.outputs["Y"].has_monte_carlo)


@requires_sigma
class TestJson(SigmaTestCase):

    def test_toJson(self):
        data = json.loads(self.project.to_json())
        self.assertEqual(data["Sigma version"], sigma.sigma_version())
        self.assertEqual(data["inputParameters"][0]["name"], "X1")
        self.assertEqual(data["outputParameters"][0]["formula"], "X1 + X2")

    def test_toJson_invalid(self):
        self.x1.standard_uncertainty = -1
        with self.assertRaises(sigma.ValidationError):
            self.project.to_json()

    def test_roundTrip(self):
        settings = sigma.Settings(mc_digits=1)
        text = self.project.to_json()
        project = sigma.Project.from_json(text, settings)
        self.assertEqual(project.to_json(), text)
        self.assertIs(project.settings, settings)
        self.assertEqual(project.inputs["X1"].id, self.x1.id)
        self.assertIs(
            project.correlations[0].input_a, project.inputs["X1"]
        )

    def test_minimal(self):
        # Sigma adds the fields that are missing
        self.assertEqual(sigma.Project.from_json("{}").inputs, ())
        project = sigma.Project.from_json(
            '{"inputParameters": [{"name": "X1"}]}'
        )
        self.assertEqual(project.inputs["X1"].standard_uncertainty, 1)

    def test_warnings(self):
        # A warning for each object that is skipped or corrected
        text = json.dumps(
            {
                "inputParameters": [
                    {"name": "X1", "stdUncertainty": -2},
                    {"name": "1"},
                ]
            }
        )
        with warnings.catch_warnings(record=True) as caught:
            warnings.simplefilter("always")
            project = sigma.Project.from_json(text)
        self.assertEqual(len(caught), 2)
        for warning in caught:
            self.assertIs(warning.category, sigma.SigmaWarning)
            self.assertEqual(warning.filename, __file__)
        self.assertEqual(len(project.inputs), 1)
        self.assertEqual(project.inputs[0].standard_uncertainty, 2)

    def test_warnings_duplicateId(self):
        # One warning, with the message of Sigma
        data = json.loads(self.project.to_json())
        data["inputParameters"][1]["Id"] = data["inputParameters"][0]["Id"]
        data["correlations"] = []
        with warnings.catch_warnings(record=True) as caught:
            warnings.simplefilter("always")
            project = sigma.Project.from_json(json.dumps(data))
        self.assertEqual(len(caught), 1)
        self.assertIn("'X2' has the same id", str(caught[0].message))
        self.assertEqual(project.inputs["X1"].id, self.x1.id)
        self.assertNotEqual(project.inputs["X2"].id, self.x1.id)
        # The GUM results are calculated with the new ids
        self.assertEqual(
            project.outputs["Y"].result.estimate,
            self.x1.estimate + self.x2.estimate,
        )
        project.validate()

    def test_results(self):
        # The same GUM results as those of calculate()
        text = self.project.to_json()
        self.project.calculate()
        project = sigma.Project.from_json(text, self.project.settings)
        self.assertEqual(
            project.outputs["Y"].result.standard_uncertainty,
            self.y.result.standard_uncertainty,
        )

    def test_settings(self):
        # The settings are used for the results
        self.x1.dof = 3
        text = self.project.to_json()
        for truncate in (True, False):
            with self.subTest(truncate=truncate):
                project = sigma.Project.from_json(
                    text, sigma.Settings(truncate_dof=truncate)
                )
                dof = project.outputs["Y"].result.effective_dof
                self.assertEqual(dof.is_integer(), truncate)

    def test_settings_invalid(self):
        with self.assertRaises(sigma.ValidationError):
            sigma.Project.from_json("{}", sigma.Settings(mc_digits=4))

    def test_invalidFormula(self):
        # Doesn't raise an error, so the project can be corrected
        self.y.formula = "X9"
        project = sigma.Project.from_json(self.project.to_json())
        self.assertFalse(project.outputs["Y"].has_result)
        project.outputs["Y"].formula = "X1"
        project.calculate()
        self.assertTrue(project.outputs["Y"].has_result)

    def test_notAProject(self):
        for text in ("", "text", "[]", '{"a": 1}', '{"inputParameters": 1}'):
            with self.subTest(text=text):
                with self.assertRaises(sigma.SigmaError) as context:
                    sigma.Project.from_json(text)
                self.assertTrue(context.exception.messages)

    def test_type(self):
        for value in (None, b"{}", {}):
            with self.subTest(value=value):
                with self.assertRaises(TypeError):
                    sigma.Project.from_json(value)

    def test_noPath(self):
        self.assertIsNone(sigma.Project.from_json("{}").path)

    def test_demoProjects(self):
        # All demo projects are loaded without warnings and are valid
        paths = sorted(DEMO_PROJECTS.glob("*.sig"))
        self.assertTrue(paths)
        with warnings.catch_warnings():
            warnings.simplefilter("error")
            for path in paths:
                with self.subTest(project=path.name):
                    text = path.read_text(encoding="utf-8")
                    project = sigma.Project.from_json(text)
                    data = json.loads(text)
                    self.assertEqual(
                        [item.name for item in project.inputs],
                        [item["name"] for item in data["inputParameters"]],
                    )
                    self.assertEqual(
                        [item.formula for item in project.outputs],
                        [item["formula"] for item in data["outputParameters"]],
                    )
                    project.validate()


@requires_sigma
class TestExpressions(SigmaTestCase):
    # Formulas that are an expression of input parameters

    def setUp(self):
        super().setUp()
        self.y.formula = 2 * self.x1 + self.x2

    def assertForeign(self, method, name):
        # The error has the name of the input parameter outside the project
        with self.assertRaises(sigma.FormulaError) as context:
            method()
        message = context.exception.errors[self.y]
        self.assertIn("not in the project", message)
        self.assertIn(repr(name), message)

    def test_calculate(self):
        expression = self.y.calculate()
        self.y.formula = "2 * X1 + X2"
        self.assertTrue(self.y.has_result)
        self.assertEqual(self.y.calculate(), expression)

    def test_monteCarlo(self):
        result = self.y.run_monte_carlo(digits=1)
        self.assertAlmostEqual(result.estimate, 25, delta=0.1)

    def test_rename(self):
        # The result is outdated, because the budget contains the name
        self.y.calculate()
        self.x1.name = "Length"
        self.assertFalse(self.y.has_result)
        self.project.validate()
        result = self.y.calculate()
        self.assertEqual(result.estimate, 25)
        self.assertEqual(result.budget[0].name, "Length")

    def test_swapNames(self):
        self.x1.name, self.x2.name = "X2", "X1"
        self.assertEqual(self.y.calculate().estimate, 25)

    def test_saveAndOpen(self):
        # The formula is text in the file
        path = self.folder / "project.sig"
        self.project.save(path)
        project = sigma.Project.open(path)
        output = project.outputs["Y"]
        self.assertEqual(output.formula, "2 * X1 + X2")
        self.assertEqual(output.result.estimate, 25)

    def test_notInProject(self):
        self.y.calculate()
        self.project.remove(self.x2)
        self.assertFalse(self.y.has_result)
        for method in (
            self.project.calculate,
            self.project.run_monte_carlo,
            self.y.calculate,
            self.y.run_monte_carlo,
        ):
            with self.subTest(method=method):
                self.assertForeign(method, "X2")
        # The project can be saved, as with an invalid formula in text
        self.project.validate()
        path = self.folder / "project.sig"
        self.project.save(path)
        output = sigma.Project.open(path).outputs["Y"]
        self.assertEqual(output.formula, "2 * X1 + X2")
        self.assertFalse(output.has_result)

    def test_sameName(self):
        # Another input parameter with the same name is not used
        z = sigma.OutputParameter("Z", "X1")
        self.project.add(z)
        self.project.calculate()
        self.project.remove(self.x2)
        self.project.add(sigma.InputParameter("x2", 100, 1))
        self.assertFalse(self.y.has_result)
        path = self.folder / "project.sig"
        for method in (
            self.project.calculate,
            self.project.run_monte_carlo,
            self.y.calculate,
            self.project.to_json,
            lambda: self.project.save(path),
            lambda: self.project.export_csv(path),
        ):
            with self.subTest(method=method):
                self.assertForeign(method, "X2")
        self.assertFalse(path.exists())
        self.assertTrue(z.has_result)
        self.assertTrue(z.has_monte_carlo)

    def test_otherProject(self):
        # The input parameter with the same name is in another project
        other = sigma.Project()
        copy = self.y.copy()
        other.add(self.x1.copy(), self.x2.copy(), copy)
        with self.assertRaises(sigma.FormulaError) as context:
            other.calculate()
        self.assertIn("'X1', 'X2'", context.exception.errors[copy])
        copy.formula = other.inputs["X1"] + other.inputs["X2"]
        self.assertEqual(copy.calculate().estimate, 15)


@requires_sigma
class TestFiles(SigmaTestCase):

    def setUp(self):
        super().setUp()
        # A name with characters that need care in a command line or URL
        self.path = self.folder / "é #1.sig"
        self.csv = self.folder / "results.csv"

    def assertFiles(self, *names):
        # On macOS, Qt stores 'é' in a file name as 'e' with a separate accent
        found = {
            unicodedata.normalize("NFC", path.name)
            for path in self.folder.iterdir()
        }
        self.assertEqual(found, set(names))

    def test_saveAndOpen(self):
        # With the same data, ids and Monte Carlo results. The GUM results are
        # calculated again.
        self.y.run_monte_carlo(digits=1, batch_size=1_000)
        self.assertIsNone(self.project.path)
        self.project.save(self.path)
        self.assertEqual(self.project.path, self.path)

        settings = sigma.Settings(mc_digits=1)
        project = sigma.Project.open(str(self.path), settings)
        self.assertEqual(project.path, self.path)
        self.assertIs(project.settings, settings)
        self.assertEqual(project.to_json(), self.project.to_json())
        y = project.outputs["Y"]
        self.assertEqual(y.id, self.y.id)
        self.assertEqual(y.result, self.y.result)
        self.assertEqual(y.monte_carlo, self.y.monte_carlo)

    def test_save_samePath(self):
        # The last opened or saved file
        with self.assertRaises(ValueError):
            self.project.save()
        self.project.save(self.path)
        self.x1.estimate = 11
        self.project.save()
        project = sigma.Project.open(self.path)
        self.assertEqual(project.inputs["X1"].estimate, 11)
        project.inputs["X1"].estimate = 12
        project.save()
        project = sigma.Project.open(self.path)
        self.assertEqual(project.inputs["X1"].estimate, 12)
        self.assertFiles(self.path.name)

    def test_currentFolder(self):
        # A relative path doesn't depend on a later change of the folder. The
        # name isn't mistaken for an option.
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(self.folder)
        self.project.save("-a.sig")
        self.project.export_csv("-b.csv")
        os.chdir(self.folder.parent)
        self.project.save()
        self.assertFiles("-a.sig", "-b.csv")

    def test_invalidData(self):
        # No file is written, and existing files aren't changed
        self.path.write_text("old")
        self.x1.standard_uncertainty = -1
        with self.assertRaises(sigma.ValidationError):
            self.project.save(self.path)
        with self.assertRaises(sigma.ValidationError):
            self.project.export_csv(self.csv)
        self.assertFiles(self.path.name)
        self.assertEqual(self.path.read_text(), "old")
        self.assertIsNone(self.project.path)

    def test_notWritten(self):
        # The path of the project doesn't change
        self.project.save(self.path)
        missing = self.folder / "missing" / "file"
        for method in (self.project.save, self.project.export_csv):
            for path in (missing, self.folder):
                with self.subTest(method=method.__name__, path=path):
                    with self.assertRaises(sigma.FileError):
                        method(path)
        self.assertEqual(self.project.path, self.path)
        self.assertFiles(self.path.name)

    def test_notOpened(self):
        self.path.write_text("text")
        for path in (self.path, self.folder, self.folder / "missing.sig"):
            with self.subTest(path=path):
                with self.assertRaises(sigma.FileError) as context:
                    sigma.Project.open(path)
                self.assertTrue(context.exception.messages)

    def test_open_settings(self):
        # Used for the GUM results
        self.x1.dof = 5
        self.project.save(self.path)
        for truncate in (True, False):
            with self.subTest(truncate=truncate):
                project = sigma.Project.open(
                    self.path, sigma.Settings(truncate_dof=truncate)
                )
                dof = project.outputs["Y"].result.effective_dof
                self.assertEqual(dof.is_integer(), truncate)
        with self.assertRaises(sigma.ValidationError):
            sigma.Project.open(self.path, sigma.Settings(mc_digits=4))

    def test_open_invalidFormula(self):
        # Not an error, as in Sigma: the project can be corrected
        self.project.add(sigma.OutputParameter("Z", "X9"))
        self.project.save(self.path)
        project = sigma.Project.open(self.path)
        self.assertTrue(project.outputs["Y"].has_result)
        self.assertFalse(project.outputs["Z"].has_result)

    def test_open_warnings(self):
        # Objects that are skipped, or have the same id. The GUM results are
        # available in both cases.
        data = json.loads(self.project.to_json())
        data["correlations"] = []
        first, second = data["inputParameters"]
        for name, changes in (
            ("skipped", {"name": "1"}),
            ("same id", {"Id": first["Id"]}),
        ):
            with self.subTest(name=name):
                data["inputParameters"] = [first, {**second, **changes}]
                data["outputParameters"][0]["formula"] = "X1"
                self.path.write_text(json.dumps(data), encoding="utf-8")
                with self.assertWarns(sigma.SigmaWarning) as context:
                    project = sigma.Project.open(self.path)
                self.assertEqual(context.filename, __file__)
                self.assertEqual(project.outputs["Y"].result.estimate, 10)

    def test_exportCsv(self):
        # The GUM results don't have to be calculated first
        self.assertIsNone(self.project.export_csv(self.csv, digits=3))
        text = self.csv.read_text(encoding="utf-8")
        self.assertIn('"Y"', text)
        self.assertIn("0.265", text)
        self.assertNotIn("0.2645", text)
        self.project.export_csv(self.csv)
        self.assertIn("0.2645751311", self.csv.read_text(encoding="utf-8"))
        self.assertIsNone(self.project.path)

    def test_exportCsv_invalidFormula(self):
        # Not an error: the output parameter is included without results
        self.project.add(sigma.OutputParameter("Z", "X9"))
        self.project.export_csv(self.csv)
        text = self.csv.read_text(encoding="utf-8")
        parameters, _, results = text.partition("Combined uncertainty:")
        self.assertIn('"Z","X9"', parameters)
        self.assertIn('"Y"', results)
        self.assertNotIn('"Z"', results)

    def test_exportCsv_monteCarlo(self):
        # Outdated results are not included
        self.y.run_monte_carlo(digits=1, batch_size=1_000)
        self.project.export_csv(self.csv)
        self.assertIn("Converged", self.csv.read_text(encoding="utf-8"))
        self.x1.estimate = 11
        with self.assertWarns(sigma.SigmaWarning) as context:
            self.project.export_csv(self.csv)
        self.assertEqual(context.filename, __file__)
        self.assertNotIn("Converged", self.csv.read_text(encoding="utf-8"))

    def test_save_outdated(self):
        # The file is saved without the outdated results
        self.y.run_monte_carlo(digits=1, batch_size=1_000)
        self.x1.estimate = 11
        with self.assertWarns(sigma.SigmaWarning) as context:
            self.project.save(self.path)
        self.assertEqual(context.filename, __file__)
        output = sigma.Project.open(self.path).outputs["Y"]
        self.assertFalse(output.has_monte_carlo)

    def test_copy(self):
        # The copy has the results, but not the path
        self.project.save(self.path)
        self.y.run_monte_carlo(digits=1, batch_size=1_000)
        other = self.project.copy()
        self.assertIsNone(other.path)
        self.assertEqual(self.project.path, self.path)
        with self.assertRaises(ValueError):
            other.save()
        y = other.outputs["Y"]
        self.assertEqual(y.result, self.y.result)
        self.assertEqual(y.monte_carlo, self.y.monte_carlo)
        other.inputs["X1"].estimate = 20
        self.assertFalse(y.has_result)
        self.assertFalse(y.has_monte_carlo)
        self.assertEqual(y.calculate().estimate, 25)
        self.assertEqual(self.y.result.estimate, 15)
        self.assertTrue(self.y.has_monte_carlo)

    def test_exportCsv_digits(self):
        for digits, error in (
            (0, sigma.ValidationError),
            (21, sigma.ValidationError),
            (1.5, TypeError),
            ("3", TypeError),
        ):
            with self.subTest(digits=digits):
                with self.assertRaises(error):
                    self.project.export_csv(self.csv, digits=digits)
        self.assertFiles()

    def test_type(self):
        for method in (
            sigma.Project.open,
            self.project.save,
            self.project.export_csv,
        ):
            with self.subTest(method=method.__name__):
                with self.assertRaises(TypeError):
                    method(1)

    def test_demoProjects(self):
        # The CSV files have the same GUM results as the references of Sigma.
        # The last digits can differ between platforms.
        def results(path):
            # The values in the lines with the combined uncertainty
            text = path.read_text(encoding="utf-8-sig")
            _, _, text = text.partition("Combined uncertainty:\n")
            text, _, _ = text.partition("\n\n")
            return [
                value.removeprefix("±")
                for row in csv.reader(text.splitlines())
                for value in row
            ]

        paths = sorted(DEMO_PROJECTS.glob("*.sig"))
        self.assertTrue(paths)
        for path in paths:
            with self.subTest(project=path.name):
                project = sigma.Project.open(path)
                for output in project.outputs:
                    self.assertTrue(output.has_result)
                    self.assertTrue(output.has_monte_carlo)
                project.export_csv(self.csv)
                values = results(self.csv)
                expected = results(DEMO_PROJECTS / "CSV" / f"{path.stem}.csv")
                self.assertTrue(expected)
                self.assertEqual(len(values), len(expected))
                for value, reference in zip(values, expected):
                    if value != reference:
                        # Raises a ValueError for texts that differ
                        self.assertTrue(
                            math.isclose(
                                float(value), float(reference), rel_tol=1e-8
                            ),
                            f"{value} instead of {reference}",
                        )


if __name__ == "__main__":
    unittest.main()
