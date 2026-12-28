// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of Stepper: the default width, and the alignment of a value
// that is longer than its text field. The scrolling is tested in
// tst_sigmatextfield.qml. The other functions are tested with the windows that
// have a stepper, in tst_inputparamwindow.qml and tst_settingswindow.qml.
TestCase {
    id: testCase

    name: "Stepper"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        Stepper {
            id: stepper

            from: 1
            to: 1000000
            inputFieldWidth: 50
        }

        Item {
            id: nextItem

            y: 40
            width: 100
            height: 20
        }

        Stepper {
            id: defaultStepper

            y: 80
            from: 1
            to: 10
        }
    }

    // Two digits fit in the default width. An unacceptable value has the least
    // space: the borders of the field and the buttons don't overlap then.
    function test_defaultWidth_fitsTwoDigits() {
        const field = defaultStepper.contentItem
        field.text = "99"
        verify( !defaultStepper.acceptableInput )
        verify( field.contentWidth <=
                field.width - field.leftPadding - field.rightPadding )
        compare( field.horizontalAlignment, Qt.AlignHCenter )
        defaultStepper.resetText()
    }

    // Regression test: a centered value that is longer than the field was cut
    // off on both sides
    function test_longValue_showsStart() {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        nextItem.forceActiveFocus()
        tryVerify( () => nextItem.activeFocus )
        const field = stepper.contentItem

        stepper.value = 7
        compare( field.horizontalAlignment, Qt.AlignHCenter )
        verify( field.positionToRectangle( 0 ).x > 0 )

        stepper.value = 1000000
        verify( field.contentWidth > field.width )
        compare( field.positionToRectangle( 0 ).x, 0 )

        stepper.value = 7
        compare( field.horizontalAlignment, Qt.AlignHCenter )
    }
}
