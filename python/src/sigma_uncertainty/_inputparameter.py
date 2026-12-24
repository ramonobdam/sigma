# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The input parameters of a project"""

import math

from ._checks import checked_number, checked_text
from ._distribution import Distribution
from ._expression import Operand, parameter_expression
from ._projectobject import ProjectObject


class InputParameter(ProjectObject, Operand):
    """An input parameter of the measurement functions

    It can be used in an expression for the formula of an output parameter,
    such as 2 * x1.

    Sigma checks the values when the project is validated or calculated.

    Args:
        name: Unique, case-insensitive name.
        estimate: Input estimate.
        standard_uncertainty: Standard uncertainty (0 or higher).
        unit: Unit of measurement.
        distribution: Probability distribution, one of the names in
            Distribution.
        dof: Degrees of freedom, a whole number from 1 to 1,000,000 or math.inf.

    Raises:
        TypeError: A value has the wrong type.
    """

    __slots__ = (
        "_distribution",
        "_dof",
        "_estimate",
        "_name",
        "_standard_uncertainty",
        "_unit",
    )

    def __init__(
        self,
        name,
        estimate=0,
        standard_uncertainty=1,
        *,
        unit="",
        distribution=Distribution.NORMAL,
        dof=math.inf,
    ):
        super().__init__()
        self.name = name
        self.estimate = estimate
        self.standard_uncertainty = standard_uncertainty
        self.unit = unit
        self.distribution = distribution
        self.dof = dof

    def __repr__(self):
        return (
            f"InputParameter({self.name!r}, {self.estimate!r}, "
            f"{self.standard_uncertainty!r}, unit={self.unit!r}, "
            f"distribution={self.distribution!r}, dof={self.dof!r})"
        )

    @property
    def name(self):
        """The name, which is unique and case-insensitive in a project"""
        return self._name

    @name.setter
    def name(self, value):
        self._name = checked_text("name", value)

    @property
    def estimate(self):
        """The input estimate"""
        return self._estimate

    @estimate.setter
    def estimate(self, value):
        self._estimate = checked_number("estimate", value)

    @property
    def standard_uncertainty(self):
        """The standard uncertainty"""
        return self._standard_uncertainty

    @standard_uncertainty.setter
    def standard_uncertainty(self, value):
        self._standard_uncertainty = checked_number(
            "standard_uncertainty", value
        )

    @property
    def unit(self):
        """The unit of measurement"""
        return self._unit

    @unit.setter
    def unit(self, value):
        self._unit = checked_text("unit", value)

    @property
    def distribution(self):
        """The name of the probability distribution, see Distribution"""
        return self._distribution

    @distribution.setter
    def distribution(self, value):
        self._distribution = checked_text("distribution", value)

    @property
    def dof(self):
        """The degrees of freedom, math.inf if infinite"""
        return self._dof

    @dof.setter
    def dof(self, value):
        self._dof = checked_number("dof", value)

    def copy(self):
        """Returns a copy with a new id that doesn't belong to a project"""
        return InputParameter(
            self.name,
            self.estimate,
            self.standard_uncertainty,
            unit=self.unit,
            distribution=self.distribution,
            dof=self.dof,
        )

    def _expression(self):
        return parameter_expression(self)
