// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import Sigma

// Component that combines a HorizontalHeaderView and a TableView with scroll
FocusScope {
    id: control

    property bool empty: rows === 0
    // The current object is locked by a Monte Carlo simulation: it can't be
    // edited
    property bool locked: false
    property alias resizableColumns: headerView.resizableColumns
    property alias headerDelegate: headerView.delegate
    property alias model: tableView.model
    property alias delegate: tableView.delegate
    property alias selectionModel: tableView.selectionModel
    property alias columns: tableView.columns
    property alias rows: tableView.rows
    property alias tableView: tableView
    property alias tableViewFocus: tableView.focus
    property alias upKeyFocusTarget: tableView.upKeyFocusTarget
    property alias downKeyFocusTarget: tableView.downKeyFocusTarget
    property alias leftKeyFocusTarget: tableView.leftKeyFocusTarget
    property alias rightKeyFocusTarget: tableView.rightKeyFocusTarget
    property alias label: tableView.label
    property alias extra: tableView.extra
    property alias extraEnabled: tableView.extraEnabled
    property alias canDuplicate: tableView.canDuplicate
    property alias monteCarloItems: tableView.monteCarloItems
    property alias showHeader: headerView.visible

    signal openRequested( edit: bool )
    signal duplicateRequested()
    signal deleteRequested()
    signal extraRequested()

    anchors {
        left: parent.left
        right: parent.right
        top: parent.top
        bottom: parent.bottom
    }

    Connections {
        // Connections between Table signals and TableView signals
        target: tableView

        function onOpenRequested( edit ) { control.openRequested( edit ) }
        function onDuplicateRequested() { control.duplicateRequested() }
        function onDeleteRequested() { control.deleteRequested() }
        function onExtraRequested() { control.extraRequested() }
    }

    HorizontalHeaderView  {
        id: headerView
        objectName: "headerView"

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        implicitHeight: visible ? contentHeight : 0
        clip: true
        resizableColumns: true
        // A click on the header doesn't move the focus to it
        keyNavigationEnabled: false
        syncView: tableView
        boundsMovement: Flickable.StopAtBounds
    }

    ScrollView {
        anchors {
            top: headerView.bottom
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        clip: false
        focus: true
        ScrollBar.horizontal: SigmaScrollBar {
            anchors {
                top: parent.bottom
                topMargin: ( Properties.spacingM - indicatorWidth ) / 2
                left: parent.left
                right: parent.right
            }
        }
        ScrollBar.vertical: SigmaScrollBar {
            anchors {
                top: parent.top
                bottom: parent.bottom
                left: parent.right
                leftMargin: ( Properties.spacingM - indicatorWidth ) / 2
            }
        }

        SigmaTableView {
            id: tableView

            anchors.fill: parent

            clip: true
            focus: true
            resizableColumns: false
            selectionBehavior: TableView.SelectRows
            selectionMode: TableView.SingleSelection
            editTriggers: control.locked ? TableView.NoEditTriggers :
                          ( TableView.DoubleTapped | TableView.EditKeyPressed )
            boundsMovement: Flickable.StopAtBounds
        }
    }
}
