// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import Sigma

// Base table delegate component with context menu. The context menu type (
// input, output, correlation or default) is set based on Table.Type of the
// parent TableView.
Rectangle {
    id: control

    required property bool current
    required property string display
    required property int row
    required property int column
    required property var model
    readonly property TableView tv: TableView.view
    property var columnWidthProvider:
        function( column ) { return Properties.defaultTableWidth }
    property bool hasFocus: current && tv.activeFocus

    property bool enableContextMenu: true
    property bool enableHover: true
    // The object of this row is used by or affects a Monte Carlo simulation
    // that runs or is queued. Always false for models without the 'locked'
    // role.
    readonly property bool locked: control.model?.locked ?? false
    // The simulation of the output parameter of this row is queued. The row is
    // also locked then. Always false for models without the 'queued' role.
    readonly property bool queued: control.model?.queued ?? false
    property bool currentRow: tv.currentRow === row
    property bool hoveredRow: tv.hoveredRow === row
    property string backgroundColor: Properties.colorRaised
    property string label: ""
    property alias hovered: hoverHandler.hovered

    implicitWidth: columnWidthProvider( column )
    implicitHeight: Properties.rowHeight + Properties.borderWidth
    color: currentRow ? Properties.colorBrand :
                        (
                            hoveredRow ? Properties.colorTextHover :
                                         Properties.colorTransparent
                        )
    clip: true

    ContextMenu.onRequested: position => {
        if ( control.enableContextMenu ) {
            tv.setCurrent( row, column )
            let menu = contextMenu.createObject( control, { value: display } )
            menu.popup( position )
        }
    }

    HoverHandler {
        id: hoverHandler

        enabled: control.enableHover
        onHoveredChanged: hovered ? tv.setHoveredRow ( row ) :
                                    tv.determineHoveredRow()
    }

    Component {
        id: contextMenu

        TableContextMenu {
            tableView: control.tv
            label: control.tv.label
            extra: control.tv.extra
            extraEnabled: control.tv.extraEnabled
            canDuplicate: control.tv.canDuplicate
            monteCarloItems: control.tv.monteCarloItems
            locked: control.locked
        }
    }
}
