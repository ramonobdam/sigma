# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 100:2008) example H.6: Measurements on a reference scale:
hardness

The Rockwell C hardness of a sample block follows from the average depth of
five indentations, corrected for the difference between the machine used and
the national standard machine. The script calculates the hardness h (H.6.5),
and creates the project file (.sig) and CSV file in the working directory.
"""

import math

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_100_H6_Hardness"

# Average depth of five indentations in the sample block, its repeatability
# and the resolution of the display (0.1 HRC)
d = sigma.InputParameter("d", 36, 0, unit="HRC", distribution="none")
d_k = sigma.InputParameter("d_k", 0, 0.45 / math.sqrt(5), unit="HRC", dof=4)
δ = sigma.InputParameter.from_half_width(
    "δ", 0, 0.05, distribution="uniform", unit="HRC"
)

# Average depths in the transfer-standard block, of the national standard
# machine and the machine used
z_S = sigma.InputParameter("z_S", 0, 0.10 / math.sqrt(6), unit="HRC")
z = sigma.InputParameter("z", 0, 0.11 / math.sqrt(6), unit="HRC")

# Variations in the hardness of the transfer-standard block: at most 1.5% of
# the depth
Δ_b = sigma.InputParameter.from_half_width(
    "Δ_b", 0, 0.015 * 36 / 2, distribution="triangular", unit="HRC"
)
# National standard machine and definition of hardness
Δ_S = sigma.InputParameter("Δ_S", 0, 0.5, unit="HRC")

# Hardness of the sample block
h = sigma.OutputParameter(
    "h", 100 - d - d_k - δ - z_S - z - Δ_b - Δ_S, unit="HRC", confidence=0.95
)

project = sigma.Project(sigma.Settings(mc_digits=3, mc_max_batches=100_000))
project.add(d, d_k, δ, z_S, z, Δ_b, Δ_S, h)
project.run_monte_carlo()

for method, res in (("GUM", h.result), ("Monte Carlo", h.monte_carlo)):
    u = res.standard_uncertainty
    lower, upper = (bound - res.estimate for bound in res.interval)
    print(method)
    print(f"  Estimate:                   {res.estimate: .2f} HRC")
    print(f"  Standard uncertainty:       {u: .2f} HRC")
    print(f"  Expanded uncertainty (95%): {lower:+.2f}, {upper:+.2f} HRC")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
