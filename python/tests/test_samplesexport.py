# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the export of the Monte Carlo samples"""

import csv
import os
import pathlib
import shutil
import statistics
import unittest
from unittest import mock

import sigma_uncertainty as sigma
from sigma_uncertainty import _runner
from sigma_uncertainty._samplesexport import SamplesExport

from _support import SIGMA_EXECUTABLE, TestCase, requires_sigma


class ExportTestCase(TestCase):

    def assertFiles(self, *names):
        # All files and folders in the temporary folder of the test
        self.assertEqual(
            sorted(
                path.relative_to(self.folder).as_posix()
                for path in self.folder.rglob("*")
            ),
            sorted(names),
        )


class TestSamplesExport(ExportTestCase):

    def test_none(self):
        with SamplesExport() as samples:
            self.assertEqual(samples.options, [])
            samples.move()

    def test_file(self):
        with SamplesExport(file=self.folder / "a.csv") as samples:
            option, path = samples.options[0].split("=")
            self.assertEqual(option, "--export-samples")
            pathlib.Path(path).write_text("samples")
            self.assertFalse((self.folder / "a.csv").exists())
            samples.move()
        self.assertFiles("a.csv")
        self.assertEqual((self.folder / "a.csv").read_text(), "samples")

    def test_folder(self):
        # The folder and its parent are created
        folder = self.folder / "b" / "c"
        with SamplesExport(folder=str(folder)) as samples:
            option, path = samples.options[0].split("=")
            self.assertEqual(option, "--export-samples-dir")
            for name in ("Y.csv", "Z.csv"):
                (pathlib.Path(path) / name).write_text(name)
            samples.move()
        self.assertFiles("b", "b/c", "b/c/Y.csv", "b/c/Z.csv")

    def test_noFiles(self):
        # All simulations failed: the folder isn't created
        with SamplesExport(folder=self.folder / "b") as samples:
            samples.move()
        self.assertFiles()

    def test_interrupted(self):
        # Also after Ctrl+C, an existing file isn't changed and no incomplete
        # file is left behind
        path = self.folder / "a.csv"
        path.write_text("old")
        for error in (KeyboardInterrupt, TimeoutError):
            with self.subTest(error=error):
                with self.assertRaises(error):
                    with SamplesExport(file=path) as samples:
                        temporary = samples.options[0].split("=")[1]
                        pathlib.Path(temporary + ".tmp").write_text("new")
                        raise error
                self.assertFiles("a.csv")
                self.assertEqual(path.read_text(), "old")

    def test_replace(self):
        path = self.folder / "a.csv"
        path.write_text("old")
        with SamplesExport(file=path) as samples:
            pathlib.Path(samples.options[0].split("=")[1]).write_text("new")
            samples.move()
        self.assertEqual(path.read_text(), "new")

    def test_currentFolder(self):
        # A relative path belongs to the current folder at the start
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(self.folder)
        samples = SamplesExport(file="a.csv")
        os.chdir(self.folder.parent)
        with samples:
            pathlib.Path(samples.options[0].split("=")[1]).write_text("new")
            samples.move()
        self.assertFiles("a.csv")

    def test_invalidDestination(self):
        # Reported at the start, so before a simulation
        self.dummy_file("file")
        for arguments in (
            {"file": self.folder},
            {"file": self.folder / "missing" / "a.csv"},
            {"file": self.folder / "file" / "a.csv"},
            {"folder": self.folder / "file"},
            {"folder": self.folder / "file" / "b"},
        ):
            with self.subTest(arguments=arguments):
                with self.assertRaises(sigma.ProjectFileError):
                    with SamplesExport(**arguments):
                        self.fail("The simulation would start")
                self.assertFiles("file")

    def test_moveFails(self):
        # The other files are still moved
        (self.folder / "b" / "Y.csv").mkdir(parents=True)
        with self.assertRaises(sigma.ProjectFileError) as context:
            with SamplesExport(folder=self.folder / "b") as samples:
                folder = pathlib.Path(samples.options[0].split("=")[1])
                for name in ("Y.csv", "Z.csv"):
                    (folder / name).write_text(name)
                samples.move()
        self.assertIn("Y.csv", str(context.exception))
        self.assertFiles("b", "b/Y.csv", "b/Z.csv")

    def test_folderNotRemoved(self):
        # E.g. because another program has a file open: a warning, which
        # doesn't replace the original error
        with mock.patch.object(shutil, "rmtree"):
            with self.assertWarns(sigma.SigmaWarning) as context:
                with self.assertRaises(TimeoutError):
                    with SamplesExport(file=self.folder / "a.csv"):
                        raise TimeoutError
        temporary, = self.folder.iterdir()
        self.assertIn(str(temporary), str(context.warning))

    def test_type(self):
        for name in ("file", "folder"):
            with self.subTest(name=name):
                with self.assertRaises(TypeError):
                    SamplesExport(**{name: 1})


