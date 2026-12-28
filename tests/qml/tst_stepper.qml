// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of Stepper: the default width, the alignment of a value that
// is longer than its text field, and a value with a binding. The scrolling is
// tested in tst_sigmatextfield.qml. The other functions are tested with the
// windows that have a stepper, in tst_inputparamwindow.qml and
// tst_settingswindow.qml.
TestCase {
    id: testCase

    name: "Stepper"
    when: windowShown

    // The value of boundStepper, like a stored setting
    property int setting: 5

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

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

        Stepper {
            id: boundStepper

            y: 120
            from: 1
            to: 10
            value: testCase.setting
            onValueModified: { testCase.setting = value }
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

    // Regression test: a typed value that was confirmed with Return or Enter
    // removed the binding to the value, the stepper no longer followed it
    function test_typedValue_keepsBinding_data() {
        return [
            { tag: "return_lower", key: Qt.Key_Return, text: "3" },
            { tag: "return_higher", key: Qt.Key_Return, text: "9" },
            { tag: "enter", key: Qt.Key_Enter, text: "3" }
        ]
    }

    function test_typedValue_keepsBinding( data ) {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        testCase.setting = 5
        compare( boundStepper.value, 5 )

        helpers.replaceText( boundStepper, data.text )
        keyClick( data.key )
        compare( testCase.setting, Number( data.text ) )
        compare( boundStepper.stepSize, 1 )

        testCase.setting = 7
        compare( boundStepper.value, 7 )
        compare( boundStepper.text, "7" )
    }
}
