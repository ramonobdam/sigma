# Sigma - Measurement Uncertainty Toolkit 
*Sigma – Measurement Uncertainty Toolkit* is a desktop and command-line application for interactive and automated measurement uncertainty analysis. It implements the classical GUM (Guide to the expression of Uncertainty in Measurement) [uncertainty framework](#gum-uncertainty-framework) ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E)) for combined uncertainty and uncertainty budgets, 
and also offers a [Monte Carlo simulation](#monte-carlo-simulation) approach ([JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008)) for more complex cases. 
Arbitrary measurement functions can be evaluated, and both independent and correlated input parameters are supported.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="resources/screenshots/Sigma_H1_main_dark.png">
  <source media="(prefers-color-scheme: light)" srcset="resources/screenshots/Sigma_H1_main_light.png">
  <img alt="Sigma screenshot" src="resources/screenshots/Sigma_H1_main_light.png">
</picture>

## Table of contents
- [Demo video](#demo-video)
- [Design considerations](#design-considerations)
- [Architecture](#architecture)
  - [UI layer](#ui-layer)
  - [Orchestration layer (C++)](#orchestration-layer-c)
  - [Core layer (C++)](#core-layer-c)
  - [Python module (sigma_uncertainty)](#python-module-sigma_uncertainty)
- [Installation](#installation)
- [Concepts](#concepts)
  - [Properties of an input parameter](#properties-of-an-input-parameter)
  - [Results of an output parameter](#results-of-an-output-parameter)
  - [Calculation methods](#calculation-methods)
- [Quick start guide](#quick-start-guide)
- [Calculating input parameter properties](#calculating-input-parameter-properties)
- [GUM uncertainty framework](#gum-uncertainty-framework)
- [Monte Carlo simulation](#monte-carlo-simulation)
  - [Simultaneous simulations](#simultaneous-simulations)
  - [Locked objects](#locked-objects)
  - [Exporting Monte Carlo samples](#exporting-monte-carlo-samples)
- [Project file changes outside of Sigma](#project-file-changes-outside-of-sigma)
- [Demo projects](#demo-projects)
- [Command-line interface](#command-line-interface)
  - [Usage](#usage)
  - [Processing order](#processing-order)
  - [Notes](#notes)
  - [Exit codes](#exit-codes)
  - [Examples](#examples)
- [Python module](#python-module)
- [AI agents](#ai-agents)
- [JSON format](#json-format)
  - [Structure](#structure)
  - [Input parameters](#input-parameters)
  - [Correlations](#correlations)
  - [Output parameters](#output-parameters)
  - [Example](#example)
  - [Notes](#notes-1)
- [Automated tests](#automated-tests)
  - [C++ tests](#c-tests)
  - [Qt Quick tests](#qt-quick-tests)
  - [Python tests](#python-tests)
  - [Build integration](#build-integration)
- [About](#about)
- [License](#license)

## Demo video
Watch a short demo video on [YouTube](https://youtu.be/0e6tj4JJM_U)

## Design considerations
Why a tool for interactive measurement uncertainty analysis?
- To make the statistical process of measurement uncertainty easy for engineers
- Manual derivation of the required sensitivity coefficients can be infeasible for complex models
- The correlation between input parameters is often ignored due to the computational complexity

*Sigma* provides an easy, structured and automated workflow for measurement uncertainty analysis:
- The entered measurement function defines the relation between the input and output parameters
- The correlations between input parameters are taken into account properly
- The sensitivity coefficients are calculated automatically based on the partial derivatives of the measurement function
- The combined uncertainty and the components of the uncertainty budget are instantly displayed in the interface. The critical components can quickly be observed by a color scale.
- Monte Carlo simulation is available for more complex models. The visualization of the simulation output values provides insight into the probability distribution of the output parameter.
- All changes are undoable, including Monte Carlo simulation results
- Calculation projects can easily be saved or exported
- Uncertainty budget calculations can be integrated into an existing calculation pipeline using *Sigma*'s [command-line interface](#command-line-interface) or [Python module](#python-module)

## Architecture
For maintainability and reusability, *Sigma* is structured into separate UI, Orchestration, and Core layers. The UI layer contains a graphical user interface (GUI) and a command-line interface (CLI). The GUI provides an interactive environment for defining parameters and immediate visualization of results. The Orchestration layer acts as the interface between the GUI/CLI and the Core systems. It orchestrates the execution of calculations, manages data flow between components, and handles file I/O. The Core layer handles the data storage and numerical computations. The Python module is a separate package that uses *Sigma* through the CLI.

### UI layer
- #### GUI (Qt Quick)
  - User interaction
  - Data input
  - Results visualization
  - Custom QML components
- #### CLI (Command-line Interface)
  - Headless project automation
  - Monte Carlo simulation via the command line
  - JSON import/export

### Orchestration layer (C++)
- Orchestration of calculations and data flow
- Transaction-based undo/redo system
- Project file save/load (.sig)
- CSV/samples export

### Core layer (C++)
- Data models
- Mathematical expression parser (ExprTk)
- Uncertainty budget calculations
- Correlated sampler
- Monte Carlo simulation
- Statistics

### Python module (sigma_uncertainty)
- Python objects for the parameters, correlations and results
- Measurement functions as Python expressions or as text
- Runs *Sigma* in the background via the CLI
- Data exchange in the JSON format
- All results come from the Core layer and are equal to those of the application

## Installation 
Installers for Windows and macOS are bundled with the release. See the [latest release](https://github.com/ramonobdam/sigma/releases) on GitHub. 

Compiling your own version of *Sigma* requires:
- Qt 6.9.3+, including Qt Graphs ([Qt Installer](https://www.qt.io/development/download))
- Qt Creator or the command-line tools CMake 3.16+ and Ninja
- C++17 compiler:
  - Windows: MSVC 2022 or 2026 ([Build Tools for Visual Studio](https://visualstudio.microsoft.com/downloads)) or MinGW
  - macOS: Xcode command-line tools (`xcode-select --install`)
  - Linux: GCC or Clang

From the project root, configure and build *Sigma* with:
```bash
cmake -B build -S .
cmake --build build
```
The executable is created in the `build` directory (`build/Sigma.exe` on Windows, `build/Sigma.app` bundle on macOS, `build/bin/Sigma` on Linux). See [Automated tests](#automated-tests) for building and running the tests.

For faster rebuilds during development, configure a separate build with `-DSIGMA_QML_BYTECODE_ONLY=ON` (e.g. with the build type `RelWithDebInfo`). The QML files are then compiled to bytecode only, without the C++ code of the QML script compiler. Keep the option off (the default) for release builds.

## Concepts
A measurement result is often calculated from other quantities, such as a density from a mass and a volume. *Sigma* calculates the uncertainty of the result from the uncertainties of these quantities.

| Concept | Description |
|:--|:--|
| Input parameter | A quantity with a known estimate and uncertainty, such as the mass. See [Properties of an input parameter](#properties-of-an-input-parameter). |
| Correlation | The relation between two input parameters whose uncertainties have a common source, for example because they were measured with the same instrument. The coefficient is between -1 and 1. |
| Output parameter | The quantity to calculate, such as the density. Its formula is the measurement function: mass / volume. See [Results of an output parameter](#results-of-an-output-parameter). |
| Project | A set of input parameters, correlations and output parameters that belong together. It's saved in a project file (`.sig`). |

### Properties of an input parameter
| Property | Description |
|:--|:--|
| Estimate | The best estimate of the value of the quantity, such as the mean of repeated readings or the value on a certificate |
| Standard uncertainty | The spread of the values that the quantity could reasonably have, expressed as a standard deviation. It can also be calculated from readings, a half-width, limits or an expanded uncertainty, see [Calculating input parameter properties](#calculating-input-parameter-properties). |
| Probability distribution | Which values are possible, and how likely each of them is. With a normal distribution, values near the estimate are the most likely. With a uniform distribution, all values between two limits are equally likely. |
| Degrees of freedom | How reliable the standard uncertainty itself is. It's higher when it's based on more readings, for example 9 for the mean of 10 readings, and infinite when the standard uncertainty is considered to be exactly known. |

### Results of an output parameter
| Result | Description |
|:--|:--|
| Estimate and standard uncertainty | The same as for an input parameter |
| Expanded uncertainty | The half-width of the coverage interval: the interval that is expected to contain most of the possible values of the output parameter, estimate ± expanded uncertainty |
| Level of confidence | The fraction of the possible values that the coverage interval is expected to contain, such as 95%. You choose it for each output parameter. |
| Coverage factor | The number by which the standard uncertainty is multiplied to get the expanded uncertainty. It follows from the level of confidence and the degrees of freedom, and is about 2 for 95% when the degrees of freedom are high. |

### Calculation methods
- The [GUM uncertainty framework](#gum-uncertainty-framework) combines the standard uncertainties, using the sensitivity of the output parameter to each input parameter. It's fast and gives an uncertainty budget, which shows how much each input parameter contributes.
- A [Monte Carlo simulation](#monte-carlo-simulation) draws random values from the probability distributions of the input parameters and calculates the output parameter for each of them. It also works well when the formula is strongly nonlinear or the output values are not normally distributed. The coverage interval follows directly from the calculated values, without a coverage factor, and doesn't have to be symmetric around the estimate.

## Quick start guide
1. Open *Sigma*
2. Define the input parameters by clicking 'New' in the Input parameters panel or choosing 'Input parameters > Add new…' (Ctrl+Shift+I) from the main menu. Enter the input name, unit, input estimate, standard uncertainty, probability distribution type and degrees of freedom, and click 'Save input parameter'. A graph next to the fields shows the probability density function of the entered values while you type, with the estimate ± the standard uncertainty marked by dashed lines. See the GUM for details on how to determine these values. They can also be calculated, e.g. from repeated readings, with 'Calculate properties…' (see [Calculating input parameter properties](#calculating-input-parameter-properties)). Note that the names of the input parameters must be unique and are case-insensitive, so 'X1' equals 'x1' and 'Δ' equals 'δ'. A name must start with a letter, may only contain letters, digits, underscores and periods (not at the end), and cannot be a mathematical function, operator or constant (e.g. `sin`, `and`, `pi`).
3. Optionally, define the correlations between input parameters by clicking 'Correlations' in the Input parameters panel or choosing 'Input parameters > Correlations…' (Ctrl+Shift+C) from the main menu. Click 'New', select input parameters A and B, enter the correlation coefficient (-1 to 1), and click 'Save correlation'.
4. Create at least one output parameter by clicking 'New' in the Output parameters panel or choosing 'Output parameters > Add new…' (Ctrl+Shift+O) from the main menu. Enter the output name, measurement function, unit and level of confidence, and click 'Save output parameter'. The measurement function of the output parameter defines the mathematical relation between the output value and the input parameters. The level of confidence specifies the required coverage probability of the expanded uncertainty interval. In other words, it gives the fraction of all possible output values that is contained in the expanded uncertainty interval. An input or output parameter can be duplicated with 'Duplicate' in the main menu or in the right-click context menu of its table. The copy gets a new name. The correlations of an input parameter and the Monte Carlo results of an output parameter are not copied.
5. The combined uncertainty and the uncertainty components (uncertainty budget) of the selected output parameter are shown in the Combined uncertainty panel on the bottom of the interface.
6. Select an output parameter and click 'Start' in the Monte Carlo simulation panel, or choose 'Monte Carlo simulation > Start' (Ctrl+R) from the main menu to start the Monte Carlo simulation. A running simulation can be stopped using 'Monte Carlo simulation > Stop' (Ctrl+T). The simulation of an output parameter can also be started and stopped via the right-click context menu of the Output parameters table. The simulations of several output parameters can run simultaneously (see [Simultaneous simulations](#simultaneous-simulations)); the panel shows the selected output parameter. 'Monte Carlo simulation > Start all' (Ctrl+Shift+R) starts the simulations of all valid output parameters that don't run or wait yet, and 'Monte Carlo simulation > Stop all' (Ctrl+Shift+T) stops all running and waiting simulations. While a simulation runs, the parameters and correlations it uses are locked (see [Locked objects](#locked-objects)), and opening or saving a project is not possible. The results can be found in the Monte Carlo simulation panel on the right. To also export the samples of the simulation to a CSV file, choose 'Monte Carlo simulation > Start and export samples…' (see [Exporting Monte Carlo samples](#exporting-monte-carlo-samples)).
7. Changes can be undone and redone via the 'Edit' menu. 'Edit > Undo history…' (Ctrl+Shift+H) shows the history of all changes. Edits that don't change any data (e.g. saving an input parameter without modifications) are not added to the history.
8. To save a project, choose 'Project > Save' (Ctrl+S) or 'Project > Save As…' from the main menu, enter the filename and location, and click 'Save project'. The file extension of *Sigma* projects is 'sig'. When 'Project > Auto Save' is enabled, changes are saved automatically. Changes made while a Monte Carlo simulation runs are saved when all simulations have finished. When 'Project > Restore last project on startup' is enabled, the last project is opened when *Sigma* starts. Changes outside of *Sigma* to the currently open project file are detected (see [Project file changes outside of Sigma](#project-file-changes-outside-of-sigma)).
9. The calculation results can be exported to CSV (Comma Separated Values) file by choosing 'Project > Export results to CSV file…' (Ctrl+E) from the main menu. Subsequently, enter the filename and location, and click 'Save CSV'. Individual table cell values can also be copied to the clipboard via the right-click context menu.
10. Application settings (color scheme, project options, significant digits for the interface and CSV export, the truncation of the effective degrees of freedom, and the Monte Carlo convergence significant digits, batch size, maximum number of batches and maximum number of simultaneous simulations) can be accessed via 'Sigma > Settings…' (Ctrl+,). On macOS use 'Sigma > Preferences…' in the application menu. Ctrl+Tab and Ctrl+Shift+Tab switch between the tabs of the settings window.

## Calculating input parameter properties
Click 'Calculate properties…' below the degrees of freedom in the input parameter window to calculate the values of an input parameter. Choose the tab that matches the available information:

| Tab | Enter | Calculated values |
|---|---|---|
| Readings | Two or more independent, repeated readings, separated by spaces, semicolons or new lines | The mean as input estimate, the standard deviation of the mean as standard uncertainty, and the Student's t-distribution with the number of readings minus 1 as degrees of freedom ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 4.2) |
| Half-width | Half of the width of the distribution (`a` for `± a`) and the distribution type | The standard uncertainty, the chosen distribution type and infinite degrees of freedom ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 4.3.7 and 4.3.9) |
| Limits | The lower and upper limit, and the distribution type | The midpoint of the limits as input estimate, the standard uncertainty, the chosen distribution type and infinite degrees of freedom ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 4.3.7 and 4.3.9) |
| Expanded uncertainty | The expanded uncertainty, e.g. from a calibration certificate, with its coverage factor or level of confidence | The standard uncertainty. With the level of confidence, also the normal distribution with infinite degrees of freedom ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 4.3.3 and 4.3.4) |

- The calculated values are shown under 'Values to fill in', rounded to the significant digits of the interface. 'Apply' fills them in with full precision and leaves the other fields unchanged. Nothing is saved until 'Save input parameter' is clicked.
- When the distribution type is `none`, it's replaced by `normal` if the calculation doesn't give a distribution.
- For the resolution of a digital display, use half of the resolution as half-width of a `uniform` distribution.
- Use the coverage factor when it's known. The level of confidence assumes a normal distribution.
- Readings use a point as decimal separator. A comma inside a number is refused, because its meaning isn't clear.
- With fewer than 4 readings, a warning is shown: the standard deviation of the Student's t-distribution is infinite or undefined for 1 or 2 degrees of freedom, so a Monte Carlo simulation isn't reliable.
- The entered data, such as the readings, is kept until the input parameter window is closed. It isn't stored in the project.

## GUM uncertainty framework
- The GUM uncertainty framework ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E)) uses the law of propagation of uncertainty, based on a first-order (linear) approximation of the measurement function `y = f(x1, ..., xN)` around the input estimates. The estimate of the output parameter is the measurement function evaluated at the input estimates. For strongly nonlinear measurement functions, this approximation may not be adequate; use the Monte Carlo simulation instead.
- The sensitivity coefficient `ci` of each input parameter `xi` is the partial derivative of the measurement function at the input estimates. It is calculated numerically with the five-point central difference formula, with a step size of 1e-6 × the input estimate (or 1e-6 when the input estimate is 0). When the measurement function isn't finite near the input estimate (e.g. `sqrt(X)` at X = 0), the partial derivative doesn't exist: the sensitivity is shown as 'undefined at input estimate', and the combined standard uncertainty, effective degrees of freedom, coverage factor, expanded uncertainty and contributions are shown as '-'. Constants (the distribution none or a standard uncertainty of 0) don't contribute, so their undefined sensitivity doesn't affect the results.
- The uncertainty component of an input parameter is `|ci| u(xi)`, with `u(xi)` the standard uncertainty of the input parameter `xi`. Constants (distribution `none`) don't contribute.
- The combined standard uncertainty is calculated from the uncertainty components and the correlations `r(xi, xj)` between the input parameters ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 5.1.2 and 5.2.2): `uc(y)² = Σ ci² u(xi)² + 2 Σi<j ci cj u(xi) u(xj) r(xi, xj)`. The uncertainty budget shows the contribution of each component to `uc(y)²`, split into the part of its own variance and the part of its correlations (which can be negative).
- The expanded uncertainty is `U = k uc(y)`. The level of confidence of the output parameter specifies the required coverage probability: the fraction of the possible values of the output parameter that the interval `y ± U` is expected to contain ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) 6.2.1). The coverage factor `k` is the two-sided quantile of the Student's t-distribution with the effective degrees of freedom for this coverage probability: the interval `[-k, k]` contains this fraction of the t-distribution ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) G.3 and G.4). For infinite effective degrees of freedom, it's the quantile of the normal distribution (e.g. `k` = 1.96 for 95%).
- The effective degrees of freedom of an output parameter, which follow from the degrees of freedom of the input parameters, are calculated using the Welch-Satterthwaite formula ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) G.4.1), which applies to uncorrelated input parameters. For correlated input parameters, the extension by H. Castrup (*A Welch-Satterthwaite Relation for Correlated Errors*, 2010) is used, which is not part of the GUM.
- By default, the effective degrees of freedom are truncated to the next lower integer, as in the examples of the GUM. With negative correlations, the result of the extension can be below 1. The truncated effective degrees of freedom are then limited to 1.
- The denominator of the extension can even become negative (for a valid set of correlations), which is outside the valid domain of the formula. The effective degrees of freedom are then set to 1, with and without truncation.
- Such a low value indicates that the GUM uncertainty framework is not reliable for this output parameter; use the Monte Carlo simulation instead.
- The truncation can be switched off in the settings ('Effective DOF' tab) or with `--truncatedof false`. The coverage factor is then calculated from the Student's t-distribution with the non-integer effective degrees of freedom, which corresponds to interpolating in the table of the t-distribution. Both are allowed by [JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) G.4.1 note 1.

## Monte Carlo simulation
- The Monte Carlo simulation implements the propagation of distributions of [JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008) (supplement 1 to the GUM). Instead of a linear approximation of the measurement function, samples are drawn from the probability distributions of the input parameters (taking their correlations into account), and the measurement function is evaluated for each set of samples. This gives a numerical representation of the probability distribution of the output parameter.
- The output estimate and standard uncertainty are the mean and standard deviation of the output values, and the coverage interval is the probabilistically symmetric interval that contains the fraction of the output values given by the level of confidence (the coverage probability), with equal fractions of the output values below and above the interval ([JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008) 7.7). No sensitivity coefficients or effective degrees of freedom are needed, so the simulation is also suitable for nonlinear measurement functions and asymmetric output distributions. It can also be used to validate the results of the GUM uncertainty framework ([JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008) section 8).
- The output of the measurement function must be finite for all sampled input values. When it isn't for a set of samples (e.g. `sqrt(X)` with X around 0, where negative samples give no real value), the simulation stops and the status shows the input values of that set of samples.
- The simulation runs in batches of function evaluations (see the batch size setting). Each batch is split into chunks of 10,000 samples, each with its own random seed based on the batch and chunk number. The chunks are evaluated in parallel on all available CPU cores and combined in a fixed order.
- The batches are repeated until the results have stabilized, using the adaptive Monte Carlo procedure of [JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008) section 7.9. After each batch, the estimate, the standard uncertainty and both endpoints of the coverage interval are determined for that batch, together with the standard deviations of the averages of these values over all batches so far. The simulation has converged when twice each of these standard deviations is within the numerical tolerance δ, which follows from the Monte Carlo significant digits setting (section 7.9.2). *Sigma* uses a tolerance of δ/5 for this criterion, as recommended in section 8.2 for Monte Carlo results that are used to validate the GUM uncertainty framework. This typically requires about 25 times as many function evaluations as a tolerance of δ. All batches are used for the results.
- Convergence is checked from the 10th batch onwards, so a simulation runs at least 10 batches (10 × the batch size).
- When a simulation doesn't converge within the maximum number of batches, the status shows the convergence factor: the fraction of the required convergence that was reached (1 means converged). It increases roughly with the square root of the number of function evaluations. With a convergence factor of 0.50, about 4 times as many (1 / 0.50²) are therefore needed.
- Monte Carlo results are reproducible: the same project and settings give the same samples and results on every machine and platform (Windows, macOS and Linux), regardless of the number of CPU cores. Only the last digits of the full precision values stored in project files may differ between platforms, due to differences in the platforms' math libraries.

### Simultaneous simulations
The simulations of several output parameters can run simultaneously. They share the available CPU cores, so each of them takes longer, but their results are the same as when they run one after the other. 'Start' and 'Stop' apply to the selected output parameter, 'Start all' and 'Stop all' to all output parameters.

- The setting 'Maximum number of simultaneous simulations' (1 to 8, default 2) limits how many simulations run at the same time. The others wait in a queue, and start in the order in which 'Start' was clicked. A waiting output parameter shows a clock symbol in its table, and its last results remain visible until its simulation starts.
- 'Stop' removes a waiting simulation from the queue and keeps its last results.
- A higher maximum applies at once. A lower maximum doesn't stop running simulations.
- A waiting simulation uses the other Monte Carlo settings (significant digits, batch size and maximum number of batches) as they are when it starts.
- Each running simulation keeps all its samples in memory until it finishes, so a high maximum combined with a large batch size can use a lot of memory.

### Locked objects
While a simulation runs or waits, the objects that it uses or that would affect it are locked. They can be selected, but not edited or deleted. A locked object shows a lock symbol in the first column of its table (or a clock symbol for a waiting output parameter):

| Object | Locked while |
|---|---|
| Output parameter | its simulation runs or waits |
| Input parameter | the simulation of an output parameter that uses it in its measurement function runs or waits |
| Correlation | the simulation of an output parameter that uses both of its input parameters runs or waits |

- All other parameters and correlations can be added, edited and deleted. A locked parameter can be duplicated. A new or changed correlation that would affect a running or waiting simulation can't be saved until that simulation has finished.
- Undo, redo, the undo history, creating, opening, saving and clearing a project, and exporting the results to a CSV file are not available while any simulation runs or waits.
- The locks are released when the simulation finishes or is stopped. Each simulation is a separate step in the undo history.

For example, while the simulation of `Y1 = X1 + X2` runs, `Y1`, `X1`, `X2` and the correlation between `X1` and `X2` are locked. The correlation between `X2` and `X3` can still be edited.

### Exporting Monte Carlo samples
The samples of a Monte Carlo simulation can be exported to a CSV file, for example to use them as training data. Each row contains the values of the input components followed by the resulting output value; the header row contains their names. All samples used for the Monte Carlo results are exported, at full (round-trip) precision. The file is only written when the simulation converges. The samples are not stored in the project file. Two simulations can't export to the same file simultaneously. A dialog shows the result of each export when its simulation has finished, or as soon as any other open window or dialog is closed.

In the GUI, use *Monte Carlo simulation > Start and export samples…*. On the command line:
```bash
Sigma --headless --open project.sig --run Y --export-samples y_samples.csv
Sigma --headless --open project.sig --run-all --export-samples-dir samples
```

With `--export-samples-dir`, each file is named after its output parameter. Characters that are not allowed in file names are replaced by `_`. When two output parameters would get the same file name (compared case-insensitively), `_2`, `_3`, etc. is appended in the order of the output parameters, and the changed file name is reported. The header row of each file contains the actual output parameter name.

## Project file changes outside of Sigma
- While a project file is open, *Sigma* monitors it. When the project data that *Sigma* loads (the input parameters, correlations and output parameters with their Monte Carlo results) differs from the data *Sigma* last read or wrote, the dialog 'Project file changed' is shown with the options 'Reload project' (the unsaved changes are lost) and 'Cancel'. Other changes are ignored: the Sigma version, the formatting, unknown fields, items that are skipped when loading, and values that are corrected to the same value when loading. A file that can no longer be loaded counts as changed.
- When the project file is removed (or renamed or moved), the dialog 'Project file has been removed' is shown with the options 'Save project' (at the same location), 'Save project as…' and 'Cancel'.
- After 'Cancel' (or Escape), *Sigma* doesn't ask again for the same open project file, until a project is opened or the project is saved to another file.
- The dialogs are postponed while the main window isn't active, any Monte Carlo simulation runs, or another window or dialog is open.
- After a detected change or removal, the project has unsaved changes ('*' in the title), also after undo, until it's saved, (re)loaded or a new project is created. Auto Save is paused in the meantime: changes are not saved automatically, so the changed file isn't overwritten and a removed file isn't recreated without the user's consent. Auto Save resumes after saving explicitly ('Project > Save', 'Save As…' or the options of the dialogs), loading a project or creating a new project.
- Switching on Auto Save ('Project > Auto Save' or in the settings window) saves any unsaved changes. Saving other settings in the settings window doesn't save the project.

## Demo projects
The [demo projects](https://github.com/ramonobdam/sigma/tree/main/demo_projects) folder contains *Sigma* project files (`.sig`) and reference CSV exports for the calculation examples given in GUM parts [JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E) and [JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008). Note that the demo projects are also added to the installation folder when you use the installer.

The subfolder `python` contains a script for each demo project. It uses the [Python module](#python-module) to create the project and calculate the results, and saves the project file and CSV file in the working directory.

*Sigma* projects can be opened using 'Project > Open…' (Ctrl+O) from the main menu or via `--open <file>` on the command line.

## Command-line interface
### Usage
- Windows: `Sigma [options]`
- macOS: `./Sigma.app/Contents/MacOS/Sigma [options]`
- Linux: `./Sigma [options]`

| Option | Description |
|:---------|:-------------|
| `-h`, `--help` | Displays help on command-line options (on Windows, `-?` is also supported) |
| `-v`, `--version` | Displays version information |
| `-H`, `--headless` | Runs *Sigma* without the GUI |
| `--open <file>` | Opens a project from `<file>` |
| `--run <par>` | Runs Monte Carlo simulation for output parameter `<par>` |
| `--run-all` | Runs Monte Carlo simulation for all output parameters |
| `--save <file>` | Saves the project to `<file>` |
| `--export <file>` | Exports the results to CSV file `<file>` |
| `--export-samples <file>` | Exports the Monte Carlo samples of `--run` to CSV `<file>` |
| `--export-samples-dir <dir>` | Exports the Monte Carlo samples of `--run-all` to CSV files in `<dir>`, one file `<par>.csv` per output parameter |
| `--to-json` | Prints the project data to stdout in JSON format |
| `--results-json` | Prints the project data including the GUM results to stdout in JSON format (see [GUM results](#gum-results)) |
| `--from-json` | Loads the project data from stdin in JSON format |
| `--csvdigits <digits>` | Sets the CSV export significant digits (1 to 20, default 10) |
| `--truncatedof <bool>` | Sets the truncation of the effective degrees of freedom to the next lower integer (`true` or `false`, default `true`, see [GUM uncertainty framework](#gum-uncertainty-framework)) |
| `--mcdigits <digits>` | Sets the Monte Carlo significant digits (1 to 3, default 2) |
| `--mcbatchsize <size>` | Sets the Monte Carlo batch size (1e+02 to 1e+06, default 1e+05) |
| `--mcmaxbatches <num>` | Sets the Monte Carlo maximum number of batches (1e+01 to 1e+05, default 1e+03) |

### Processing order
The options are always processed in the following order, regardless of the order in which they are given on the command line:
1. `--help` or `--version`: the help or version information is printed and no other options are processed
2. Setting options (`--csvdigits`, `--truncatedof`, `--mcdigits`, `--mcbatchsize`, `--mcmaxbatches`)
3. `--open`
4. `--from-json`
5. `--run`, with `--export-samples` when given
6. `--run-all`, with `--export-samples-dir` when given
7. `--save`
8. `--export`
9. `--to-json` or `--results-json`

`--export-samples` and `--export-samples-dir` are checked before the first simulation starts: they require `--run` and `--run-all` respectively. `--to-json` and `--results-json` can't be combined, and the output parameter of `--run` must exist, which is checked at the same time. An error in the options or in reading or writing a file stops the processing, and *Sigma* exits with the corresponding [exit code](#exit-codes). A failed Monte Carlo simulation doesn't stop the processing: the other simulations and options are processed, and *Sigma* exits with exit code `4` at the end. The reason is reported on stderr, and is also in the `status` of the `monteCarlo` object, or in the `error` of the `results` object for an invalid measurement function.

### Notes
- Without `--headless`, the GUI is started and the options are processed once the main window has been loaded. The GUI then remains open, unless an error occurred. If no project is loaded via `--open` or `--from-json` and 'Restore last project on startup' is enabled, the last project is opened.
- In headless mode, the stored application settings are not used: the default settings apply, unless they are overruled by the setting options. In GUI mode, the setting options overrule the stored application settings and are stored when *Sigma* is closed.
- The setting values may be given in scientific notation (e.g. `--mcbatchsize 1e4`). Non-integer values are rounded to the nearest integer.
- Output parameter names given with `--run` are case-insensitive. Use quotes for names that contain spaces.
- `--run-all` runs the Monte Carlo simulations of all output parameters one after the other, in the order in which they are defined in the project.
- A Monte Carlo simulation fails when the output parameter is invalid, or when the simulation does not converge within the maximum number of batches. A simulation runs at least 10 batches, see [Monte Carlo simulation](#monte-carlo-simulation).
- `--from-json` adds the JSON project data to the current project. It can be combined with `--open` to add items to an existing project.
- Error and warning messages (e.g. for invalid input parameters that are skipped while loading a project) are written to stderr.

### Exit codes
| Code | Description |
|:-----|:------------|
| `0` | Success |
| `1` | Usage error: unknown option, invalid setting value, invalid project JSON input (`--from-json`, see [JSON format](#json-format)), `--export-samples` / `--export-samples-dir` without `--run` / `--run-all`, both `--to-json` and `--results-json`, or an unknown output parameter (`--run`) |
| `2` | Project could not be loaded (`--open`) |
| `3` | Project could not be saved (`--save`) |
| `4` | Monte Carlo simulation failed (`--run`, `--run-all`), after all options have been processed |
| `5` | CSV file could not be exported (`--export`), or Monte Carlo samples could not be exported (`--export-samples`, `--export-samples-dir`) |
| `130` | Interrupted by the user (Ctrl+C) |
| `255` | The GUI could not be loaded |

### Examples
Open a project, run all Monte Carlo simulations in headless mode, save the project, and export the results:
```bash
Sigma --headless --open project.sig --run-all --save project.sig --export export.csv
```

Run the Monte Carlo simulation for output parameter `Y1` with 1 significant digit and a batch size of 10,000, and print the results in JSON format:
```bash
Sigma -H --open project.sig --mcdigits 1 --mcbatchsize 1e4 --run Y1 --to-json
```

Open a project and print it with the GUM results in JSON format:
```bash
Sigma -H --open project.sig --results-json
```

Create a project from a JSON file and save it as a *Sigma* project:
```bash
Sigma -H --from-json --save project.sig < project.json
```

## Python module
The Python module `sigma_uncertainty` describes a project with Python objects and runs *Sigma* in the background for the calculations:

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

A saved project can be opened in the application. The module requires Python 3.10 or later and an installed *Sigma* 2.0.0 or later. See the [README of the Python module](python/README.md) for the installation and a description of all functions.

## AI agents
With the [skill for AI agents](skills/sigma-uncertainty/SKILL.md), you can describe a measurement in your own words and let an AI agent calculate its uncertainty with *Sigma*. The agent asks for missing information, shows the input data (input parameters, correlations and output parameters) for you to confirm, runs the calculations with the [Python module](#python-module) and saves a project file.

1. Install *Sigma* and the [Python module](python/README.md#installation).
2. Copy the folder `skills/sigma-uncertainty` to the skills folder of your agent, e.g. `.claude/skills`, `.codex/skills`, `.github/skills` or `.agents/skills`. The folder is in the installation folder of *Sigma* and in this repository ('Code > Download ZIP' on GitHub). Copy it again after an update. The agent must be able to run programs on your computer.
3. Describe your measurement, for example: "I measured a voltage of 5.007, 4.994, 5.005, 4.990 and 4.999 V over a resistor with a current of 19.66 mA. What is the uncertainty of the resistance?"

An AI agent can make mistakes, such as a wrong measurement function or a missing source of uncertainty. Open the project file in *Sigma* and check the input parameters, correlations and measurement function before you use the results.

## JSON Format
*Sigma* projects (.sig) are loaded and saved in JSON format and can also be imported and exported using the `--from-json` and `--to-json` command-line options. `--results-json` also exports the [GUM results](#gum-results). The JSON format can be used to create projects programmatically or integrate *Sigma* with other tools.

### Structure
A *Sigma* project JSON object contains the *Sigma* version and three arrays:

```json
{
    "Sigma version":    "1.6.0",
    "inputParameters":  [ ... ],
    "correlations":     [ ... ],
    "outputParameters": [ ... ]
}
```

| Field              | Type   | Required | Description                                                  |
|--------------------|--------|----------|--------------------------------------------------------------|
| `Sigma version`    | string | no       | Version of *Sigma* that created the JSON (the version in the examples is arbitrary). Written by *Sigma*, ignored when loading, so files of other versions can be loaded. |
| `inputParameters`  | array  | no       | Input parameters (see below)                                 |
| `correlations`     | array  | no       | Correlations between input parameters (see below)            |
| `outputParameters` | array  | no       | Output parameters (see below)                                |

The input parameters are loaded first, followed by the correlations and the output parameters, regardless of the order of the fields in the JSON object.

Before a project is loaded (from a project file or via `--from-json`), its structure is checked. The project is not loaded, and the currently open project is kept, when:
- the data is not valid JSON or not a JSON object,
- `inputParameters`, `correlations` or `outputParameters` is not an array of objects,
- a non-empty JSON object contains none of the fields above (e.g. a JSON file that is not a *Sigma* project).

An empty JSON object (`{}`) is a valid, empty project.

### Input parameters
Each input parameter defines a quantity with an associated probability distribution.

```json
{
    "Id":              "{ac7a4821-a1a4-4d72-88f5-f29b00779d41}",
    "name":            "X1",
    "unit":            "m",
    "nominalValue":    0,
    "stdUncertainty":  1,
    "distribution":    "normal",
    "DOFInfinite":     true,
    "DOF":             1
}
```

| Field            | Type    | Required | Default    | Description                                      |
|------------------|---------|----------|------------|--------------------------------------------------|
| `Id`             | string  | no       | generated  | UUID in `{xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx}` format. Required when referenced in a correlation. |
| `name`           | string  | yes      |            | Unique, case-insensitive name. Must start with a letter, may only contain letters, digits, underscores and periods (not at the end), and cannot be a mathematical function, operator or constant (e.g. `sin`, `and`, `pi`) |
| `unit`           | string  | no       | `""`       | Unit of measurement                              |
| `nominalValue`   | number  | no       | `0`        | Input estimate (best estimate of the quantity)   |
| `stdUncertainty` | number  | no       | `1`        | Standard uncertainty (≥0). A negative value is replaced by its absolute value. |
| `distribution`   | string  | no       | `"normal"` | Probability distribution (see below). An unrecognized value is replaced by `"normal"`. |
| `DOFInfinite`    | boolean | no       | `true`     | `true` if the degrees of freedom are infinite.    |
| `DOF`            | integer | no       | `1`        | Degrees of freedom in the range `[1, 1e6]`, used when `DOFInfinite` is `false`. Values outside the range are limited to the range, and decimals are removed. |

Input parameters with an invalid or duplicate name are skipped.

#### Distributions
| Value              | Description                  |
|--------------------|------------------------------|
| `normal`           | Normal (Gaussian) distribution |
| `uniform`          | Uniform (rectangular) distribution with half-width `√3 · stdUncertainty` |
| `triangular`       | Symmetric triangular distribution with half-width `√6 · stdUncertainty` |
| `arcsine`          | Arcsine (U-shaped) distribution with half-width `√2 · stdUncertainty` |
| <code>student's&nbsp;t</code>| Scaled and shifted Student's t-distribution with scale `stdUncertainty` and `DOF` degrees of freedom. Equal to the normal distribution when `DOFInfinite` is `true` |
| `none`             | Constant — no distribution   |

### Correlations
Correlations define the statistical dependence between pairs of input parameters. The input parameter Ids can be entered in arbitrary order. Only non-zero correlations need to be specified.

```json
{
    "Id":                "{bbf6947c-fd34-4b9e-b367-fbca27143be3}",
    "IdInputParameterA": "{ac7a4821-a1a4-4d72-88f5-f29b00779d41}",
    "IdInputParameterB": "{856a592f-4562-41ce-bb79-f1c57dbfba21}",
    "correlation":       0.5
}
```

| Field               | Type   | Required | Default   | Description                                      |
|---------------------|--------|----------|-----------|--------------------------------------------------|
| `Id`                | string | no       | generated | UUID of the correlation in `{xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx}` format |
| `IdInputParameterA` | string | yes      |           | `Id` of the first input parameter                |
| `IdInputParameterB` | string | yes      |           | `Id` of the second input parameter               |
| `correlation`       | number | no       | `0`       | Correlation coefficient in the range `[-1, 1]`   |

Correlations are skipped when they are invalid (an input parameter does not exist, both Ids refer to the same input parameter, or the coefficient is outside `[-1, 1]`) or when a correlation between the same input parameters was already defined.

In the Monte Carlo simulation, the correlation coefficient of two normally distributed input parameters (`normal`, or <code>student's&nbsp;t</code> with infinite degrees of freedom) is used as Pearson correlation, as in the GUM uncertainty framework. When at least one of the two input parameters has another distribution, the coefficient is interpreted as Spearman rank correlation. This only depends on the two correlated input parameters, not on the other input parameters of the measurement function.

Correlation coefficients of exactly -1 and 1 (fully correlated input parameters) are supported. Together, the correlations must be consistent: they must form a valid (positive semi-definite) correlation matrix. For example, when A and B, and A and C are strongly positively correlated, B and C can't be strongly negatively correlated. Correlations that are not specified are 0. In the GUI, a warning is shown when a correlation is inconsistent with the other correlations. It can still be saved, since correlations are entered one by one (e.g. with A–B = 0.9, adding A–C = 0.9 is only consistent once B–C is added as well). As long as the correlations are inconsistent, the Monte Carlo simulation of an output parameter that uses them is not possible and reports this in its status. For the Monte Carlo simulation, the correlation matrix is factorized using the Cholesky decomposition or, when that is not possible (e.g. for correlations of -1 or 1), using the eigendecomposition, which is allowed by [JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008) section 6.4.8.4 note 1.

### Output parameters
Each output parameter defines a measurand expressed as a measurement function (formula) of input parameters.

```json
{
    "Id":         "{a377bfca-38a4-4177-918c-0bc554859a3c}",
    "name":       "Y1",
    "unit":       "m",
    "formula":    "X1 + X2",
    "confidence": 0.95
}
```

| Field        | Type   | Required | Default   | Description                                                  |
|--------------|--------|----------|-----------|--------------------------------------------------------------|
| `Id`         | string | no       | generated | UUID of the output parameter in `{xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx}` format |
| `name`       | string | yes      |           | Unique, case-insensitive name of at least one character      |
| `unit`       | string | no       | `""`      | Unit of measurement                                          |
| `formula`    | string | yes      |           | Measurement function: mathematical expression using input parameter names |
| `confidence` | number | no       | `0.95`    | Level of confidence — the required coverage probability of the expanded uncertainty interval in the range `[0, 0.999]`, e.g. `0.95` for 95%. Values outside the range are limited to the range. |
| `monteCarlo` | object | no       |           | Monte Carlo simulation results (see below). Written by *Sigma*. |

Output parameters with an empty or duplicate name are skipped. Output parameters with an empty or invalid formula are loaded, but no results are calculated.

#### GUM results
With `--results-json`, *Sigma* adds a `results` object with the results of the [GUM uncertainty framework](#gum-uncertainty-framework) to each output parameter. Projects are saved without this object: *Sigma* calculates the GUM results when it loads a project, so the object is ignored then.

| Field                 | Type    | Description                                                     |
|-----------------------|---------|-----------------------------------------------------------------|
| `valid`               | boolean | `true` if the measurement function is valid                     |
| `error`               | string  | The message about the measurement function, as shown below it in the GUI: the reason when it's invalid, otherwise the input parameters that were detected |
| `estimate`            | number  | Output estimate                                                 |
| `standardUncertainty` | number  | Combined standard uncertainty                                   |
| `effectiveDOF`        | number  | Effective degrees of freedom                                    |
| `coverageFactor`      | number  | Coverage factor                                                 |
| `expandedUncertainty` | number  | Expanded uncertainty                                            |
| `components`          | array   | Uncertainty budget: an object for each input parameter in the measurement function (see below) |

| Component field           | Type   | Description                                                   |
|---------------------------|--------|---------------------------------------------------------------|
| `IdInputParameter`        | string | `Id` of the input parameter                                   |
| `sensitivity`             | number | Sensitivity coefficient                                       |
| `component`               | number | Uncertainty component                                         |
| `varianceContribution`    | number | Contribution of its own variance, as a fraction of the combined variance (0.25 means 25%) |
| `correlationContribution` | number | Contribution of its correlations, as a fraction of the combined variance (can be negative) |
| `totalContribution`       | number | The sum of both contributions                                 |

- When `valid` is `false`, only `valid` and `error` are given.
- Numbers that aren't finite are `null`, as JSON has no NaN or infinity. `effectiveDOF` is `null` when the effective degrees of freedom are infinite, and the contributions are `null` when the combined standard uncertainty is 0.
- When a sensitivity is undefined at the input estimate (see [GUM uncertainty framework](#gum-uncertainty-framework)), `sensitivity` and `component` of that input parameter are `null`, as are `standardUncertainty`, `effectiveDOF`, `coverageFactor`, `expandedUncertainty` and all contributions. An `effectiveDOF` of `null` therefore means infinite degrees of freedom when `standardUncertainty` is a number, and undefined ones when it's `null`.

#### Monte Carlo results
When saving a project or using `--to-json` or `--results-json`, *Sigma* adds a `monteCarlo` object with the Monte Carlo simulation results to each output parameter. The results are restored when the project is loaded. This object is not needed when creating a project manually. The Monte Carlo samples themselves are not stored (see [Exporting Monte Carlo samples](#exporting-monte-carlo-samples)).

| Field                  | Type    | Description                                                     |
|------------------------|---------|-----------------------------------------------------------------|
| `valid`                | boolean | `true` if the simulation converged and the results are valid    |
| `status`               | string  | Simulation status message                                       |
| `convergenceFactor`    | number  | Convergence factor: 1 if the simulation converged, 0 without a simulation (see [Monte Carlo simulation](#monte-carlo-simulation)) |
| `mean`                 | number  | Output estimate (mean of the simulated output values)           |
| `stdDeviation`         | number  | Standard uncertainty (standard deviation of the simulated output values) |
| `lowerBound`           | number  | Lower bound of the coverage interval                            |
| `higherBound`          | number  | Upper bound of the coverage interval                            |
| `numericalTolerance`   | number  | Numerical tolerance of the standard uncertainty                 |
| `histogramValues`      | array   | Histogram values of the simulated output distribution           |
| `histogramXMin`        | number  | Minimum output value of the histogram                           |
| `histogramXMax`        | number  | Maximum output value of the histogram                           |
| `histogramYMax`        | number  | Maximum histogram value                                         |
| `histogramLowerIndex`  | integer | Histogram bin index of the lower bound of the coverage interval |
| `histogramHigherIndex` | integer | Histogram bin index of the upper bound of the coverage interval |

### Example
A minimal project, as it can be created manually. It leaves out what *Sigma* adds when it writes a project: the `Sigma version`, the `Id` of the output parameter, and the `results` and `monteCarlo` objects.

```json
{
    "inputParameters": [
        {
            "Id":             "{ac7a4821-a1a4-4d72-88f5-f29b00779d41}",
            "name":           "X1",
            "unit":           "m",
            "nominalValue":   0,
            "stdUncertainty": 1,
            "distribution":   "normal",
            "DOFInfinite":    true
        },
        {
            "Id":             "{856a592f-4562-41ce-bb79-f1c57dbfba21}",
            "name":           "X2",
            "unit":           "m",
            "nominalValue":   2,
            "stdUncertainty": 3,
            "distribution":   "uniform",
            "DOFInfinite":    false,
            "DOF":            10
        }
    ],
    "correlations": [
        {
            "IdInputParameterA": "{ac7a4821-a1a4-4d72-88f5-f29b00779d41}",
            "IdInputParameterB": "{856a592f-4562-41ce-bb79-f1c57dbfba21}",
            "correlation":       0.5
        }
    ],
    "outputParameters": [
        {
            "name":       "Y1",
            "unit":       "m",
            "formula":    "X1 + X2",
            "confidence": 0.95
        }
    ]
}
```

With `--results-json`, *Sigma* adds this `results` object to output parameter `Y1`:

```json
"results": {
    "valid":               true,
    "error":               "Input parameters detected: X1, X2",
    "estimate":            2,
    "standardUncertainty": 3.605551275,
    "effectiveDOF":        20,
    "coverageFactor":      2.085963447,
    "expandedUncertainty": 7.521048168,
    "components": [
        {
            "IdInputParameter":        "{ac7a4821-a1a4-4d72-88f5-f29b00779d41}",
            "sensitivity":             1,
            "component":               1,
            "varianceContribution":    0.07692307692,
            "correlationContribution": 0.1153846154,
            "totalContribution":       0.1923076923
        },
        {
            "IdInputParameter":        "{856a592f-4562-41ce-bb79-f1c57dbfba21}",
            "sensitivity":             1,
            "component":               3,
            "varianceContribution":    0.6923076923,
            "correlationContribution": 0.1153846154,
            "totalContribution":       0.8076923077
        }
    ]
}
```

### Notes

- Missing `Id` fields are generated automatically by *Sigma* when the project is loaded, and are included when the project is saved. When creating JSON manually, Ids can be omitted unless correlations are defined, in which case `Id` must be specified for the referenced input parameters. Ids without curly braces are also accepted.
- When input parameters have the same `Id`, the first one keeps it and the others get a new one, which is reported on stderr. A correlation with that `Id` only applies to the first one. The same is done for correlations, and for output parameters.
- Invalid values are reported on stderr. Values that are out of range are corrected as described above, and items that cannot be loaded are skipped.
- The `formula` field supports standard mathematical operators (`+`, `-`, `*`, `/`, `%`, `^`) and functions (`sin()`, `cos()`, `sqrt()`, `exp()`, `abs()`, `log()`, `log10()` etc.) via the [ExprTk](https://www.partow.net/programming/exprtk/index.html) expression parser.
- The mathematical constants `pi`, `epsilon` and `inf` are reserved and cannot be used as input parameter names.
- Leading and trailing whitespace in `name`, `unit`, `distribution`, and `formula` strings is trimmed automatically.

## Automated tests
*Sigma* contains a Qt Test based test suite containing unit and regression tests, and Qt Quick tests of the QML components.

### C++ tests
Each file is a separate test program that is registered with CTest.

| File | Focus |
|---|---|
| `tst_commandlineinterface.cpp` | Command-line options, run with the *Sigma* program: exit codes, JSON input and output, saving, exporting and Monte Carlo simulations |
| `tst_correlation.cpp` | Validity, uniqueness and consistency of correlations, JSON round-trip |
| `tst_demoprojects.cpp` | Regression tests for all demo projects defined in `demo_projects.json`: runs each project via the CLI and compares the saved `.sig` and exported `.csv` with reference results |
| `tst_densitycurve.cpp` | Points, range and standard uncertainty of the probability density graph |
| `tst_diffutil.cpp` | Undo/redo transactions and the saved state of the undo stack |
| `tst_distribution.cpp` | Inverse CDFs, densities and sampling of the distributions, accuracy of the normal and Student's t functions |
| `tst_inputcalculator.cpp` | Input values from readings, a half-width, limits or an expanded uncertainty, reading the numbers |
| `tst_inputparameter.cpp` | Validation of input parameters, ExprTk symbol table, JSON round-trip |
| `tst_mixedcopulasampler.cpp` | Portable random number generator, correlated sampling, correlation matrix factorization |
| `tst_model.cpp` | Table model of the parameters and correlations: signals, removing rows, locked and queued state |
| `tst_montecarlo.cpp` | Convergence, stopping, reproducibility, correlations, sample export, JSON round-trip |
| `tst_outputmodel.cpp` | Results and uncertainty budget tables: following the selected output parameter and its changes |
| `tst_outputparameter.cpp` | Compiling the measurement function, the GUM uncertainty budget (validated against [JCGM 100](https://doi.org/10.59161/JCGM100-2008E) Annex H.1), the results in JSON format, copying and locking during a simulation, waiting simulations |
| `tst_projectfilemonitor.cpp` | Detecting changes and removal of the open project file, and their effect on unsaved changes and Auto Save |
| `tst_qml.cpp` | Qt Quick tests of the QML components (see [Qt Quick tests](#qt-quick-tests)) |
| `tst_samplebatch.cpp` | Generating sample batches: reproducibility, correlations, invalid output values |
| `tst_samplewriter.cpp` | CSV export of Monte Carlo samples, sample file names |
| `tst_statistics.cpp` | Mean, standard deviation, coverage interval and histogram |
| `tst_stringutils.cpp` | Number and CSV formatting, locale behavior, file path conversion |
| `tst_uncertaintycalculation.cpp` | Adding, changing and removing parameters and correlations, undo/redo, loading and saving projects, unsaved changes and Auto Save, simultaneous and waiting simulations, locked objects |
| `tst_uncertaintycomponent.cpp` | Sensitivity, component and correlation contributions, Welch-Satterthwaite |

### Qt Quick tests
`tst_qml` runs all `tests/qml/tst_*.qml` files with the QML module of the application and the real application logic. The test files share the helpers in `TestHelpers.qml` and use `ParentWindow.qml` as a stand-in for the main window.

| File | Focus |
|---|---|
| `tst_setup.qml` | Test setup: context properties, singletons, showing a window and a dialog |
| `tst_basewindow.qml` | BaseWindow, the base type of the windows: title and window position |
| `tst_colorbehavior.qml` | ColorBehavior: fading a color, or changing it at once when disabled |
| `tst_comboboxlistmodel.qml` | ComboBoxListModel: keeping the case of the edit text |
| `tst_contextmenus.qml` | The context menus: visible and enabled items, texts and actions |
| `tst_correlationeditwindow.qml` | CorrelationEditWindow: opening, validating and saving a correlation |
| `tst_correlationswindow.qml` | CorrelationsWindow: adding, editing and deleting correlations, keyboard navigation, locked correlations |
| `tst_densitygraph.qml` | DensityGraph: the graph or the message, the series and the axes |
| `tst_graphaxisx.qml` | GraphAxisX: the digits of the labels, the number of intervals and the shifts of the labels at the ends |
| `tst_graphticklabel.qml` | GraphTickLabel: the label of a tick, without rounding errors at 0, and the shift of a label at an end |
| `tst_iconmessage.qml` | IconMessage: the icon, color and wrapping of a warning or an error |
| `tst_inputcalculatorwindow.qml` | InputCalculatorWindow: the tabs, calculating and applying the values of an input parameter, keyboard navigation |
| `tst_inputparamwindow.qml` | InputParamWindow: opening, validating, calculating and saving an input parameter, the columns and the density graph |
| `tst_main.qml` | The main window: menus, shortcuts, context menus, opening and saving projects, starting and stopping simulations, sample export results |
| `tst_menustate.qml` | The MenuState singleton: the enabled state of the menu items |
| `tst_outputparamwindow.qml` | OutputParamWindow: opening, validating and saving an output parameter |
| `tst_projectfilechanged.qml` | ProjectFileChanged dialog: texts, actions and keyboard navigation |
| `tst_projectfilemonitor.qml` | ProjectFileMonitor: showing and postponing the ProjectFileChanged dialog |
| `tst_properties.qml` | The Properties singleton: the availability of undo and redo |
| `tst_settingswindow.qml` | SettingsWindow: the tabs, validating, saving, canceling and resetting the settings |
| `tst_sigmatabbar.qml` | SigmaTabBar and SigmaTabButton: choosing a tab, keyboard navigation, colors and separators |
| `tst_sigmatextarea.qml` | SigmaTextArea: typing several lines, keyboard navigation, scrolling, selecting, error message and colors |
| `tst_sigmatextfield.qml` | SigmaTextField: scrolling of a text that is longer than the field |
| `tst_stepper.qml` | Stepper: the default width, the alignment of a value that is longer than the field, and a value with a binding |
| `tst_symbolcombobox.qml` | SymbolComboBox: the symbols for units, keyboard navigation of the field and the symbol button |
| `tst_symbolfield.qml` | SymbolField: the Greek letters and their buttons, colors of the pressed buttons |
| `tst_tables.qml` | The tables: keyboard navigation, selection, context menu, icons and colors of the cells, opening the edit window |
| `tst_textcursor.qml` | TextCursor, the cursor of the text field and the text area: visibility and blinking |
| `tst_undohistorywindow.qml` | UndoHistoryWindow: selecting and restoring a state, undo and redo, keyboard navigation |

### Python tests
The tests of the [Python module](#python-module) are in `python/tests`, and use `unittest` from the Python standard library. CTest runs them as one test, `python_module`, with the *Sigma* executable of the build.

| File | Focus |
|---|---|
| `test_calculations.py` | Values of an input parameter from readings, a half-width, limits or an expanded uncertainty |
| `test_correlation.py` | Correlation: the input parameters and the coefficient |
| `test_demoscripts.py` | The scripts of the demo projects give the same GUM results as the reference CSV files |
| `test_errors.py` | The errors and the warning: messages and properties |
| `test_executable.py` | Finding *Sigma* and checking its version |
| `test_expression.py` | Expressions: operators, parentheses, renamed input parameters |
| `test_functions.py` | The functions for expressions, such as `sqrt()` |
| `test_inputparameter.py` | InputParameter and Distribution: properties, creating an input parameter from calculated values |
| `test_json.py` | Conversion to and from the JSON format, skipped and changed objects |
| `test_montecarloresult.py` | Monte Carlo results and the histogram |
| `test_outputparameter.py` | OutputParameter: properties, no results without a project |
| `test_package.py` | The version and the public names of the module |
| `test_project.py` | Project: adding and removing objects, validating, calculating, simulations, outdated results, files |
| `test_result.py` | GUM results and the uncertainty budget (validated against [JCGM 100](https://doi.org/10.59161/JCGM100-2008E) Annex H.1) |
| `test_runner.py` | Running *Sigma*: input and output, exit codes, timeout |
| `test_samplesexport.py` | Exporting Monte Carlo samples via a temporary folder |
| `test_settings.py` | Settings: defaults, types and command-line options |

The test is only added when CMake finds Python 3.10 or later. To use another Python installation, configure with `-DPython3_EXECUTABLE=<path>`.

### Build integration
The main *Sigma* CMakeLists.txt contains a `SIGMA_BUILD_TESTS` option, which is enabled by default. When enabled, CMake adds the `tests` subdirectory and registers the test executables with CTest. The tests require the Qt Test and Qt Quick Test modules; disable the option with `-DSIGMA_BUILD_TESTS=OFF` if they are not available. The application code except `main.cpp` (the QML module `Sigma` with the QML files, all C++ sources and the resources) is the static library `SigmaLib`, which is used by both the application and the Qt Quick tests.

From the project root, configure and build the project with tests enabled, then run the tests. The `build` directory is created in the project root and stores the generated build files and compiled binaries.
```bash
cmake -B build -S . -DSIGMA_BUILD_TESTS=ON
cmake --build build
ctest --test-dir build --output-on-failure
```

## About
*Sigma – Measurement Uncertainty Toolkit*, which consists of the application and the Python module, is designed and developed by Ramon Obdam. Most of the original application was written by hand. AI tools assisted with later development, such as new features, the automated tests and the Python module. The design decisions, reviews and releases are made by the author. The calculations are validated against the examples of the GUM, see [Automated tests](#automated-tests).

## License
*Sigma* is released under the [MIT license](LICENSE).
