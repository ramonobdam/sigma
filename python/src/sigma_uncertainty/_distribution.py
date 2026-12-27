# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The probability distributions of the input parameters"""


class Distribution:
    """The names of the probability distributions

    For example, Distribution.UNIFORM is the same as "uniform".
    """

    NORMAL = "normal"
    UNIFORM = "uniform"
    TRIANGULAR = "triangular"
    ARCSINE = "arcsine"
    STUDENT_T = "student's t"
    NONE = "none"
