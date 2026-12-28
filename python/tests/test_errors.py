# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the errors and warnings"""

import unittest
import warnings

import sigma_uncertainty as sigma


class TestErrors(unittest.TestCase):

    def test_baseClass(self):
        # All errors can be caught with SigmaError
        for error in (
            sigma.FormulaError,
            sigma.FileError,
            sigma.ResultsNotAvailableError,
            sigma.SigmaNotFoundError,
            sigma.SigmaVersionError,
            sigma.SimulationError,
            sigma.ValidationError,
        ):
            with self.subTest(error=error.__name__):
                self.assertTrue(issubclass(error, sigma.SigmaError))
        self.assertTrue(issubclass(sigma.SigmaError, Exception))

    def test_message(self):
        error = sigma.SigmaError("Sigma stopped unexpectedly")
        self.assertEqual(str(error), "Sigma stopped unexpectedly")

        # Without the exit code and messages of Sigma
        self.assertIsNone(error.exit_code)
        self.assertEqual(error.messages, ())

    def test_exitCode(self):
        # All errors can have the exit code and messages of Sigma
        for error_class in (
            sigma.SigmaError,
            sigma.FileError,
            sigma.SimulationError,
            sigma.ValidationError,
        ):
            with self.subTest(error=error_class.__name__):
                messages = ["Unknown option 'nonsense'."]
                error = error_class(
                    "Failed", exit_code=1, messages=messages
                )
                self.assertEqual(error.exit_code, 1)
                self.assertEqual(error.messages, tuple(messages))

    def test_validationError(self):
        objects = [object(), object()]
        messages = ["First message", "Second message"]
        error = sigma.ValidationError("Not valid", objects, messages)
        self.assertEqual(str(error), "Not valid")
        self.assertEqual(error.objects, tuple(objects))
        self.assertEqual(error.messages, tuple(messages))

        # Changing the lists afterwards doesn't change the error
        objects.clear()
        messages.clear()
        self.assertEqual(len(error.objects), 2)
        self.assertEqual(len(error.messages), 2)

    def test_validationError_defaults(self):
        error = sigma.ValidationError("Not valid")
        self.assertEqual(error.objects, ())
        self.assertEqual(error.messages, ())

    def test_outputParameterErrors(self):
        # FormulaError and SimulationError have a message for each output
        # parameter
        for error_class in (sigma.FormulaError, sigma.SimulationError):
            with self.subTest(error=error_class.__name__):
                output = object()
                errors = {output: "Measurement function is empty"}
                error = error_class("Failed", errors)
                self.assertEqual(str(error), "Failed")
                self.assertEqual(error.errors, errors)

                # A copy: changing the dictionary doesn't change the error
                errors.clear()
                self.assertEqual(len(error.errors), 1)

                self.assertEqual(error_class("Failed").errors, {})

    def test_convergenceFactors(self):
        # Without a convergence factor, and as a copy
        for error_class in (sigma.FormulaError, sigma.SimulationError):
            with self.subTest(error=error_class.__name__):
                output = object()
                errors = {output: "Not converged"}
                error = error_class("Failed", errors)
                self.assertEqual(error.convergence_factors, {})

                factors = {output: 0.5}
                error = error_class("Failed", errors, factors)
                factors.clear()
                self.assertEqual(error.convergence_factors, {output: 0.5})

    def test_formulaError_forOutputs(self):
        # The message has a line for each output parameter
        errors = {
            sigma.OutputParameter("Y1", ""): "Measurement function is empty",
            sigma.OutputParameter("Y2", "X9"): "Undefined symbol: 'X9'",
        }
        error = sigma.FormulaError.for_outputs(errors)
        self.assertEqual(error.errors, errors)
        first, second = str(error).split("\n")
        self.assertIn("'Y1'", first)
        self.assertIn("Measurement function is empty", first)
        self.assertIn("'Y2'", second)

    def test_formulaError_withSimulations(self):
        # The simulations that failed for another reason are not lost
        invalid = sigma.OutputParameter("Y1", "X9")
        failed = sigma.OutputParameter("Y2", "X1")
        error = sigma.FormulaError.for_outputs(
            {invalid: "Undefined symbol"},
            {failed: "Not converged"},
            {failed: 0.5},
            exit_code=4,
            messages=["message"],
        )
        self.assertEqual(
            error.errors,
            {invalid: "Undefined symbol", failed: "Not converged"},
        )
        self.assertEqual(error.convergence_factors, {failed: 0.5})
        self.assertIn("'Y2' failed: Not converged", str(error))
        self.assertEqual(error.exit_code, 4)
        self.assertEqual(error.messages, ("message",))

    def test_outputParameterErrors_separate(self):
        # Catching one of them doesn't catch the other
        self.assertFalse(
            issubclass(sigma.FormulaError, sigma.SimulationError)
        )
        self.assertFalse(
            issubclass(sigma.SimulationError, sigma.FormulaError)
        )

    def test_warning(self):
        self.assertTrue(issubclass(sigma.SigmaWarning, Warning))
        self.assertFalse(issubclass(sigma.SigmaWarning, sigma.SigmaError))

        # The warnings module can turn the warning into an error
        with warnings.catch_warnings():
            warnings.simplefilter("error", sigma.SigmaWarning)
            with self.assertRaises(sigma.SigmaWarning):
                warnings.warn("Skipped", sigma.SigmaWarning)


if __name__ == "__main__":
    unittest.main()
