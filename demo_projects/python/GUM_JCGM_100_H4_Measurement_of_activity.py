# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 100:2008) example H.4: Measurement of activity

The radon activity concentration of a water sample is determined by comparing
its counting rate with that of a standard solution. The script calculates the
activity concentration A_x (H.4.3.1), and creates the project file (.sig) and
CSV file in the working directory.
"""

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_100_H4_Measurement_of_activity"

# Activity concentration of the standard solution
A_S = sigma.InputParameter("A_S", 0.1368, 0.0018, unit="Bq/g")

# Mass of the standard solution and of the sample
m_S = sigma.InputParameter("m_S", 5.0192, 0.005, unit="g")
m_X = sigma.InputParameter("m_X", 5.0571, 0.001, unit="g")

# Counting rates of the sample and the standard: the means of six cycles, in
# which both were measured
R_x = sigma.InputParameter("R_x", 652.6, 6.42, unit="min⁻¹", dof=5)
R_S = sigma.InputParameter("R_S", 206.09, 3.79, unit="min⁻¹", dof=5)
r = sigma.Correlation(R_x, R_S, 0.646)

# Activity concentration of the sample
A_x = sigma.OutputParameter(
    "A_x", A_S * (m_S / m_X) * (R_x / R_S), unit="Bq/g", confidence=0.95
)

project = sigma.Project(sigma.Settings(mc_digits=2, mc_max_batches=100_000))
project.add(A_S, m_S, m_X, R_x, R_S, r, A_x)
project.run_monte_carlo()

for method, res in (("GUM", A_x.result), ("Monte Carlo", A_x.monte_carlo)):
    u = res.standard_uncertainty
    lower, upper = (bound - res.estimate for bound in res.interval)
    print(method)
    print(f"  Estimate:                   {res.estimate: .4f} Bq/g")
    print(f"  Standard uncertainty:       {u: .4f} Bq/g")
    print(f"  Expanded uncertainty (95%): {lower:+.4f}, {upper:+.4f} Bq/g")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
