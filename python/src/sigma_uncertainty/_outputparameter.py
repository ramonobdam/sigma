# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2027 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The output parameters of a project"""

from ._checks import checked_number, checked_text
from ._errors import FormulaError, ResultsNotAvailableError
from ._expression import Expression, Operand
from ._projectobject import ProjectObject
from ._runner import Deadline
from ._samplesexport import SamplesExport
from ._settings import monte_carlo_settings


class OutputParameter(ProjectObject):
    """An output parameter, calculated from the input parameters

    Sigma checks the values when the project is validated or calculated.

    Args:
        name: Unique, case-insensitive name.
        formula: Measurement function: an Expression of input parameters, such
            as x1 + x2, or text with their names.
        unit: Unit of measurement.
        confidence: Level of confidence of the expanded uncertainty and the
            coverage interval (0 to 0.999).

    Raises:
        TypeError: A value has the wrong type.
    """

    __slots__ = (
        "_confidence",
        "_formula",
        "_monte_carlo",
        "_monte_carlo_data",
        "_monte_carlo_state",
        "_name",
        "_result",
        "_result_state",
        "_unit",
    )

    def __init__(self, name, formula, *, unit="", confidence=0.95):
        super().__init__()
        self.name = name
        self.formula = formula
        self.unit = unit
        self.confidence = confidence
        self._clear_results()

    def __repr__(self):
        return (
            f"OutputParameter({self.name!r}, {str(self.formula)!r}, "
            f"unit={self.unit!r}, confidence={self.confidence!r})"
        )

    @property
    def name(self):
        """The name, which is unique and case-insensitive in a project"""
        return self._name

    @name.setter
    def name(self, value):
        self._name = checked_text("name", value)

    @property
    def formula(self):
        """The measurement function, an Expression or text"""
        return self._formula

    @formula.setter
    def formula(self, value):
        if isinstance(value, Operand):
            self._formula = value._expression()
        elif isinstance(value, str):
            self._formula = checked_text("formula", value)
        else:
            raise TypeError(
                "formula must be an expression or text, not "
                f"{type(value).__name__}"
            )

    @property
    def unit(self):
        """The unit of measurement"""
        return self._unit

    @unit.setter
    def unit(self, value):
        self._unit = checked_text("unit", value)

    @property
    def confidence(self):
        """The level of confidence"""
        return self._confidence

    @confidence.setter
    def confidence(self, value):
        self._confidence = checked_number("confidence", value)

    @property
    def has_result(self):
        """True if result is available and not outdated"""
        if self._result is None:
            return False
        state = self._project._gum_state(self, self._result)
        return state == self._result_state

    @property
    def result(self):
        """The GUM results, a Result object

        Raises:
            ResultsNotAvailableError: The results are not calculated yet, or
                outdated because of a change in the project.
        """
        if self.has_result:
            return self._result
        reason = "not available" if self._result is None else "outdated"
        raise ResultsNotAvailableError(
            f"The GUM results of output parameter {self.name!r} are "
            f"{reason}: use calculate() first"
        )

    @property
    def has_monte_carlo(self):
        """True if monte_carlo is available and not outdated"""
        if self._monte_carlo is None:
            return False
        input_ids, state = self._monte_carlo_state
        return state == self._project._output_state(self, input_ids)

    @property
    def monte_carlo(self):
        """The Monte Carlo results, a MonteCarloResult object

        Raises:
            ResultsNotAvailableError: The simulation has not run yet or
                failed, or its results are outdated because of a change in the
                project.
        """
        if self.has_monte_carlo:
            return self._monte_carlo
        reason = "not available" if self._monte_carlo is None else "outdated"
        raise ResultsNotAvailableError(
            f"The Monte Carlo results of output parameter {self.name!r} are "
            f"{reason}: use run_monte_carlo() first"
        )

    def calculate(self):
        """Calculates the GUM results and returns the Result object

        The results of the other output parameters are calculated as well.
        Their invalid formulas are ignored.

        Raises:
            ValueError: The output parameter doesn't belong to a project.
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            FormulaError: The formula is invalid.
            SigmaError: Sigma can't be used.
        """
        self._calculate()
        return self._result

    def run_monte_carlo(
        self,
        *,
        digits=None,
        batch_size=None,
        max_batches=None,
        samples_file=None,
        timeout=None,
    ):
        """Runs the Monte Carlo simulation and returns the MonteCarloResult

        The GUM results of all output parameters are calculated as well. The
        data and the formula are checked before the simulation starts.

        Args:
            digits: Replaces mc_digits of the settings for this call.
            batch_size: Replaces mc_batch_size of the settings for this call.
            max_batches: Replaces mc_max_batches of the settings for this
                call.
            samples_file: CSV file for the Monte Carlo samples. An existing file
                is replaced when the simulation has succeeded.
            timeout: Maximum time in seconds.

        Raises:
            TypeError: A value has the wrong type.
            ValueError: The output parameter doesn't belong to a project, or
                timeout is not positive.
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            FormulaError: The formula is invalid.
            SimulationError: The simulation failed, e.g. because it didn't
                converge.
            FileError: The samples can't be exported.
            TimeoutError: The timeout is exceeded. This call gives no Monte
                Carlo results, but those of an earlier call are kept.
            SigmaError: Sigma can't be used.
        """
        self._check_project()
        deadline = Deadline(timeout)
        samples = SamplesExport(file=samples_file)
        settings = monte_carlo_settings(
            self._project.settings, digits, batch_size, max_batches
        )
        self._calculate(settings, deadline)
        self._project._run_monte_carlo(
            [self], settings, f"--run={self.name}", samples, deadline
        )
        return self._monte_carlo

    def copy(self):
        """Returns a copy with a new id that doesn't belong to a project

        The copy has no results. If its formula is an expression, it still
        refers to the same input parameters.
        """
        return OutputParameter(
            self.name,
            self.formula,
            unit=self.unit,
            confidence=self.confidence,
        )

    def _calculate(self, settings=None, deadline=None):
        # Calculates the GUM results of all output parameters. Only the invalid
        # formula of this one raises an error.
        self._check_project()
        errors = self._project._calculate(settings, deadline)
        if self in errors:
            raise FormulaError.for_outputs({self: errors[self]})

    def _foreign_inputs(self):
        # Returns the input parameters in the expression that don't belong to
        # the project. Text only has names, which Sigma checks.
        if not isinstance(self._formula, Expression):
            return ()
        return tuple(
            item
            for item in self._formula._inputs()
            if item._project is not self._project
        )

    def _check_project(self):
        if self._project is None:
            raise ValueError(
                f"Output parameter {self.name!r} doesn't belong to a project"
            )

    def _clear_results(self):
        # The results are set by Project, with the data that they were
        # calculated with. The state of the Monte Carlo results starts with the
        # ids of the input parameters in the formula. The data in the JSON
        # format is kept for Sigma, e.g. to save the project.
        self._result = None
        self._result_state = None
        self._monte_carlo = None
        self._monte_carlo_data = None
        self._monte_carlo_state = None
