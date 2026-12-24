# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Measurement uncertainty calculations with Sigma

The module describes a project with Python objects, runs the Sigma program in
the background and puts the results in the objects.
"""

from ._correlation import Correlation
from ._distribution import Distribution
from ._errors import (
    FormulaError,
    ProjectFileError,
    ResultsNotAvailableError,
    SigmaError,
    SigmaNotFoundError,
    SigmaVersionError,
    SigmaWarning,
    SimulationError,
    ValidationError,
)
from ._executable import get_executable, set_executable, sigma_version
from ._expression import Expression
from ._functions import (
    acos,
    acosh,
    asin,
    asinh,
    atan,
    atan2,
    atanh,
    cos,
    cosh,
    degrees,
    erf,
    erfc,
    exp,
    expm1,
    hypot,
    log,
    log10,
    log1p,
    log2,
    max,
    min,
    radians,
    sin,
    sinh,
    sqrt,
    tan,
    tanh,
)
from ._inputparameter import InputParameter
from ._montecarloresult import Histogram, MonteCarloResult
from ._outputparameter import OutputParameter
from ._project import Project
from ._result import BudgetComponent, Result
from ._settings import Settings

__version__ = "0.1.0"

# Without min() and max(), so that "from sigma_uncertainty import *" doesn't
# replace these functions of Python
__all__ = [
    "BudgetComponent",
    "Correlation",
    "Distribution",
    "Expression",
    "FormulaError",
    "Histogram",
    "InputParameter",
    "MonteCarloResult",
    "OutputParameter",
    "Project",
    "ProjectFileError",
    "Result",
    "ResultsNotAvailableError",
    "Settings",
    "SigmaError",
    "SigmaNotFoundError",
    "SigmaVersionError",
    "SigmaWarning",
    "SimulationError",
    "ValidationError",
    "acos",
    "acosh",
    "asin",
    "asinh",
    "atan",
    "atan2",
    "atanh",
    "cos",
    "cosh",
    "degrees",
    "erf",
    "erfc",
    "exp",
    "expm1",
    "get_executable",
    "hypot",
    "log",
    "log10",
    "log1p",
    "log2",
    "radians",
    "set_executable",
    "sigma_version",
    "sin",
    "sinh",
    "sqrt",
    "tan",
    "tanh",
]
