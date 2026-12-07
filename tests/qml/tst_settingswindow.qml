// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of SettingsWindow, through its public interface and the user
// interface (mouse/keyboard). The internal items are found by their
// objectName.
TestCase {
    id: testCase

    name: "SettingsWindow"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

    // The transient parent of the window (like the main window in the
    // application)
    ParentWindow {
        id: parentWindow

        visible: true
    }

    // Without settings for the window position (it isn't stored)
    Component {
        id: windowComponent

        SettingsWindow {
            transientParent: parentWindow
            settingsObject: null
        }
    }

    property int initialDisplayPrecision

    // ---------------------------------------------------------------- helpers

    function initTestCase() {
        testCase.initialDisplayPrecision = appSettings.displayPrecision
    }

    function init() {
        // Not the minimum, so a value below the minimum is clamped to another
        // value
        appSettings.setDisplayPrecision( appSettings.maxDisplayPrecision )
    }

    function cleanupTestCase() {
        appSettings.setDisplayPrecision( testCase.initialDisplayPrecision )
    }

    function createWindow() {
        const w = createTemporaryObject( windowComponent, testCase )
        verify( w )
        return w
    }

    // ------------------------------------------------------------- steppers

    // Regression test: text typed in a stepper but not committed before Escape
    // was shown again when the window was opened again (the value didn't
    // change) and committed when the Save button got the focus: the setting
    // was changed to the clamped value. Stepper discards it when the window
    // is hidden.
    function test_stepperTextDiscardedAfterEscape() {
        const w = createWindow()
        helpers.openWindow( w )
        const field = helpers.item( w, "displayPrecisionField" )
        const precision = appSettings.displayPrecision
        const text = field.text
        helpers.replaceText( field,
                             String( appSettings.minDisplayPrecision - 1 ) )
        verify( !field.acceptableInput )
        keyClick( Qt.Key_Escape )
        verify( !w.visible )
        compare( field.text, text )

        helpers.openWindow( w )
        compare( field.text, text )
        verify( field.acceptableInput )
        compare( appSettings.displayPrecision, precision )
    }
}
