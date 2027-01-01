# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2027 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of finding Sigma and checking its version"""

import os
import pathlib
import unittest
from unittest import mock

import sigma_uncertainty as sigma
from sigma_uncertainty import _executable

from _support import SIGMA_EXECUTABLE, TestCase, program_name, requires_sigma

VARIABLE = _executable.ENVIRONMENT_VARIABLE


class TestSearchOrder(TestCase):
    # Each test creates the places it needs with dummy files: the environment
    # variable, the PATH and the default folder are replaced. On Windows, the
    # current folder is also searched, so it's changed to the empty temporary
    # folder.

    def setUp(self):
        super().setUp()
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(self.folder)
        self.path_folder = self.folder / "path"
        self.path_folder.mkdir()
        environment = {"PATH": str(self.path_folder)}
        if "PATHEXT" in os.environ:
            environment["PATHEXT"] = ".EXE"
        patcher = mock.patch.dict(os.environ, environment, clear=True)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.default = self.folder / "default" / program_name()
        self.second_default = self.folder / "second" / program_name()
        patcher = mock.patch.dict(
            _executable._DEFAULT_PATHS,
            {_executable.sys.platform: (self.default, self.second_default)},
        )
        patcher.start()
        self.addCleanup(patcher.stop)

    def create_default(self):
        self.default.parent.mkdir()
        self.default.write_bytes(b"")
        return self.default

    def test_notFound(self):
        with self.assertRaises(sigma.SigmaNotFoundError) as context:
            sigma.get_executable()
        self.assertIn(VARIABLE, str(context.exception))

    def test_defaultFolder(self):
        default = self.create_default()
        self.assertEqual(sigma.get_executable(), default)

    def test_defaultFolder_second(self):
        # The second folder is only used when Sigma isn't in the first one
        self.second_default.parent.mkdir()
        self.second_default.write_bytes(b"")
        self.assertEqual(sigma.get_executable(), self.second_default)
        default = self.create_default()
        self.assertEqual(sigma.get_executable(), default)

    def test_path(self):
        # The PATH comes before the default folder
        self.create_default()
        in_path = self.path_folder / program_name()
        in_path.write_bytes(b"")
        in_path.chmod(0o755)
        self.assertEqual(
            sigma.get_executable().resolve(), in_path.resolve()
        )

    def test_environmentVariable(self):
        # The environment variable comes before the PATH
        self.create_default()
        self.dummy_file("path/" + program_name())
        variable = self.dummy_file("variable")
        os.environ[VARIABLE] = str(variable)
        self.assertEqual(sigma.get_executable(), variable)

    def test_environmentVariable_empty(self):
        # An empty variable is not used
        default = self.create_default()
        os.environ[VARIABLE] = ""
        self.assertEqual(sigma.get_executable(), default)

    def test_environmentVariable_missing(self):
        # A variable with a path that doesn't exist raises an error, also when
        # Sigma is in the default folder
        self.create_default()
        os.environ[VARIABLE] = str(self.folder / "missing")
        with self.assertRaises(sigma.SigmaNotFoundError) as context:
            sigma.get_executable()
        self.assertIn(VARIABLE, str(context.exception))
        self.assertIn("missing", str(context.exception))

    def test_setExecutable(self):
        # set_executable() comes before the environment variable. It accepts
        # a string or a path.
        os.environ[VARIABLE] = str(self.dummy_file("variable"))
        program = self.dummy_file("program")
        for value in (str(program), program):
            with self.subTest(type=type(value).__name__):
                sigma.set_executable(value)
                self.assertEqual(sigma.get_executable(), program)
                self.assertIsInstance(sigma.get_executable(), pathlib.Path)

    def test_setExecutable_missing(self):
        os.environ[VARIABLE] = str(self.dummy_file("variable"))
        sigma.set_executable(self.folder / "missing")
        with self.assertRaises(sigma.SigmaNotFoundError) as context:
            sigma.get_executable()
        self.assertIn("set_executable()", str(context.exception))

    def test_setExecutable_none(self):
        # None uses the search order again
        variable = self.dummy_file("variable")
        os.environ[VARIABLE] = str(variable)
        sigma.set_executable(self.dummy_file("program"))
        sigma.set_executable(None)
        self.assertEqual(sigma.get_executable(), variable)

    def test_folder(self):
        # A folder is not a program
        sigma.set_executable(self.folder)
        with self.assertRaises(sigma.SigmaNotFoundError):
            sigma.get_executable()


