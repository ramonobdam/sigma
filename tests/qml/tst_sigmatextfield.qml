// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of SigmaTextField: the scrolling of a text that is longer than
// the field. The items of its context menu are tested in tst_contextmenus.qml
// and its cursor in tst_textcursor.qml.
TestCase {
    id: testCase

    readonly property string longText: "0.020275875100994122334888"

    name: "SigmaTextField"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        SigmaTextField {
            id: field

            width: 120
        }

        Item {
            id: nextItem

            y: 40
            width: 100
            height: 20
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        mouseMove( nextItem )
        nextItem.forceActiveFocus()
        tryVerify( () => nextItem.activeFocus )
        // Setting another text puts the cursor at the end
        field.text = ""
        field.text = testCase.longText
        verify( field.contentWidth > field.width )
    }

    function startIsVisible() {
        return field.positionToRectangle( 0 ).x >= 0
    }

    function cursorIsVisible() {
        // The position of the cursor is rounded
        const x = field.positionToRectangle( field.cursorPosition ).x
        const width = field.width - field.leftPadding - field.rightPadding
        return x >= 0 && x < width + 1
    }

    function drawnField() {
        // The image of the field when its background has its final color
        const color = field.activeFocus ? Properties.colorTextHover :
                                          field.backgroundColor
        tryVerify( () => Qt.colorEqual( field.backgroundItem.color, color ) )
        return grabImage( field )
    }

    // ---------------------------------------------------------------- tests

    // Regression test: a field without the focus showed the end of its text.
    // The image is the same with another end of the text.
    function test_withoutFocus_showsStart() {
        compare( field.cursorPosition, field.length )
        verify( startIsVisible() )
        const image = drawnField()
        field.text = testCase.longText + "999"
        verify( startIsVisible() )
        tryVerify( () => grabImage( field ).equals( image ) )
    }

    // The cursor stays at the end, the field scrolls to it and back
    function test_withFocus_showsCursor() {
        const startImage = drawnField()
        field.forceActiveFocus( Qt.TabFocusReason )
        tryVerify( () => field.activeFocus )
        compare( field.cursorPosition, field.length )
        verify( cursorIsVisible() )
        verify( !startIsVisible() )
        const endImage = drawnField()
        // No Home and End: they don't move the cursor on macOS
        field.cursorPosition = 0
        verify( startIsVisible() )
        field.cursorPosition = field.length
        verify( cursorIsVisible() )
        tryVerify( () => grabImage( field ).equals( endImage ) )

        keyClick( "5" )
        compare( field.text, testCase.longText + "5" )
        verify( cursorIsVisible() )

        // Grabbing the image also draws the end of the text, before the field
        // loses the focus
        verify( !grabImage( field ).equals( startImage ) )
        nextItem.forceActiveFocus()
        tryVerify( () => !field.activeFocus )
        verify( startIsVisible() )
        tryVerify( () => grabImage( field ).equals( startImage ) )
    }

    // A click puts the cursor at the clicked character, without scrolling
    function test_click_putsCursorAtCharacter() {
        mouseClick( field, field.leftPadding + 1 )
        tryVerify( () => field.activeFocus )
        compare( field.cursorPosition, 0 )
        verify( startIsVisible() )
    }
}
