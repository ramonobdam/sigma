// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of GraphTickLabel. The tests aim for masking MC/DC coverage
// of the decisions of the component: the comment of a test names the decision
// and the conditions it covers.
TestCase {
    id: testCase

    name: "GraphTickLabel"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        GraphTickLabel {
            id: tickLabel
        }
    }

    // ------------------------------------------------------------------ tests

    // A label of a tick at 0 with a rounding error is 0, a label without
    // text stays empty. Masking MC/DC of text.length > 0 &&
    // |value| < tickInterval * zeroTolerance.
    function test_labelText_data() {
        return [
            // Both conditions true
            { tag: "roundingError", text: "6.94e-18", expected: "0" },
            { tag: "negativeRoundingError", text: "-8.96e-14",
              expected: "0" },
            { tag: "zero", text: "0", expected: "0" },
            // |value| < tickInterval * zeroTolerance false
            { tag: "value", text: "0.0299", expected: "0.0299" },
            { tag: "negativeValue", text: "-0.0299", expected: "-0.0299" },
            { tag: "large", text: "5e+07", expected: "5e+07" },
            // text.length > 0 false (Number( "" ) is 0)
            { tag: "empty", text: "", expected: "" }
        ]
    }

    function test_labelText( data ) {
        tickLabel.min = 0
        tickLabel.max = 1
        tickLabel.tickInterval = 0.0299
        tickLabel.text = data.text
        compare( tickLabel.labelText, data.expected )
        compare( findChild( tickLabel, "label" ).text, data.expected )
    }

    // The size of the label is the size of its text
    function test_size() {
        tickLabel.text = "0.0299"
        const label = findChild( tickLabel, "label" )
        verify( label.implicitWidth > 0 )
        compare( tickLabel.implicitWidth, label.implicitWidth )
        compare( tickLabel.implicitHeight, label.implicitHeight )
    }

    // The label at an end moves inward by the shift of its end. Masking
    // MC/DC of text.length > 0 && |value - min| < tickInterval / 2 (and of
    // max), and of atMin ? leftShift : atMax ? -rightShift : 0.
    function test_shift_data() {
        return [
            { tag: "atMin", text: "50000533", atMin: true, atMax: false,
              shift: 6 },
            { tag: "atMax", text: "50000713", atMin: false, atMax: true,
              shift: -5 },
            // Both |value - ...| < tickInterval / 2 false
            { tag: "middle", text: "50000623", atMin: false, atMax: false,
              shift: 0 },
            // text.length > 0 false
            { tag: "empty", text: "", atMin: false, atMax: false, shift: 0 }
        ]
    }

    function test_shift( data ) {
        tickLabel.min = 50000533.2
        tickLabel.max = 50000712.8
        tickLabel.tickInterval = 45
        tickLabel.leftShift = 6
        tickLabel.rightShift = 5
        tickLabel.text = data.text
        compare( tickLabel.atMin, data.atMin )
        compare( tickLabel.atMax, data.atMax )
        compare( tickLabel.shift, data.shift )
        const label = findChild( tickLabel, "label" )
        compare( label.anchors.horizontalCenterOffset, data.shift )
    }
}
