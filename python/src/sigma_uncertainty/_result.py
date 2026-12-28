# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The results of the GUM uncertainty framework"""

import dataclasses
import math
import uuid


@dataclasses.dataclass(frozen=True)
class BudgetComponent:
    """One row of the uncertainty budget, for an input parameter

    The contributions are fractions of the combined variance: 0.25 means 25%.
    They are nan when the combined standard uncertainty is 0 or nan.

    Attributes:
        input_id: The id of the input parameter.
        name: Name of the input parameter when the result was calculated.
        sensitivity: Sensitivity coefficient, nan if undefined.
        uncertainty: Uncertainty component, nan if the sensitivity is
            undefined.
        variance_contribution: Contribution of its own variance.
        correlation_contribution: Contribution of its correlations, which can
            be negative.
        total_contribution: The sum of both contributions.
    """

    input_id: uuid.UUID
    name: str
    sensitivity: float
    uncertainty: float
    variance_contribution: float
    correlation_contribution: float
    total_contribution: float


@dataclasses.dataclass(frozen=True)
class Result:
    """The GUM results of an output parameter

    When the sensitivity of an input parameter is undefined at its input
    estimate, only the estimate, the confidence and the budget have a value:
    the other results are nan.

    Attributes:
        estimate: Output estimate.
        standard_uncertainty: Combined standard uncertainty.
        effective_dof: Effective degrees of freedom, math.inf if infinite.
        coverage_factor: Coverage factor.
        expanded_uncertainty: Expanded uncertainty.
        confidence: Level of confidence that was used.
        budget: Tuple with a BudgetComponent for each input parameter in the
            formula.
    """

    estimate: float
    standard_uncertainty: float
    effective_dof: float
    coverage_factor: float
    expanded_uncertainty: float
    confidence: float
    budget: tuple

    @property
    def interval(self):
        """The lower and upper bound of the coverage interval

        The estimate ± expanded_uncertainty.
        """
        return (
            self.estimate - self.expanded_uncertainty,
            self.estimate + self.expanded_uncertainty,
        )


def result_from_data(data, input_names):
    """Returns the Result in the data of an output parameter

    Args:
        data: Output parameter in the JSON format of --results-json, with
            valid results.
        input_names: Dictionary with the names of the input parameters by id.
    """
    results = data["results"]
    standard_uncertainty = number_from_json(results["standardUncertainty"])
    effective_dof = number_from_json(results["effectiveDOF"])
    if math.isnan(effective_dof) and not math.isnan(standard_uncertainty):
        # JSON has no infinity
        effective_dof = math.inf
    return Result(
        estimate=number_from_json(results["estimate"]),
        standard_uncertainty=standard_uncertainty,
        effective_dof=effective_dof,
        coverage_factor=number_from_json(results["coverageFactor"]),
        expanded_uncertainty=number_from_json(results["expandedUncertainty"]),
        confidence=float(data["confidence"]),
        budget=tuple(
            _component_from_data(component, input_names)
            for component in results["components"]
        ),
    )


def _component_from_data(data, input_names):
    input_id = uuid.UUID(data["IdInputParameter"])
    return BudgetComponent(
        input_id=input_id,
        name=input_names[input_id],
        sensitivity=number_from_json(data["sensitivity"]),
        uncertainty=number_from_json(data["component"]),
        variance_contribution=number_from_json(data["varianceContribution"]),
        correlation_contribution=number_from_json(
            data["correlationContribution"]
        ),
        total_contribution=number_from_json(data["totalContribution"]),
    )


def number_from_json(value):
    """Returns a number in the JSON data as float

    Numbers that aren't finite are null in JSON, which is None in Python.
    """
    return math.nan if value is None else float(value)
