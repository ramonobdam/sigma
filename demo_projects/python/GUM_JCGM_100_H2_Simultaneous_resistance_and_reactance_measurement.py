# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 100:2008) example H.2: Simultaneous resistance and reactance
measurement

The resistance R, reactance X and impedance Z of a circuit element follow from
the voltage, current and phase angle, which are correlated because they were
measured at the same time. The script calculates R, X and Z (H.2.3), and
creates the project file (.sig) and CSV file in the working directory.
"""

import sys

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_100_H2_Simultaneous_resistance_and_reactance_measurement"

# Amplitudes of the voltage and current, and the phase angle: the means of five
# simultaneous observations
V = sigma.InputParameter("V", 4.999, 0.0032, unit="V", dof=4)
I = sigma.InputParameter("I", 0.019661, 0.0000095, unit="A", dof=4)
Φ = sigma.InputParameter("Φ", 1.04446, 0.00075, unit="rad", dof=4)
r_VI = sigma.Correlation(V, I, -0.36)
r_VΦ = sigma.Correlation(V, Φ, 0.86)
r_IΦ = sigma.Correlation(I, Φ, -0.65)

# Resistance, reactance and impedance
R = sigma.OutputParameter("R", V / I * sigma.cos(Φ), unit="Ω", confidence=0.95)
X = sigma.OutputParameter("X", V / I * sigma.sin(Φ), unit="Ω", confidence=0.95)
Z = sigma.OutputParameter("Z", V / I, unit="Ω", confidence=0.95)

project = sigma.Project(sigma.Settings(mc_digits=2, mc_max_batches=100_000))
project.add(V, I, Φ, r_VI, r_VΦ, r_IΦ, R, X, Z)
project.run_monte_carlo()

# Needed to print Ω on Windows when the output is redirected
sys.stdout.reconfigure(encoding="utf-8")

for y in project.outputs:
    for method, res in (("GUM", y.result), ("Monte Carlo", y.monte_carlo)):
        u = res.standard_uncertainty
        lower, upper = (bound - res.estimate for bound in res.interval)
        print(f"{y.name}, {method}")
        print(f"  Estimate:                   {res.estimate: .3f} Ω")
        print(f"  Standard uncertainty:       {u: .3f} Ω")
        print(f"  Expanded uncertainty (95%): {lower:+.3f}, {upper:+.3f} Ω")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
