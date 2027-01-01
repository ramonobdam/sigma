# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2027 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the scripts of the demo projects"""

import contextlib
import csv
import io
import math
import os
import pathlib
import runpy
import unittest
from unittest import mock

import sigma_uncertainty as sigma

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma

DEMO_PROJECTS = pathlib.Path(__file__).parents[2] / "demo_projects"


def short(run_monte_carlo):
    # Returns a version of the method that only runs a short simulation
    def run(self, **kwargs):
        return run_monte_carlo(self, digits=1, batch_size=1_000)

    return run


def values(path):
    # Returns the values in a CSV file, without the Monte Carlo results and the
    # output parameters: the scripts can write a formula in another way
    text = path.read_text(encoding="utf-8-sig")
    _, _, text = text.partition("Input parameters:\n")
    text, _, _ = text.partition("Monte Carlo simulation:\n")
    inputs, _, results = text.partition("Output parameters:\n")
    _, _, results = results.partition("Combined uncertainty:\n")
    return [
        value.removeprefix("±")
        for row in csv.reader((inputs + results).splitlines())
        for value in row
    ]


@requires_sigma
class TestDemoScripts(TestCase):

    def setUp(self):
        super().setUp()
        sigma.set_executable(SIGMA_EXECUTABLE)
        # The scripts create their files in the working directory
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(self.folder)
        for owner in (sigma.Project, sigma.OutputParameter):
            patch = mock.patch.object(
                owner, "run_monte_carlo", short(owner.run_monte_carlo)
            )
            patch.start()
            self.addCleanup(patch.stop)

    def assertSameValues(self, path, reference):
        # Some scripts calculate a standard uncertainty that is rounded in the
        # demo project
        actual = values(path)
        expected = values(reference)
        self.assertTrue(expected)
        self.assertEqual(len(actual), len(expected))
        for value, other in zip(actual, expected):
            if value != other:
                # Raises a ValueError for texts that differ
                self.assertTrue(
                    math.isclose(float(value), float(other), rel_tol=1e-5),
                    f"{value} instead of {other}",
                )

    def test_scripts(self):
        # Each demo project has a script that gives the same GUM results
        names = sorted(path.stem for path in DEMO_PROJECTS.glob("*.sig"))
        self.assertTrue(names)
        for name in names:
            with self.subTest(project=name):
                # The encoding of a redirected output on Windows
                output = io.TextIOWrapper(io.BytesIO(), encoding="cp1252")
                with contextlib.redirect_stdout(output):
                    runpy.run_path(
                        str(DEMO_PROJECTS / "python" / f"{name}.py")
                    )
                output.flush()
                self.assertIn(b"Expanded uncertainty", output.buffer.getvalue())
                self.assertTrue(pathlib.Path(f"{name}.sig").is_file())
                self.assertSameValues(
                    pathlib.Path(f"{name}.csv"),
                    DEMO_PROJECTS / "CSV" / f"{name}.csv",
                )


if __name__ == "__main__":
    unittest.main()