class TestDefaultPaths(unittest.TestCase):

    def test_macOS(self):
        # The folder of the installer comes first, followed by Sigma.app
        # directly in the applications folder
        self.assertEqual(
            [path.as_posix() for path in _executable._DEFAULT_PATHS["darwin"]],
            [
                "/Applications/Sigma/Sigma.app/Contents/MacOS/Sigma",
                "/Applications/Sigma.app/Contents/MacOS/Sigma",
            ],
        )


class TestVersionCheck(TestCase):
    # The output of 'Sigma --version' is replaced, so the dummy files are
    # not started

    def check(self, output):
        path = self.dummy_file("program")
        with mock.patch.object(
            _executable, "_read_version_output", return_value=output
        ) as read:
            _executable.check_version(path)
        return read

    def test_supported(self):
        # Compared as numbers, so 10.0.0 is later than 2.0.0
        for output in ("Sigma 2.0.0\n", "Sigma 2.1.0\n", "Sigma 10.0.0\n"):
            with self.subTest(output=output):
                self.check(output)

    def test_tooOld(self):
        for output in ("Sigma 1.9.1\n", "Sigma 1.10.0\n", "Sigma 0.9.9\n"):
            with self.subTest(output=output):
                with self.assertRaises(sigma.SigmaVersionError) as context:
                    self.check(output)
                self.assertIn("2.0.0", str(context.exception))

    def test_noVersion(self):
        # E.g. another program with the name Sigma
        for output in ("", "Sigma\n", "Unknown option 'version'.\n"):
            with self.subTest(output=output):
                with self.assertRaises(sigma.SigmaError) as context:
                    self.check(output)
                self.assertNotIsInstance(
                    context.exception, sigma.SigmaVersionError
                )

    def test_readOnce(self):
        # The version is read once for each program
        path = self.dummy_file("program")
        with mock.patch.object(
            _executable, "_read_version_output", return_value="Sigma 2.0.0"
        ) as read:
            _executable.check_version(path)
            _executable.check_version(path)
        self.assertEqual(read.call_count, 1)

    def test_readAgain(self):
        # The version is read again when the program has changed, e.g. after
        # a new build
        path = self.dummy_file("program")
        with mock.patch.object(
            _executable, "_read_version_output", return_value="Sigma 2.0.0"
        ) as read:
            _executable.check_version(path)
            stat = path.stat()
            os.utime(path, ns=(stat.st_atime_ns, stat.st_mtime_ns + 10**9))
            _executable.check_version(path)
        self.assertEqual(read.call_count, 2)

    def test_exitCode(self):
        # E.g. Windows can't find the Qt libraries: the exit code and messages
        # are in the error
        path = self.dummy_file("program")
        completed = _executable.subprocess.CompletedProcess(
            [], 3221225781, b"", b"Library not found\n"
        )
        with mock.patch.object(
            _executable.subprocess, "run", return_value=completed
        ):
            with self.assertRaises(sigma.SigmaError) as context:
                _executable.check_version(path)
        error = context.exception
        self.assertIs(type(error), sigma.SigmaError)
        self.assertEqual(error.exit_code, 3221225781)
        self.assertEqual(error.messages, ("Library not found",))
        self.assertIn("3221225781", str(error))
        self.assertIn("Library not found", str(error))

    def test_notAProgram(self):
        # The dummy file can't be started
        path = self.dummy_file("program")
        with self.assertRaises(sigma.SigmaError) as context:
            _executable.check_version(path)
        self.assertIn(str(path), str(context.exception))


class TestMessages(unittest.TestCase):

    def test_messages(self):
        # Empty lines and line endings are removed
        self.assertEqual(
            _executable.messages(b"First\r\n\r\n  Second  \n\n"),
            ("First", "Second"),
        )

    def test_notUtf8(self):
        # Characters that aren't UTF-8 don't raise an error
        self.assertEqual(
            _executable.messages(b"File '\xe9'\n"), ("File '\ufffd'",)
        )


@requires_sigma
class TestSigmaVersion(TestCase):

    def test_sigmaVersion(self):
        sigma.set_executable(SIGMA_EXECUTABLE)
        version = sigma.sigma_version()
        self.assertRegex(version, r"^\d+\.\d+\.\d+$")
        _executable.check_version(pathlib.Path(SIGMA_EXECUTABLE))


if __name__ == "__main__":
    unittest.main()
