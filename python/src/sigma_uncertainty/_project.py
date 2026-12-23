# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The project with its input parameters, correlations and output parameters"""

import json
import warnings

from . import _json, _runner
from ._correlation import Correlation
from ._errors import SigmaWarning, ValidationError
from ._exitcodes import EXIT_SUCCESS, EXIT_USAGE_ERROR
from ._inputparameter import InputParameter
from ._outputparameter import OutputParameter
from ._settings import Settings, setting_options


class _NamedObjects(tuple):
    """The input or output parameters of a project

    They can also be read by their case-insensitive name.
    """

    __slots__ = ()

    def __getitem__(self, key):
        if not isinstance(key, str):
            return super().__getitem__(key)
        found = self._find(key)
        if found is None:
            raise KeyError(key)
        return found

    def __contains__(self, key):
        if not isinstance(key, str):
            return super().__contains__(key)
        return self._find(key) is not None

    def _find(self, name):
        # Returns the object with the name, or None. The names are compared as
        # in Sigma.
        for item in self:
            if item.name.lower() == name.lower():
                return item
        return None


class Project:
    """A project with input parameters, correlations and output parameters

    Args:
        settings: Settings object. The default settings are used when it's
            omitted.

    Raises:
        TypeError: settings is not a Settings object.
    """

    def __init__(self, settings=None):
        self._inputs = []
        self._correlations = []
        self._outputs = []
        self.settings = Settings() if settings is None else settings

    def __repr__(self):
        return (
            f"<Project with {len(self._inputs)} input parameter(s), "
            f"{len(self._correlations)} correlation(s) and "
            f"{len(self._outputs)} output parameter(s)>"
        )

    @property
    def inputs(self):
        """The input parameters, by index or name"""
        return _NamedObjects(self._inputs)

    @property
    def correlations(self):
        """The correlations"""
        return tuple(self._correlations)

    @property
    def outputs(self):
        """The output parameters, by index or name"""
        return _NamedObjects(self._outputs)

    @property
    def settings(self):
        """The settings that are used for the calculations"""
        return self._settings

    @settings.setter
    def settings(self, value):
        if not isinstance(value, Settings):
            raise TypeError(
                f"settings must be Settings, not {type(value).__name__}"
            )
        self._settings = value

    def add(self, *objects):
        """Adds one or more objects to the project

        When an error is raised, none of the objects are added.

        Args:
            *objects: InputParameter, Correlation and OutputParameter objects,
                in any order.

        Raises:
            TypeError: An object has another type.
            ValueError: An object is in a project already or given more than
                once, or an input parameter of a correlation is not in the
                project.
        """
        self._check_types(objects)
        self._check_unique(objects)
        for item in objects:
            if item._project is self:
                raise ValueError(f"{item!r} is already in the project")
            if item._project is not None:
                raise ValueError(f"{item!r} is already in another project")
        for item in objects:
            if isinstance(item, Correlation):
                self._check_correlation(item, objects)

        for item in objects:
            self._list_of(item).append(item)
            item._project = self

    def remove(self, *objects):
        """Removes one or more objects from the project

        The correlations of an input parameter are removed as well. When an
        error is raised, none of the objects are removed.

        Args:
            *objects: InputParameter, Correlation and OutputParameter objects,
                in any order.

        Raises:
            TypeError: An object has another type.
            ValueError: An object is not in the project or given more than once.
        """
        self._check_types(objects)
        self._check_unique(objects)
        for item in objects:
            if item._project is not self:
                raise ValueError(f"{item!r} is not in the project")

        correlations = [
            correlation
            for correlation in self._correlations
            if correlation not in objects
            and (
                correlation.input_a in objects
                or correlation.input_b in objects
            )
        ]
        for item in (*objects, *correlations):
            self._list_of(item).remove(item)
            item._project = None

    def validate(self):
        """Validates the project data and settings with Sigma

        An output parameter with an invalid formula doesn't raise an error.

        Raises:
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            SigmaError: Sigma can't be used.
        """
        self._run("--to-json")

    def to_json(self):
        """Returns the project as text in the JSON format of Sigma

        The project is validated first, see validate(). The settings are not
        included.

        Raises:
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            SigmaError: Sigma can't be used.
        """
        return self._run("--to-json").stdout

    @classmethod
    def from_json(cls, text, settings=None):
        """Returns the project in a text in the JSON format of Sigma

        A SigmaWarning is given for each object that Sigma skips or corrects,
        or that has the same id as another object. The project contains the
        data as loaded by Sigma.

        Args:
            text: The project data, e.g. of to_json().
            settings: Settings object. The default settings are used when it's
                omitted.

        Raises:
            TypeError: text is not text, or settings not a Settings object.
            SigmaError: The text is not a project in the JSON format, or Sigma
                can't be used.
        """
        if not isinstance(text, str):
            raise TypeError(f"text must be text, not {type(text).__name__}")
        project = cls(settings)
        completed = _runner.run(["--from-json", "--to-json"], text)
        objects, messages = _json.from_data(json.loads(completed.stdout))
        for message in (*completed.messages, *messages):
            warnings.warn(message, SigmaWarning, stacklevel=2)
        project.add(*objects)
        return project

    def _run(self, *arguments):
        # Runs Sigma with the settings and project data, and checks that Sigma
        # accepts them. The arguments include --to-json or --results-json.
        # Returns the Completed object.
        objects = (*self._inputs, *self._correlations, *self._outputs)
        completed = _runner.run(
            [*setting_options(self.settings), "--from-json", *arguments],
            json.dumps(_json.to_data(objects)),
            accepted=(EXIT_SUCCESS, EXIT_USAGE_ERROR),
        )
        if completed.exit_code == EXIT_USAGE_ERROR:
            # The other options and the JSON data are always valid
            raise ValidationError(
                "\n".join(("A setting is not valid", *completed.messages)),
                messages=completed.messages,
                exit_code=completed.exit_code,
            )
        _json.compare(
            objects, json.loads(completed.stdout), completed.messages
        )
        return completed

    def _list_of(self, item):
        # Returns the list for the type of the object
        if isinstance(item, InputParameter):
            return self._inputs
        if isinstance(item, Correlation):
            return self._correlations
        return self._outputs

    def _check_correlation(self, correlation, objects):
        # Both input parameters must be in the project, or added in the same
        # call
        for parameter in (correlation.input_a, correlation.input_b):
            if parameter._project is not self and parameter not in objects:
                raise ValueError(
                    f"{correlation!r} can't be added: the input parameter "
                    f"{parameter.name!r} is not in the project"
                )

    @staticmethod
    def _check_types(objects):
        for item in objects:
            if not isinstance(
                item, (InputParameter, Correlation, OutputParameter)
            ):
                raise TypeError(
                    "A project contains InputParameter, Correlation and "
                    f"OutputParameter objects, not {type(item).__name__}"
                )

    @staticmethod
    def _check_unique(objects):
        # The objects are compared by identity
        if len(set(objects)) != len(objects):
            raise ValueError("An object is given more than once")
