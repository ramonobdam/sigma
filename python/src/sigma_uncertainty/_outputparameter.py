# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The output parameters of a project"""

from ._errors import FormulaError, ResultsNotAvailableError
from ._projectobject import ProjectObject, checked_number, checked_text


class OutputParameter(ProjectObject):
    """An output parameter, calculated from the input parameters

    Sigma checks the values when the project is validated or calculated.

    Args:
        name: Unique, case-insensitive name.
        formula: Measurement function, with the names of the input parameters.
        unit: Unit of measurement.
        confidence: Level of confidence of the expanded uncertainty and the
            coverage interval (0 to 0.999).

    Raises:
        TypeError: A value has the wrong type.
    """

    __slots__ = (
        "_confidence",
        "_formula",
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
        # The last result and the data that it was calculated with, set by
        # Project
        self._result = None
        self._result_state = None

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
        """The measurement function"""
        return self._formula

    @formula.setter
    def formula(self, value):
        self._formula = checked_text("formula", value)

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
        if self._project is None:
            raise ValueError(
                f"Output parameter {self.name!r} doesn't belong to a project"
            )
        errors = self._project._calculate()
        if self in errors:
            raise FormulaError.for_outputs({self: errors[self]})
        return self._result

    def copy(self):
        """Returns a copy with a new id, without results and project"""
        return OutputParameter(
            self.name,
            self.formula,
            unit=self.unit,
            confidence=self.confidence,
        )
