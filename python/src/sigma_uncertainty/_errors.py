# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2027 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The errors and warnings of the module"""


class SigmaError(Exception):
    """Base class of the errors of the module

    Also raised when Sigma stops unexpectedly.

    Attributes:
        exit_code: Exit code of Sigma, or None when the error doesn't come from
            Sigma.
        messages: Tuple with the messages of Sigma.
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

    Attributes:
        objects: Tuple with the objects that were skipped or corrected.
    """

    def __init__(self, message, objects=(), messages=(), *, exit_code=None):
        super().__init__(message, exit_code=exit_code, messages=messages)
        self.objects = tuple(objects)


class _OutputParameterError(SigmaError):
    """Base class of the errors with a message for each output parameter"""

    def __init__(
        self,
        message,
        errors=None,
        convergence_factors=None,
        *,
        exit_code=None,
        messages=(),
    ):
        super().__init__(message, exit_code=exit_code, messages=messages)
        self.errors = dict(errors or {})
        self.convergence_factors = dict(convergence_factors or {})

    @classmethod
    def for_outputs(
        cls,
        formula_errors,
        simulation_errors=None,
        convergence_factors=None,
        *,
        exit_code=None,
        messages=(),
    ):
        """Returns the error with a line for each output parameter

        Args:
            formula_errors: Dictionary with the message for each output
                parameter with an invalid formula.
            simulation_errors: Dictionary with the message for each output
                parameter with a failed simulation.
            convergence_factors: Dictionary with the convergence factor for
                each output parameter with a simulation that didn't converge.
            exit_code: Exit code of Sigma.
            messages: The messages of Sigma.
        """
        simulation_errors = simulation_errors or {}
        lines = [
            f"Output parameter {output.name!r} has an invalid formula: "
            f"{message}"
            for output, message in formula_errors.items()
        ]
        lines += [
            "The Monte Carlo simulation of output parameter "
            f"{output.name!r} failed: {message}"
            for output, message in simulation_errors.items()
        ]
        return cls(
            "\n".join(lines),
            {**formula_errors, **simulation_errors},
            convergence_factors,
            exit_code=exit_code,
            messages=messages,
        )


class FormulaError(_OutputParameterError):
    """An output parameter has an invalid formula

    Attributes:
        errors: Dictionary with the message for each output parameter. It also
            contains the simulations that failed for another reason.
        convergence_factors: Dictionary with the convergence factor for each
            output parameter with a simulation that didn't converge.
    """


class SimulationError(_OutputParameterError):
    """A Monte Carlo simulation failed

    Attributes:
        errors: Dictionary with the message for each output parameter.
        convergence_factors: Dictionary with the convergence factor for each
            output parameter with a simulation that didn't converge: the
            fraction of the required convergence that was reached (below 1).
            Output parameters that failed for another reason are not included.
    """


class ResultsNotAvailableError(SigmaError):
    """Results are read that don't exist or are outdated"""


class FileError(SigmaError):
    """A project, CSV or samples file can't be read or written"""


class SigmaWarning(UserWarning):
    """A problem that doesn't stop the method

    For example an object that Sigma skips when a project is loaded.
    """
