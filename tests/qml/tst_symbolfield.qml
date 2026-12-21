// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of SymbolField: the default symbols of its popup, and the
// colors of its buttons while they're pressed. The symbols for units are tested
// in tst_symbolcombobox.qml.
TestCase {
    id: testCase

    name: "SymbolField"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        SymbolField {
            id: symbolField

            field: textField
        }

        SigmaTextField {
            id: textField

            y: 300
            width: 100
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        symbolField.symbolPopup.close()
        tryVerify( () => !symbolField.symbolPopup.visible )
        textField.clear()
    }

    function openPopup() {
        // Returns the button of the first symbol
        symbolField.symbolPopup.open()
        tryVerify( () => symbolField.symbolPopup.opened )
        const flow = symbolField.symbolPopup.contentItem.children[ 0 ]
        const button = flow.children[ 0 ]
        compare( button.text, symbolField.symbols[ 0 ] )
        // The buttons are on top of each other until the next frame
        tryVerify( () => flow.children[ 1 ].x > button.x )
        return button
    }

    function verifySymbolButtonDown( button ) {
        // The colors fade
        verify( button.down )
        const color = Properties.lightTheme ? Properties.colorTextWeak :
                                              Properties.colorStrokeStrong
        tryVerify( () => Qt.colorEqual( button.background.color, color ) )
        tryVerify( () => Qt.colorEqual( button.textColor,
                                        button.backgroundColor ) )
    }

    // ---------------------------------------------------------------- tests

    // The Greek letters in the order of the alphabet, each once. Omicron,
    // final sigma and the capitals that look like Latin letters are left out.
    function test_symbols() {
        compare( symbolField.symbols,
                 "αβγδεζηθικλμνξπρστυφχψω" + "ΓΔΘΛΞΠΣΦΨΩ" )
    }

    // The popup has a button for each symbol, in full rows
    function test_buttons() {
        const symbols = symbolField.symbols
        compare( symbolField.buttonList.count, symbols.length )
        for ( let i = 0; i < symbols.length; ++i ) {
            compare( symbolField.buttonList.get( i ).buttonText, symbols[ i ] )
            compare( symbolField.buttonList.get( i ).symbol, symbols[ i ] )
        }
        compare( symbols.length % symbolField.columns, 0 )
    }

    // Regression test: the button that opens the popup has the down colors
    // while it's pressed, although a MouseArea takes the press
    function test_fieldButtonDown() {
        const button = symbolField.fieldButton
        verify( !button.down )
        mousePress( button )
        verify( button.down )
        tryVerify( () => Qt.colorEqual( button.background.color,
                                        Properties.colorTextDown ) )
        tryVerify( () => Qt.colorEqual( button.background.border.color,
                                        Properties.colorDown ) )
        mouseRelease( button )
        verify( !button.down )
        tryVerify( () => symbolField.symbolPopup.opened )
    }

    // Regression test: the text of a symbol also has the down color while its
    // button is pressed. down: mouseArea.pressed || pressed (both false, and
    // each true)
    function test_symbolButtonDown() {
        const button = openPopup()
        verify( !button.down )
        mousePress( button )
        verifySymbolButtonDown( button )
        mouseRelease( button )
        verify( !button.down )
        tryVerify( () => Qt.colorEqual( button.textColor,
                                        Properties.colorTextStrong ) )
        compare( textField.text, button.text )

        button.forceActiveFocus()
        keyPress( Qt.Key_Space )
        verifySymbolButtonDown( button )
        keyRelease( Qt.Key_Space )
        verify( !button.down )
        compare( textField.text, button.text + button.text )
    }
}
