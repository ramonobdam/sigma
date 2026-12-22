# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Starting the Sigma program and turning its exit code into an error"""

import dataclasses
import subprocess

from . import _executable
from ._errors import (
    ProjectFileError,
    SigmaError,
    SigmaNotFoundError,
    SimulationError,
)

# The exit codes of Sigma (src/exitcodes.h)
EXIT_SUCCESS = 0
EXIT_USAGE_ERROR = 1
EXIT_LOAD_ERROR = 2
EXIT_SAVE_ERROR = 3
EXIT_SIMULATION_ERROR = 4
EXIT_EXPORT_ERROR = 5
EXIT_INTERRUPTED = 130


@dataclasses.dataclass(frozen=True)
class Completed:
    """The output of Sigma after it has finished"""

    exit_code: int
    stdout: str
    messages: tuple


def run(arguments, stdin="", *, accepted=(EXIT_SUCCESS,)):
    """Runs Sigma in headless mode with the arguments and returns its output

    stdin is sent to Sigma, e.g. project data in JSON format. An exit code
    that is not in accepted raises the corresponding error.
    """
    path = _executable.get_executable()
    _executable.check_version(path)
    try:
        process = subprocess.run(
            [str(path), "--headless", *arguments],
            input=stdin.encode("utf-8"),
            capture_output=True,
            creationflags=_executable.creation_flags(),
        )
    except FileNotFoundError as error:
        raise SigmaNotFoundError(
            f"The Sigma program can't be started: {path}"
        ) from error
    except OSError as error:
        raise SigmaError(
            f"The Sigma program can't be started ({path}): {error}"
        ) from error

    completed = Completed(
        exit_code=process.returncode,
        stdout=process.stdout.decode("utf-8"),
        messages=_executable.messages(process.stderr),
    )
    if completed.exit_code not in accepted:
        raise error_for(completed)
    return completed


def error_for(completed):
    """Returns the error for the exit code of Sigma"""
    code = completed.exit_code
    if code in (EXIT_LOAD_ERROR, EXIT_SAVE_ERROR, EXIT_EXPORT_ERROR):
        error_class = ProjectFileError
    elif code == EXIT_SIMULATION_ERROR:
        error_class = SimulationError
    else:
        error_class = SigmaError

    descriptions = {
        EXIT_USAGE_ERROR: "Sigma refused the options",
        EXIT_LOAD_ERROR: "Sigma can't read the project",
        EXIT_SAVE_ERROR: "Sigma can't save the project",
        EXIT_SIMULATION_ERROR: "A Monte Carlo simulation failed",
        EXIT_EXPORT_ERROR: "Sigma can't write the CSV file",
        EXIT_INTERRUPTED: "Sigma was interrupted",
    }
    description = descriptions.get(
        code, f"Sigma stopped unexpectedly with exit code {code}"
    )
    message = "\n".join((description, *completed.messages))
    return error_class(
        message, exit_code=code, messages=completed.messages
    )
