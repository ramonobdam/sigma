# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Helpers that several test files use"""

import os
import pathlib
import sys
import tempfile
import unittest

import sigma_uncertainty as sigma
from sigma_uncertainty import _executable

# The Sigma program that the tests use, e.g. the one of the CMake build
SIGMA_EXECUTABLE = os.environ.get(_executable.ENVIRONMENT_VARIABLE)

# Skips a test or class that runs Sigma when SIGMA_EXECUTABLE isn't set
requires_sigma = unittest.skipUnless(
    SIGMA_EXECUTABLE,
    f"{_executable.ENVIRONMENT_VARIABLE} is not set",
)


class TestCase(unittest.TestCase):
    """A test case that restores the module state after each test, with a
    temporary folder in self.folder"""

    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.folder = pathlib.Path(temporary.name)
        self.addCleanup(sigma.set_executable, None)
        self.addCleanup(_executable._versions.clear)
        _executable._versions.clear()

    def dummy_file(self, name):
        """Creates an empty file that can be found as a program, and returns
        its path"""
        path = self.folder / name
        path.write_bytes(b"")
        path.chmod(0o755)
        return path


def program_name():
    """Returns the file name of Sigma in the PATH on this platform"""
    return "Sigma.exe" if sys.platform == "win32" else "Sigma"
