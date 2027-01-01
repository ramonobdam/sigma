# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2027 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The expressions of input parameters, for the formula of an output parameter
"""

import math

from ._checks import checked_number

# The order in which Sigma applies the operators, as in Python: a higher number
# goes first. An operand with a lower number needs parentheses.
_SUM = 1
_PRODUCT = 2
_NEGATIVE = 3
_POWER = 4
_ATOM = 5


class Operand:
    """Base class of the objects that can be used in an expression

    An operation doesn't calculate a value, but returns a new Expression.
    """

    __slots__ = ()

    def _expression(self):
        # Returns the object as an Expression
        raise NotImplementedError

    def __add__(self, other):
        return _binary(self, " + ", other, _SUM)

    def __radd__(self, other):
        if isinstance(other, (int, float)) and other == 0:
            # sum() starts with 0
            return self._expression()
        return _binary(other, " + ", self, _SUM)

    def __sub__(self, other):
        return _binary(self, " - ", other, _SUM)

    def __rsub__(self, other):
        return _binary(other, " - ", self, _SUM)

    def __mul__(self, other):
        return _binary(self, " * ", other, _PRODUCT)

    def __rmul__(self, other):
        return _binary(other, " * ", self, _PRODUCT)

    def __truediv__(self, other):
        return _binary(self, " / ", other, _PRODUCT)

    def __rtruediv__(self, other):
        return _binary(other, " / ", self, _PRODUCT)

    def __pow__(self, other):
        return _binary(self, "^", other, _POWER)

    def __rpow__(self, other):
        return _binary(other, "^", self, _POWER)

    def __neg__(self):
        operand = self._expression()
        return Expression(("-", *operand._parts_for(_POWER)), _NEGATIVE)

    def __pos__(self):
        return self._expression()

    def __abs__(self):
        return function("abs", self)


class Expression(Operand):
    """An expression of input parameters, e.g. x1 + x2

    It's created by an operation on an InputParameter or another Expression,
    or by a function such as sqrt(). It has no value: Sigma calculates the
    results of the output parameter that uses it. str() returns it as text in
    the syntax of Sigma, with the current names of the input parameters.

    Output parameters and numbers that are nan or infinite can't be used.
    """

    __slots__ = ("_parts", "_precedence")

    def __init__(self, parts, precedence):
        # The texts and InputParameter objects, in the order of the formula
        self._parts = tuple(parts)
        # The precedence of the last operation
        self._precedence = precedence

    def __repr__(self):
        return f"<Expression {self}>"

    def __str__(self):
        return "".join(
            part if isinstance(part, str) else part.name
            for part in self._parts
        )

    def _expression(self):
        return self

    def _inputs(self):
        # Returns the input parameters, each of them once
        return tuple(
            dict.fromkeys(
                part for part in self._parts if not isinstance(part, str)
            )
        )

    def _parts_for(self, precedence):
        # Returns the parts as an operand of an operation, with parentheses
        # when its own operation has a lower precedence
        if self._precedence < precedence:
            return ("(", *self._parts, ")")
        return self._parts


def parameter_expression(parameter):
    """Returns the Expression of a single input parameter

    Args:
        parameter: InputParameter object.
    """
    return Expression((parameter,), _ATOM)


def function(name, *arguments):
    """Returns the Expression of a function of Sigma

    Args:
        name: Name of the function in Sigma.
        *arguments: Input parameters, expressions and numbers.

    Raises:
        TypeError: An argument has another type.
        ValueError: A number is not finite.
    """
    parts = []
    for argument in arguments:
        parts += [", " if parts else f"{name}(", *_operand(argument)._parts]
    return Expression((*parts, ")"), _ATOM)


def _binary(left, operator, right, precedence):
    # Returns the Expression of an operation, or NotImplemented when an operand
    # has another type: Python then raises a TypeError
    try:
        left = _operand(left)
        right = _operand(right)
    except TypeError:
        return NotImplemented
    # Both operands of a power, and the right operand of the other operations,
    # also need parentheses with the same precedence, e.g. X1 - (X2 - X3)
    first = left._parts_for(_ATOM if precedence == _POWER else precedence)
    second = right._parts_for(precedence + 1)
    if second[0] == "-":
        # X1 - (-X2) instead of X1 - -X2
        second = ("(", *second, ")")
    return Expression((*first, operator, *second), precedence)


def _operand(value):
    # Returns an input parameter, expression or number as an Expression
    if isinstance(value, Operand):
        return value._expression()
    try:
        number = checked_number("number", value)
    except TypeError:
        raise TypeError(
            "An expression contains input parameters, expressions and "
            f"numbers, not {type(value).__name__}"
        ) from None
    if not math.isfinite(number):
        raise ValueError(
            f"A number in an expression must be finite, not {number}"
        )
    # repr() has all digits. Whole numbers are shown without decimals.
    text = repr(abs(number)).removesuffix(".0")
    if number < 0:
        return Expression(("-", text), _NEGATIVE)
    return Expression((text,), _ATOM)
