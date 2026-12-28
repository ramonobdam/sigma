# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 101:2008) example 9.5: Gauge block calibration

The same comparison as in example H.1 of JCGM 100:2008, with more detailed
input parameters. The script calculates the deviation δL of the gauge block
from its nominal length of 50 mm (9.5.4), and creates the project file (.sig)
and CSV file in the working directory.
"""

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_101_9.5_Gauge_block_calibration"

# Length of the reference standard, from its calibration certificate
L_S = sigma.InputParameter.from_expanded_uncertainty(
    "L_S",
    50_000_623,
    75,
    coverage_factor=3,
    unit="nm",
    distribution="student's t",
    dof=18,
)
# Average measured difference in length between the gauge block and standard
D = sigma.InputParameter(
    "D", 215, 6, unit="nm", distribution="student's t", dof=24
)

# Thermal expansion coefficient of the standard, and average temperature
# deviation of the gauge block from 20 °C
α_S = sigma.InputParameter.from_half_width(
    "α_S", 11.5e-6, 2e-6, distribution="uniform", unit="°C⁻¹"
)
θ0 = sigma.InputParameter("θ0", -0.1, 0.2, unit="°C")

# Differences in expansion coefficient and temperature between both blocks
δα = sigma.InputParameter.from_half_width(
    "δα", 0, 1e-6, distribution="uniform", unit="°C⁻¹", dof=50
)
δθ = sigma.InputParameter.from_half_width(
    "δθ", 0, 0.05, distribution="uniform", unit="°C", dof=2
)

# Random and systematic effects of the comparator
d1 = sigma.InputParameter(
    "d1", 0, 4, unit="nm", distribution="student's t", dof=5
)
d2 = sigma.InputParameter(
    "d2", 0, 7, unit="nm", distribution="student's t", dof=8
)

# Cyclic variation of the temperature
Δ = sigma.InputParameter.from_half_width(
    "Δ", 0, 0.5, distribution="arcsine", unit="°C"
)
# Nominal length, without uncertainty
L_nom = sigma.InputParameter(
    "L_nom", 50_000_000, 0, unit="nm", distribution="none"
)

# Deviation from the nominal length at 20 °C
δL = sigma.OutputParameter(
    "δL",
    L_S + D + d1 + d2 - L_S * (δα * (θ0 + Δ) + α_S * δθ) - L_nom,
    unit="nm",
    confidence=0.99,
)

project = sigma.Project(sigma.Settings(mc_digits=2, mc_max_batches=100_000))
project.add(L_S, D, α_S, θ0, δα, δθ, d1, d2, Δ, L_nom, δL)
project.run_monte_carlo()

for method, res in (("GUM", δL.result), ("Monte Carlo", δL.monte_carlo)):
    lower, upper = (bound - res.estimate for bound in res.interval)
    print(method)
    print(f"  Estimate:                   {res.estimate: .1f} nm")
    print(f"  Standard uncertainty:       {res.standard_uncertainty: .1f} nm")
    print(f"  Expanded uncertainty (99%): {lower:+.1f}, {upper:+.1f} nm")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
