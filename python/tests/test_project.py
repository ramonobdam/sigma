# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the project"""

import unittest

import sigma_uncertainty as sigma


class ProjectTestCase(unittest.TestCase):
    # A project and objects that are not added yet

    def setUp(self):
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


if __name__ == "__main__":
    unittest.main()
