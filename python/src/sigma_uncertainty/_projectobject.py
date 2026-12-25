# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The base class of the objects of a project"""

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

    def __copy__(self):
        # copy.copy() gives the same as the method copy(). By default, the copy
        # would have the same id and project.
        return self.copy()

    @property
    def id(self):
        """The uuid.UUID that identifies the object"""
        return self._id
