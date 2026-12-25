# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The calculations of the values of an input parameter

These are the same as in the input parameter window of Sigma. The command line
of Sigma doesn't have them.
"""

import math
import statistics

from ._checks import checked_number, checked_text
from ._distribution import Distribution

# The half-width divided by the standard uncertainty, for the distributions
# with limits
_HALF_WIDTH_FACTORS = {
    Distribution.UNIFORM: math.sqrt(3),
    Distribution.TRIANGULAR: math.sqrt(6),
    Distribution.ARCSINE: math.sqrt(2),
}

# The highest level of confidence in Sigma
_MAX_CONFIDENCE = 0.999


def from_readings(readings):
    """Calculates the values from repeated, independent readings

    Args:
        readings: Two or more numbers.

    Returns:
        A tuple with the estimate, the standard uncertainty and the degrees of
        freedom.

    Raises:
        TypeError: A reading is not a number.
        ValueError: There are fewer than 2 readings, a reading is not finite or
            the result is too large.
    """
    readings = [checked_number("A reading", reading) for reading in readings]
    number = len(readings)
    if number < 2:
        raise ValueError(f"At least 2 readings are needed, not {number}")
    for reading in readings:
        if not math.isfinite(reading):
            raise ValueError(f"A reading must be finite, not {reading}")
    # The differences with the first reading are used to limit the rounding
    # errors: equal readings give a standard uncertainty of exactly 0
    offset = readings[0]
    differences = [reading - offset for reading in readings]
    mean = sum(differences) / number
    variance = sum(
        (difference - mean) * (difference - mean)
        for difference in differences
    ) / (number - 1)
    return (
        _finite(offset + mean),
        _finite(math.sqrt(variance / number)),
        number - 1,
    )


def from_half_width(half_width, distribution):
    """Calculates the standard uncertainty from the half-width

    Args:
        half_width: Half of the width of the distribution (0 or higher).
        distribution: Name of a distribution with limits.

    Raises:
        TypeError: A value has the wrong type.
        ValueError: The distribution has no limits, the half-width is negative
            or nan, or the result is too large.
    """
    half_width = checked_number("half_width", half_width)
    distribution = checked_text("distribution", distribution)
    if distribution not in _HALF_WIDTH_FACTORS:
        raise ValueError(f"The distribution {distribution!r} has no limits")
    # The condition is also true for nan, as in the other functions
    if not half_width >= 0:
        raise ValueError(
            f"The half-width must be 0 or higher, not {half_width}"
        )
    return _finite(half_width / _HALF_WIDTH_FACTORS[distribution])


def from_limits(lower_limit, upper_limit, distribution):
    """Calculates the values from the limits of a distribution

    Args:
        lower_limit: Lower limit of the distribution.
        upper_limit: Upper limit of the distribution.
        distribution: Name of a distribution with limits.

    Returns:
        A tuple with the estimate and the standard uncertainty.

    Raises:
        TypeError: A value has the wrong type.
        ValueError: The distribution has no limits, the upper limit is lower
            than the lower limit, a limit is nan or the result is too large.
    """
    lower_limit = checked_number("lower_limit", lower_limit)
    upper_limit = checked_number("upper_limit", upper_limit)
    if not upper_limit >= lower_limit:
        raise ValueError(
            f"The upper limit ({upper_limit}) must not be lower than the "
            f"lower limit ({lower_limit})"
        )
    standard_uncertainty = from_half_width(
        (upper_limit - lower_limit) / 2, distribution
    )
    return _finite((lower_limit + upper_limit) / 2), standard_uncertainty


def from_expanded_uncertainty(
    expanded_uncertainty, coverage_factor, confidence
):
    """Calculates the standard uncertainty from an expanded uncertainty

    Args:
        expanded_uncertainty: Half of the width of the interval (0 or higher).
        coverage_factor: Coverage factor (higher than 0), or None.
        confidence: Level of confidence of an interval of the normal
            distribution (higher than 0, at most 0.999), or None.

    Raises:
        TypeError: A value has the wrong type.
        ValueError: Both coverage_factor and confidence are given, or neither
            of them, a value is out of range, or the result is too large.
    """
    expanded_uncertainty = checked_number(
        "expanded_uncertainty", expanded_uncertainty
    )
    if (coverage_factor is None) == (confidence is None):
        raise ValueError("Give either coverage_factor or confidence")
    if not expanded_uncertainty >= 0:
        raise ValueError(
            "The expanded uncertainty must be 0 or higher, not "
            f"{expanded_uncertainty}"
        )
    if confidence is None:
        coverage_factor = checked_number("coverage_factor", coverage_factor)
        if not coverage_factor > 0:
            raise ValueError(
                "The coverage factor must be higher than 0, not "
                f"{coverage_factor}"
            )
    else:
        confidence = checked_number("confidence", confidence)
        if not 0 < confidence <= _MAX_CONFIDENCE:
            raise ValueError(
                "The level of confidence must be higher than 0 and at most "
                f"{_MAX_CONFIDENCE}, not {confidence}"
            )
        coverage_factor = statistics.NormalDist().inv_cdf(
            (1 + confidence) / 2
        )
        if coverage_factor == 0:
            # The level of confidence is almost 0
            return _finite(math.inf)
    return _finite(expanded_uncertainty / coverage_factor)


def _finite(value):
    # Returns the value, or raises an error if it's not finite
    if not math.isfinite(value):
        raise ValueError("The result is too large")
    return value
