# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 101:2008) example 9.3: Mass calibration

A weight is compared with a reference weight on a balance in air. Their
densities differ, so the buoyancy of the air is taken into account. The script
calculates the deviation δ_m of the weight from its nominal mass of 100 g
(9.3.2), and creates the project file (.sig) and CSV file in the working
directory.
"""

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_101_9.3_Mass_calibration"

# Mass of the reference weight, and of the small weight that was added to it
m_Rc = sigma.InputParameter("m_Rc", 100_000, 0.05, unit="mg")
δm_Rc = sigma.InputParameter("δm_Rc", 1.234, 0.02, unit="mg")

# Density of the air, the weight and the reference weight
ρ_a = sigma.InputParameter.from_half_width(
    "ρ_a", 1.2, 0.1, distribution="uniform", unit="kg/m³"
)
ρ_w = sigma.InputParameter.from_half_width(
    "ρ_w", 8000, 1000, distribution="uniform", unit="kg/m³"
)
ρ_R = sigma.InputParameter.from_half_width(
    "ρ_R", 8000, 0.05, distribution="uniform", unit="kg/m³"
)

# Reference density of the air and nominal mass, both without uncertainty
ρ_a0 = sigma.InputParameter("ρ_a0", 1.2, 0, unit="kg/m³", distribution="none")
m_nom = sigma.InputParameter(
    "m_nom", 100_000, 0, unit="mg", distribution="none"
)

# Deviation from the nominal mass
δ_m = sigma.OutputParameter(
    "δ_m",
    (m_Rc + δm_Rc) * (1 + (ρ_a - ρ_a0) * (1 / ρ_w - 1 / ρ_R)) - m_nom,
    unit="mg",
    confidence=0.95,
)

project = sigma.Project(sigma.Settings(mc_digits=3, mc_max_batches=100_000))
project.add(m_Rc, δm_Rc, ρ_a, ρ_w, ρ_R, ρ_a0, m_nom, δ_m)
project.run_monte_carlo()

for method, res in (("GUM", δ_m.result), ("Monte Carlo", δ_m.monte_carlo)):
    lower, upper = (bound - res.estimate for bound in res.interval)
    print(method)
    print(f"  Estimate:                   {res.estimate: .4f} mg")
    print(f"  Standard uncertainty:       {res.standard_uncertainty: .4f} mg")
    print(f"  Expanded uncertainty (95%): {lower:+.4f}, {upper:+.4f} mg")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
