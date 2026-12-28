# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Conversion to and from the JSON format of Sigma, and the validation"""

import math
import uuid

from ._correlation import Correlation
from ._errors import ValidationError
from ._inputparameter import InputParameter
from ._outputparameter import OutputParameter

# The properties that Sigma can correct, for each class
_PROPERTIES = {
    InputParameter: (
        "name",
        "estimate",
        "standard_uncertainty",
        "unit",
        "distribution",
        "dof",
    ),
    Correlation: ("coefficient",),
    OutputParameter: ("name", "formula", "unit", "confidence"),
}


def to_data(objects, formulas=None):
    """Returns the objects of a project as a dictionary in the JSON format

    Args:
        objects: The InputParameter, Correlation and OutputParameter objects.
        formulas: Dictionary with the text that replaces the formula of an
            output parameter, or None.

    Raises:
        ValidationError: A value can't be sent to Sigma, e.g. nan.
    """
    formulas = formulas or {}
    _check_values(objects)
    return {
        "inputParameters": [
            {
                "Id": _id_text(item),
                "name": item.name,
                "unit": item.unit,
                "nominalValue": item.estimate,
                "stdUncertainty": item.standard_uncertainty,
                "distribution": item.distribution,
                "DOFInfinite": math.isinf(item.dof),
                "DOF": 1 if math.isinf(item.dof) else int(item.dof),
            }
            for item in objects
            if isinstance(item, InputParameter)
        ],
        "correlations": [
            {
                "Id": _id_text(item),
                "IdInputParameterA": _id_text(item.input_a),
                "IdInputParameterB": _id_text(item.input_b),
                "correlation": item.coefficient,
            }
            for item in objects
            if isinstance(item, Correlation)
        ],
        "outputParameters": [
            {
                "Id": _id_text(item),
                "name": item.name,
                "unit": item.unit,
                "formula": formulas.get(item, str(item.formula)),
                "confidence": item.confidence,
                **_monte_carlo_data(item),
            }
            for item in objects
            if isinstance(item, OutputParameter)
        ],
    }


def from_data(data):
    """Returns new objects that have the ids in the data

    Args:
        data: Dictionary in the JSON format, as printed by Sigma: each object
            has a unique id.
    """
    objects = []
    inputs = {}
    for item in data["inputParameters"]:
        parameter = InputParameter(
            item["name"],
            item["nominalValue"],
            item["stdUncertainty"],
            unit=item["unit"],
            distribution=item["distribution"],
            dof=math.inf if item["DOFInfinite"] else item["DOF"],
        )
        parameter._id = uuid.UUID(item["Id"])
        inputs[parameter.id] = parameter
        objects.append(parameter)

    for item in data["correlations"]:
        correlation = Correlation(
            inputs[uuid.UUID(item["IdInputParameterA"])],
            inputs[uuid.UUID(item["IdInputParameterB"])],
            item["correlation"],
        )
        correlation._id = uuid.UUID(item["Id"])
        objects.append(correlation)

    for item in data["outputParameters"]:
        output = OutputParameter(
            item["name"],
            item["formula"],
            unit=item["unit"],
            confidence=item["confidence"],
        )
        output._id = uuid.UUID(item["Id"])
        objects.append(output)
    return objects


def compare(objects, data, messages=(), formulas=None):
    """Checks that Sigma didn't skip or correct any of the objects

    Args:
        objects: The objects that were sent to Sigma.
        data: Dictionary in the JSON format that Sigma returned.
        messages: The messages of Sigma, for the error.
        formulas: The same as for to_data().

    Raises:
        ValidationError: An object was skipped or corrected.
    """
    formulas = formulas or {}
    returned = {(type(item), item.id): item for item in from_data(data)}
    problems = []
    invalid = []
    for item in objects:
        other = returned.get((type(item), item.id))
        if other is None:
            changes = ["skipped by Sigma"]
        else:
            changes = []
            for name in _PROPERTIES[type(item)]:
                value = getattr(item, name)
                if name == "formula":
                    value = formulas.get(item, str(value))
                if value != getattr(other, name):
                    changes.append(
                        f"{name} {value!r} was changed to "
                        f"{getattr(other, name)!r}"
                    )
        if changes:
            invalid.append(item)
            problems += [f"{item!r}: {change}" for change in changes]
    if invalid:
        raise ValidationError(
            "\n".join(("The project data is not valid", *problems, *messages)),
            invalid,
            messages,
        )


def _check_values(objects):
    # Finds the values that JSON doesn't support, and degrees of freedom with
    # decimals, which Sigma would replace by another value
    problems = []
    invalid = []
    for item in objects:
        changes = []
        for name in _PROPERTIES[type(item)]:
            value = getattr(item, name)
            if name == "dof":
                if value != math.inf and not value.is_integer():
                    changes.append(
                        f"dof must be a whole number or math.inf, not {value}"
                    )
            elif isinstance(value, float) and not math.isfinite(value):
                changes.append(f"{name} must be a finite number, not {value}")
        if changes:
            invalid.append(item)
            problems += [f"{item!r}: {change}" for change in changes]
    if invalid:
        raise ValidationError(
            "\n".join(("The project data is not valid", *problems)), invalid
        )


def _id_text(item):
    # Returns the id with braces, as in Sigma
    return f"{{{item.id}}}"


def _monte_carlo_data(output):
    # Returns a dictionary with the Monte Carlo results. It's empty if they
    # don't exist or are outdated.
    if output.has_monte_carlo:
        return {"monteCarlo": output._monte_carlo_data}
    return {}
