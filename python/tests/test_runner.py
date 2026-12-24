# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of starting Sigma and the errors for its exit codes"""

import json
import math
import unittest
from unittest import mock

import sigma_uncertainty as sigma
from sigma_uncertainty import _executable, _runner

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma

# An empty project in the JSON format of Sigma
EMPTY_PROJECT = json.dumps(
    {"inputParameters": [], "outputParameters": [], "correlations": []}
)


@requires_sigma
class TestRun(TestCase):

    def setUp(self):
        super().setUp()
        sigma.set_executable(SIGMA_EXECUTABLE)

    def test_stdout(self):
        completed = _runner.run(["--version"])
        self.assertEqual(completed.exit_code, 0)
        self.assertEqual(
            completed.stdout.strip(), f"Sigma {sigma.sigma_version()}"
        )
        self.assertEqual(completed.messages, ())

    def test_lineEndings(self):
        # The same on each platform
        completed = _runner.run(["--from-json", "--to-json"], EMPTY_PROJECT)
        self.assertIn("\n", completed.stdout)
        self.assertNotIn("\r", completed.stdout)

    def test_stdin(self):
        # The project data is sent to Sigma and printed again, with
        # characters that aren't ASCII in both directions
        project = {
            "inputParameters": [
                {
                    "name": "α_S",
                    "nominalValue": 11.5e-6,
                    "stdUncertainty": 1.2e-6,
                    "distribution": "normal",
                    "DOFInfinite": True,
                    "DOF": 1,
                    "unit": "°C⁻¹",
                }
            ],
            "outputParameters": [],
            "correlations": [],
        }
        completed = _runner.run(
            ["--from-json", "--to-json"], json.dumps(project)
        )
        data = json.loads(completed.stdout)
        parameter = data["inputParameters"][0]
        self.assertEqual(parameter["name"], "α_S")
        self.assertEqual(parameter["unit"], "°C⁻¹")
        self.assertEqual(parameter["nominalValue"], 11.5e-6)

    def assertExitCode(self, error_class, exit_code, arguments, stdin=""):
        with self.assertRaises(error_class) as context:
            _runner.run(arguments, stdin)
        error = context.exception
        self.assertIs(type(error), error_class)
        self.assertEqual(error.exit_code, exit_code)
        self.assertTrue(error.messages)
        # The messages of Sigma are part of the message of the error
        for message in error.messages:
            self.assertIn(message, str(error))
        return error

    def test_usageError(self):
        error = self.assertExitCode(sigma.SigmaError, 1, ["--nonsense"])
        self.assertIn("nonsense", error.messages[0])

    def test_loadError(self):
        missing = str(self.folder / "missing.sig")
        self.assertExitCode(sigma.ProjectFileError, 2, ["--open", missing])

    def test_saveError(self):
        missing = str(self.folder / "missing" / "project.sig")
        self.assertExitCode(
            sigma.ProjectFileError,
            3,
            ["--from-json", "--save", missing],
            EMPTY_PROJECT,
        )

    def test_exportError(self):
        missing = str(self.folder / "missing" / "results.csv")
        self.assertExitCode(
            sigma.ProjectFileError,
            5,
            ["--from-json", "--export", missing],
            EMPTY_PROJECT,
        )

    def test_accepted(self):
        # An accepted exit code returns the output instead of raising an error
        completed = _runner.run(["--nonsense"], accepted=(0, 1))
        self.assertEqual(completed.exit_code, 1)
        self.assertIn("nonsense", completed.messages[0])

    def test_deadline(self):
        # Sigma isn't started when there is no time left
        deadline = _runner.Deadline(10)
        completed = _runner.run(["--version"], deadline=deadline)
        self.assertEqual(completed.exit_code, 0)
        deadline._end = 0
        with mock.patch.object(_runner.subprocess, "run") as run:
            with self.assertRaises(TimeoutError):
                _runner.run(["--version"], deadline=deadline)
        run.assert_not_called()

    def test_tooOld(self):
        # The version is checked before Sigma is started with the arguments
        with mock.patch.object(
            _executable, "_read_version_output", return_value="Sigma 1.9.0"
        ), mock.patch.object(_runner.subprocess, "run") as run:
            with self.assertRaises(sigma.SigmaVersionError):
                _runner.run(["--version"])
        run.assert_not_called()


class TestNotFound(TestCase):

    def test_notFound(self):
        sigma.set_executable(self.folder / "missing")
        with self.assertRaises(sigma.SigmaNotFoundError):
            _runner.run(["--version"])


class TestDeadline(unittest.TestCase):

    def test_none(self):
        self.assertIsNone(_runner.Deadline().remaining())

    def test_remaining(self):
        with mock.patch.object(_runner.time, "monotonic") as monotonic:
            monotonic.return_value = 100
            deadline = _runner.Deadline(1.5)
            self.assertEqual(deadline.remaining(), 1.5)
            monotonic.return_value = 101
            self.assertEqual(deadline.remaining(), 0.5)
            monotonic.return_value = 101.5
            with self.assertRaises(TimeoutError) as context:
                deadline.remaining()
        self.assertIn("1.5 s", str(context.exception))

    def test_long(self):
        # Longer than the operating systems support
        for timeout in (1e9, math.inf):
            with self.subTest(timeout=timeout):
                self.assertIsNone(_runner.Deadline(timeout).remaining())

    def test_invalid(self):
        for timeout in (0, -1, math.nan):
            with self.subTest(timeout=timeout):
                with self.assertRaises(ValueError):
                    _runner.Deadline(timeout)
        with self.assertRaises(TypeError):
            _runner.Deadline("10")


class TestErrorFor(unittest.TestCase):
    # The error for each exit code, also for exit codes that are difficult to
    # cause with the Sigma program

    def error(self, exit_code, messages=("First line", "Second line")):
        completed = _runner.Completed(exit_code, "", tuple(messages))
        return _runner.error_for(completed)

    def test_errorClasses(self):
        for exit_code, error_class in (
            (1, sigma.SigmaError),
            (2, sigma.ProjectFileError),
            (3, sigma.ProjectFileError),
            (4, sigma.SimulationError),
            (5, sigma.ProjectFileError),
            (130, sigma.SigmaError),
            (255, sigma.SigmaError),
            (-11, sigma.SigmaError),
        ):
            with self.subTest(exit_code=exit_code):
                error = self.error(exit_code)
                self.assertIs(type(error), error_class)
                self.assertEqual(error.exit_code, exit_code)
                self.assertEqual(error.messages, ("First line", "Second line"))
                self.assertIn("First line\nSecond line", str(error))

    def test_unexpected(self):
        # Exit codes without a meaning, e.g. a crash, are mentioned in the
        # message
        for exit_code in (255, -11):
            with self.subTest(exit_code=exit_code):
                message = str(self.error(exit_code, ()))
                self.assertIn("unexpectedly", message)
                self.assertIn(str(exit_code), message)

    def test_simulationError(self):
        # The errors of the output parameters are added when the JSON data is
        # read
        self.assertEqual(self.error(4).errors, {})


if __name__ == "__main__":
    unittest.main()
