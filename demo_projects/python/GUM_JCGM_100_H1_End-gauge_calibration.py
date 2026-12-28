# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 100:2008) example H.1: End-gauge calibration

The length of an end gauge of nominally 50 mm is compared with that of a known
standard. The script calculates the length l at 20 °C (H.1.5 and H.1.6), and
creates the project file (.sig) and CSV file in the working directory.
"""

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_100_H1_End-gauge_calibration"

# Length of the standard, from its calibration certificate
l_S = sigma.InputParameter.from_expanded_uncertainty(
    "l_S", 50_000_623, 75, coverage_factor=3, unit="nm", dof=18
)
# Measured difference in length between the end gauge and the standard
d = sigma.InputParameter("d", 215, 9.7, unit="nm", dof=25)

# Thermal expansion coefficient of the standard, and temperature deviation of
# the end gauge from 20 °C
α_S = sigma.InputParameter(
    "α_S", 11.5e-6, 1.2e-6, unit="°C⁻¹", distribution="uniform"
)
θ = sigma.InputParameter("θ", -0.1, 0.41, unit="°C")

# Differences in expansion coefficient and temperature between both gauges
δα = sigma.InputParameter(
    "δα", 0, 0.58e-6, unit="°C⁻¹", distribution="uniform", dof=50
)
δθ = sigma.InputParameter(
    "δθ", 0, 0.029, unit="°C", distribution="uniform", dof=2
)

# Length of the end gauge at 20 °C
l = sigma.OutputParameter(
    "l", l_S + d - l_S * (δα * θ + α_S * δθ), unit="nm", confidence=0.99
)

project = sigma.Project(sigma.Settings(mc_digits=2, mc_max_batches=100_000))
project.add(l_S, d, α_S, θ, δα, δθ, l)
project.run_monte_carlo()

for method, res in (("GUM", l.result), ("Monte Carlo", l.monte_carlo)):
    lower, upper = (bound - res.estimate for bound in res.interval)
    print(method)
    print(f"  Estimate:                   {res.estimate: .1f} nm")
    print(f"  Standard uncertainty:       {res.standard_uncertainty: .1f} nm")
    print(f"  Expanded uncertainty (99%): {lower:+.1f}, {upper:+.1f} nm")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
