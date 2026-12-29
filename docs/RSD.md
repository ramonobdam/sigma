## What Sigma can do for you
*Sigma* makes measurement uncertainty analysis easy, from a simple uncertainty budget to a Monte Carlo simulation:

- **Enter your measurement function and get the uncertainty budget instantly.** The sensitivity coefficients are calculated automatically, and a color scale shows the critical components.
- **Follow the GUM**, the *Guide to the expression of Uncertainty in Measurement*. *Sigma* implements its [uncertainty framework](https://github.com/ramonobdam/sigma#gum-uncertainty-framework) ([JCGM 100:2008](https://doi.org/10.59161/JCGM100-2008E)) and [Monte Carlo method](https://github.com/ramonobdam/sigma#monte-carlo-simulation) ([JCGM 101:2008](https://doi.org/10.59161/JCGM101-2008)).
- **Take correlations into account.** Both independent and correlated input parameters are supported.
- **Start from the information you have.** *Sigma* [calculates the standard uncertainty](https://github.com/ramonobdam/sigma#calculating-input-parameter-properties) from repeated readings, limits or a calibration certificate.
- **Automate your calculations.** Run *Sigma* from your own scripts with the [Python module](https://pypi.org/project/sigma-uncertainty/), or integrate it into your workflow with the [command-line interface](https://github.com/ramonobdam/sigma#command-line-interface) and the [JSON format](https://github.com/ramonobdam/sigma#json-format).
- **Use it on your own platform.** *Sigma* runs on Windows, macOS and Linux.

![The main window of Sigma with an uncertainty budget and a Monte Carlo simulation](https://raw.githubusercontent.com/ramonobdam/sigma/main/resources/screenshots/Sigma_H1_main_light.png)

## See it in action
Watch the [demo video](https://youtu.be/E05iEmj3GHA) on YouTube, or open one of the [demo projects](https://github.com/ramonobdam/sigma#demo-projects) with the calculation examples of the GUM.

![Calculating the properties of an input parameter from repeated readings](https://raw.githubusercontent.com/ramonobdam/sigma/main/resources/screenshots/Sigma_input_parameter_calc_readings_light.png)

## Get started
1. Download the installer for Windows or macOS from the [latest release](https://github.com/ramonobdam/sigma/releases/latest), or [build *Sigma* yourself](https://github.com/ramonobdam/sigma#installation), e.g. on Linux.
2. Follow the [quick start guide](https://github.com/ramonobdam/sigma#quick-start-guide).
3. To use *Sigma* in Python, install the module with `pip install sigma-uncertainty` and see its [documentation](https://github.com/ramonobdam/sigma/blob/main/python/README.md).

The [README](https://github.com/ramonobdam/sigma#readme) on GitHub contains the full documentation. Questions, bug reports and suggestions are welcome as [GitHub issues](https://github.com/ramonobdam/sigma/issues).
