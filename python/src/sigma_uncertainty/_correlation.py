# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The correlations between the input parameters of a project"""

from ._checks import checked_number
from ._inputparameter import InputParameter
from ._projectobject import ProjectObject


class Correlation(ProjectObject):
    """The correlation between two input parameters

    Args:
        input_a: First InputParameter.
        input_b: Second InputParameter.
        coefficient: Correlation coefficient (-1 to 1).

    Raises:
        TypeError: A value has the wrong type.
    """

    __slots__ = ("_coefficient", "_input_a", "_input_b")

    def __init__(self, input_a, input_b, coefficient):
        super().__init__()
        for value in (input_a, input_b):
            if not isinstance(value, InputParameter):
                raise TypeError(
                    "A correlation needs two InputParameter objects, not "
                    f"{type(value).__name__}"
                )
        self._input_a = input_a
        self._input_b = input_b
        self.coefficient = coefficient

    def __copy__(self):
        raise TypeError(
            "A correlation can't be copied: create a new Correlation for the "
            "copied input parameters"
        )

    def __repr__(self):
        return (
            f"Correlation({self.input_a.name!r}, {self.input_b.name!r}, "
            f"{self.coefficient!r})"
        )

    @property
    def input_a(self):
        """The first input parameter"""
        return self._input_a

    @property
    def input_b(self):
        """The second input parameter"""
        return self._input_b

    @property
    def coefficient(self):
        """The correlation coefficient"""
        return self._coefficient

    @coefficient.setter
    def coefficient(self, value):
        self._coefficient = checked_number("coefficient", value)
