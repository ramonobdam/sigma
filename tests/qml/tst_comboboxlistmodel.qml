// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of ComboBoxListModel: the case of the edit text of an
// editable combo box. The tests aim for masking MC/DC coverage of the
// decision they name.
//
// Not covered: a combo box that isn't editable (ComboBox doesn't replace its
// text on focus out, so the condition editable doesn't change the outcome).
TestCase {
    id: testCase

    name: "ComboBoxListModel"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        ComboBoxListModel {
            id: combo

            width: 150

            // 'Nm' is found before 'nm' when the case is ignored
            model: ListModel {
                ListElement { display: "Nm" }
                ListElement { display: "x" }
                ListElement { display: "nm" }
            }
            editable: true

            KeyNavigation.tab: nextItem
        }

        SigmaTextField {
            id: nextItem

            y: 40
            width: 100
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        combo.popup.close()
        tryVerify( () => !combo.popup.visible )
        selectItem( 0 )
    }

    function selectItem( index ) {
        // Select the item and its text (also when it's the current item)
        combo.currentIndex = index
        combo.editText = combo.textAt( index )
    }

    function replaceText( text ) {
        // Replace the edit text like a user: select it and type the new text
        mouseClick( combo.contentItem )
        tryVerify( () => combo.contentItem.activeFocus )
        combo.contentItem.selectAll()
        for ( let c of text ) {
            keyClick( c )
        }
        compare( combo.editText, text )
    }

    // ---------------------------------------------------------------- tests

    // Masking MC/DC of the decision of keepFocusEditText(), on focus out:
    // editText !== focusEditText && editText.toLowerCase() ===
    // focusEditText.toLowerCase(). ComboBox selects the first item that
    // matches the edit text case-insensitively ('Nm'): the text of the field
    // is kept, with the item that matches it exactly. Not covered: the lower
    // case texts differ (on focus out ComboBox only changes the case).
    function test_keepCase_data() {
        return [
            // All conditions true: an item selected before ('nm') and typed
            // texts
            { tag: "selected", index: 2, text: "", popupIndex: -1,
              expectedText: "nm", expectedIndex: 2 },
            { tag: "typed", index: 2, text: "nm", popupIndex: -1,
              expectedText: "nm", expectedIndex: 2 },
            { tag: "typedWithoutItem", index: 2, text: "NM", popupIndex: -1,
              expectedText: "NM", expectedIndex: -1 },
            // editText !== focusEditText false: the first match is the current
            // item, ComboBox keeps the text
            { tag: "typedCurrentItem", index: 0, text: "nM", popupIndex: -1,
              expectedText: "nM", expectedIndex: 0 },
            // 'Nm' chosen in the popup after typing 'NM' (the text of the
            // field)
            { tag: "chosenInPopup", index: 2, text: "NM", popupIndex: 0,
              expectedText: "Nm", expectedIndex: 0 },
            // editText !== focusEditText false: the exact match is found first
            { tag: "typedFirstItem", index: 2, text: "Nm", popupIndex: -1,
              expectedText: "Nm", expectedIndex: 0 },
            // The next item ('x') chosen with the Down key (the text of the
            // field)
            { tag: "downKey", index: 0, text: "", popupIndex: -1, down: true,
              expectedText: "x", expectedIndex: 1 }
        ]
    }

    function test_keepCase( data ) {
        selectItem( data.index )
        if ( data.text.length > 0 ) {
            replaceText( data.text )
        }
        else {
            mouseClick( combo.contentItem )
            tryVerify( () => combo.contentItem.activeFocus )
        }
        if ( data.popupIndex >= 0 ) {
            combo.popup.open()
            tryVerify( () => combo.popup.opened )
            const view = combo.popup.contentItem
            const delegate = view.itemAtIndex( data.popupIndex )
            verify( delegate )
            mouseClick( delegate )
            tryVerify( () => !combo.popup.visible )
            compare( combo.editText, data.expectedText )
        }
        if ( data.down ) {
            keyClick( Qt.Key_Down )
            verify( !combo.popup.visible )
            compare( combo.editText, data.expectedText )
        }
        keyClick( Qt.Key_Tab )
        tryVerify( () => nextItem.activeFocus )
        compare( combo.editText, data.expectedText )
        compare( combo.currentIndex, data.expectedIndex )
    }

    // An item or text set by code while the field doesn't have the focus is
    // kept as ComboBox sets it (only the focus out keeps the text of the
    // field)
    function test_byCode_data() {
        return [
            { tag: "index", editText: "nm", newIndex: 0, expectedText: "Nm",
              expectedIndex: 0 },
            { tag: "editText", editText: "nm", newIndex: -2,
              expectedText: "nm", expectedIndex: 1 }
        ]
    }

    function test_byCode( data ) {
        selectItem( 1 )
        mouseClick( combo.contentItem )
        tryVerify( () => combo.contentItem.activeFocus )
        nextItem.forceActiveFocus()
        tryVerify( () => nextItem.activeFocus )
        combo.editText = data.editText
        if ( data.newIndex > -2 ) {
            combo.currentIndex = data.newIndex
        }
        compare( combo.editText, data.expectedText )
        compare( combo.currentIndex, data.expectedIndex )
    }
}
