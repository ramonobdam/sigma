# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Starting the Sigma program and turning its exit code into an error"""

import dataclasses
import subprocess
import time

from . import _executable
from ._errors import (
    ProjectFileError,
    SigmaError,
    SigmaNotFoundError,
    SimulationError,
)
from ._exitcodes import (
    EXIT_EXPORT_ERROR,
    EXIT_INTERRUPTED,
    EXIT_LOAD_ERROR,
    EXIT_SAVE_ERROR,
    EXIT_SIMULATION_ERROR,
    EXIT_SUCCESS,
    EXIT_USAGE_ERROR,
)
from ._projectobject import checked_number

# The operating systems don't support a much longer timeout in seconds, about
# 23 days
_MAXIMUM_TIMEOUT = 2_000_000


@dataclasses.dataclass(frozen=True)
class Completed:
    """The result of Sigma after it has finished

    Attributes:
        exit_code: Exit code, see _exitcodes.py.
        stdout: Output as text, e.g. project data in JSON format.
        messages: Tuple with the lines of stderr.
    """

    exit_code: int
    stdout: str
    messages: tuple


class Deadline:
    """The time at which Sigma is stopped, for one or more calls of run()

    Args:
        timeout: Time in seconds from now, or None for no limit.

    Raises:
        TypeError: timeout is not a number.
        ValueError: timeout is not positive.
    """

    def __init__(self, timeout=None):
        self._timeout = timeout
        self._end = None
        if timeout is not None:
            seconds = checked_number("timeout", timeout)
            if not seconds > 0:
                raise ValueError(f"timeout must be positive, not {timeout!r}")
            self._end = time.monotonic() + seconds

    def remaining(self):
        """Returns the remaining time in seconds, or None for no limit

        Raises:
            TimeoutError: There is no time left.
        """
        if self._end is None:
            return None
        seconds = self._end - time.monotonic()
        if seconds <= 0:
            raise self.error()
        return seconds if seconds < _MAXIMUM_TIMEOUT else None

    def error(self):
        """Returns the TimeoutError for this deadline"""
        return TimeoutError(
            f"Sigma didn't finish within the timeout of {self._timeout} s"
        )


def run(arguments, stdin="", *, accepted=(EXIT_SUCCESS,), deadline=None):
    """Runs Sigma in headless mode and returns a Completed object

    Args:
        arguments: Command-line options, without --headless.
        stdin: Text that is sent to Sigma, e.g. project data in JSON format.
        accepted: Exit codes that don't raise an error.
        deadline: Deadline object, or None for no limit.

    Raises:
        SigmaNotFoundError: Sigma is not found.
        SigmaVersionError: Sigma is too old.
        SigmaError: Sigma can't be started, or stopped with another exit code.
            The subclass depends on the exit code, see error_for().
        TimeoutError: The deadline has passed. Sigma is stopped.
    """
    if deadline is None:
        deadline = Deadline()
    path = _executable.get_executable()
    _executable.check_version(path)
    timeout = deadline.remaining()
    try:
        process = subprocess.run(
            [str(path), "--headless", *arguments],
            input=stdin.encode("utf-8"),
            capture_output=True,
            timeout=timeout,
            creationflags=_executable.creation_flags(),
        )
    except subprocess.TimeoutExpired as error:
        raise deadline.error() from error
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
        # On Windows, the lines end with \r\n
        stdout=process.stdout.decode("utf-8").replace("\r\n", "\n"),
        messages=_executable.messages(process.stderr),
    )
    if completed.exit_code not in accepted:
        raise error_for(completed)
    return completed


def error_for(completed):
    """Returns the error for the exit code of Sigma

    Args:
        completed: The Completed object of Sigma.
    """
    code = completed.exit_code
    if code in (EXIT_LOAD_ERROR, EXIT_SAVE_ERROR, EXIT_EXPORT_ERROR):
        error_class = ProjectFileError
    elif code == EXIT_SIMULATION_ERROR:
        error_class = SimulationError
    else:
        error_class = SigmaError

    descriptions = {
        EXIT_USAGE_ERROR: "Sigma refused the options or project data",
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
