---
name: sigma-uncertainty
description: Calculate the uncertainty of a measurement result with Sigma, following the GUM (JCGM 100 and JCGM 101). Use when the user wants a measurement uncertainty, an uncertainty budget, error propagation, a coverage interval or a Monte Carlo simulation of a measurement, or wants to create, read or change a Sigma project file (.sig).
---

# Measurement uncertainty with Sigma
Help the user describe a measurement, calculate its uncertainty with the Python module `sigma_uncertainty`, and save a project file that they can check in the Sigma application.

A wrong measurement function or uncertainty gives a result that looks just as convincing as a correct one. Most of your work is therefore getting the input right.

## Rules
- **Never invent a value.** Ask for every estimate, uncertainty and unit that is missing. You may suggest a typical value, but label it as an assumption and let the user confirm it.
- **Let Sigma calculate.** Don't calculate results yourself, and only report numbers that a script printed.
- **Confirm before calculating.** Always show the input data first: the input parameters, correlations and output parameters (step 3), also when the measurement seems simple.
- **Don't reuse old results.** Files of an earlier calculation in the folder don't replace the confirmation or the calculation, even when the values look the same. Only use them if the user asks for it.
- **Write formulas as plain text,** such as `V / I * cos(radians(phi))`, not in LaTeX, which isn't displayed everywhere.
- **Never hide a problem.** Report errors, warnings and simulations that didn't converge.

## 1. Check the installation
```bash
python -c "import sigma_uncertainty as sigma; print(sigma.__version__, sigma.sigma_version())"
```

- Python not found: it can be installed without being on the PATH. Run the command above with the Python of a virtual environment in the project, or with the full path of `python.exe` (Windows) or `bin/python` (macOS and Linux) in the folder `anaconda3` or `miniconda3` in the home folder. If none of them works, ask the user for the path. Don't search the whole disk.
- `ModuleNotFoundError`: the module needs Python 3.10 or later. Ask the user before you run `pip install sigma-uncertainty`.
- `SigmaNotFoundError` or `SigmaVersionError`: ask the user to install Sigma 2.0.0 or later from https://github.com/ramonobdam/sigma/releases. If it's in another folder, use `sigma.set_executable(path)`.

**Don't continue until this command works.** Without it, you can't make the tables or calculate the results. Never write the tables yourself.

## 2. Describe the measurement
Use what the user already told you, and ask the rest in two rounds:

1. **Main questions:** at most one question for each of these topics: unclear or missing values, the instruments, the spread of a single reading, the correlations and the level of confidence. Don't ask for details yet. An example of an unclear value: "Is ± 0.05 V a limit, a standard uncertainty or an expanded uncertainty?"
2. **Details:** only if an answer needs them, such as a coverage factor, the standard deviation and the number of earlier readings, or the coefficient and type of a correlation.

Find out the following:

