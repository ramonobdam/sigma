# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Finding the Sigma program and checking its version"""

import os
import pathlib
import re
import shutil
import subprocess
import sys

from ._errors import SigmaError, SigmaNotFoundError, SigmaVersionError
from ._exitcodes import EXIT_SUCCESS

# The environment variable with the path of the Sigma program
ENVIRONMENT_VARIABLE = "SIGMA_EXECUTABLE"

# The oldest version of Sigma that the module supports
MINIMUM_VERSION = (2, 0, 0)

# The program in the default installation folders, for each platform. On macOS,
# the installer creates a folder for Sigma.app.
_DEFAULT_PATHS = {
    "win32": (pathlib.Path(r"C:\Program Files\Sigma\Sigma.exe"),),
    "darwin": (
        pathlib.Path("/Applications/Sigma/Sigma.app/Contents/MacOS/Sigma"),
        pathlib.Path("/Applications/Sigma.app/Contents/MacOS/Sigma"),
    ),
}

# Time in seconds for 'Sigma --version'
_VERSION_TIMEOUT = 30

# The path set with set_executable(), or None
_executable = None

# The versions that were read, for each path and modification time
_versions = {}


def set_executable(path):
    """Sets the path of the Sigma program

    Args:
        path: Path of the program, or None to use the search order again.
    """
    global _executable
    _executable = None if path is None else pathlib.Path(path)


def get_executable():
    """Returns the path of the Sigma program that is used

    The search order is the path set with set_executable(), the environment
    variable SIGMA_EXECUTABLE, Sigma in the PATH and the default installation
    folders. When a path is set but doesn't exist, the next places are not
    searched.

    Raises:
        SigmaNotFoundError: Sigma is not found, or a path that is set doesn't
            exist.
    """
    if _executable is not None:
        return _existing(_executable, "set with set_executable()")

    variable = os.environ.get(ENVIRONMENT_VARIABLE)
    if variable:
        return _existing(
            pathlib.Path(variable),
            f"set in the environment variable {ENVIRONMENT_VARIABLE}",
        )

    found = shutil.which("Sigma")
    if found is not None:
        return pathlib.Path(found)

    for default in _DEFAULT_PATHS.get(sys.platform, ()):
        if default.is_file():
            return default

    raise SigmaNotFoundError(
        "The Sigma program can't be found. Install Sigma, or set its path "
        f"with set_executable() or the environment variable "
        f"{ENVIRONMENT_VARIABLE}"
    )


def sigma_version():
    """Returns the version of the Sigma program that is used, e.g. 2.0.0

    Raises:
        SigmaNotFoundError: Sigma is not found.
        SigmaError: The version can't be read.
    """
    return _version_of(get_executable())


def check_version(path):
    """Checks that a Sigma program is not older than MINIMUM_VERSION

    Args:
        path: Path of the program.

    Raises:
        SigmaVersionError: The program is too old.
        SigmaError: The version can't be read.
    """
    version = _version_of(path)
    if _version_tuple(version) < MINIMUM_VERSION:
        minimum = ".".join(str(number) for number in MINIMUM_VERSION)
        raise SigmaVersionError(
            f"Sigma {version} is too old for this module: version {minimum} "
            f"or later is required ({path})"
        )


def creation_flags():
    """Returns the flags to start Sigma without a console window"""
    if sys.platform == "win32":
        return subprocess.CREATE_NO_WINDOW
    return 0


def messages(stderr):
    """Returns the lines of the stderr output of Sigma without empty lines

    The messages contain e.g. file names, so characters that aren't UTF-8 are
    replaced instead of raising an error.

    Args:
        stderr: The output as bytes.
    """
    text = stderr.decode("utf-8", errors="replace")
    return tuple(line.strip() for line in text.splitlines() if line.strip())


def _existing(path, origin):
    # Returns path when it's a file, or raises a SigmaNotFoundError
    if path.is_file():
        return path
    raise SigmaNotFoundError(
        f"The Sigma program {origin} doesn't exist: {path}"
    )


def _version_of(path):
    # Returns the version of the program at path. It's read again when the
    # program has changed, e.g. after a new build.
    key = (path, path.stat().st_mtime_ns)
    if key not in _versions:
        _versions[key] = _parse_version(_read_version_output(path))
    return _versions[key]


def _read_version_output(path):
    # Returns the output of 'Sigma --headless --version'. Another exit code
    # than EXIT_SUCCESS raises a SigmaError, e.g. when Qt can't be loaded.
    try:
        completed = subprocess.run(
            [str(path), "--headless", "--version"],
            stdin=subprocess.DEVNULL,
            capture_output=True,
            timeout=_VERSION_TIMEOUT,
            creationflags=creation_flags(),
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise SigmaError(
            f"The version of the Sigma program can't be read ({path}): "
            f"{error}"
        ) from error
    if completed.returncode != EXIT_SUCCESS:
        lines = messages(completed.stderr)
        raise SigmaError(
            "\n".join((
                f"The Sigma program stopped with exit code "
                f"{completed.returncode} when its version was read ({path})",
                *lines,
            )),
            exit_code=completed.returncode,
            messages=lines,
        )
    return completed.stdout.decode("utf-8", errors="replace")


def _parse_version(output):
    # Returns the version in the output of 'Sigma --version', e.g.
    # "Sigma 2.0.0"
    match = re.search(r"\b(\d+\.\d+\.\d+)\b", output)
    if match is None:
        raise SigmaError(
            f"The output of the Sigma program has no version: {output!r}"
        )
    return match.group(1)


def _version_tuple(version):
    # Compares the numbers, so that 10.0.0 is later than 2.0.0
    return tuple(int(number) for number in version.split("."))
