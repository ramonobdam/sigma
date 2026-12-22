# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The errors and warnings of the module"""


class SigmaError(Exception):
    """Base class of the errors of the module. Also raised when Sigma stops
    unexpectedly.

    exit_code is the exit code of Sigma, or None when the error doesn't come
    from Sigma. messages contains the messages of Sigma.
    """

    def __init__(self, message, *, exit_code=None, messages=()):
        super().__init__(message)
        self.exit_code = exit_code
        self.messages = tuple(messages)


class SigmaNotFoundError(SigmaError):
    """The Sigma program can't be found"""


class SigmaVersionError(SigmaError):
    """The installed Sigma is too old for this module"""


class ValidationError(SigmaError):
    """Sigma skipped an object, corrected a value or refused a setting

    objects contains the objects that were skipped or corrected.
    """

    def __init__(self, message, objects=(), messages=(), *, exit_code=None):
        super().__init__(message, exit_code=exit_code, messages=messages)
        self.objects = tuple(objects)


class _OutputParameterError(SigmaError):
    """An error with a message for each output parameter in errors"""

    def __init__(self, message, errors=None, *, exit_code=None, messages=()):
        super().__init__(message, exit_code=exit_code, messages=messages)
        self.errors = dict(errors or {})


class FormulaError(_OutputParameterError):
    """An output parameter has an invalid formula"""


class SimulationError(_OutputParameterError):
    """A Monte Carlo simulation failed"""


class ResultsNotAvailableError(SigmaError):
    """Results are read that don't exist or are outdated"""


class ProjectFileError(SigmaError):
    """A file can't be read or written"""


class SigmaWarning(UserWarning):
    """A message of Sigma when a project is loaded, e.g. a skipped object"""
