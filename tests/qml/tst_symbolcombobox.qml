// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of SymbolComboBox: the symbols for units and the keyboard
// navigation of its field and its symbol button. The case of the edit text is
// tested in tst_comboboxlistmodel.qml.
TestCase {
    id: testCase

    name: "SymbolComboBox"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        SigmaTextField {
            id: previousItem

            width: 100

            KeyNavigation.tab: combo
        }

        SymbolComboBox {
            id: combo

            y: 40

            model: ListModel {
                ListElement { display: "Nm" }
                ListElement { display: "nm" }
            }
            editable: true

            KeyNavigation.tab: nextItem
            KeyNavigation.backtab: previousItem
        }

        SigmaTextField {
            id: nextItem

            y: 80
            width: 100

            KeyNavigation.backtab: combo
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        combo.symbolPopup.close()
        previousItem.forceActiveFocus()
        tryVerify( () => previousItem.activeFocus )
    }

    function verifyField() {
        // The text field of the combo box has the focus, not its symbol button
        verify( combo.comboBox.contentItem.activeFocus )
        verify( !combo.fieldButton.activeFocus )
    }

    // ---------------------------------------------------------------- tests

    // The superscripts, the subscripts, the Greek letters in the order of the
    // alphabet and the other symbols, each once and in full rows
    function test_symbols() {
        compare( combo.symbols,
                 "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻" + "₀₁₂₃₄₅₆₇₈₉₊₋" +
                 "αβγδεζηθικλμνξπρστυφχψω" + "ΓΔΘΛΞΠΣΦΨΩ" + "°·‰" )
        compare( combo.symbols.length % combo.columns, 0 )
    }

    // The field passes the KeyNavigation of the SymbolComboBox on, so Tab and
    // Backtab skip the symbol button (it doesn't take the focus). The combo
    // box doesn't remember the button as its focused item: entering it again
    // focuses the field.
    function test_tabOrder() {
        keyClick( Qt.Key_Tab )
        verifyField()
        keyClick( Qt.Key_Tab )
        verify( nextItem.activeFocus )
        keyClick( Qt.Key_Backtab )
        verifyField()
        keyClick( Qt.Key_Backtab )
        verify( previousItem.activeFocus )
        keyClick( Qt.Key_Tab )
        verifyField()
        keyClick( Qt.Key_Backtab )
        verify( previousItem.activeFocus )
    }

    // A click on the symbol button opens the symbols, the field keeps the
    // focus
    function test_buttonClick() {
        keyClick( Qt.Key_Tab )
        verifyField()
        mouseClick( combo.fieldButton )
        tryVerify( () => combo.symbolPopup.opened )
        verifyField()
        mouseClick( combo.fieldButton )
        tryVerify( () => !combo.symbolPopup.visible )
        verifyField()
    }
}
