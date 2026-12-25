# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The results of a Monte Carlo simulation"""

import dataclasses

from ._result import number_from_json


@dataclasses.dataclass(frozen=True)
class Histogram:
    """The histogram of the simulated output values

    Attributes:
        values: Tuple with the fraction of the samples in each bin.
        edges: Tuple with the limits of the bins, one more than the values.
    """

    values: tuple
    edges: tuple


@dataclasses.dataclass(frozen=True)
class MonteCarloResult:
    """The results of a Monte Carlo simulation that converged

    Attributes:
        estimate: Output estimate, the mean of the output values.
        standard_uncertainty: Standard uncertainty, the standard deviation of
            the output values.
        interval: Tuple with the lower and upper bound of the coverage
            interval.
        confidence: Level of confidence that was used.
        numerical_tolerance: Numerical tolerance of the standard uncertainty.
        status: Status message of Sigma, with the number of function
            evaluations.
        histogram: Histogram of the output values, not shown by print().
    """

    estimate: float
    standard_uncertainty: float
    interval: tuple
    confidence: float
    numerical_tolerance: float
    status: str
    histogram: Histogram = dataclasses.field(repr=False)

    @property
    def expanded_uncertainty(self):
        """The lower and upper bound of the interval minus the estimate

        A tuple with two numbers, because the interval can be asymmetric. The
        first one is normally negative.
        """
        lower, upper = self.interval
        return (lower - self.estimate, upper - self.estimate)


def monte_carlo_result_from_data(data, confidence):
    """Returns the MonteCarloResult in the JSON data

    Args:
        data: The monteCarlo object of an output parameter in the JSON format,
            with valid results.
        confidence: Level of confidence of the output parameter.
    """
    values = tuple(number_from_json(value) for value in data["histogramValues"])
    x_min = number_from_json(data["histogramXMin"])
    x_max = number_from_json(data["histogramXMax"])
    edges = (
        x_min + (x_max - x_min) * index / len(values)
        for index in range(len(values))
    )
    return MonteCarloResult(
        estimate=number_from_json(data["mean"]),
        standard_uncertainty=number_from_json(data["stdDeviation"]),
        interval=(
            number_from_json(data["lowerBound"]),
            number_from_json(data["higherBound"]),
        ),
        confidence=float(confidence),
        numerical_tolerance=number_from_json(data["numericalTolerance"]),
        status=data["status"],
        histogram=Histogram(values=values, edges=(*edges, x_max)),
    )
