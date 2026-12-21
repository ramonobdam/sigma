// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of ColorBehavior, which fades the colors of the controls. The
// duration isn't tested, because that depends on the load of the computer.
TestCase {
    id: testCase

    name: "ColorBehavior"

    Component {
        id: rectangleComponent

        Rectangle {
            property bool fade: true

            color: "black"
            border.color: "black"

            ColorBehavior on color { enabled: fade }
            ColorBehavior on border.color { enabled: fade }
        }
    }

    // ---------------------------------------------------------------- tests

    // The colors don't change at once, but do get the new value
    function test_fade() {
        const rectangle = createTemporaryObject( rectangleComponent, testCase )
        verify( rectangle )
        rectangle.color = "white"
        rectangle.border.color = "red"
        verify( Qt.colorEqual( rectangle.color, "black" ) )
        verify( Qt.colorEqual( rectangle.border.color, "black" ) )
        tryVerify( () => Qt.colorEqual( rectangle.color, "white" ) )
        tryVerify( () => Qt.colorEqual( rectangle.border.color, "red" ) )
    }

    // The colors change at once when the behavior is disabled, like the
    // background of the text field in a combo box
    function test_disabled() {
        const rectangle = createTemporaryObject( rectangleComponent, testCase,
                                                 { fade: false } )
        verify( rectangle )
        rectangle.color = "white"
        rectangle.border.color = "red"
        verify( Qt.colorEqual( rectangle.color, "white" ) )
        verify( Qt.colorEqual( rectangle.border.color, "red" ) )
    }
}
