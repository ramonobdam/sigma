# Python module of Sigma
`sigma_uncertainty` is the Python module of [*Sigma – Measurement Uncertainty Toolkit*](https://github.com/ramonobdam/sigma). It describes a project with Python objects, runs the *Sigma* program in the background, and puts the results in the objects. *Sigma* calculates the results and validates the data, so the rules and results are the same as in the application.

The module supports:
- Uncertainty budgets with the [GUM uncertainty framework](https://github.com/ramonobdam/sigma/blob/main/README.md#gum-uncertainty-framework)
- [Monte Carlo simulations](https://github.com/ramonobdam/sigma/blob/main/README.md#monte-carlo-simulation), with the coverage interval, a histogram and export of the samples
- Formulas as Python expressions, such as `x1 + x2`, or as text
- Correlated input parameters
- Input parameters from readings, a half-width, distribution limits or an expanded uncertainty
- Opening and saving the project files of the application, and exporting to CSV

## Table of contents
- [Installation](#installation)
- [Basics](#basics)
- [Project](#project)
- [InputParameter](#inputparameter)
- [Correlation](#correlation)
- [OutputParameter](#outputparameter)
- [Formulas](#formulas)
- [Result](#result)
- [MonteCarloResult](#montecarloresult)
- [Histogram and samples](#histogram-and-samples)
- [Settings](#settings)
- [Errors and warnings](#errors-and-warnings)
- [Performance](#performance)
- [Automated tests](#automated-tests)
- [About](#about)
- [License](#license)

## Example
```python
import sigma_uncertainty as sigma

# Define the input parameters, correlation and output parameter
x1 = sigma.InputParameter("X1", 10, 0.1, unit="m")
x2 = sigma.InputParameter("X2", 5, 0.2, unit="m", distribution="uniform")
r = sigma.Correlation(x1, x2, 0.5)
y = sigma.OutputParameter("Y", x1 + x2, unit="m", confidence=0.95)

# Add them to a project
project = sigma.Project()
project.add(x1, x2, r, y)

# GUM uncertainty framework
result = y.calculate()
print(result.estimate)                  # 15.0
print(result.standard_uncertainty)      # 0.26457...
print(result.expanded_uncertainty)      # 0.51855...
for component in result.budget:
    print(f"{component.name:<5} {component.total_contribution:7.1%}")
    # X1      28.6%
    # X2      71.4%

# Monte Carlo simulation
mc = y.run_monte_carlo()
print(mc.estimate)                      # 14.99957...
print(mc.interval)                      # (14.52603..., 15.47358...)

# Save the project and export the results
project.save("project.sig")
project.export_csv("results.csv")
```

See [Concepts](#concepts) for the terms that are used. The [scripts of the demo projects](https://github.com/ramonobdam/sigma/tree/main/demo_projects/python) are more examples: they calculate the examples in the GUM.

## Installation
1. Install [*Sigma*](https://github.com/ramonobdam/sigma/releases) 2.0.0 or later.
2. Install [Python](https://www.python.org/downloads/) 3.10 or later.
3. Install the module from [PyPI](https://pypi.org/project/sigma-uncertainty/):

```bash
pip install sigma-uncertainty
```

The module has no other dependencies. It looks for the *Sigma* program in this order:
1. The path set with `sigma.set_executable(path)`
2. The environment variable `SIGMA_EXECUTABLE`
3. `Sigma` in the `PATH`
4. The default installation folder: `C:\Program Files\Sigma\Sigma.exe` on Windows, `/Applications/Sigma/Sigma.app/Contents/MacOS/Sigma` on macOS (or `Sigma.app` directly in `/Applications`). There is no default folder on Linux.

| Function | Description |
|:--|:--|
| `sigma.set_executable(path)` | Sets the path of the *Sigma* program |
| `sigma.get_executable()` | Returns the path of the *Sigma* program that is used |
| `sigma.sigma_version()` | Returns the version of that program, e.g. `"2.0.0"` |

### Version numbers
The Python module and *Sigma* have independent version numbers. `sigma.__version__` is the version of the module, and `sigma.sigma_version()` the version of the installed *Sigma*.

| Python module | Requires *Sigma* |
|:--|:--|
| 1.0.x | 2.0.0 or later |

## Basics

### Concepts
A measurement result is often calculated from other quantities, such as a density from a mass and a volume. *Sigma* calculates the uncertainty of the result from the uncertainties of these quantities.

| Concept | Description |
|:--|:--|
| Input parameter | A quantity with a known estimate and uncertainty, such as the mass. See [Properties of an input parameter](#properties-of-an-input-parameter). |
| Correlation | The relation between two input parameters whose uncertainties have a common source, for example because they were measured with the same instrument. The coefficient is between -1 and 1. |
| Output parameter | The quantity to calculate, such as the density. Its formula is the measurement function: mass / volume. See [Results of an output parameter](#results-of-an-output-parameter). |
| Project | A set of input parameters, correlations and output parameters that belong together |

#### Properties of an input parameter
| Property | Description |
|:--|:--|
| Estimate | The best estimate of the value of the quantity, such as the mean of repeated readings or the value on a certificate |
| Standard uncertainty | The spread of the values that the quantity could reasonably have, expressed as a standard deviation. It can also be calculated from readings, a half-width, limits or an expanded uncertainty, see [InputParameter](#inputparameter). |
| Probability distribution | Which values are possible, and how likely each of them is. With a normal distribution, values near the estimate are the most likely. With a uniform distribution, all values between two limits are equally likely. |
| Degrees of freedom | How reliable the standard uncertainty itself is. It's higher when it's based on more readings, for example 9 for the mean of 10 readings, and infinite when the standard uncertainty is considered to be exactly known. |

#### Results of an output parameter
| Result | Description |
|:--|:--|
| Estimate and standard uncertainty | The same as for an input parameter |
| Expanded uncertainty | The half-width of the coverage interval: the interval that is expected to contain most of the possible values of the output parameter, estimate ± expanded uncertainty |
| Level of confidence | The fraction of the possible values that the coverage interval is expected to contain, such as 95%. You choose it for each output parameter. |
| Coverage factor | The number by which the standard uncertainty is multiplied to get the expanded uncertainty. It follows from the level of confidence and the degrees of freedom, and is about 2 for 95% when the degrees of freedom are high. |

#### Calculation methods
- The [GUM uncertainty framework](https://github.com/ramonobdam/sigma/blob/main/README.md#gum-uncertainty-framework) combines the standard uncertainties, using the sensitivity of the output parameter to each input parameter. It's fast and gives an uncertainty budget, which shows how much each input parameter contributes.
- A [Monte Carlo simulation](https://github.com/ramonobdam/sigma/blob/main/README.md#monte-carlo-simulation) draws random values from the probability distributions of the input parameters and calculates the output parameter for each of them. It also works well when the formula is strongly nonlinear or the output values are not normally distributed. The coverage interval follows directly from the calculated values, without a coverage factor, and doesn't have to be symmetric around the estimate.

### Objects and projects
Input parameters, correlations and output parameters are created separately and then added to a project with `project.add()`. The order doesn't matter: an output parameter can be added before the input parameters in its formula. Only objects that were added are used in the calculations, so don't forget to add the correlations.

The project uses the object itself and not a copy. A change of the object therefore also applies to the project:

```python
x1 = sigma.InputParameter("X1", 10, 0.1)
project = sigma.Project()
project.add(x1)

x1.standard_uncertainty = 0.2
print(project.inputs["X1"].standard_uncertainty)    # 0.2
print(project.inputs["X1"] is x1)                   # True
```

An object belongs to one project at most. Use its `copy()` method, such as `x1.copy()`, to use the same input or output parameter in several projects. The copy has the same name, so change the name to add it to the same project.

### Results
The results are calculated when you ask for them, with `calculate()` for the GUM uncertainty framework and `run_monte_carlo()` for a Monte Carlo simulation. These methods are available for the whole project and for a single output parameter:

```python
project.calculate()             # All output parameters
print(y.result.estimate)

result = y.calculate()          # Returns the result of Y
print(result.estimate)
```

After a change in the project, the results that depend on it are outdated and no longer available. `has_result` and `has_monte_carlo` tell whether an output parameter has results that are up to date.

| Change | Outdated results |
|:--|:--|
| The formula or level of confidence of an output parameter | The results of that output parameter |
| A property of an input parameter, except its unit | The results of the output parameters that use it |
| A correlation is added, changed or removed | The results of the output parameters that use both of its input parameters |
| `settings.truncate_dof` | The GUM results of all output parameters |
| The Monte Carlo settings | None. They are used for the next simulation. |

When the values are set back to what they were, the results are available again without a new calculation. A result that was stored in a variable, such as `result` above, never changes and remains readable.

## Project
```python
sigma.Project(settings=None)
```
Creates an empty project. `settings` is a [`Settings`](#settings) object; the default settings are used when it's omitted.

### Properties
| Property | Type | Description |
|:--|:--|:--|
| `inputs` | sequence of `InputParameter` | The input parameters |
| `correlations` | sequence of `Correlation` | The correlations |
| `outputs` | sequence of `OutputParameter` | The output parameters |
| `settings` | `Settings` | The settings used for the calculations |
| `path` | `pathlib.Path` or `None` | The file that was last opened or saved |

`inputs`, `correlations` and `outputs` are read-only sequences: they can be read by index and in a loop, like a tuple. `inputs` and `outputs` can also be read by name, which is case-insensitive: `project.inputs["X1"]`.

### Adding and removing objects
| Method | Description |
|:--|:--|
| `add(*objects)` | Adds one or more input parameters, correlations and output parameters |
| `remove(*objects)` | Removes one or more objects from the project |

- The objects can be given in any order. To add a list of objects, unpack it with `*`: `project.add(*objects)`.
- Add the input parameters of a correlation before the correlation, or in the same call.
- `remove()` also removes the correlations of an input parameter. They don't come back when the input parameter is added again.
- To remove an object by name, look it up first: `project.remove(project.inputs["X1"])`.

### Copying
`copy()` returns an independent copy of the project, for example to compare two variants of a calculation:

```python
variant = project.copy()
variant.inputs["X1"].standard_uncertainty = 0.05
variant.calculate()
```

- The copy has its own input parameters, correlations, output parameters and settings. Correlations and expressions refer to the copied input parameters.
- The `id` property of each object is the same as in the original project, so the objects of both projects can be matched. The results are copied as well.
- The `path` of the copy is `None`, so `save()` doesn't replace the file of the original project.

### Calculating
| Method | Description |
|:--|:--|
| `calculate()` | Calculates the GUM results of all output parameters |
| `run_monte_carlo(*, digits=None, batch_size=None, max_batches=None, samples_dir=None, timeout=None)` | Runs the Monte Carlo simulations of all output parameters. Also updates the GUM results. |
| `validate()` | Checks the project data without calculating the results. This is optional: the other methods also check the data. |

- These methods return nothing: the results are in the output parameters.
- When one output parameter has an invalid formula or its simulation fails, the results of the others are still available. See [Errors and warnings](#errors-and-warnings).
- `digits`, `batch_size` and `max_batches` replace the Monte Carlo settings of the project for this call, see [Settings](#settings).
- `samples_dir` exports the Monte Carlo samples to a folder, with one CSV file for each output parameter. The folder is created when needed. The samples can only be exported while a simulation runs: they are not stored in the object.
- `timeout` is the maximum time in seconds for all simulations together, see [Timeout](#timeout).

### Files
| Method | Description |
|:--|:--|
| `Project.open(path, settings=None)` | Class method. Creates a project from a *Sigma* project file (`.sig`). |
| `save(path=None)` | Saves the project to a *Sigma* project file. Without `path`, the last opened or saved file is used. |
| `export_csv(path, *, digits=10)` | Exports the project and results to a CSV file with 1 to 20 significant digits |
| `Project.from_json(text, settings=None)` | Class method. Creates a project from a JSON string. |
| `to_json()` | Returns the project as a JSON string in the [JSON format](https://github.com/ramonobdam/sigma/blob/main/README.md#json-format) of *Sigma* |

- `open()` and `from_json()` also calculate the GUM results, and restore the Monte Carlo results in the file or text.
- `save()`, `export_csv()` and `to_json()` include the Monte Carlo results that are up to date. The CSV file always contains the current GUM results.
- Existing files are overwritten. The path is used as given: no file extension is added.
- The settings are not stored in the project file.
- The JSON format uses other names for some properties: `nominalValue` and `stdUncertainty` for input parameters, and `mean` and `stdDeviation` for Monte Carlo results.

## InputParameter
```python
sigma.InputParameter(
    name,
    estimate=0,
    standard_uncertainty=1,
    *,
    unit="",
    distribution="normal",
    dof=math.inf,
)
```
All properties except `id` can be changed.

| Property | Type | Default | Description |
|:--|:--|:--|:--|
| `id` | `uuid.UUID` | generated | Identifies the input parameter |
| `name` | `str` | | Unique, case-insensitive name. See the [naming rules](https://github.com/ramonobdam/sigma/blob/main/README.md#input-parameters). |
| `estimate` | `float` | `0` | Input estimate |
| `standard_uncertainty` | `float` | `1` | Standard uncertainty (≥ 0) |
| `unit` | `str` | `""` | Unit of measurement |
| `distribution` | `str` | `"normal"` | Probability distribution, see [Distributions](#distributions) |
| `dof` | `float` | `math.inf` | Degrees of freedom: `math.inf` or a whole number from 1 to 1,000,000 |

An input parameter can also be created from other information. The estimate, standard uncertainty and other properties are then calculated:

| Method | Creates an input parameter from |
|:--|:--|
| [`from_readings()`](#from-readings) | Repeated readings |
| [`from_half_width()`](#from-a-half-width) | The estimate and the half-width of the distribution |
| [`from_limits()`](#from-limits) | The lower and upper limit of the distribution |
| [`from_expanded_uncertainty()`](#from-an-expanded-uncertainty) | The estimate and an expanded uncertainty, for example from a calibration certificate |

These are class methods: call them on the class, such as `sigma.InputParameter.from_readings()`.

`copy()` returns a copy with a new `id` that doesn't belong to a project.

An input parameter can be used in an expression, such as `x1 + x2`. When it's renamed, expressions use the new name, but formulas that are given as text are not changed. See [Formulas](#formulas).

### Distributions
A distribution is set with its name or with the corresponding constant:

| Constant | Name |
|:--|:--|
| `sigma.Distribution.NORMAL` | `"normal"` |
| `sigma.Distribution.UNIFORM` | `"uniform"` |
| `sigma.Distribution.TRIANGULAR` | `"triangular"` |
| `sigma.Distribution.ARCSINE` | `"arcsine"` |
| `sigma.Distribution.STUDENT_T` | `"student's t"` |
| `sigma.Distribution.NONE` | `"none"` (constant) |

`standard_uncertainty` is the standard deviation of the distribution, not the half-width. For the Student's t-distribution, it's the scale. Use one of the `from_...()` methods to calculate the standard uncertainty.

### From readings
```python
sigma.InputParameter.from_readings(
    name, readings, *, unit="", distribution="student's t"
)
```
Calculates the input estimate, standard uncertainty and degrees of freedom from repeated, independent readings of a quantity (Type A evaluation, [JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 4.2):

```python
x1 = sigma.InputParameter.from_readings(
    "X1", [10.1, 9.9, 10.0, 10.2, 9.8], unit="m"
)

print(x1.estimate)                  # 10.0
print(x1.standard_uncertainty)      # 0.07071...
print(x1.dof)                       # 4.0
```

| Property | Value for `n` readings with experimental standard deviation `s` |
|:--|:--|
| `estimate` | The mean |
| `standard_uncertainty` | `s / sqrt(n)`, the experimental standard deviation of the mean |
| `dof` | `n - 1` |

- `readings` is a list or any other sequence of two or more numbers, such as a NumPy array or a column of a pandas DataFrame.
- The default distribution is the Student's t-distribution, as specified in [JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008) 6.4.9 for readings from a normal distribution. The Monte Carlo simulation then gives a larger standard uncertainty than the GUM uncertainty framework, mainly for a small number of readings.
- Use at least 4 readings for a Monte Carlo simulation. With 2 or 3 readings, the standard deviation of this distribution is not finite, so the simulation may not converge or give a standard uncertainty that has no meaning.
- Remove missing values first, for example with `dropna()` in pandas.
- The readings are not stored.

### From a half-width
```python
sigma.InputParameter.from_half_width(
    name,
    estimate,
    half_width,
    *,
    distribution,
    unit="",
    dof=math.inf,
)
```
Calculates the standard uncertainty from the half-width of a distribution with limits, for example from a specification of 5 ± 0.5:

```python
x2 = sigma.InputParameter.from_half_width(
    "X2", 5, 0.5, distribution="uniform", unit="m"
)

print(x2.standard_uncertainty)      # 0.28867...
```

| Distribution | Standard uncertainty for half-width `a` |
|:--|:--|
| `"uniform"` | `a / sqrt(3)` |
| `"triangular"` | `a / sqrt(6)` |
| `"arcsine"` | `a / sqrt(2)` |

- `distribution` is required, because the standard uncertainty depends on it. The other distributions have no half-width.
- The half-width is not stored. When `distribution` is changed afterwards, `standard_uncertainty` remains the same.
- The half-width gives no information on the degrees of freedom, so `dof` is infinite by default.

### From limits
```python
sigma.InputParameter.from_limits(
    name,
    lower_limit,
    upper_limit,
    *,
    distribution,
    unit="",
    dof=math.inf,
)
```
Calculates the input estimate and standard uncertainty from the lower and upper limit of a distribution, for example from a range of 4.5 to 5.5:

```python
x3 = sigma.InputParameter.from_limits(
    "X3", 4.5, 5.5, distribution="uniform", unit="m"
)

print(x3.estimate)                  # 5.0
print(x3.standard_uncertainty)      # 0.28867...
```

- The input estimate is the midpoint of the limits ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 4.3.7). The standard uncertainty is calculated as in [From a half-width](#from-a-half-width), with half of the difference of the limits as half-width.
- `distribution` is required, as for `from_half_width()`.
- The limits are not stored.

### From an expanded uncertainty
```python
sigma.InputParameter.from_expanded_uncertainty(
    name,
    estimate,
    expanded_uncertainty,
    *,
    coverage_factor=None,
    confidence=None,
    unit="",
    distribution="normal",
    dof=math.inf,
)
```
Calculates the standard uncertainty from an expanded uncertainty and a coverage factor or level of confidence, for example from a calibration certificate ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 4.3.3 and 4.3.4). The expanded uncertainty is the half-width of the interval, `U` for `± U`:

```python
x4 = sigma.InputParameter.from_expanded_uncertainty(
    "X4", 10, 0.075, coverage_factor=3, unit="mm"
)
x5 = sigma.InputParameter.from_expanded_uncertainty(
    "X5", 10, 0.05, confidence=0.95, unit="mm"
)

print(x4.standard_uncertainty)      # 0.02499...
print(x5.standard_uncertainty)      # 0.02551...
```

| Given | Standard uncertainty | Distribution and degrees of freedom |
|:--|:--|:--|
| `coverage_factor` `k` | `U / k` | `distribution` and `dof` as given, by default `"normal"` and `math.inf` |
| `confidence` `p` | `U / k`, with `k` the coverage factor of the normal distribution for `p` | `"normal"` with infinite degrees of freedom |

- Give either `coverage_factor` or `confidence`. Use the coverage factor when it's known, for example from the certificate.
- With `confidence`, leave out `distribution` and `dof`: the coverage factor assumes the normal distribution with infinite degrees of freedom.
- The highest level of confidence is 0.999, as in *Sigma*.
- The expanded uncertainty is not stored.

## Correlation
```python
sigma.Correlation(input_a, input_b, coefficient)
```
`input_a` and `input_b` are `InputParameter` objects.

| Property | Type | Description |
|:--|:--|:--|
| `id` | `uuid.UUID` | Identifies the correlation |
| `input_a`, `input_b` | `InputParameter` | The correlated input parameters. They can't be changed: create a new correlation instead. |
| `coefficient` | `float` | Correlation coefficient in the range -1 to 1. Can be changed. |

A correlation has no `copy()` method, because it belongs to its two input parameters: for copied input parameters, create a new correlation.

There can be only one correlation between two input parameters. See [Correlations](https://github.com/ramonobdam/sigma/blob/main/README.md#correlations) for the meaning of the coefficient.

## OutputParameter
```python
sigma.OutputParameter(name, formula, *, unit="", confidence=0.95)
```
`id` and the results are read-only. All other properties can be changed.

| Property | Type | Default | Description |
|:--|:--|:--|:--|
| `id` | `uuid.UUID` | generated | Identifies the output parameter |
| `name` | `str` | | Unique, case-insensitive name |
| `formula` | `str` or `Expression` | | Measurement function, see [Formulas](#formulas) |
| `unit` | `str` | `""` | Unit of measurement |
| `confidence` | `float` | `0.95` | Level of confidence, from 0 to 0.999 |
| `result` | `Result` | | The GUM results |
| `monte_carlo` | `MonteCarloResult` | | The Monte Carlo results |
| `has_result` | `bool` | `False` | `True` if `result` is available and not outdated |
| `has_monte_carlo` | `bool` | `False` | `True` if `monte_carlo` is available and not outdated |

An output parameter has methods to calculate its results and to copy it:

| Method | Returns | Description |
|:--|:--|:--|
| `calculate()` | `Result` | Calculates the GUM results of all output parameters, and returns the result of this one |
| `run_monte_carlo(*, digits=None, batch_size=None, max_batches=None, samples_file=None, timeout=None)` | `MonteCarloResult` | Runs the Monte Carlo simulation of this output parameter. Also updates the GUM results of all output parameters. |
| `copy()` | `OutputParameter` | Returns a copy with a new `id` that doesn't belong to a project, and without results |

- The calculation methods `calculate()` and `run_monte_carlo()` are also available for the [whole project](#calculating).
- `digits`, `batch_size` and `max_batches` replace the Monte Carlo settings of the project for this call, see [Settings](#settings).
- `samples_file` exports the Monte Carlo samples to a CSV file in an existing folder, see [Samples with pandas](#samples-with-pandas).
- `timeout` is the maximum time in seconds, see [Timeout](#timeout).

## Formulas
The formula of an output parameter is an expression of input parameter objects, or text:

```python
y = sigma.OutputParameter("Y", 2 * sigma.sqrt(x1**2 + x2**2))
y = sigma.OutputParameter("Y", "2 * sqrt(X1^2 + X2^2)")
```

| | Expression | Text |
|:--|:--|:--|
| Refers to input parameters by | object | name |
| Input parameter is renamed | Uses the new name | Must be changed |
| Syntax | Python, with `x1**2` for a power | [*Sigma*](https://github.com/ramonobdam/sigma/blob/main/README.md#notes-1), with `X1^2` for a power |
| Typing errors | Reported by Python when the expression is created | Reported by *Sigma* when the results are calculated |

### Expressions
An operation on an `InputParameter` or `Expression` returns a new `Expression`. *Sigma* does the calculation: an expression has no value.

```python
x1 = sigma.InputParameter("X1")
x2 = sigma.InputParameter("X2")
x3 = sigma.InputParameter("X3")

# The same as x1 + x2 + x3
total = sum([x1, x2, x3])

# Use the expression in two formulas
mean = sigma.OutputParameter("Mean", total / 3)
square = sigma.OutputParameter("Square", total**2)

# Use a function of the module
level = sigma.OutputParameter("Level", 10 * sigma.log10(x1 / x2))

print(level.formula)                    # 10 * log10(X1 / X2)
print(mean.formula)                     # (X1 + X2 + X3) / 3
x1.name = "Length"
print(mean.formula)                     # (Length + X2 + X3) / 3
```

An expression can contain input parameters, numbers, and these operators and functions:

| | Supported |
|:--|:--|
| Operators | `+`, `-`, `*`, `/`, `**` |
| Functions | `sqrt`, `exp`, `log`, `log10`, `log2`, `log1p`, `expm1`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, `asinh`, `acosh`, `atanh`, `hypot`, `degrees`, `radians`, `erf`, `erfc`, `min`, `max` |
| Python functions | `abs()`, `sum()` |

- The functions are part of the module, for example `sigma.sqrt(x1)`. They have the same names and meaning as in Python's `math` module, so `log` is the natural logarithm. Most functions of `math` itself can't be used, because they need a number.
- Other Python functions can also be used if they only need the operators above, such as `math.prod()`.
- `degrees` and `radians` convert an angle, for example `sigma.sin(sigma.radians(x1))`. They are `rad2deg` and `deg2rad` in the text of the formula, the names in *Sigma*.
- `from sigma_uncertainty import *` doesn't import `min` and `max`, because they would replace the functions of Python. `sigma.min` and `sigma.max` have two or more arguments, and `sigma.hypot` has two.
- Numbers are used at full precision, for example `x1 * math.pi`.
- An expression can be used in several formulas. Use this instead of an output parameter, which can't be part of an expression.
- For other functions and operators of *Sigma*, such as conditions, use text.

### Behavior
- `str(output.formula)` is the formula as text with the current names. *Sigma* receives this text, and it's stored in project files. Formulas of an opened project are therefore always text.
- To calculate the results, all input parameters in an expression must be in the project.
- `OutputParameter.copy()` keeps the formula. An expression still refers to the original input parameters. For another project, set a new formula with the copied input parameters.

## Result
The results of the [GUM uncertainty framework](https://github.com/ramonobdam/sigma/blob/main/README.md#gum-uncertainty-framework).

| Property | Type | Description |
|:--|:--|:--|
| `estimate` | `float` | Output estimate |
| `standard_uncertainty` | `float` | Combined standard uncertainty |
| `effective_dof` | `float` | Effective degrees of freedom, `math.inf` if infinite |
| `coverage_factor` | `float` | Coverage factor |
| `expanded_uncertainty` | `float` | Expanded uncertainty |
| `confidence` | `float` | Level of confidence that was used |
| `interval` | `tuple[float, float]` | Lower and upper bound of the coverage interval: `estimate` ± `expanded_uncertainty` |
| `budget` | `tuple[BudgetComponent, ...]` | Uncertainty budget |

When the sensitivity of an input parameter is [undefined](https://github.com/ramonobdam/sigma/blob/main/README.md#gum-uncertainty-framework) at its input estimate, `standard_uncertainty`, `effective_dof`, `coverage_factor`, `expanded_uncertainty` and both bounds of `interval` are `nan`. Input parameters without uncertainty (the distribution none or a standard uncertainty of 0) don't affect the results.

### BudgetComponent
One row of the uncertainty budget, for each input parameter in the formula.

| Property | Type | Description |
|:--|:--|:--|
| `input_id` | `uuid.UUID` | The `id` of the input parameter |
| `name` | `str` | The name of the input parameter when the result was calculated |
| `sensitivity` | `float` | Sensitivity coefficient, `nan` if undefined at the input estimate |
| `uncertainty` | `float` | Uncertainty component, `nan` if the sensitivity is undefined |
| `variance_contribution` | `float` | Contribution of its own variance |
| `correlation_contribution` | `float` | Contribution of its correlations, can be negative |
| `total_contribution` | `float` | The sum of both contributions |

The contributions are fractions of the combined variance: 0.25 means 25%. They are `nan` when the combined standard uncertainty is 0 or `nan`.

## MonteCarloResult
The results of a [Monte Carlo simulation](https://github.com/ramonobdam/sigma/blob/main/README.md#monte-carlo-simulation) that converged.

| Property | Type | Description |
|:--|:--|:--|
| `estimate` | `float` | Output estimate (mean) |
| `standard_uncertainty` | `float` | Standard uncertainty (standard deviation) |
| `interval` | `tuple[float, float]` | Lower and upper bound of the coverage interval |
| `expanded_uncertainty` | `tuple[float, float]` | Lower and upper bound minus the estimate, as in *Sigma*: two values, because the interval can be asymmetric |
| `confidence` | `float` | Level of confidence that was used |
| `numerical_tolerance` | `float` | Numerical tolerance of the standard uncertainty |
| `status` | `str` | Status message of *Sigma* |
| `histogram` | `Histogram` | Histogram of the output values |

`Histogram` has two properties: `values`, the fraction of the samples in each bin, and `edges`, the limits of the bins. There is one more edge than there are values, as in NumPy and Matplotlib. See [Histogram with Matplotlib](#histogram-with-matplotlib) for an example.

## Histogram and samples
These examples use the project of the first [example](#example). They need Matplotlib and pandas, which are not installed with the module: `pip install matplotlib pandas`.

### Histogram with Matplotlib
The histogram is part of the Monte Carlo results, so the samples are not needed:

```python
import matplotlib.pyplot as plt

mc = y.run_monte_carlo()
edges = mc.histogram.edges

# Draw a bar for each bin, starting at its left edge
fig, ax = plt.subplots()
ax.bar(
    edges[:-1],
    mc.histogram.values,
    width=edges[1] - edges[0],
    align="edge",
    color="#00607F",
    edgecolor="white",
)

# Add lines for the estimate and the coverage interval
line = {"color": "#E54242", "linewidth": 1}
ax.axvline(mc.estimate, **line, label="Estimate")
lower, upper = mc.interval
ax.axvline(lower, **line, linestyle="--", label="Coverage interval")
ax.axvline(upper, **line, linestyle="--")

# Add the axis titles and legend
ax.set_xlabel(f"{y.name} [{y.unit}]")
ax.set_ylabel("Fraction of the samples")
fig.legend(loc="upper center", ncols=2)
plt.show()
```

<img alt="Histogram of the Monte Carlo results" width="500" src="https://raw.githubusercontent.com/ramonobdam/sigma/main/python/images/histogram.png">

### Samples with pandas
The samples are exported to a CSV file during the simulation. The file has a column for each input parameter in the formula, followed by the output parameter:

```python
import pandas as pd

y.run_monte_carlo(samples_file="samples.csv")
samples = pd.read_csv("samples.csv")

print(samples["Y"].mean())                    # 14.99957...
print(samples["Y"].quantile([0.025, 0.975]))  # 14.52603..., 15.47358...
print(samples.corr(method="spearman"))        # X1-X2: 0.500...
```

With the default settings, the file contains at least 1,000,000 rows.

The samples can also be used for a histogram with another number of bins:

```python
fig, ax = plt.subplots()
ax.hist(samples["Y"], bins=200, density=True, color="#00607F")
ax.set_xlabel(f"{y.name} [{y.unit}]")
ax.set_ylabel("Probability density")
plt.show()
```

## Settings
```python
project.settings.mc_digits = 1
settings = sigma.Settings(mc_digits=1, mc_batch_size=10_000)
project = sigma.Project(settings=settings)
```

| Property | Default | Range | Description |
|:--|:--|:--|:--|
| `truncate_dof` | `True` | | Truncates the effective degrees of freedom to the next lower integer, as in the examples of the GUM. With `False`, the value isn't rounded, which the GUM [also allows](https://github.com/ramonobdam/sigma/blob/main/README.md#gum-uncertainty-framework). |
| `mc_digits` | `2` | 1 to 3 | Monte Carlo significant digits |
| `mc_batch_size` | `100_000` | 100 to 1,000,000 | Monte Carlo batch size |
| `mc_max_batches` | `1_000` | 10 to 100,000 | Monte Carlo maximum number of batches |

The Monte Carlo settings can be replaced for a single call of `run_monte_carlo()`, for example to use different settings for each output parameter:

```python
y1.run_monte_carlo(digits=1)
y2.run_monte_carlo(digits=2, max_batches=10_000)
y3.run_monte_carlo()        # Uses the settings of the project
```

| Parameter | Replaces |
|:--|:--|
| `digits` | `mc_digits` |
| `batch_size` | `mc_batch_size` |
| `max_batches` | `mc_max_batches` |

A parameter that is omitted or `None` uses the setting of the project. The settings of the project are not changed, and the settings that were used are not stored with the results.

The settings of the *Sigma* application are not used, so a script gives the same results on every computer.

## Errors and warnings
*Sigma* checks the names, values and correlations when a project is calculated, saved or exported. An invalid formula only gives an error when the results are calculated, so you can save a project with an unfinished formula. A project can be incomplete while you're building it. Invalid data is never skipped or corrected silently: you get an error with the messages of *Sigma*.

These are the errors of the module. They are all subclasses of `sigma.SigmaError`:

| Error | Meaning |
|:--|:--|
| `ValidationError` | A name, value, correlation or setting is not valid. The property `objects` contains the objects. |
| `FormulaError` | An output parameter has an invalid formula |
| `SimulationError` | A Monte Carlo simulation failed, for example because it didn't converge or the correlations are inconsistent |
| `ResultsNotAvailableError` | The results are not calculated yet, or they are [outdated](#results) |
| `FileError` | A project, CSV or samples file can't be read or written |
| `SigmaNotFoundError` | The *Sigma* program can't be found, see [Installation](#installation) |
| `SigmaVersionError` | The installed *Sigma* is too old for this module |

`FormulaError` and `SimulationError` have the property `errors`, a dictionary with the message for each output parameter that failed. The results of the other output parameters are available:

```python
try:
    project.run_monte_carlo()
except (sigma.FormulaError, sigma.SimulationError) as error:
    for output, message in error.errors.items():
        print(output.name, message)
```

When a simulation didn't converge within the maximum number of batches, the property `convergence_factors` contains its convergence factor: the fraction of the required convergence that was reached. The number of batches needed is roughly the maximum number of batches divided by the square of this factor. For example, with a factor of 0.50 after 1,000 batches, about 4,000 batches are needed:

```python
try:
    y.run_monte_carlo(max_batches=1_000)
except sigma.SimulationError as error:
    for output, factor in error.convergence_factors.items():
        print(output.name, round(1_000 / factor**2))
```

A `SigmaWarning` is given for a problem that doesn't stop the method, for example when a file contains an object that *Sigma* can't load. It's a Python warning, so it can be shown, hidden or turned into an error with the `warnings` module.

For all arguments and errors of a method, use `help()`, for example `help(sigma.Project.open)`.

## Performance
Every method that needs *Sigma* starts the program once or twice, using its [command-line interface](https://github.com/ramonobdam/sigma/blob/main/README.md#command-line-interface). Without a simulation, each start takes about 0.1 s for a small project. One `project.run_monte_carlo()` is therefore faster than a loop over `output.run_monte_carlo()`, and `project.calculate()` faster than a loop that calculates after each change.

A project must not be used by several threads at the same time. Different projects can be used in different threads.

### Timeout
`run_monte_carlo()` has an optional `timeout` in seconds for the whole call. When it's exceeded, *Sigma* is stopped and Python's `TimeoutError` is raised. The output parameters then keep the Monte Carlo results of an earlier call, if they have any. The call itself gives no results, not even for output parameters whose simulation had already finished. To get those results, call `run_monte_carlo()` of each output parameter with its own `timeout`.

To limit a simulation without losing the information on its progress, use `max_batches` instead. If the simulation doesn't converge, the message of the `SimulationError` contains the number of function evaluations and the convergence factor. The property `convergence_factors` contains this factor for each output parameter, see [Errors and warnings](#errors-and-warnings).

## Automated tests
The tests are part of the [automated tests](https://github.com/ramonobdam/sigma/blob/main/README.md#python-tests) of *Sigma*.

## About
*Sigma – Measurement Uncertainty Toolkit*, which consists of the application and the Python module, is designed and developed by Ramon Obdam. Most of the original application was written by hand. AI tools assisted with later development, such as new features, the automated tests and the Python module. The design decisions, reviews and releases are made by the author. The calculations are validated against the examples of the GUM, see [Automated tests](https://github.com/ramonobdam/sigma/blob/main/README.md#automated-tests).

## License
The module has the same [MIT license](https://github.com/ramonobdam/sigma/blob/main/python/LICENSE) as *Sigma*.
