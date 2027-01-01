# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Input tables and report of a Sigma project, for AI agents

show_input() prints the tables of the input data, to confirm before the
calculation.
create_report() calculates the results and saves the project file, the CSV
file, the histograms and a report in Markdown. The tables have the same column
names as in the Sigma application.
"""

import math
import pathlib
import sys

import sigma_uncertainty as sigma


def show_input(project, *, sources, assumptions, correlations=""):
    """Prints the tables of the input data, without calculating the results

    Args:
        project: The Project.
        sources: Dictionary with the meaning and source of each input
            parameter, by name.
        assumptions: List of assumptions, including the effects that are not
            included.
        correlations: Type (Pearson or Spearman) and source of the
            correlation coefficients. Required if the project has any.

    Raises:
        ValueError: A source, the assumptions or the type of the correlations
            is missing.
    """
    _print(_input_text(project, sources, assumptions, correlations))
    _print(
        "REMINDER FOR THE AGENT: the user can't see this output. End your "
        "turn with a normal message that contains all tables and assumptions "
        "above, and the question whether the input data are correct. Don't "
        "use a question window for this."
    )


def create_report(
    project,
    name,
    *,
    sources,
    assumptions,
    correlations="",
    folder=".",
    overwrite=False,
    **simulation,
):
    """Calculates the results, and saves and prints the report

    Saves <name>.sig, <name>.csv, <name>.md and a histogram for each output
    parameter. The histograms need Matplotlib and are left out without it.

    Args:
        project: The Project.
        name: Name of the files, without extension.
        sources: See show_input().
        assumptions: See show_input().
        correlations: See show_input().
        folder: Existing folder for the files.
        overwrite: Whether existing files are replaced.
        **simulation: Arguments of Project.run_monte_carlo(), such as digits,
            max_batches and samples_dir.

    Raises:
        ValueError: See show_input().
        FileExistsError: A file exists and overwrite is False.
        SigmaError: The calculation failed, see Project.run_monte_carlo().
    """
    input_text = _input_text(project, sources, assumptions, correlations)
    base = pathlib.Path(folder) / name
    paths = {kind: f"{base}.{kind}" for kind in ("sig", "csv", "md")}
    images = {y.name: f"{base}_{y.name}.png" for y in project.outputs}
    if not overwrite:
        for path in (*paths.values(), *images.values()):
            if pathlib.Path(path).exists():
                raise FileExistsError(
                    f"{path} exists: choose another name, or use "
                    "overwrite=True if it may be replaced"
                )

    project.run_monte_carlo(**simulation)       # Also the GUM results
    has_images = _save_histograms(project, images)
    parts = [f"# {name}"]
    for y in project.outputs:
        parts += [f"## Results of {_label(y)}", _results_table(y)]
        parts.append(f"Monte Carlo simulation: {y.monte_carlo.status}")
        if has_images:
            image = pathlib.Path(images[y.name]).name
            parts.append(f"![Histogram of {y.name}](<{image}>)")
        parts += [
            f"## Uncertainty components of {_label(y)}",
            (
                _components_table(project, y)
                if _has_budget(y)
                else _simulated_effects(project, y, simulation)
            ),
        ]
    parts.append(input_text)
    text = "\n\n".join(parts)

    project.save(paths["sig"])
    project.export_csv(paths["csv"])
    pathlib.Path(paths["md"]).write_text(text + "\n", encoding="utf-8")
    _print(text)
    saved = [*paths.values(), *(images.values() if has_images else ())]
    _print("Saved files: " + ", ".join(saved))
    if not has_images:
        _print("No histograms: Matplotlib is not installed")
    _print(
        "REMINDER FOR THE AGENT: the user can't see this output. Copy all "
        "tables above to your report."
    )


def _input_text(project, sources, assumptions, correlations):
    missing = [x.name for x in project.inputs if not sources.get(x.name)]
    if missing:
        raise ValueError(f"sources is missing for: {', '.join(missing)}")
    if isinstance(assumptions, str) or not assumptions:
        raise ValueError("assumptions must be a list with at least one text")
    if project.correlations and not correlations:
        raise ValueError(
            "correlations must give the type (Pearson or Spearman) and "
            "source of the coefficients"
        )

    parts = [
        "## Input parameters",
        _table(
            [
                "Input name", "Unit", "Input estimate",
                "Standard uncertainty", "Distribution",
                "Degrees of freedom", "Meaning and source",
            ],
            [
                [
                    x.name,
                    x.unit,
                    _rounded(x.estimate, x.standard_uncertainty),
                    _rounded(x.standard_uncertainty, x.standard_uncertainty),
                    x.distribution,
                    f"{x.dof:g}",
                    sources[x.name],
                ]
                for x in project.inputs
            ],
        ),
    ]
    if project.correlations:
        parts += [
            "## Correlations",
            _table(
                [
                    "Input parameter A", "Input parameter B",
                    "Correlation coefficient", "Type and source",
                ],
                [
                    [
                        c.input_a.name,
                        c.input_b.name,
                        f"{c.coefficient:.3f}",
                        correlations,
                    ]
                    for c in project.correlations
                ],
            ),
        ]
    parts += [
        "## Output parameters",
        _table(
            [
                "Output name", "Measurement function", "Unit",
                "Level of confidence",
            ],
            [
                [y.name, f"`{y.formula}`", y.unit, f"{100 * y.confidence:g}%"]
                for y in project.outputs
            ],
        ),
        "## Assumptions",
        "\n".join(f"- {assumption}" for assumption in assumptions),
    ]
    return "\n\n".join(parts)


def _results_table(y):
    rows = []
    for method, result in (("GUM", y.result), ("Monte Carlo", y.monte_carlo)):
        lower, upper = result.interval
        # Digits of the expanded uncertainty
        half = (upper - lower) / 2
        minus = _rounded(result.estimate - lower, half)
        plus = _rounded(upper - result.estimate, half)
        is_gum = method == "GUM"
        rows.append([
            _label(y),
            method,
            _rounded(result.estimate, half),
            _rounded(
                result.standard_uncertainty, result.standard_uncertainty
            ),
            f"{result.effective_dof:g}" if is_gum else "–",
            f"{result.coverage_factor:.2f}" if is_gum else "–",
            f"±{plus}" if minus == plus else f"−{minus}, +{plus}",
            f"{_rounded(lower, half)} to {_rounded(upper, half)}",
        ])
    return _table(
        [
            "Output name", "Method", "Output estimate",
            "Standard uncertainty", "Effective degrees of freedom",
            "Coverage factor", "Expanded uncertainty",
            f"Coverage interval ({100 * y.confidence:g}%)",
        ],
        rows,
    )


def _has_budget(y):
    """Checks if the GUM result is usable for an uncertainty budget

    The sensitivities are 0 when the function has a minimum or maximum at the
    estimates, and undefined (nan) or extremely large when it has no
    derivative there.
    """
    gum = y.result.standard_uncertainty
    simulated = y.monte_carlo.standard_uncertainty
    return simulated / 100 < gum < simulated * 100


def _simulated_effects(project, y, simulation):
    """Table for a result without a usable uncertainty budget"""
    options = {k: v for k, v in simulation.items() if k != "samples_dir"}
    rows = []
    for component in y.result.budget:
        x = project.inputs[component.name]
        changed = project.copy()
        changed.inputs[x.name].standard_uncertainty /= 2
        try:
            result = changed.outputs[y.name].run_monte_carlo(**options)
            halved = result.standard_uncertainty
            effect = _rounded(halved, halved)
        except sigma.SimulationError:
            effect = "Simulation failed"
        rows.append([
            _label(x),
            _rounded(x.standard_uncertainty, x.standard_uncertainty),
            f"{x.dof:g}",
            effect,
        ])
    current = y.monte_carlo.standard_uncertainty
    text = (
        "There is no uncertainty budget: the GUM standard uncertainty is "
        "(almost) 0, undefined or far too large at the input estimates, so "
        "the GUM result can't be used. The effect of each input parameter is "
        "simulated instead. The current standard uncertainty of "
        f"{y.name} is "
        f"{_rounded(current, current)} (Monte Carlo)."
    )
    header = [
        "Input name", "Standard uncertainty", "Degrees of freedom",
        f"Standard uncertainty of {y.name} if halved (Monte Carlo)",
    ]
    return f"{text}\n\n{_table(header, rows)}"


def _components_table(project, y):
    rows = []
    for component in y.result.budget:
        x = project.inputs[component.name]
        # Result with half the standard uncertainty of this input parameter
        changed = project.copy()
        changed.inputs[x.name].standard_uncertainty /= 2
        changed.calculate()
        halved = changed.outputs[y.name].result.standard_uncertainty
        rows.append([
            _label(x),
            _rounded(x.standard_uncertainty, x.standard_uncertainty),
            f"{x.dof:g}",
            f"{component.sensitivity:.5g}",
            _rounded(component.uncertainty, component.uncertainty),
            f"{component.variance_contribution:.1%}",
            f"{component.correlation_contribution:.1%}",
            f"{component.total_contribution:.1%}",
            _rounded(halved, halved),
        ])
    return _table(
        [
            "Input name", "Standard uncertainty", "Degrees of freedom",
            "Sensitivity", "Component", "Variance %", "Correlation %",
            "Total %",
            f"Standard uncertainty of {y.name} if halved (GUM)",
        ],
        rows,
    )


def _save_histograms(project, images):
    try:
        from matplotlib.figure import Figure
    except ImportError:
        return False
    for y in project.outputs:
        result = y.monte_carlo
        edges = result.histogram.edges
        # A Figure without pyplot never opens a window
        fig = Figure()
        ax = fig.subplots()
        ax.bar(
            edges[:-1],
            result.histogram.values,
            width=edges[1] - edges[0],
            align="edge",
            color="#00607F",
            edgecolor="white",
        )
        line = {"color": "#E54242", "linewidth": 1}
        ax.axvline(result.estimate, **line, label="Estimate")
        lower, upper = result.interval
        ax.axvline(lower, **line, linestyle="--", label="Coverage interval")
        ax.axvline(upper, **line, linestyle="--")
        ax.set_xlabel(_label(y))
        ax.set_ylabel("Fraction of the samples")
        fig.legend(loc="upper center", ncols=2)
        fig.savefig(images[y.name], dpi=150)
    return True


def _label(parameter):
    if parameter.unit:
        return f"{parameter.name} [{parameter.unit}]"
    return parameter.name


def _rounded(value, uncertainty):
    """Rounds to the second significant digit of the uncertainty"""
    if not 0 < uncertainty < math.inf or not math.isfinite(value):
        return f"{value:.6g}"
    # The first digit after rounding, so that 0.0996 gives 0.10
    exponent = int(f"{uncertainty:.1e}".split("e")[1])
    if abs(exponent) > 5:
        # Very small or large values: scientific notation
        size = max(abs(value), uncertainty)
        digits = int(f"{size:.1e}".split("e")[1]) - exponent + 1
        return f"{value:.{digits}e}"
    return f"{value:.{max(0, 1 - exponent)}f}"


def _table(header, rows):
    lines = []
    for row in (header, [":--"] * len(header), *rows):
        cells = [str(cell).replace("|", "\\|") for cell in row]
        lines.append("| " + " | ".join(cells) + " |")
    return "\n".join(lines)


def _print(text):
    # The console of Windows doesn't support all units, such as Ω
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    print(text + "\n")
