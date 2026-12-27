# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""GUM (JCGM 101:2008) example 9.2: Additive model

The sum of four independent input parameters, for three sets of distributions:
normal, uniform with the same width, and uniform with one wider distribution.
The script calculates Y1 (9.2.2), Y2 (9.2.3) and Y3 (9.2.4), and creates the
project file (.sig) and CSV file in the working directory.
"""

import sigma_uncertainty as sigma

NAME = "GUM_JCGM_101_9.2_Additive_model"

# Normal distributions
normal = [sigma.InputParameter(f"X{i}_n", 0, 1) for i in range(1, 5)]

# Uniform distributions, of which X5_u is wider
uniform = [
    sigma.InputParameter(f"X{i}_u", 0, 1, distribution="uniform")
    for i in range(1, 5)
]
wide = sigma.InputParameter("X5_u", 0, 10, distribution="uniform")

# Sums of four input parameters
Y1 = sigma.OutputParameter("Y1", sum(normal), confidence=0.95)
Y2 = sigma.OutputParameter("Y2", sum(uniform), confidence=0.95)
Y3 = sigma.OutputParameter("Y3", sum(uniform[:3]) + wide, confidence=0.95)

project = sigma.Project(sigma.Settings(mc_digits=2, mc_max_batches=100_000))
project.add(*normal, *uniform, wide, Y1, Y2, Y3)
Y1.run_monte_carlo()
Y2.run_monte_carlo()
Y3.run_monte_carlo(digits=3)

for y in project.outputs:
    for method, res in (("GUM", y.result), ("Monte Carlo", y.monte_carlo)):
        u = res.standard_uncertainty
        lower, upper = (bound - res.estimate for bound in res.interval)
        print(f"{y.name}, {method}")
        print(f"  Estimate:                   {res.estimate: .1f}")
        print(f"  Standard uncertainty:       {u: .1f}")
        print(f"  Expanded uncertainty (95%): {lower:+.1f}, {upper:+.1f}")

project.save(f"{NAME}.sig")
project.export_csv(f"{NAME}.csv")
