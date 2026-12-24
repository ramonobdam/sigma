# Sigma – Measurement Uncertainty Toolkit
# Copyright (c) 2025–2026 Ramon Obdam
# Licensed under the MIT License. See LICENSE file for details.

"""Tests of the JSON conversion and the comparison, without Sigma"""

import copy
import json
import math
import unittest

import sigma_uncertainty as sigma
from sigma_uncertainty import _json


class JsonTestCase(unittest.TestCase):

    def setUp(self):
        self.x1 = sigma.InputParameter("X1", 10, 0.1, unit="m")
        self.x2 = sigma.InputParameter(
            "X2", 5, 0.2, distribution="student's t", dof=9
        )
        self.r = sigma.Correlation(self.x1, self.x2, 0.5)
        self.y = sigma.OutputParameter(
            "Y", "X1 + X2", unit="mm", confidence=0.9
        )
        self.objects = [self.y, self.r, self.x1, self.x2]


class TestToData(JsonTestCase):

    def test_data(self):
        self.assertEqual(
            _json.to_data(self.objects),
            {
                "inputParameters": [
                    {
                        "Id": f"{{{self.x1.id}}}",
                        "name": "X1",
                        "unit": "m",
                        "nominalValue": 10,
                        "stdUncertainty": 0.1,
                        "distribution": "normal",
                        "DOFInfinite": True,
                        "DOF": 1,
                    },
                    {
                        "Id": f"{{{self.x2.id}}}",
                        "name": "X2",
                        "unit": "",
                        "nominalValue": 5,
                        "stdUncertainty": 0.2,
                        "distribution": "student's t",
                        "DOFInfinite": False,
                        "DOF": 9,
                    },
                ],
                "correlations": [
                    {
                        "Id": f"{{{self.r.id}}}",
                        "IdInputParameterA": f"{{{self.x1.id}}}",
                        "IdInputParameterB": f"{{{self.x2.id}}}",
                        "correlation": 0.5,
                    }
                ],
                "outputParameters": [
                    {
                        "Id": f"{{{self.y.id}}}",
                        "name": "Y",
                        "unit": "mm",
                        "formula": "X1 + X2",
                        "confidence": 0.9,
                        "monteCarlo": {
                            "status": "Click 'Start' to run Monte Carlo "
                            "simulation"
                        },
                    }
                ],
            },
        )

    def test_dofType(self):
        # Sigma only reads whole numbers
        data = _json.to_data([self.x2])
        self.assertIs(type(data["inputParameters"][0]["DOF"]), int)

    def test_notFinite(self):
        # JSON doesn't support these values
        for item, name in (
            (self.x1, "estimate"),
            (self.x1, "standard_uncertainty"),
            (self.r, "coefficient"),
            (self.y, "confidence"),
        ):
            for value in (math.nan, math.inf, -math.inf):
                with self.subTest(name=name, value=value):
                    before = getattr(item, name)
                    setattr(item, name, value)
                    with self.assertRaises(sigma.ValidationError) as context:
                        _json.to_data(self.objects)
                    setattr(item, name, before)
                    self.assertEqual(context.exception.objects, (item,))
                    self.assertIn(name, str(context.exception))

    def test_dof(self):
        # Infinite is allowed, but not nan or a number with decimals
        for value in (math.nan, -math.inf, 2.5):
            with self.subTest(value=value):
                self.x1.dof = value
                with self.assertRaises(sigma.ValidationError) as context:
                    _json.to_data(self.objects)
                self.assertEqual(context.exception.objects, (self.x1,))
                self.assertIn("dof", str(context.exception))

    def test_allReported(self):
        self.x1.estimate = math.nan
        self.x1.standard_uncertainty = math.inf
        self.x2.dof = 0.5
        with self.assertRaises(sigma.ValidationError) as context:
            _json.to_data(self.objects)
        self.assertEqual(context.exception.objects, (self.x1, self.x2))
        for name in ("estimate", "standard_uncertainty", "dof"):
            self.assertIn(name + " must be", str(context.exception))


class TestFromData(JsonTestCase):

    def test_roundTrip(self):
        data = _json.to_data(self.objects)
        objects, messages = _json.from_data(json.loads(json.dumps(data)))
        self.assertEqual(messages, [])
        self.assertEqual(_json.to_data(objects), data)
        x1, x2, r, y = objects
        self.assertEqual(x1.dof, math.inf)
        self.assertEqual(x2.dof, 9)
        self.assertIs(r.input_a, x1)
        self.assertIs(r.input_b, x2)
        self.assertEqual(y.id, self.y.id)

    def test_duplicateIds(self):
        # Each object gets its own id, with a message. The correlations use
        # the first input parameter with the id.
        data = _json.to_data(self.objects)
        x3 = copy.deepcopy(data["inputParameters"][0])
        x3["name"] = "X3"
        data["inputParameters"].append(x3)
        for name in ("correlations", "outputParameters"):
            data[name].append(copy.deepcopy(data[name][0]))
        objects, messages = _json.from_data(data)
        self.assertEqual(len(messages), 3)
        self.assertIn("'X3'", messages[0])
        self.assertIn("'X1'", messages[0])
        self.assertEqual(len(objects), 7)
        self.assertEqual(len({item.id for item in objects}), 7)
        self.assertEqual(objects[0].id, self.x1.id)
        for correlation in objects[3:5]:
            self.assertIs(correlation.input_a, objects[0])


class TestCompare(JsonTestCase):

    def setUp(self):
        super().setUp()
        self.data = _json.to_data(self.objects)

    def assertInvalid(self, objects, *texts):
        with self.assertRaises(sigma.ValidationError) as context:
            _json.compare(self.objects, self.data, ("Message of Sigma",))
        error = context.exception
        self.assertEqual(set(error.objects), set(objects))
        self.assertEqual(error.messages, ("Message of Sigma",))
        for text in (*texts, "Message of Sigma"):
            self.assertIn(text, str(error))

    def test_equal(self):
        _json.compare(self.objects, self.data)
        _json.compare([], _json.to_data([]))

    def test_changed(self):
        for item, name, field, value in (
            (self.x1, "inputParameters", "name", "X3"),
            (self.x1, "inputParameters", "unit", "mm"),
            (self.x1, "inputParameters", "nominalValue", 10.000000000000002),
            (self.x1, "inputParameters", "stdUncertainty", 1),
            (self.x1, "inputParameters", "distribution", "uniform"),
            (self.x1, "inputParameters", "DOFInfinite", False),
            (self.r, "correlations", "correlation", 0.4),
            (self.y, "outputParameters", "name", "Z"),
            (self.y, "outputParameters", "unit", ""),
            (self.y, "outputParameters", "formula", "X1"),
            (self.y, "outputParameters", "confidence", 0.95),
        ):
            with self.subTest(name=name, field=field):
                before = self.data[name][0][field]
                self.data[name][0][field] = value
                self.assertInvalid([item], "was changed to")
                self.data[name][0][field] = before

    def test_skipped(self):
        for item, name in (
            (self.r, "correlations"),
            (self.y, "outputParameters"),
        ):
            with self.subTest(name=name):
                before = self.data[name]
                self.data[name] = []
                self.assertInvalid([item], "skipped")
                self.data[name] = before

    def test_several(self):
        self.data["inputParameters"][0]["nominalValue"] = 11
        self.data["inputParameters"][0]["unit"] = "cm"
        self.data["outputParameters"] = []
        self.assertInvalid(
            [self.x1, self.y],
            "estimate 10.0 was changed to 11.0",
            "unit 'm' was changed to 'cm'",
            "skipped",
        )


if __name__ == "__main__":
    unittest.main()
