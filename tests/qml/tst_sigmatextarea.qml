// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of SigmaTextArea. The internal items are found by their
// objectName. The tests aim for masking MC/DC coverage of the decisions of the
// component: the comment of a test names the decision and the conditions it
// covers. The items of its context menu are tested in tst_contextmenus.qml and
// its cursor in tst_textcursor.qml.
//
// Not covered: the drop shadow.
TestCase {
    id: testCase

    name: "SigmaTextArea"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        Item {
            id: previousItem

            width: 100
            height: 20
        }

        FocusScope {
            id: container

            property int escapeCount: 0

            y: 30
            width: 220
            height: 100

            Keys.onEscapePressed: ++escapeCount

            SigmaTextArea {
                id: area

                anchors.fill: parent

                KeyNavigation.tab: nextItem
                KeyNavigation.backtab: previousItem
            }
        }

        Item {
            id: nextItem

            y: 140
            width: 100
            height: 20
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        area.enabled = true
        area.valid = true
        area.text = ""
        container.escapeCount = 0
        mouseMove( nextItem )
        nextItem.forceActiveFocus()
        tryVerify( () => nextItem.activeFocus )
        tryBackground( Properties.colorElevated )
    }

    function part( objectName ) {
        const item = findChild( area, objectName )
        verify( item, objectName )
        return item
    }

    function tryBackground( color ) {
        const background = part( "textAreaBackground" )
        tryVerify( () => Qt.colorEqual( background.color, color ) )
    }

    function typeText( text ) {
        for ( let c of text ) {
            keyClick( c )
        }
    }

    function lines( count ) {
        return Array.from( { length: count }, ( _, i ) => i + 1 ).join( "\n" )
    }

    // ------------------------------------------------------------------ tests

    // Enter starts a new line
    function test_enter() {
        mouseClick( area )
        verify( area.textArea.activeFocus )
        typeText( "1.5" )
        keyClick( Qt.Key_Return )
        typeText( "2" )
        keyClick( Qt.Key_Enter )
        typeText( "3" )
        compare( area.text, "1.5\n2\n3" )
        compare( area.textArea.lineCount, 3 )
    }

    // Tab and Shift+Tab move the focus to the next and previous item and back
    // to the text, and don't change the text
    function test_tab() {
        area.text = "1"
        area.forceActiveFocus()
        verify( area.textArea.activeFocus )
        keyClick( Qt.Key_Tab )
        verify( nextItem.activeFocus )
        area.forceActiveFocus()
        keyClick( Qt.Key_Backtab, Qt.ShiftModifier )
        verify( previousItem.activeFocus )
        compare( area.text, "1" )
    }

    // Escape isn't used by the text area: a window can close with it
    function test_escape() {
        area.forceActiveFocus()
        keyClick( Qt.Key_Escape )
        compare( container.escapeCount, 1 )
    }

    // The text is plain text: tags are shown and not interpreted
    function test_plainText() {
        area.text = "<b>1</b>"
        compare( area.textArea.getText( 0, 8 ), "<b>1</b>" )
    }

    // A line that is too long is wrapped
    function test_wrap() {
        area.text = "10.12 ".repeat( 20 )
        verify( area.textArea.lineCount > 1 )
        verify( area.textArea.contentWidth <= area.width )
    }

    // The scroll bar is only shown when the text doesn't fit. The space for
    // the text doesn't change.
    function test_scrollBar() {
        const bar = part( "textAreaScrollBar" )
        area.text = lines( 2 )
        verify( !bar.visible )
        const textRight = area.textArea.width - area.textArea.rightPadding
        area.text = lines( 30 )
        tryVerify( () => bar.visible )
        compare( area.textArea.width - area.textArea.rightPadding, textRight )
        verify( textRight < bar.x )
        area.text = ""
        tryVerify( () => !bar.visible )
    }

    // The line with the cursor is kept visible
    function test_scrollToCursor() {
        const flickable = part( "textAreaFlickable" )
        area.text = lines( 30 )
        area.forceActiveFocus()
        area.textArea.cursorPosition = 0
        tryCompare( flickable, "contentY", 0 )
        for ( let i = 0; i < 29; ++i ) {
            keyClick( Qt.Key_Down )
        }
        const cursor = area.textArea.cursorRectangle
        tryVerify( () => cursor.y >= flickable.contentY &&
                         cursor.y + cursor.height <=
                             flickable.contentY + flickable.height )
        verify( flickable.contentY > 0 )
    }

    // The mouse wheel scrolls the text
    function test_wheel() {
        const flickable = part( "textAreaFlickable" )
        area.text = lines( 30 )
        area.textArea.cursorPosition = 0
        tryCompare( flickable, "contentY", 0 )
        mouseWheel( area, 50, 50, 0, -120 )
        tryVerify( () => flickable.contentY > 0 )
    }

    // Dragging selects text and doesn't scroll
    function test_drag() {
        const flickable = part( "textAreaFlickable" )
        area.text = lines( 30 )
        area.textArea.cursorPosition = 0
        tryCompare( flickable, "contentY", 0 )
        mouseDrag( area, 10, 70, 40, -50 )
        verify( area.textArea.selectedText.length > 0 )
        compare( flickable.contentY, 0 )
    }

    // Border: enabled ? ( !valid ? colorError500 : ( activeFocus ? colorBrand
    // : colorStrokeStrong ) ) : colorStrokeWeak
    function test_border_data() {
        return [
            { tag: "normal", enabled: true, valid: true, focus: false,
              color: Properties.colorStrokeStrong },
            { tag: "focus", enabled: true, valid: true, focus: true,
              color: Properties.colorBrand },
            { tag: "invalid", enabled: true, valid: false, focus: false,
              color: Properties.colorError500 },
            { tag: "invalidFocus", enabled: true, valid: false, focus: true,
              color: Properties.colorError500 },
            { tag: "disabled", enabled: false, valid: false, focus: false,
              color: Properties.colorStrokeWeak }
        ]
    }

    function test_border( data ) {
        area.enabled = data.enabled
        area.valid = data.valid
        if ( data.focus ) {
            area.forceActiveFocus()
        }
        compare( area.activeFocus, data.focus )
        verify( Qt.colorEqual( part( "textAreaBackground" ).border.color,
                               data.color ) )
    }

    // Background: activeFocus || hovered && enabled (activeFocus alone,
    // hovered and enabled, hovered and disabled, none)
    function test_background_data() {
        return [
            { tag: "normal", focus: false, hovered: false, enabled: true,
              color: Properties.colorElevated },
            { tag: "focus", focus: true, hovered: false, enabled: true,
              color: Properties.colorTextHover },
            { tag: "hovered", focus: false, hovered: true, enabled: true,
              color: Properties.colorTextHover },
            { tag: "hoveredDisabled", focus: false, hovered: true,
              enabled: false, color: Properties.colorElevated }
        ]
    }

    function test_background( data ) {
        if ( data.focus ) {
            area.forceActiveFocus()
        }
        if ( data.hovered ) {
            mouseMove( area )
            tryBackground( Properties.colorTextHover )
        }
        area.enabled = data.enabled
        tryBackground( data.color )
    }

    // The message below the text area: valid ? "" : unacceptableInputMessage.
    // messageHeight is the space for 2 lines.
    function test_unacceptableInputMessage() {
        const message = part( "unacceptableInputMessage" )
        verify( !message.visible )
        area.valid = false
        verify( message.visible )
        compare( message.text, Properties.unacceptableInputValueText )
        area.unacceptableInputMessage = "The first line\nThe second line"
        compare( message.text, "The first line\nThe second line" )
        compare( message.lineCount, 2 )
        verify( message.y > area.height )
        verify( message.y + message.height <= area.height +
                                              area.messageHeight )
        area.valid = true
        verify( !message.visible )
        area.unacceptableInputMessage = Properties.unacceptableInputValueText
    }

    // The color of the text: enabled ? colorTextStrong : colorStrokeWeak
    function test_textColor() {
        verify( Qt.colorEqual( area.textArea.color,
                               Properties.colorTextStrong ) )
        area.enabled = false
        verify( Qt.colorEqual( area.textArea.color,
                               Properties.colorStrokeWeak ) )
    }
}
