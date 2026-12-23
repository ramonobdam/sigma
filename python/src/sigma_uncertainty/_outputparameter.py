# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The output parameters of a project"""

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

    __slots__ = ("_confidence", "_formula", "_name", "_unit")

    def __init__(self, name, formula, *, unit="", confidence=0.95):
        super().__init__()
        self.name = name
        self.formula = formula
        self.unit = unit
        self.confidence = confidence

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

    def copy(self):
        """Returns a copy with a new id, without results and project"""
        return OutputParameter(
            self.name,
            self.formula,
            unit=self.unit,
            confidence=self.confidence,
        )
