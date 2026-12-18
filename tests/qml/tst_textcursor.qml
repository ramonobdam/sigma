// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of TextCursor, the cursor of SigmaTextField and
// SigmaTextArea. Each test is done for both. The tests aim for masking MC/DC
// coverage of the decisions of the component: the comment of a test names the
// decision and the conditions it covers.
//
// Not covered: the conditions of the timer (the cursor isn't visible when it
// doesn't run). The tests of the blinking are skipped when it's turned off in
// the settings of the system.
TestCase {
    id: testCase

    name: "TextCursor"
    when: windowShown

    readonly property int flashTime: Application.styleHints.cursorFlashTime

    ParentWindow {
        id: parentWindow

        visible: true

        SigmaTextField {
            id: textField

            width: 100
        }

        SigmaTextArea {
            id: textArea

            y: 40
            width: 100
            height: 60
        }

        Item {
            id: otherItem

            y: 120
            width: 100
            height: 20
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        for ( let field of [ textField, textArea.textArea ] ) {
            field.readOnly = false
            field.text = "123"
            field.cursorPosition = 0
        }
        otherItem.forceActiveFocus()
        tryVerify( () => otherItem.activeFocus )
    }

    function fields() {
        return [
            { tag: "textField", field: textField },
            { tag: "textArea", field: textArea.textArea }
        ]
    }

    function cursor( field ) {
        const item = findChild( field, "textCursor" )
        verify( item )
        return item
    }

    function waitForBlink( field ) {
        // Give the field the focus and wait until the cursor is blinked off
        field.forceActiveFocus()
        tryCompare( cursor( field ), "opacity", 0, 2 * testCase.flashTime )
    }

    // ------------------------------------------------------------------ tests

    // visible: activeFocus && !readOnly && selectionStart === selectionEnd
    // (all true, and each false)
    function test_visible_data() {
        return fields()
    }

    function test_visible( data ) {
        const field = data.field
        const item = cursor( field )
        verify( !item.visible )
        field.forceActiveFocus()
        verify( item.visible )
        verify( Qt.colorEqual( item.color, field.color ) )

        field.readOnly = true
        verify( !item.visible )
        field.readOnly = false
        verify( item.visible )

        field.selectAll()
        verify( !item.visible )
        field.deselect()
        verify( item.visible )

        otherItem.forceActiveFocus()
        verify( !item.visible )
    }

    // The cursor is blinked off and on again
    function test_blink_data() {
        return fields()
    }

    function test_blink( data ) {
        if ( testCase.flashTime <= 0 ) {
            skip( "The blinking of the cursor is turned off" )
        }
        waitForBlink( data.field )
        tryCompare( cursor( data.field ), "opacity", 1,
                    2 * testCase.flashTime )
    }

    // A cursor that is blinked off is shown again at once when it moves
    function test_move_data() {
        return fields()
    }

    function test_move( data ) {
        if ( testCase.flashTime <= 0 ) {
            skip( "The blinking of the cursor is turned off" )
        }
        waitForBlink( data.field )
        keyClick( Qt.Key_Right )
        compare( data.field.cursorPosition, 1 )
        compare( cursor( data.field ).opacity, 1 )
    }

    // A cursor that was blinked off is shown at once when the field gets the
    // focus again
    function test_focus_data() {
        return fields()
    }

    function test_focus( data ) {
        if ( testCase.flashTime <= 0 ) {
            skip( "The blinking of the cursor is turned off" )
        }
        waitForBlink( data.field )
        otherItem.forceActiveFocus()
        data.field.forceActiveFocus()
        verify( cursor( data.field ).visible )
        compare( cursor( data.field ).opacity, 1 )
    }
}
