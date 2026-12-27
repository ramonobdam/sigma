# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 101:2008) example 9.4.3: Comparison loss in microwave power meter
calibration

The comparison loss δY follows from the real part X1 and imaginary part X2 of
the voltage reflection coefficient of the power meter, which are correlated.
The script calculates δY for three values of X1, and creates the project file
(.sig) and CSV file in the working directory.
"""

import sys

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_101_9.4.3_Comparison_loss"

# Real part of the reflection coefficient, for the three cases
X10 = sigma.InputParameter("X10", 0, 0.005)
X11 = sigma.InputParameter("X11", 0.01, 0.005)
X15 = sigma.InputParameter("X15", 0.05, 0.005)

# Imaginary part
X2 = sigma.InputParameter("X2", 0, 0.005)

# Correlation of both parts
r0 = sigma.Correlation(X10, X2, 0.9)
r1 = sigma.Correlation(X11, X2, 0.9)
r2 = sigma.Correlation(X15, X2, 0.9)

# Comparison loss
δY0 = sigma.OutputParameter("δY0", X10**2 + X2**2, confidence=0.95)
δY1 = sigma.OutputParameter("δY1", X11**2 + X2**2, confidence=0.95)
δY2 = sigma.OutputParameter("δY2", X15**2 + X2**2, confidence=0.95)

project = sigma.Project(sigma.Settings(mc_digits=3, mc_max_batches=100_000))
project.add(X10, X11, X15, X2, r0, r1, r2, δY0, δY1, δY2)
project.run_monte_carlo()

# Needed to print δ on Windows when the output is redirected
sys.stdout.reconfigure(encoding="utf-8")

for y in project.outputs:
    for method, res in (("GUM", y.result), ("Monte Carlo", y.monte_carlo)):
        u = res.standard_uncertainty
        lower, upper = (bound - res.estimate for bound in res.interval)
        print(f"{y.name}, {method}")
        print(f"  Estimate:                   {res.estimate: .6f}")
        print(f"  Standard uncertainty:       {u: .6f}")
        print(f"  Expanded uncertainty (95%): {lower:+.6f}, {upper:+.6f}")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
