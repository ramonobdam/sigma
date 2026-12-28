# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""The project with its input parameters, correlations and output parameters"""

import copy
import json
import pathlib
import uuid
import warnings

from . import _json, _runner
from ._checks import checked_whole_number
from ._correlation import Correlation
from ._errors import (
    FormulaError,
    SigmaWarning,
    SimulationError,
    ValidationError,
)
from ._exitcodes import (
    EXIT_SIMULATION_ERROR,
    EXIT_SUCCESS,
    EXIT_USAGE_ERROR,
)
from ._inputparameter import InputParameter
from ._montecarloresult import monte_carlo_result_from_data
from ._outputparameter import OutputParameter
from ._result import result_from_data
from ._runner import Deadline
from ._samplesexport import SamplesExport
from ._settings import Settings, monte_carlo_settings, setting_options

# Start of the status of a simulation that didn't converge
_NOT_CONVERGED = "Not converged"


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
        self._path = None
        self.settings = Settings() if settings is None else settings

    def __copy__(self):
        # copy.copy() gives the same as the method copy(). By default, both
        # projects would share their objects.
        return self.copy()

    def __deepcopy__(self, memo):
        # The input parameters in an expression that don't belong to the
        # project are not copied: that would also copy the project they're in
        for output in self._outputs:
            for item in output._foreign_inputs():
                memo[id(item)] = item
        project = type(self).__new__(type(self))
        # The objects refer to their project
        memo[id(self)] = project
        for name, value in vars(self).items():
            setattr(project, name, copy.deepcopy(value, memo))
        # save() must not replace the file of this project
        project._path = None
        return project

    def __repr__(self):
        return (
            f"<Project with {len(self._inputs)} input parameter(s), "
            f"{len(self._correlations)} correlation(s) and "
            f"{len(self._outputs)} output parameter(s)>"
        )

    @property
    def inputs(self):
        """The input parameters, by index or case-insensitive name

        An unknown name raises a KeyError.
        """
        return _NamedObjects(self._inputs)

    @property
    def correlations(self):
        """The correlations"""
        return tuple(self._correlations)

    @property
    def outputs(self):
        """The output parameters, by index or case-insensitive name

        An unknown name raises a KeyError.
        """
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

    @property
    def path(self):
        """The file that was last opened or saved, a pathlib.Path or None"""
        return self._path

    def copy(self):
        """Returns an independent copy of the project

        The copy has its own objects and settings, and the same results. The id
        property of each object is the same as in the original project. Its
        path is None.
        """
        return copy.deepcopy(self)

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

        The correlations of an input parameter are removed as well, and don't
        come back when it's added again. An output parameter loses its results.
        When an error is raised, none of the objects are removed.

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
            if isinstance(item, OutputParameter):
                item._clear_results()

    def validate(self):
        """Validates the project data and settings with Sigma

        An output parameter with an invalid formula doesn't raise an error.

        Raises:
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            SigmaError: Sigma can't be used.
        """
        self._run("--to-json")

    def calculate(self):
        """Calculates the GUM results of all output parameters

        The results are in the output parameters. When a formula is invalid,
        the results of the other output parameters are still calculated.

        Raises:
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            FormulaError: One or more formulas are invalid.
            SigmaError: Sigma can't be used.
        """
        errors = self._calculate()
        if errors:
            raise FormulaError.for_outputs(errors)

    def run_monte_carlo(
        self,
        *,
        digits=None,
        batch_size=None,
        max_batches=None,
        samples_dir=None,
        timeout=None,
    ):
        """Runs the Monte Carlo simulations of all output parameters

        The results are in the output parameters, and the GUM results are
        calculated as well. The data is validated before the simulations start.
        When a simulation fails, the others still run.

        Args:
            digits: Replaces mc_digits of the settings for this call.
            batch_size: Replaces mc_batch_size of the settings for this call.
            max_batches: Replaces mc_max_batches of the settings for this
                call.
            samples_dir: Folder for the Monte Carlo samples, with a CSV file for
                each output parameter. It's created if it doesn't exist.
            timeout: Maximum time in seconds for all simulations together.

        Raises:
            TypeError: A value has the wrong type.
            ValueError: timeout is not positive.
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            FormulaError: One or more formulas are invalid.
            SimulationError: All formulas are valid, but one or more
                simulations failed.
            FileError: The samples can't be exported.
            TimeoutError: The timeout is exceeded. This call gives no Monte
                Carlo results, but those of an earlier call are kept.
            SigmaError: Sigma can't be used.
        """
        deadline = Deadline(timeout)
        samples = SamplesExport(folder=samples_dir)
        settings = monte_carlo_settings(
            self._settings, digits, batch_size, max_batches
        )
        self._calculate(settings, deadline)
        self._run_monte_carlo(
            self._outputs, settings, "--run-all", samples, deadline
        )

    @classmethod
    def open(cls, path, settings=None):
        """Creates a project from a Sigma project file

        The GUM results are calculated and the Monte Carlo results in the file
        are restored. An invalid formula doesn't raise an error. A SigmaWarning
        is given for each object that Sigma skips or corrects, or that has the
        same id as another object. No Monte Carlo results are restored if
        objects have the same id.

        Args:
            path: Path of the project file (.sig).
            settings: Settings object. The default settings are used when it's
                omitted.

        Raises:
            TypeError: path is not a path, or settings not a Settings object.
            ValidationError: Sigma refused a setting.
            FileError: The file can't be read or is not a project file.
            SigmaError: Sigma can't be used.
        """
        path = pathlib.Path(path).absolute()
        project = cls(settings)
        completed = _runner.run(
            [
                *setting_options(project.settings),
                f"--open={path}",
                "--results-json",
            ],
            accepted=(EXIT_SUCCESS, EXIT_USAGE_ERROR),
        )
        cls._check_settings(completed)
        project._load(completed)
        project._path = path
        return project

    def save(self, path=None):
        """Saves the project to a Sigma project file

        The project is validated first, see validate(). An existing file is
        replaced. The file contains the Monte Carlo results that are not
        outdated, but not the settings. A SigmaWarning is given when outdated
        results are left out.

        Args:
            path: Path of the project file (.sig). The file that was last
                opened or saved is used when it's omitted.

        Raises:
            TypeError: path is not a path.
            ValueError: path is omitted, but no file was opened or saved yet.
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            FormulaError: An expression uses an input parameter that is not in
                the project, while another one has the same name.
            FileError: The file can't be written.
            SigmaError: Sigma can't be used.
        """
        if path is not None:
            path = pathlib.Path(path).absolute()
        elif self._path is not None:
            path = self._path
        else:
            raise ValueError(
                "path is required: the project was not opened or saved before"
            )
        self._check_formula_names()
        self.validate()
        self._run(f"--save={path}", "--to-json")
        self._path = path
        self._warn_outdated()

    def export_csv(self, path, *, digits=10):
        """Exports the project and its results to a CSV file

        The project is validated first, see validate(). An existing file is
        replaced. The file contains the current GUM results, also when they
        are not calculated yet, and the Monte Carlo results that are not
        outdated. A SigmaWarning is given when outdated results are left out.

        Args:
            path: Path of the CSV file.
            digits: Significant digits of the numbers (1 to 20).

        Raises:
            TypeError: path is not a path, or digits not a whole number.
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting or digits.
            FormulaError: An expression uses an input parameter that is not in
                the project, while another one has the same name.
            FileError: The file can't be written.
            SigmaError: Sigma can't be used.
        """
        path = pathlib.Path(path).absolute()
        digits = checked_whole_number("digits", digits)
        self._check_formula_names()
        self.validate()
        self._run(f"--csvdigits={digits}", f"--export={path}", "--to-json")
        self._warn_outdated()

    def to_json(self):
        """Returns the project as text in the JSON format of Sigma

        The project is validated first, see validate(). The text contains the
        Monte Carlo results that are not outdated, but not the settings. A
        SigmaWarning is given when outdated results are left out.

        Raises:
            ValidationError: Sigma skipped or corrected an object, or refused
                a setting.
            FormulaError: An expression uses an input parameter that is not in
                the project, while another one has the same name.
            SigmaError: Sigma can't be used.
        """
        self._check_formula_names()
        completed, _ = self._run("--to-json")
        self._warn_outdated()
        return completed.stdout

    @classmethod
    def from_json(cls, text, settings=None):
        """Creates a project from text in the JSON format of Sigma

        The GUM results are calculated and the Monte Carlo results in the text
        are restored. An invalid formula doesn't raise an error. A SigmaWarning
        is given for each object that Sigma skips or corrects, or that has the
        same id as another object. No Monte Carlo results are restored if
        objects have the same id.

        Args:
            text: The project data, e.g. of to_json().
            settings: Settings object. The default settings are used when it's
                omitted.

        Raises:
            TypeError: text is not text, or settings not a Settings object.
            ValidationError: Sigma refused a setting.
            SigmaError: The text is not a project in the JSON format, or Sigma
                can't be used.
        """
        if not isinstance(text, str):
            raise TypeError(f"text must be text, not {type(text).__name__}")
        project = cls(settings)
        completed = _runner.run(
            [
                *setting_options(project.settings),
                "--from-json",
                "--results-json",
            ],
            text,
            accepted=(EXIT_SUCCESS, EXIT_USAGE_ERROR),
        )
        cls._check_settings(completed)
        project._load(completed)
        return project

    def _load(self, completed):
        # Adds the objects in the output of --results-json, sets their GUM
        # results and restores their Monte Carlo results. When objects have the
        # same id, the ids don't tell which input parameters are used in the
        # results: the GUM results are then calculated again with the new ids,
        # and the Monte Carlo results are ignored.
        data = json.loads(completed.stdout)
        objects, messages = _json.from_data(data)
        for message in (*completed.messages, *messages):
            # The line that calls open() or from_json()
            warnings.warn(message, SigmaWarning, stacklevel=3)
        self.add(*objects)
        if messages:
            self._calculate()
            return
        self._set_results(data)
        for output, item in zip(self._outputs, data["outputParameters"]):
            self._restore_monte_carlo(output, item)

    def _run(self, *arguments, settings=None, deadline=None):
        # Runs Sigma with the project data and the settings, by default those
        # of the project, and checks that Sigma accepts them. The arguments
        # include --to-json or --results-json. A failed simulation doesn't
        # raise an error. Returns the Completed object and the data in its JSON
        # output.
        objects = (*self._inputs, *self._correlations, *self._outputs)
        formulas = {}
        if "--results-json" in arguments:
            # Without a formula, Sigma can't calculate results with another
            # input parameter that has the same name
            formulas = {output: "" for output in self._foreign_errors()}
        completed = _runner.run(
            [
                *setting_options(settings or self._settings),
                "--from-json",
                *arguments,
            ],
            json.dumps(_json.to_data(objects, formulas)),
            accepted=(
                EXIT_SUCCESS, EXIT_USAGE_ERROR, EXIT_SIMULATION_ERROR
            ),
            deadline=deadline,
        )
        self._check_settings(completed)
        data = json.loads(completed.stdout)
        _json.compare(objects, data, completed.messages, formulas)
        return completed, data

    @staticmethod
    def _check_settings(completed):
        # Raises an error if Sigma refused a setting. The other options and the
        # JSON data are always valid.
        if completed.exit_code == EXIT_USAGE_ERROR:
            raise ValidationError(
                "\n".join(("A setting is not valid", *completed.messages)),
                messages=completed.messages,
                exit_code=completed.exit_code,
            )

    def _calculate(self, settings=None, deadline=None):
        # Calculates the GUM results of all output parameters. Returns a
        # dictionary with the message for each output parameter with an invalid
        # formula.
        _, data = self._run(
            "--results-json", settings=settings, deadline=deadline
        )
        return self._set_results(data)

    def _set_results(self, data):
        # Sets the GUM results in the output of --results-json. Returns the
        # same as _calculate().
        input_names = {item.id: item.name for item in self._inputs}
        outputs = {item.id: item for item in self._outputs}
        foreign_errors = self._foreign_errors()
        errors = {}
        for item in data["outputParameters"]:
            output = outputs[uuid.UUID(item["Id"])]
            if item["results"]["valid"]:
                result = result_from_data(item, input_names)
                output._result = result
                output._result_state = self._gum_state(output, result)
            else:
                output._result = None
                output._result_state = None
                errors[output] = foreign_errors.get(
                    output, item["results"]["error"]
                )
        return errors

    def _run_monte_carlo(
        self, outputs, settings, option, samples, deadline
    ):
        # Runs the simulations of the output parameters with --run or
        # --run-all, and raises an error if any of them fails. The GUM results
        # must be calculated first. samples is a SamplesExport object.
        #
        # The states are read before the simulations, which can take long
        states = {
            output: self._monte_carlo_state(
                output,
                (item.input_id for item in output._result.budget),
            )
            for output in outputs
            if output._result is not None
        }
        with samples:
            completed, data = self._run(
                option,
                *samples.options,
                "--results-json",
                settings=settings,
                deadline=deadline,
            )
            items = {
                uuid.UUID(item["Id"]): item
                for item in data["outputParameters"]
            }
            foreign_errors = self._foreign_errors()
            formula_errors = {}
            simulation_errors = {}
            convergence_factors = {}
            for output in outputs:
                item = items[output.id]
                if not item["results"]["valid"]:
                    formula_errors[output] = foreign_errors.get(
                        output, item["results"]["error"]
                    )
                elif not item["monteCarlo"]["valid"]:
                    status = item["monteCarlo"]["status"]
                    simulation_errors[output] = status
                    # Older versions of Sigma don't have the factor. It has no
                    # meaning when the simulation failed for another reason.
                    factor = item["monteCarlo"].get("convergenceFactor")
                    if factor is not None and status.startswith(
                        _NOT_CONVERGED
                    ):
                        convergence_factors[output] = factor
                else:
                    self._set_monte_carlo(output, item, states[output])
                    continue
                self._set_monte_carlo(output, None, None)
            # The results are available when the samples can't be moved
            samples.move()
        if formula_errors or simulation_errors:
            error_class = FormulaError if formula_errors else SimulationError
            raise error_class.for_outputs(
                formula_errors,
                simulation_errors,
                convergence_factors,
                exit_code=completed.exit_code,
                messages=completed.messages,
            )

    def _restore_monte_carlo(self, output, item):
        # Sets the Monte Carlo results in the data of the output parameter, if
        # it has any. The input parameters are unknown with an invalid formula.
        if item["monteCarlo"]["valid"] and item["results"]["valid"]:
            input_ids = (
                uuid.UUID(component["IdInputParameter"])
                for component in item["results"]["components"]
            )
            self._set_monte_carlo(
                output, item, self._monte_carlo_state(output, input_ids)
            )

    @staticmethod
    def _set_monte_carlo(output, item, state):
        # Sets the Monte Carlo results in the data of the output parameter, or
        # removes them when item is None
        if item is None:
            output._monte_carlo = None
            output._monte_carlo_data = None
        else:
            output._monte_carlo_data = item["monteCarlo"]
            output._monte_carlo = monte_carlo_result_from_data(
                item["monteCarlo"], item["confidence"]
            )
        output._monte_carlo_state = state

    def _monte_carlo_state(self, output, input_ids):
        # Returns the ids of the input parameters in the formula and the data
        # that the Monte Carlo results depend on
        input_ids = frozenset(input_ids)
        return input_ids, self._output_state(output, input_ids)

    def _gum_state(self, output, result):
        # Returns the data that the result of the output parameter depends on.
        # The result is outdated when this has changed since the calculation.
        input_ids = {component.input_id for component in result.budget}
        return (
            self._settings.truncate_dof,
            self._output_state(output, input_ids),
        )

    def _output_state(self, output, input_ids):
        # Returns the data that affects the output parameter: its formula, the
        # input parameters in it that don't belong to the project, its
        # confidence, the input parameters in its formula (with the given ids)
        # and the correlations between them. The units and the order of the
        # objects have no effect.
        return (
            str(output.formula),
            {item.id for item in output._foreign_inputs()},
            output.confidence,
            {
                (
                    item.id,
                    item.name,
                    item.estimate,
                    item.standard_uncertainty,
                    item.distribution,
                    item.dof,
                )
                for item in self._inputs
                if item.id in input_ids
            },
            {
                (
                    frozenset((item.input_a.id, item.input_b.id)),
                    item.coefficient,
                )
                for item in self._correlations
                if item.input_a.id in input_ids
                and item.input_b.id in input_ids
            },
        )

    def _warn_outdated(self):
        # Warns that the outdated Monte Carlo results are not in the output
        names = [
            repr(output.name)
            for output in self._outputs
            if output._monte_carlo is not None and not output.has_monte_carlo
        ]
        if names:
            # The line that calls save(), export_csv() or to_json()
            warnings.warn(
                "Outdated Monte Carlo results are left out: "
                f"{', '.join(names)}",
                SigmaWarning,
                stacklevel=3,
            )

    def _foreign_errors(self):
        # Returns a dictionary with the message for each output parameter with
        # an expression of input parameters that don't belong to the project
        errors = {}
        for output in self._outputs:
            names = [repr(item.name) for item in output._foreign_inputs()]
            if names:
                errors[output] = (
                    f"Input parameter not in the project: {', '.join(names)}"
                )
        return errors

    def _check_formula_names(self):
        # Raises an error if the text of an expression would refer to another
        # input parameter with the same name
        names = {item.name.lower() for item in self._inputs}
        foreign_errors = self._foreign_errors()
        errors = {
            output: message
            for output, message in foreign_errors.items()
            if any(
                item.name.lower() in names
                for item in output._foreign_inputs()
            )
        }
        if errors:
            raise FormulaError.for_outputs(errors)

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
