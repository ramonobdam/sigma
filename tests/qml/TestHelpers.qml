// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest

// The helpers shared by the Qt Quick tests: finding the internal items of a
// window, opening and closing a window, typing and choosing an item in a
// ComboBox like a user, and the units of the calculation. Declared in a test
// file with its TestCase as 'test'. Not a base type of TestCase: Qt Creator
// only lists test files whose root type is TestCase itself.
QtObject {
    id: control

    required property TestCase test

    function item( w, objectName ) {
        // The item with the objectName in the window w
        const i = control.test.findChild( w, objectName )
        control.test.verify( i, objectName )
        return i
    }

    function openWindow( w, edit ) {
        // Show the window, with its open( edit ) function when it has one
        // (the default editMode when edit is undefined), and wait until it's
        // active and an item has the focus
        if ( typeof w.open !== "function" ) {
            w.show()
        }
        else if ( edit === undefined ) {
            w.open()
        }
        else {
            w.open( edit )
        }
        control.test.tryVerify(
            () => w.visible && w.active && w.activeFocusItem !== null
        )
    }

    function closeWindow( w ) {
        w.close()
        control.test.tryVerify( () => !w.visible )
    }

    function reactivate( w ) {
        // Wait until the window w is active again after closing another window
        // and an item has the focus. Only the offscreen platform (CTest)
        // doesn't activate the window by itself.
        if ( Qt.platform.pluginName === "offscreen" ) {
            w.requestActivate()
        }
        control.test.tryVerify( () => w.active && w.activeFocusItem !== null )
    }

    function replaceText( target, text, shown = text ) {
        // Replace the text of a text input like a user: click it, remove the
        // text and type the new text. Backspace and Delete remove the text on
        // both sides of the cursor, wherever the click put it (no End: on
        // macOS it doesn't move the cursor to the end of the line). shown:
        // the text when the validator rejects some of the typed characters.
        control.test.mouseClick( target )
        control.test.tryVerify( () => target.activeFocus )
        const length = target.text.length
        for ( let i = 0; i < length; ++i ) {
            control.test.keyClick( Qt.Key_Backspace )
            control.test.keyClick( Qt.Key_Delete )
        }
        for ( let c of text ) {
            control.test.keyClick( c )
        }
        control.test.compare( target.text, shown )
    }

    function chooseItem( combo, text ) {
        // Choose the item with the text in a ComboBox like a user: give it
        // the focus and step to the item with the arrow keys (activated() is
        // emitted for each step, like when a user does it)
        const index = combo.find( text )
        control.test.verify( index !== -1, text )
        combo.forceActiveFocus()
        control.test.tryVerify( () => combo.activeFocus )
        while ( combo.currentIndex !== index ) {
            const currentIndex = combo.currentIndex
            control.test.keyClick( combo.currentIndex < index ? Qt.Key_Down :
                                                                Qt.Key_Up )
            control.test.verify( combo.currentIndex !== currentIndex,
                                 "currentIndex not changed by the arrow key" )
        }
    }

    function units() {
        // The units of the calculation (the ComboBoxes of the units)
        const model = calculation.unitsModel()
        let list = []
        for ( let i = 0; i < model.rowCount(); ++i ) {
            list.push( model.data( model.index( i, 0 ) ) )
        }
        return list
    }

    function newUnit( base ) {
        // A unit that isn't in the units yet: base, or base with a number.
        // The units are shared by all test files and only grow (newProject()
        // keeps them), so a test can't rely on a fixed unit being new.
        const list = control.units()
        let unit = base
        for ( let i = 2; list.indexOf( unit ) !== -1; ++i ) {
            unit = base + i
        }
        return unit
    }
}
