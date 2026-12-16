// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// TableView component that adds functions for setting the current index and
// keeping track of the hovered row. Signals are emitted to request opening the
// delete delete dialog or add/edit window.
TableView {
    id: control

    property int hoveredRow: -1
    property string label: ""
    property string extra: ""
    property bool extraEnabled: true
    // The context menu can duplicate the object of the row
    property bool canDuplicate: false
    // The context menu can start and stop the Monte Carlo simulation
    property bool monteCarloItems: false
    property var upKeyFocusTarget: control
    property var downKeyFocusTarget: control
    property var leftKeyFocusTarget: control
    property var rightKeyFocusTarget: control

    // The deleteRequested sigmal is emitted when the delete key is pressed and
    // the table has at least one row
    signal deleteRequested()

    // The openRequested signal is usually connected to the same signal of the
    // context menu of the table delegate
    signal openRequested( edit: bool )

    // The duplicateRequested signal is usually connected to the same signal of
    // the context menu of the table delegate
    signal duplicateRequested()

    // The extraRequested signal is usually connected to the same signal of the
    // context menu of the table delegate
    signal extraRequested()

    // Without a current cell that shows the focus, a click doesn't move the
    // focus to the table
    keyNavigationEnabled: selectionModel !== null && rows > 0

    function determineHoveredRow () {
        for ( var row = 0; row < rows; ++row ) {
            for ( var column = 0; column < columns; ++column ) {
                let item = itemAtCell( Qt.point( column, row ) )
                if ( item !== null && item.hovered ) {
                    setHoveredRow( row )
                    return
                }
            }
        }
        setHoveredRow( -1 )
    }

    function setHoveredRow ( row ) {
        hoveredRow = row
    }

    function setCurrent( row, column ) {
        if ( selectionModel !== null) {
            selectionModel.setCurrentIndex( index( row, column ),
                                            ItemSelectionModel.Clear |
                                            ItemSelectionModel.Rows
                                           )
        }
    }

    function requestEdit() {
        // Called by the edit delegate, which only serves to open the window to
        // edit the object of the row. The editor is closed first, otherwise
        // the table ignores the navigation keys. TableView does that itself
        // when the editor loses the focus, but not on Windows: there the new
        // window already has the focus before the editor gets it. Later,
        // because the editor can't be closed while it's created.
        Qt.callLater( () => {
                         control.closeEditor()
                         control.openRequested( true )
                     } )
    }

    // Overrule the arrow and (back)tab key presses for suitable current cell
    // positions. When the active focus is on a cell in the top row, left column
    // or right column, move the active focus to specified surrounding elements.
    // All these keys leave a table without rows. The delete key emits
    // deleteRequested.
    Keys.onPressed: ( event ) => {
        if ( event.key === Qt.Key_Up ) {
            if ( activeFocus && ( rows === 0 || currentRow === 0 ) ) {
                upKeyFocusTarget.forceActiveFocus()
                event.accepted = true
            }
            else {
                event.accepted = false
            }
            return
        }
        if ( event.key === Qt.Key_Down ) {
            if (
                activeFocus &&
                ( rows === 0 || currentRow === ( rows - 1 ) )
            ) {
                downKeyFocusTarget.forceActiveFocus()
                event.accepted = true
            }
            else {
                event.accepted = false
            }
            return
        }
        if ( event.key === Qt.Key_Right || event.key === Qt.Key_Tab ) {
            if (
                activeFocus &&
                ( rows === 0 || currentColumn === ( columns - 1 ) )
            ) {
                rightKeyFocusTarget.forceActiveFocus()
                event.accepted = true
            }
            else {
                event.accepted = false
            }
            return
        }
        if ( event.key === Qt.Key_Left || event.key === Qt.Key_Backtab ) {
            if ( activeFocus && ( rows === 0 || currentColumn === 0 ) ) {
                leftKeyFocusTarget.forceActiveFocus()
                event.accepted = true
            }
            else {
                event.accepted = false
            }
            return
        }
        if ( event.key === Qt.Key_Delete ) {
            if ( activeFocus && rows > 0) {
                deleteRequested()
                event.accepted = true
            }
            else {
                event.accepted = false
            }
            return
        }
    }
}
