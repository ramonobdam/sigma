// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import Sigma

// Context menu component for Monte Carlo results table
BaseContextMenu {
    id: control

    property Item table

    width: Properties.contextMenuWidthMonteCarlo

    Connections {
        // Connections between ContextMenu signals and TableView signals
        target: control

        function onExtraRequested() {
            if ( table ) {
                table.extraRequested()
            }
        }
    }

    ContextMenuItem {
        objectName: "startItem"
        text: Properties.menuTextStart
        enabled: MenuState.canStartMonteCarlo(
            calculation.outputValid,
            Properties.outputLocked,
            Properties.windowOpen
        )
        onTriggered: { calculation.runMonteCarlo() }
    }

    ContextMenuItem {
        objectName: "startExportItem"
        text: Properties.menuTextStartExport
        enabled: MenuState.canStartMonteCarlo(
            calculation.outputValid,
            Properties.outputLocked,
            Properties.windowOpen
        )
        onTriggered: { samplesDialog.open() }
    }

    ContextMenuItem {
        objectName: "startAllItem"
        text: "Start all"
        enabled: MenuState.canStartAllMonteCarlo(
            Properties.canStartAllMonteCarlo,
            Properties.windowOpen
        )
        onTriggered: { calculation.startAllMonteCarlo() }
    }

    ContextMenuItem {
        objectName: "stopItem"
        text: Properties.menuTextStop
        enabled: MenuState.canStopMonteCarlo(
            calculation.outputValid,
            Properties.outputLocked,
            Properties.windowOpen
        )
        onTriggered: { calculation.stopMonteCarlo() }
    }

    ContextMenuItem {
        objectName: "stopAllItem"
        text: "Stop all"
        enabled: MenuState.canStopAllMonteCarlo(
            Properties.monteCarloRunning,
            Properties.windowOpen
        )
        onTriggered: { calculation.stopAllMonteCarlo() }
    }

    Rectangle {
        height: Properties.borderWidth
        color: Properties.colorStrokeWeak
    }

    ContextMenuItem {
        id: copyItem
        objectName: "copyItem"
        visible: control.value.length > 0
        text: "Copy value '" + control.value + "'"
        onTriggered: { copyToClipboard( control.value ) }
    }

    Rectangle {
        objectName: "copyRule"
        height: copyItem.visible ? Properties.borderWidth : 0
        color: Properties.colorStrokeWeak
    }

    ContextMenuItem {
        objectName: "exportItem"
        text: "Export results to CSV file..."
        onTriggered: { control.extraRequested() }
        enabled: !Properties.monteCarloRunning
    }
}
