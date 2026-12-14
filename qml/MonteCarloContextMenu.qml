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
        text: "Start Monte Carlo simulation"
        enabled: MenuState.canStartMonteCarlo(
            calculation.outputValid,
            Properties.outputLocked,
            Properties.windowOpen
        )
        onTriggered: { calculation.runMonteCarlo() }
    }

    ContextMenuItem {
        objectName: "startExportItem"
        text: "Start and export samples..."
        enabled: MenuState.canStartMonteCarlo(
            calculation.outputValid,
            Properties.outputLocked,
            Properties.windowOpen
        )
        onTriggered: { samplesDialog.open() }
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
