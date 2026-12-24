# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The functions that can be used in an expression

They have the same names and meaning as in the math module of Python. The
arguments are input parameters, expressions and numbers.
"""

from ._expression import function


def acos(x):
    """Returns the arc cosine of x, in radians"""
    return function("acos", x)


def acosh(x):
    """Returns the inverse hyperbolic cosine of x"""
    return function("acosh", x)


def asin(x):
    """Returns the arc sine of x, in radians"""
    return function("asin", x)


def asinh(x):
    """Returns the inverse hyperbolic sine of x"""
    return function("asinh", x)


def atan(x):
    """Returns the arc tangent of x, in radians"""
    return function("atan", x)


def atan2(y, x):
    """Returns the arc tangent of y / x in the correct quadrant, in radians"""
    return function("atan2", y, x)


def atanh(x):
    """Returns the inverse hyperbolic tangent of x"""
    return function("atanh", x)


def cos(x):
    """Returns the cosine of x, in radians"""
    return function("cos", x)


def cosh(x):
    """Returns the hyperbolic cosine of x"""
    return function("cosh", x)


def degrees(x):
    """Returns the angle x in degrees, from radians"""
    return function("rad2deg", x)


def erf(x):
    """Returns the error function of x"""
    return function("erf", x)


def erfc(x):
    """Returns the complementary error function of x: 1 - erf(x)"""
    return function("erfc", x)


def exp(x):
    """Returns e to the power of x"""
    return function("exp", x)


def expm1(x):
    """Returns exp(x) - 1, also accurate for a small x"""
    return function("expm1", x)


def hypot(x, y):
    """Returns the square root of x**2 + y**2"""
    return function("hypot", x, y)


def log(x):
    """Returns the natural logarithm of x"""
    return function("log", x)


def log10(x):
    """Returns the logarithm of x with base 10"""
    return function("log10", x)


def log1p(x):
    """Returns the natural logarithm of 1 + x, also accurate for a small x"""
    return function("log1p", x)


def log2(x):
    """Returns the logarithm of x with base 2"""
    return function("log2", x)


def max(x, y, *others):
    """Returns the largest of two or more arguments"""
    return function("max", x, y, *others)


def min(x, y, *others):
    """Returns the smallest of two or more arguments"""
    return function("min", x, y, *others)


def radians(x):
    """Returns the angle x in radians, from degrees"""
    return function("deg2rad", x)


def sin(x):
    """Returns the sine of x, in radians"""
    return function("sin", x)


def sinh(x):
    """Returns the hyperbolic sine of x"""
    return function("sinh", x)


def sqrt(x):
    """Returns the square root of x"""
    return function("sqrt", x)


def tan(x):
    """Returns the tangent of x, in radians"""
    return function("tan", x)


def tanh(x):
    """Returns the hyperbolic tangent of x"""
    return function("tanh", x)
