# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 100:2008) example H.3: Calibration of a thermometer

The calibration curve is a straight line, fitted to the corrections of 11
thermometer readings. The script calculates the correction b at a temperature
of 30 °C (H.3.4), and creates the project file (.sig) and CSV file in the
working directory.
"""

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_100_H3_Calibration_of_a_thermometer"

# Intercept and slope of the calibration curve, and their correlation
y1 = sigma.InputParameter("y1", -0.1712, 0.0029, unit="°C", dof=9)
y2 = sigma.InputParameter("y2", 0.00218, 0.00067, dof=9)
r = sigma.Correlation(y1, y2, -0.93)

# Reference temperature of the curve and temperature of the correction, both
# without uncertainty
t0 = sigma.InputParameter("t0", 20, 0, unit="°C", distribution="none")
t = sigma.InputParameter("t", 30, 0, unit="°C", distribution="none")

# Correction of the thermometer reading
b = sigma.OutputParameter("b", y1 + y2 * (t - t0), unit="°C", confidence=0.95)

project = sigma.Project(sigma.Settings(mc_digits=3, mc_max_batches=100_000))
project.add(y1, y2, t0, t, r, b)
project.run_monte_carlo()

for method, res in (("GUM", b.result), ("Monte Carlo", b.monte_carlo)):
    lower, upper = (bound - res.estimate for bound in res.interval)
    print(method)
    print(f"  Estimate:                   {res.estimate: .4f} °C")
    print(f"  Standard uncertainty:       {res.standard_uncertainty: .4f} °C")
    print(f"  Expanded uncertainty (95%): {lower:+.4f}, {upper:+.4f} °C")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