@requires_sigma
class TestRunMonteCarlo(ExportTestCase):

    def setUp(self):
        super().setUp()
        sigma.set_executable(SIGMA_EXECUTABLE)
        self.project = sigma.Project(
            sigma.Settings(mc_digits=1, mc_batch_size=1_000)
        )
        self.y = sigma.OutputParameter("Y", "X1 + α")
        self.z = sigma.OutputParameter("Z", "2 * X1")
        self.project.add(
            sigma.InputParameter("X1", 10, 0.1),
            sigma.InputParameter("α", 5, 0.2),
            self.y,
            self.z,
        )

    def read(self, name):
        # Returns the header and the rows with numbers
        with open(
            self.folder / name, encoding="utf-8", newline=""
        ) as file:
            header, *rows = csv.reader(file)
        return header, [[float(value) for value in row] for row in rows]

    def test_file(self):
        # A column for each input parameter in the formula, followed by the
        # output parameter, with the samples of the results
        #
        # A name with characters that need care in a command line or URL
        name = "é #1.csv"
        result = self.y.run_monte_carlo(samples_file=self.folder / name)
        self.assertFiles(name)
        header, rows = self.read(name)
        self.assertEqual(sorted(header[:-1]), ["X1", "α"])
        self.assertEqual(header[-1], "Y")
        self.assertGreaterEqual(len(rows), 1_000)
        for *inputs, output in rows[:10]:
            self.assertAlmostEqual(sum(inputs), output)
        self.assertAlmostEqual(
            statistics.fmean(row[-1] for row in rows), result.estimate
        )

    def test_folder(self):
        self.project.run_monte_carlo(samples_dir=self.folder / "samples")
        self.assertFiles("samples", "samples/Y.csv", "samples/Z.csv")
        header, _ = self.read("samples/Z.csv")
        self.assertEqual(header, ["X1", "Z"])

    def test_failed(self):
        # Only the samples of the successful simulation are exported
        self.y.formula = "sqrt( X1 - 10 )"
        with self.assertRaises(sigma.SimulationError):
            self.project.run_monte_carlo(samples_dir=self.folder)
        self.assertFiles("Z.csv")
        with self.assertRaises(sigma.SimulationError):
            self.y.run_monte_carlo(samples_file=self.folder / "a.csv")
        self.assertFiles("Z.csv")

    def test_invalidDestination(self):
        # Before the simulation
        with mock.patch.object(self.project, "_set_monte_carlo") as results:
            with self.assertRaises(sigma.ProjectFileError):
                self.y.run_monte_carlo(
                    samples_file=self.folder / "missing" / "a.csv"
                )
        results.assert_not_called()

    def test_folderNotRemoved(self):
        # The results are available, and the warning refers to the line that
        # runs the simulation
        with mock.patch.object(shutil, "rmtree"):
            for run, name in (
                (self.y.run_monte_carlo, "samples_file"),
                (self.project.run_monte_carlo, "samples_dir"),
            ):
                with self.subTest(name=name):
                    with self.assertWarns(sigma.SigmaWarning) as context:
                        run(**{name: self.folder / name})
                    self.assertEqual(context.filename, __file__)
                    self.assertTrue(self.y.has_monte_carlo)

    def test_timeout(self):
        # Sigma is stopped while it writes the samples: 3 significant digits
        # need many more samples than it can draw in this time
        starts = []
        run = _runner.subprocess.run

        def record(arguments, **options):
            starts.append(arguments)
            return run(arguments, **options)

        with mock.patch.object(_runner.subprocess, "run", record):
            for method, name in (
                (self.y.run_monte_carlo, "samples_file"),
                (self.project.run_monte_carlo, "samples_dir"),
            ):
                with self.subTest(name=name):
                    with self.assertRaises(TimeoutError):
                        method(
                            digits=3,
                            max_batches=100_000,
                            timeout=1,
                            **{name: self.folder / "samples"},
                        )
                    # It was the simulation that was stopped
                    self.assertIn("--export-samples", " ".join(starts[-1]))
                    self.assertFiles()
        self.assertFalse(self.y.has_monte_carlo)


if __name__ == "__main__":
    unittest.main()