1. **Goal:** what does the user want to know, and how is it calculated from the measured quantities? This measurement function determines which input parameters are needed.
2. **Input parameters:** what is the estimate and unit of each quantity, and where does its uncertainty come from?
3. **Missing effects:** could something else influence the result, such as the resolution or calibration of an instrument, the temperature, drift, or the way of measuring? Add these effects as input parameters.
4. **Correlations:** do input parameters share a source of uncertainty, such as the same instrument, reference standard or temperature? See [Correlations](#correlations).
5. **Output parameter:** what are the final measurement function, the unit and the level of confidence? Use 95% if the user has no preference.

After the goal, this is the order in which a project is entered in the Sigma application.

**Always ask this question about the instruments,** unless the user already answered it, and don't ask whether the user *wants* to include their uncertainty:

> What do you know about the uncertainty of the instruments, such as their calibration, accuracy and resolution?
> 1. I have the specifications
> 2. It is negligible
> 3. I don't know it

**If a quantity was measured only once, also ask about the spread between readings,** unless the user already described it:

> How much do the readings vary when you repeat the measurement?
> 1. I know the standard deviation of earlier readings
> 2. It is negligible
> 3. I don't know it

**Always ask about the correlations** if there is more than one input parameter, unless the user already described them:

> Could the same error affect more than one of these quantities, so that they are correlated?
> 1. No
> 2. Yes, and I know the correlation coefficient
> 3. Yes, but I don't know the coefficient
> 4. I don't know it

**Readings that were taken at the same time, in pairs or sets,** are a separate case: always calculate their correlation from the readings (see [Correlations](#correlations)), also when the user answers "No". The question is only about shared errors, such as those of an instrument.

**Always ask for the level of confidence,** unless the user already gave it:

> Which level of confidence do you want for the result?
> 1. 95% (most common)
> 2. 99%
> 3. Another value

An effect that is *negligible* can be left out. An effect that is *unknown* must be mentioned as missing in the assumptions and the report.

### From information to input parameter
| The user has | Use |
|:--|:--|
| Repeated, independent readings | `from_readings(name, readings)` |
| Limits or a tolerance "± a", without further information | `from_half_width(name, estimate, a, distribution="uniform")` |
| Lower and upper limit | `from_limits(name, lower, upper, distribution="uniform")` |
| Limits, with values near the middle more likely | The same, with `distribution="triangular"` |
| Limits of a quantity that cycles between them, such as a controlled temperature | The same, with `distribution="arcsine"` |
| Accuracy "± (a% of reading + b% of range)" | Add both parts to one half-width, in the unit of the reading, and use `from_half_width()` with `distribution="uniform"` |
| Resolution `d` of a digital display | `from_half_width(name, 0, d / 2, distribution="uniform")` |
| Calibration certificate with expanded uncertainty `U` and coverage factor `k` | `from_expanded_uncertainty(name, estimate, U, coverage_factor=k)` |
| Calibration certificate that also states the (effective) degrees of freedom, such as 5 | `from_expanded_uncertainty(name, estimate, U, coverage_factor=k, distribution="student's t", dof=5)` |
| Expanded uncertainty with only a level of confidence | `from_expanded_uncertainty(name, estimate, U, confidence=0.95)` |
| Standard uncertainty (one standard deviation) | `InputParameter(name, estimate, u)` |
| Exact constant | A number in the formula |

These are class methods of `sigma.InputParameter`. All of them accept `unit`. Leave it out for a quantity without a unit: don't enter "dimensionless" or "1". If you give `dof` for a certificate or a standard uncertainty, also use `distribution="student's t"`. The normal distribution has no degrees of freedom, so the Monte Carlo simulation would ignore them. `from_readings()` does both.

### Correlations
A coefficient describes how the *uncertainties* of two input parameters are related, from -1 to 1. Always find out which type it is, and mention the type when you confirm the input data and report the results:

- **Pearson** describes the linear relation between the values.
- **Spearman** describes the relation between the ranks of the values.

Give Sigma one coefficient for each pair. It's used for both methods, so don't run the methods with different coefficients. The distributions of the pair determine how Sigma interprets it:

| | Both distributions normal* | Any other pair |
|:--|:--|:--|
| GUM uncertainty framework | Pearson | Pearson |
| Monte Carlo simulation | Pearson | Spearman |

\* `"normal"`, or `"student's t"` with infinite degrees of freedom. Input parameters from `from_readings()` have finite degrees of freedom, so they belong to "any other pair".

- Two quantities that are measured with the same instrument are only correlated if the same error affects both of them, such as a calibration error.
- If the user gives a coefficient, ask for its type and source. If they don't know the type, say so in the assumptions. A coefficient that is calculated with a standard function, such as `CORREL` in Excel or `numpy.corrcoef`, is a Pearson coefficient.
- If the user has readings that were taken in pairs, calculate the Pearson coefficient with `statistics.correlation(readings_a, readings_b)` and use it for both methods. The GUM (5.2.3) uses this coefficient for paired readings. Also calculate the Spearman coefficient as a check: if it differs clearly, look for outliers or a curved relation, and tell the user. With few pairs, the coefficient itself is very uncertain, so mention the number of pairs.
- For the distributions of Sigma, both types usually give nearly the same result: a Spearman coefficient of 0.50 corresponds to a Pearson coefficient of about 0.48 to 0.51. That's why one coefficient is enough.
- Don't estimate a coefficient yourself. Without data, see if the shared source can be a separate input parameter (see below), or calculate with a few values to show how much it matters.

### Common mistakes
- **"± a" is ambiguous.** It can be a limit, an expanded uncertainty or a standard uncertainty. Ask which one it is.
- **Units are not converted.** Sigma only shows the unit. Convert all values to units that fit together in the formula, also the uncertainties. Convert relative uncertainties to absolute uncertainties: 0.5% of a reading of 20 V is 0.1 V.
- **Several effects on one quantity** are separate input parameters. Add them to the formula as corrections with estimate 0, for example `V + dV_cal`. The mean of readings doesn't include the calibration or resolution of the instrument.
- **One quantity is one input parameter,** also when it occurs more than once in the formula. A shared effect, such as the calibration error of an instrument that was used twice, can often be modeled as one input parameter in both places. That is better than guessing a correlation coefficient.
- **An error is not an uncertainty,** but users often mix up the words. "An error of ± 0.05 V" is usually a limit. A known error, such as "the meter reads 0.03 V too high", needs a correction: add an input parameter with estimate −0.03 V and the uncertainty of that correction. A difference from a reference value is not an uncertainty either. Ask if it isn't clear what the user means.
- **An input parameter without an uncertainty** gets a standard uncertainty of 1, the default value of `InputParameter()`. Always give the uncertainty. Enter a value without its own uncertainty, such as a single reading with separate corrections, as a number in the formula: `12.00 + dV_cal`.
- **The standard deviation of the readings (s)** is not the uncertainty of their mean, which is s/√n for n independent readings. `from_readings()` calculates this. If the user only gives a standard deviation, ask which of the two it is and the number of readings. Then use `distribution="student's t"` with `dof` = n − 1, as `from_readings()` does.
- **A single reading** doesn't show the spread between readings. Use the standard deviation s of earlier, similar readings as the standard uncertainty, with `distribution="student's t"` and `dof` = the number of earlier readings − 1.
- **Fewer than 4 readings** are not suitable for a Monte Carlo simulation with the default Student's t-distribution. Ask for more readings or for earlier knowledge about the spread.
- **Readings that aren't independent,** for example with a drift, or without repeating the zeroing or the positioning. Their s/√n can be too small. Look for a trend, and ask what was repeated.
- **Counting an effect twice.** Effects that vary during the readings, such as noise, are already included in their spread. Only add effects that the spread doesn't show, such as the calibration.
- **Enlarging an uncertainty "to be safe",** or to cover a known error that isn't corrected. Use realistic values and correct known errors.
- **Signs** of corrections, deviations and angles matter. Ask when the sign isn't clear, for example whether the voltage leads or lags the current.

## 3. Confirm the input data
Write a script in the working directory, so that the calculation can be checked and repeated. Only write the measurement yourself. The tables, histograms and report are made by [scripts/sigma_report.py](scripts/sigma_report.py) in the folder of this skill: import it, don't copy or rewrite its code. This example calculates a resistance from repeated voltage readings and a current:

```python
import sys

import sigma_uncertainty as sigma

sys.path.insert(0, r"<folder of this skill>/scripts")
import sigma_report

# Voltage: mean of the readings, and the accuracy limits of the voltmeter
V = sigma.InputParameter.from_readings(
    "V", [5.007, 4.994, 5.005, 4.990, 4.999], unit="V"
)
dV = sigma.InputParameter.from_half_width(
    "dV", 0, 0.005, distribution="uniform", unit="V"
)
# Current: calibration certificate with U = 0.04 mA and k = 2
I = sigma.InputParameter.from_expanded_uncertainty(
    "I", 0.01966, 0.00004, coverage_factor=2, unit="A"
)
R = sigma.OutputParameter("R", (V + dV) / I, unit="Ω", confidence=0.95)

project = sigma.Project()
project.add(V, dV, I, R)

notes = {
    "sources": {
        "V": "Voltage, mean of 5 readings",
        "dV": "Error of the voltmeter, limits ±0.005 V (manual)",
        "I": "Current, certificate with U = 0.04 mA and k = 2",
    },
    "assumptions": ["The temperature of the resistor is not included"],
    # With correlations, also their type and source, for example:
    # "correlations": "Pearson, from 6 paired readings",
}
sigma_report.show_input(project, **notes)
```

`show_input()` prints the tables of the input parameters, correlations and output parameters, and the assumptions. They match the tables of the Sigma application. The user can't see the output of a script, so end your turn with a normal message that contains all of them, with all columns. Close it with a question, such as "Are the input data correct? Reply 'yes' to start the calculation, or tell me what to change." **Don't use a question window for this confirmation:** it can't show tables, and the user may not see the text before it.

Wait for the answer before you calculate. If the user asked you not to wait, continue and show the same tables with the results.

## 4. Calculate
After the confirmation, replace the last line of the script and run it again:

```python
sigma_report.create_report(project, "resistance", **notes)
```

This runs both methods and prints the report. It also saves the project file `resistance.sig`, `resistance.csv`, the report `resistance.md` and a histogram for each output parameter, such as `resistance_R.png`. Existing files are only replaced with `overwrite=True`; ask first if they aren't yours.

Matplotlib is needed for the histograms. Ask the user before you install it. Without it, tell the user that Sigma shows the histogram when they open the project file.

### Samples
Don't export the samples by default: the files are large, about 70 MB for each output parameter. Only do this when the user needs the samples themselves, for example for machine learning, other statistics or a histogram with narrower bars. Tell the user about the size, and add `samples_dir="samples"` to `create_report()`. This creates a CSV file for each output parameter, such as `samples/R.csv`, with a column for each input parameter in its formula, followed by the output parameter.

### Notes
- Add every object to the project, also the correlations: `sigma.Correlation(x1, x2, 0.5)`.
- Input names start with a letter and contain only letters (also Greek), digits, underscores and periods. They are case-insensitive, and can't be the name of a function or constant, such as `sin` or `pi`.
- Use the operators `+`, `-`, `*`, `/` and `**`, and these functions of the module, for example `sigma.sqrt(x)`: `sqrt`, `exp`, `log` (natural logarithm), `log10`, `log2`, `log1p`, `expm1`, `sin`, `cos`, `tan`, `asin`, `acos`, `atan`, `atan2`, `sinh`, `cosh`, `tanh`, `asinh`, `acosh`, `atanh`, `hypot`, `degrees`, `radians`, `erf`, `erfc`, `min` and `max`. Python's `abs()` and `sum()` also work.
- Angles are in radians. Convert degrees with `sigma.radians()`, for example `sigma.cos(sigma.radians(phi))`.
- The module has no constants. Use those of Python, such as `math.pi`. Use the functions of the module for operations on input parameters, such as `sigma.sqrt(x)`: those of `math` only accept numbers, for example `x * math.sqrt(2)`.
- Change an existing project with `project = sigma.Project.open("file.sig")`, and find its objects by name, such as `project.inputs["V"]` and `project.outputs["R"]`.
- Use `help()`, such as `help(sigma.InputParameter)`, or the [documentation](https://github.com/ramonobdam/sigma/blob/main/python/README.md) for everything else.

### When something fails
| Error | What to do |
|:--|:--|
| `ValidationError`, `FormulaError` | Read the message, correct the script and run it again. Ask the user if the correction changes the measurement. |
| `SimulationError`: not converged | Its `convergence_factors` give the fraction of the required convergence that was reached. About `max_batches / factor**2` batches are needed. Use a higher `max_batches` (1,000 by default, 100,000 at most), or `digits=1` for less precision. Both can be added to `create_report()`. Tell the user what you changed. |
| `SimulationError`: invalid output value | The formula has no finite value for some samples, such as the square root of a negative number. Check with the user whether the distribution allows values that are physically impossible. |
| `SimulationError`: inconsistent correlations | The coefficients contradict each other. Check them with the user, don't adjust them yourself. |

## 5. Check the results
- Is the estimate the value that the user expects? If not, check the units and the measurement function first.
- Do the largest contributions make sense?
- Compare the GUM and Monte Carlo results. When they differ clearly, explain why. Common causes are a strongly nonlinear measurement function, a large contribution that isn't normally distributed, or few readings: the Student's t-distribution has a larger standard deviation in the simulation. The Monte Carlo result is then usually the better one.
- Check the effective degrees of freedom and the coverage factor of the GUM result. Sigma rounds the effective degrees of freedom down to an integer by default, as in the examples of the GUM (`project.settings.truncate_dof`). With correlated input parameters, the degrees of freedom can become far too low, such as 1 with a coverage factor of 12.7. The expanded uncertainty is then much too large: use the Monte Carlo result, and tell the user why.
- For readings that were taken in pairs or sets, always check the results without correlations: calculate the output value for each set of readings, and use these values as readings of a single input parameter (GUM H.2, approach 2). If the standard uncertainties of the same method differ clearly, a correlation is missing or wrong.
- When the standard uncertainty of the GUM result is `nan`, a sensitivity is undefined at the estimates. When it's (almost) 0, the function has a minimum or maximum there, such as `cos(x)` at 0. It can also be far too large. Use the Monte Carlo result in all these cases. The report then has no uncertainty budget. Instead, a table shows the simulated standard uncertainty of the output parameter when the uncertainty of each input parameter is halved, one at a time. Use it to say what would reduce the uncertainty the most.

## 6. Report
Give the user the complete report, not a summary. Copy the tables that `create_report()` printed, with their headings, all their columns and in the same order. Don't combine tables, and don't add a second table with the same results.

1. **Result:** first one sentence for each output parameter with the result that you recommend, for example "R = 254.27 Ω ± 0.73 Ω (95%, Monte Carlo)". Give only one result here. Then the results table of each output parameter, which compares both methods. If the GUM result can't be used, explain it below the table and don't present it as the measured value. Explain the difference between the methods, and say whether the simulation converged.
2. **Uncertainty budget:** the table of the uncertainty components of each output parameter. Explain negative percentages: they are caused by the correlations. Also say what would reduce the uncertainty the most. Use the last column for this, not the percentages: it gives the result when the uncertainty of that input parameter is halved. With correlations, this can even be larger.
3. **Histogram:** look at the images, show them and describe their shape. Always add a normal link to the file below each image, because the chat may not show the image. Compare the distances from the estimate to both bounds of the coverage interval before you call a histogram asymmetric. Take these distances from the results table, and don't calculate them again. The bars are the same as in Sigma: 71 bars from the smallest to the largest sample. With few readings, a few extreme samples make the range wide, so that only the bars in the middle are visible. Explain this when it happens.
4. **Input data:** the tables of the input parameters, correlations and output parameters.
5. **Assumptions,** and the effects that are not included.
6. **Files:** the script and all saved files. Ask the user to open the project file in Sigma to check the input parameters, correlations and measurement function.

The tables round the uncertainties to two significant digits and the estimate to the same decimal place. More digits have no meaning: the GUM (7.2.6) recommends at most two, and the simulation is only accurate to two digits by default (`digits=2`). The project file contains the values that aren't rounded.
