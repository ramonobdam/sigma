# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Checks of the types of the values that the user gives"""

import operator


def checked_text(name, value):
    """Returns the value that must be text

    Whitespace at the start and end is removed, as in Sigma. Sigma checks the
    contents.

    Args:
        name: Name of the property or argument, for the error message.
        value: The value to check.

    Raises:
        TypeError: The value is not text.
    """
    if not isinstance(value, str):
        raise TypeError(f"{name} must be text, not {type(value).__name__}")
    return value.strip()


def checked_number(name, value):
    """Returns the value that must be a number, as float

    Sigma checks the range.

    Args:
        name: Name of the property or argument, for the error message.
        value: The value to convert, e.g. a number of NumPy.

    Raises:
        TypeError: The value is not a number.
    """
    # float() also accepts text, which is refused here
    if not isinstance(value, (str, bytes, bytearray)):
        try:
            return float(value)
        except TypeError:
            pass
    raise TypeError(f"{name} must be a number, not {type(value).__name__}")


def checked_whole_number(name, value):
    """Returns the value that must be a whole number, as int

    A float without decimals, such as 1e6, is also accepted. Sigma checks the
    range.

    Args:
        name: Name of the property or argument, for the error message.
        value: The value to convert.

    Raises:
        TypeError: The value is not a whole number.
    """
    if isinstance(value, float) and value.is_integer():
        return int(value)
    try:
        return operator.index(value)
    except TypeError:
        raise TypeError(
            f"{name} must be a whole number, not {value!r}"
        ) from None
