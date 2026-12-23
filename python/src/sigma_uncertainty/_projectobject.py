# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The base class of the objects of a project, and the type checks"""

import uuid


class ProjectObject:
    """Base class of the objects that can be added to a project

    The classes have __slots__, so setting a property that doesn't exist, e.g.
    because of a typing error, raises an AttributeError.
    """

    __slots__ = ("_id", "_project")

    def __init__(self):
        self._id = uuid.uuid4()
        # The project that the object belongs to, set by Project
        self._project = None

    @property
    def id(self):
        """The uuid.UUID that identifies the object"""
        return self._id


def checked_text(name, value):
    """Returns the value of a property that must be text

    Whitespace at the start and end is removed, as in Sigma. Sigma checks the
    contents.

    Args:
        name: Name of the property, for the message of the error.
        value: The value to check.

    Raises:
        TypeError: The value is not text.
    """
    if not isinstance(value, str):
        raise TypeError(f"{name} must be text, not {type(value).__name__}")
    return value.strip()


def checked_number(name, value):
    """Returns the value of a property that must be a number, as float

    Sigma checks the range.

    Args:
        name: Name of the property, for the message of the error.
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
