// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtCore
import Sigma

// Window component showing the correlations table
BaseWindow {
    id: control

    property bool correlationAvailable: correlationsTable.rows > 0
    property TableView tableView
    // The window to add or edit a correlation or the dialog to delete one is
    // open
    readonly property bool editOrDeleteOpen: editCorrelation.visible ||
                                             deleteCorrelation.visible
    // This window or one of its dialogs is open
    readonly property bool windowOpen: control.visible ||
                                       editCorrelation.visible ||
                                       deleteCorrelation.visible

    function close() {
        control.hide()
    }

    function openDelete() {
        // A locked correlation can't be deleted
        if (
            control.visible &&
            control.correlationAvailable &&
            !Properties.correlationLocked
        ) {
            deleteCorrelation.show()
        }
    }

    function openCorrelation( edit ) {
        editCorrelation.open( edit )
    }

    function getCorrelationColumnWidth( column ) {
        return roundToDevicePixels( settings.correlationColumnWidths[ column ] )
    }

    function storeCorrelationColumnWidths( tableView ) {
        for ( let i = 0;  i < tableView.columns; ++i ) {
            if ( tableView.columnWidth( i ) > 0 ) {
                settings.correlationColumnWidths[ i ] = tableView.columnWidth( i )
            }
        }
    }

    function roundToDevicePixels( value ) {
        // Round the value in device independent pixels (DIP) to the nearest
        // value in device pixels (DPI) to prevent pixel rounding issues when
        // dpi-scaling is applied.
        let valueDPIrounded = Math.round( value * Screen.devicePixelRatio )
        return valueDPIrounded / Screen.devicePixelRatio
    }

    windowTitle: "Input parameter correlations"
    width: 500
    height: 420
    settingsKey: "correlationsWindow"
    settingsObject: settings
    onVisibleChanged: {
        // In addition to the handler of BaseWindow (frameless window and
        // position)
        if ( control.visible ) {
            addCorrelationButton.forceActiveFocus()
        }
    }

    Settings {
        // Store persistent settings
        id: settings

        // Table column widths:
        property list<real> correlationColumnWidths:
            calculation.getCorrelationColumnWidths()
    }

    CorrelationEditWindow {
        id: editCorrelation
        objectName: "editCorrelation"

        tableView: correlationsTable.tableView
    }

    DeleteCorrelationDialog {
        id: deleteCorrelation
        objectName: "deleteCorrelation"

        transientParent: control
    }

    Item {
        id: container
        objectName: "container"

        anchors {
            left: parent.left
            right: parent.right
            top: titleBar.bottom
            bottom: parent.bottom
            margins: Properties.spacingM
        }

        focus: true
        ContextMenu.menu: TableContextMenu {
            label: "correlation"
            addNewOnly: true
            onOpenRequested: ( edit ) => control.openCorrelation( edit )
        }
        Keys.onEscapePressed: { control.close() }

        Heading {
            id: correlationsHeading

            anchors {
                topMargin: 0
            }

            text: "Correlations"
        }

        Item {
            id: buttons

            anchors {
                top: parent.top
                right: parent.right
                // Compensate for 'activefocus border' on button
                topMargin: -2 * Properties.borderWidth
                rightMargin: -2 * Properties.borderWidth
            }

            SecondaryButton {
                id: addCorrelationButton
            objectName: "addCorrelationButton"

                text: Properties.buttonTextNew
                toolTipText: enabled ? Properties.tipNewCorrelation :
                                       Properties.tipAdd2InputParamFirst
                anchors {
                    right: parent.left
                }
                enabled: control.tableView.rows > 1
                onClicked: { control.openCorrelation( false ) }
                KeyNavigation.backtab: closeButton
                KeyNavigation.tab: control.correlationAvailable ?
                                       correlationsTable :
                                       closeButton
                KeyNavigation.up: KeyNavigation.backtab
                KeyNavigation.down: KeyNavigation.tab
            }
        }

        Table {
            id: correlationsTable
            objectName: "correlationsTable"

            anchors {
                top: correlationsHeading.bottom
                topMargin: Properties.spacingM
                bottom: horizontalRule.top
                bottomMargin: Properties.spacingM
            }

            model: calculation.correlationItemModel()
            selectionModel: calculation.correlationSelectionModel()
            headerDelegate: HeaderDelegate {
                // The first column shows the lock symbol
                useLocked: column === 0
                columnWidthProvider: control.getCorrelationColumnWidth
            }
            delegate: DefaultTableDelegate {
                // The first column shows the lock symbol
                useLocked: column === 0
                backgroundColor: control.color
                columnWidthProvider: control.getCorrelationColumnWidth
                TableView.editDelegate: Component {
                    Item {
                        Component.onCompleted:
                            correlationsTable.tableView.requestEdit()
                    }
                }
            }
            label: "correlation"
            locked: Properties.correlationLocked
            onDeleteRequested: { control.openDelete() }
            onOpenRequested: ( edit ) => control.openCorrelation( edit )
            upKeyFocusTarget: addCorrelationButton
            downKeyFocusTarget: closeButton
            leftKeyFocusTarget: addCorrelationButton
            rightKeyFocusTarget: closeButton
            Component.onDestruction:
                control.storeCorrelationColumnWidths( tableView )
        }

        FormSubHeading {
            id: horizontalRule

            anchors {
                bottom: closeButton.top
                bottomMargin: control.interFieldSpacing
            }
        }

        SecondaryButton {
            id: closeButton
            objectName: "closeButton"

            anchors {
                bottom: parent.bottom
                left: parent.left
            }

            text: "Close"
            onClicked: { control.close() }

            KeyNavigation.backtab:
                control.correlationAvailable ? correlationsTable :
                                               addCorrelationButton
            KeyNavigation.tab: addCorrelationButton
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }
    }
}
