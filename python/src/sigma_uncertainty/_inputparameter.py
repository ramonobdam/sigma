# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2027 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The input parameters of a project"""

import math
import warnings

from . import _calculations
from ._checks import checked_number, checked_text
from ._distribution import Distribution
from ._errors import SigmaWarning
from ._expression import Operand, parameter_expression
from ._projectobject import ProjectObject

# The standard deviation of the Student's t-distribution is only finite for at
# least 3 degrees of freedom
_MIN_READINGS_MONTE_CARLO = 4


class InputParameter(ProjectObject, Operand):
    """An input parameter of the measurement functions

    It can be used in an expression for the formula of an output parameter,
    such as 2 * x1.

    Sigma checks the values when the project is validated or calculated.

    Args:
        name: Unique, case-insensitive name.
        estimate: Input estimate.
        standard_uncertainty: Standard uncertainty (0 or higher): the standard
            deviation of the distribution, or the scale for the Student's
            t-distribution.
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

    @classmethod
    def from_readings(
        cls, name, readings, *, unit="", distribution=Distribution.STUDENT_T
    ):
        """Creates an input parameter from repeated, independent readings

        The estimate is the mean, the standard uncertainty the experimental
        standard deviation of the mean, and the degrees of freedom the number
        of readings minus 1. With fewer than 4 readings and the Student's
        t-distribution, a SigmaWarning is given: a Monte Carlo simulation isn't
        reliable then.

        Args:
            name: Unique, case-insensitive name.
            readings: Two or more numbers, e.g. a list or NumPy array.
            unit: Unit of measurement.
            distribution: Probability distribution, one of the names in
                Distribution.

        Raises:
            TypeError: A value has the wrong type.
            ValueError: There are fewer than 2 readings, a reading is not
                finite or a calculated value is too large for a float.
        """
        estimate, standard_uncertainty, dof = _calculations.from_readings(
            readings
        )
        parameter = cls(
            name,
            estimate,
            standard_uncertainty,
            unit=unit,
            distribution=distribution,
            dof=dof,
        )
        if (
            dof + 1 < _MIN_READINGS_MONTE_CARLO
            and parameter.distribution == Distribution.STUDENT_T
        ):
            # The line that calls from_readings()
            warnings.warn(
                f"{parameter.name!r} has fewer than "
                f"{_MIN_READINGS_MONTE_CARLO} readings: a Monte Carlo "
                "simulation with the Student's t-distribution isn't reliable",
                SigmaWarning,
                stacklevel=2,
            )
        return parameter

    @classmethod
    def from_half_width(
        cls,
        name,
        estimate,
        half_width,
        *,
        distribution,
        unit="",
        dof=math.inf,
    ):
        """Creates an input parameter from the half-width of its distribution

        Args:
            name: Unique, case-insensitive name.
            estimate: Input estimate.
            half_width: Half-width of the distribution (0 or higher).
            distribution: Probability distribution: uniform, triangular or
                arcsine.
            unit: Unit of measurement.
            dof: Degrees of freedom, a whole number from 1 to 1,000,000 or
                math.inf.

        Raises:
            TypeError: A value has the wrong type.
            ValueError: The distribution has no limits, the half-width is
                negative or nan, or a calculated value is too large for a
                float.
        """
        return cls(
            name,
            estimate,
            _calculations.from_half_width(half_width, distribution),
            unit=unit,
            distribution=distribution,
            dof=dof,
        )

    @classmethod
    def from_limits(
        cls,
        name,
        lower_limit,
        upper_limit,
        *,
        distribution,
        unit="",
        dof=math.inf,
    ):
        """Creates an input parameter from the limits of its distribution

        The estimate is the midpoint of the limits.

        Args:
            name: Unique, case-insensitive name.
            lower_limit: Lower limit of the distribution.
            upper_limit: Upper limit of the distribution.
            distribution: Probability distribution: uniform, triangular or
                arcsine.
            unit: Unit of measurement.
            dof: Degrees of freedom, a whole number from 1 to 1,000,000 or
                math.inf.

        Raises:
            TypeError: A value has the wrong type.
            ValueError: The distribution has no limits, the upper limit is
                lower than the lower limit, a limit is nan or a calculated
                value is too large for a float.
        """
        estimate, standard_uncertainty = _calculations.from_limits(
            lower_limit, upper_limit, distribution
        )
        return cls(
            name,
            estimate,
            standard_uncertainty,
            unit=unit,
            distribution=distribution,
            dof=dof,
        )

    @classmethod
    def from_expanded_uncertainty(
        cls,
        name,
        estimate,
        expanded_uncertainty,
        *,
        coverage_factor=None,
        confidence=None,
        unit="",
        distribution=Distribution.NORMAL,
        dof=math.inf,
    ):
        """Creates an input parameter from an expanded uncertainty

        Either the coverage factor or the level of confidence is needed. With
        the level of confidence, the distribution is normal with infinite
        degrees of freedom.

        Args:
            name: Unique, case-insensitive name.
            estimate: Input estimate.
            expanded_uncertainty: Half-width of the interval, U for ± U (0 or
                higher).
            coverage_factor: Coverage factor (higher than 0).
            confidence: Level of confidence (higher than 0, at most 0.999).
            unit: Unit of measurement.
            distribution: Probability distribution, one of the names in
                Distribution.
            dof: Degrees of freedom, a whole number from 1 to 1,000,000 or
                math.inf.

        Raises:
            TypeError: A value has the wrong type.
            ValueError: Both coverage_factor and confidence are given, or
                neither of them, a value is out of range, confidence is
                combined with another distribution or finite degrees of
                freedom, or a calculated value is too large for a float.
        """
        parameter = cls(
            name,
            estimate,
            _calculations.from_expanded_uncertainty(
                expanded_uncertainty, coverage_factor, confidence
            ),
            unit=unit,
            distribution=distribution,
            dof=dof,
        )
        if confidence is not None and (
            parameter.distribution != Distribution.NORMAL
            or parameter.dof != math.inf
        ):
            raise ValueError(
                "confidence needs the normal distribution with infinite "
                "degrees of freedom: use coverage_factor instead"
            )
        return parameter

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
