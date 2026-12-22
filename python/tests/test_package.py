# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the package: its version and public names"""

import unittest

import sigma_uncertainty as sigma


class TestPackage(unittest.TestCase):

    def test_version(self):
        self.assertRegex(sigma.__version__, r"^\d+\.\d+\.\d+$")

    def test_publicNames(self):
        # All names in __all__ exist, and are listed once and in order
        for name in sigma.__all__:
            with self.subTest(name=name):
                self.assertTrue(hasattr(sigma, name))
        self.assertEqual(sigma.__all__, sorted(set(sigma.__all__)))


if __name__ == "__main__":
    unittest.main()
