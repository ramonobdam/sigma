// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import Sigma

// Context menu component for the table delegate. The object of a row that is
// locked by a Monte Carlo simulation can't be edited or deleted.
BaseContextMenu {
    id: control

    property string label: ""
    property string extra: ""
    property bool extraEnabled: true
    property bool locked: false
    property bool addNewOnly: false
    // Show the item to duplicate the object
    property bool canDuplicate: false
    // Show the items to start and stop the Monte Carlo simulation of the
    // selected output parameter (for a table with output parameters)
    property bool monteCarloItems: false
    readonly property bool labelAvailable: label.length > 0

    ContextMenuItem {
        id: addNewItem
        objectName: "addNewItem"
        text: "Add new " + control.label + "…"
        onTriggered: { control.openRequested( false ) }
        visible: control.labelAvailable
    }

    ContextMenuRule {
        objectName: "editRule"
        visible: editItem.visible && addNewItem.visible
    }

    ContextMenuItem {
        id: editItem
        objectName: "editItem"
        text: "Edit…"
        enabled: !control.locked
        onTriggered: { control.openRequested( true ) }
        visible: !control.addNewOnly && control.labelAvailable
    }

    ContextMenuItem {
        // Also for a locked object, which isn't changed
        objectName: "duplicateItem"
        text: "Duplicate"
        onTriggered: { control.duplicateRequested() }
        visible: control.canDuplicate
    }

    ContextMenuItem {
        id: deleteItem
        objectName: "deleteItem"
        text: "Delete…"
        enabled: !control.locked
        onTriggered: { control.deleteRequested() }
        visible: !control.addNewOnly && control.labelAvailable
    }

    ContextMenuRule {
        objectName: "monteCarloRule"
        visible: control.monteCarloItems
    }

    ContextMenuItem {
        objectName: "startItem"
        text: "Start Monte Carlo simulation"
        enabled: MenuState.canStartMonteCarlo(
            calculation.outputValid,
            Properties.outputLocked,
            Properties.windowOpen
        )
        onTriggered: { calculation.runMonteCarlo() }
        visible: control.monteCarloItems
    }

    ContextMenuItem {
        objectName: "startExportItem"
        text: "Start and export samples…"
        enabled: MenuState.canStartMonteCarlo(
            calculation.outputValid,
            Properties.outputLocked,
            Properties.windowOpen
        )
        onTriggered: { samplesDialog.open() }
        visible: control.monteCarloItems
    }

    ContextMenuItem {
        objectName: "stopItem"
        text: "Stop Monte Carlo simulation"
        enabled: MenuState.canStopMonteCarlo(
            calculation.outputValid,
            Properties.outputLocked,
            Properties.windowOpen
        )
        onTriggered: { calculation.stopMonteCarlo() }
        visible: control.monteCarloItems
    }

    ContextMenuRule {
        objectName: "copyRule"
        visible: copyItem.visible &&
                 ( deleteItem.visible || addNewItem.visible )
    }

    ContextMenuItem {
        id: copyItem
        objectName: "copyItem"
        text: "Copy value '" + control.value + "'"
        onTriggered: { control.copyToClipboard( control.value ) }
        visible: control.value.length > 0
    }

    ContextMenuRule {
        objectName: "extraRule"
        visible: extraItem.visible &&
                 (
                     addNewItem.visible ||
                     deleteItem.visible ||
                     copyItem.visible
                 )
    }

    ContextMenuItem {
        id: extraItem
        objectName: "extraItem"
        text: control.extra
        enabled: control.extraEnabled
        onTriggered: { control.extraRequested() }
        visible: control.extra.length > 0
    }
}
