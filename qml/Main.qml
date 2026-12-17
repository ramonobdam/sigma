// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Dialogs
import QtCore
import QtQml.Models
import QtGraphs
import Sigma

ApplicationWindow {
    id: window

    property int titleBarHeight:
        Math.max( SafeArea.margins.top, Properties.minimumTitleBarHeight )

    // A window or (file) dialog that locks undo/redo is open: any other
    // window or dialog, except the undo history window and the correlations
    // window itself (its windows to edit or delete a correlation do lock)
    readonly property bool undoRedoLockingOpen: lockingWindowOpen ||
                                                samplesDialog.windowOpen

    // The same without samplesDialog, which postpones its results while one
    // of these is open
    readonly property bool lockingWindowOpen:
        inputParamWindow.visible ||
        outputParamWindow.visible ||
        correlationsWindow.editOrDeleteOpen ||
        deleteInputParamDialog.visible ||
        deleteOutputParamDialog.visible ||
        settingsWindow.visible ||
        aboutWindow.visible ||
        fileDialog.visible ||
        clearDialog.visible ||
        discardUnsavedChanges.visible ||
        projectFailed.visible ||
        csvDialog.windowOpen

    // Any other window or (file) dialog is open
    readonly property bool otherWindowOpen: undoRedoLockingOpen ||
                                            correlationsWindow.windowOpen ||
                                            undoHistoryWindow.visible

    // Undo and redo (Properties.canUndo and Properties.canRedo) aren't
    // available while a window or dialog that locks them is open. That
    // includes the ProjectFileChanged dialog, which isn't in otherWindowOpen:
    // ProjectFileMonitor postpones the dialog while another window is open.
    Binding {
        target: Properties
        property: "undoRedoLocked"
        value: window.undoRedoLockingOpen || projectFileChanged.visible
    }

    // The menu items that open a window, change the project or control the
    // simulation aren't available while any other window or dialog is open
    // (MenuState). Their shortcuts would also work while a modal window is
    // open.
    Binding {
        target: Properties
        property: "windowOpen"
        value: window.otherWindowOpen || projectFileChanged.visible
    }

    function reloadProject() {
        const url = Properties.projectFilePath
        if ( !calculation.loadProject( url ) ) {
            projectFailed.save = false
            projectFailed.fileURL = url
            projectFailed.afterSave = null
            projectFailed.show()
        }
    }

    // The optional function afterSave (e.g. closing the window or opening a
    // project) is only called when the project has been saved successfully
    function saveProjectAs( afterSave = null ) {
        fileDialog.fileMode = FileDialog.SaveFile
        fileDialog.afterSave = afterSave
        fileDialog.open()
    }

    function saveProject( afterSave = null ) {
        let success = calculation.saveProject()
        if ( success && afterSave ) {
            afterSave()
        }
        else if ( !success ) {
            projectFailed.save = true
            projectFailed.fileURL = Properties.projectFilePath
            projectFailed.afterSave = afterSave
            projectFailed.show()
        }
    }

    function openProject( checkForUnsavedChanges = true ) {
        if ( checkForUnsavedChanges && Properties.unsavedChanges ) {
            // Saving changes before opening a project
            discardUnsavedChanges.mode = DiscardUnsavedChanges.OpenProject
            discardUnsavedChanges.show()
        }
        else {
            fileDialog.fileMode = FileDialog.OpenFile
            fileDialog.afterSave = null
            fileDialog.open()
        }
    }

    function newProject( checkForUnsavedChanges = true ) {
        if ( checkForUnsavedChanges && Properties.unsavedChanges ) {
            // Saving changes before creating a new project
            discardUnsavedChanges.mode = DiscardUnsavedChanges.NewProject
            discardUnsavedChanges.show()
        }
        else if ( calculation.newProject() ) {
            saveProjectAs()
        }
    }

    function roundToDevicePixels( value ) {
        // Round the value in device independent pixels (DIP) to the nearest
        // value in device pixels (DPI) to prevent pixel rounding issues when
        // dpi-scaling is applied.
        let valueDPIrounded = Math.round( value * Screen.devicePixelRatio )
        return valueDPIrounded / Screen.devicePixelRatio
    }

    // The following functions obtain and store the table column widths from the
    // persistent settings
    function getInputColumnWidth( column ) {
        return roundToDevicePixels( settings.inputColumnWidths[ column ] )
    }

    function storeInputColumnWidths( tableView ) {
        for ( let i = 0;  i < tableView.columns; ++i ) {
            if ( tableView.columnWidth( i ) > 0 ) {
                settings.inputColumnWidths[ i ] = tableView.columnWidth( i )
            }
        }
    }

    function getOutputColumnWidth( column ) {
        return roundToDevicePixels( settings.outputColumnWidths[ column ] )
    }

    function storeOutputColumnWidths( tableView ) {
        for ( let i = 0;  i < tableView.columns; ++i ) {
            if ( tableView.columnWidth( i ) > 0 ) {
                settings.outputColumnWidths[ i ] = tableView.columnWidth( i )
            }
        }
    }

    function getResultsColumnWidth( column ) {
        return roundToDevicePixels( settings.resultsColumnWidths[ column ] )
    }

    function storeResultsColumnWidths( tableView ) {
        for ( let i = 0;  i < tableView.columns; ++i ) {
            if ( tableView.columnWidth( i ) > 0 ) {
                settings.resultsColumnWidths[ i ] = tableView.columnWidth( i )
            }
        }
    }

    function getBudgetColumnWidth( column ) {
        return roundToDevicePixels( settings.budgetColumnWidths[ column ] )
    }

    function storeBudgetColumnWidths( tableView ) {
        for ( let i = 0;  i < tableView.columns; ++i ) {
            if ( tableView.columnWidth( i ) > 0 ) {
                settings.budgetColumnWidths[ i ] = tableView.columnWidth( i )
            }
        }
    }

    function openInputParam( edit ) {
        inputParamWindow.open( edit )
    }

    function openOutputParam( edit ) {
        outputParamWindow.open( edit )
    }

    function deleteInputParam() {
        // A locked parameter can't be deleted
        if ( !Properties.inputLocked ) {
            deleteInputParamDialog.show()
        }
    }

    function deleteOutputParam() {
        // A locked parameter can't be deleted
        if ( !Properties.outputLocked ) {
            deleteOutputParamDialog.show()
        }
    }

    function openCorrelations() {
        correlationsWindow.show()
    }

    function openCSV() {
        csvDialog.open()
    }

    function openSettings() {
        settingsWindow.show()
    }

    function closeWindow() {
        window.close()
    }

    function clearProject() {
        clearDialog.show()
    }

    function openAbout() {
        aboutWindow.show()
    }

    function openUndoHistory() {
        undoHistoryWindow.show()
    }

    function undo() {
        calculation.undo()
    }

    function redo() {
        calculation.redo()
    }

    width: Properties.defaultMainWindowWidth
    height: Properties.defaultMainWindowHeight
    topPadding: 0
    minimumWidth: Properties.minWidthParam +
                  Properties.spacingM +
                  Properties.minWidthMonteCarlo +
                  splitViewMain.anchors.margins * 2
    minimumHeight: Properties.minHeightParam +
                   Properties.spacingM +
                   Properties.minHeightResults +
                   splitViewMain.anchors.margins * 2
    visible: true
    title: Properties.macOS ? "" : Properties.windowTitle
    flags: Properties.windowFlags
    color: Properties.colorBase
    font.family: Fonts.inter.font.family
    font.pixelSize: Properties.fontSizeBody
    Material.theme: Properties.lightTheme ? Material.Light : Material.Dark
    onClosing: ( close ) => {
        // Before closing the main window:

        // Stop all running and queued Monte Carlo simulations
        if ( Properties.monteCarloRunning ) {
            calculation.stopAllMonteCarlo()
        }

        // Open 'discard unsaved changes?' dialog if needed
        if ( Properties.unsavedChanges && !discardUnsavedChanges.discardChanges ) {
            close.accepted = false
            discardUnsavedChanges.mode = DiscardUnsavedChanges.Close
            discardUnsavedChanges.show()
        }
    }
    Component.onCompleted: {
        // Create native framesless window on Windows
        captionHelper.attachTo( window )
        captionHelper.captionHeight = window.titleBarHeight
    }
    onActiveChanged: {
        if ( window.active ) {
            // Also notices changes the file system didn't report (e.g. on
            // network drives). A postponed dialog is shown by
            // projectFileMonitor.
            calculation.checkProjectFile()
        }
    }

    ProjectFileMonitor {
        id: projectFileMonitor

        dialog: projectFileChanged
        windowActive: window.active
        monteCarloRunning: Properties.monteCarloRunning
        otherWindowOpen: window.otherWindowOpen
        outOfSync: calculation.projectFileOutOfSync
        projectFilePath: Properties.projectFilePath
    }

    Connections {
        // Project file changes outside of Sigma
        target: calculation

        function onProjectFileModified() {
            projectFileMonitor.request( ProjectFileChanged.Changed )
        }
        function onProjectFileRemoved() {
            projectFileMonitor.request( ProjectFileChanged.Removed )
        }
        function onProjectFilePathChanged() {
            projectFileMonitor.reset()
        }
        function onProjectLoaded() {
            projectFileMonitor.reset()
        }
    }

    Settings {
        // Store persistent settings
        id: settings

        // Main window position and dimensions:
        property alias x: window.x
        property alias y: window.y
        property alias width: window.width
        property alias height: window.height

        // Selected files:
        property alias projectFile: fileDialog.selectedFile
        property alias csvSelectedFile: csvDialog.selectedFile

        // SplitView states:
        property var svMain
        property var svVertical
        property var svParam

        // Table column widths:
        property list<real> inputColumnWidths: calculation.getInputColumnWidths()
        property list<real> outputColumnWidths:
            calculation.getOutputColumnWidths()
        property list<real> resultsColumnWidths:
            calculation.getResultsColumnWidths()
        property list<real> budgetColumnWidths:
            calculation.getBudgetColumnWidths()
        property list<real> correlationColumnWidths:
            calculation.getCorrelationColumnWidths()
    }

    SigmaTitleBar {
        id: titleBar

        title: Properties.windowTitle
        titleBarHeight: window.titleBarHeight
        titleBarLeftMargin: Properties.macOS ?
                                Properties.titleBarTextLeftMargin :
                                (
                                    icon.anchors.leftMargin +
                                    icon.width +
                                    menuBar.anchors.leftMargin +
                                    menuBar.implicitWidth +
                                    Properties.spacingM
                                )
        titleAlignment: Text.AlignHCenter
        color: window.color

        Component.onCompleted: {
            registerItem( menuBar )
        }

        Image {
            id: icon

            anchors {
                left: parent.left
                leftMargin: ( parent.height - height ) / 2
                verticalCenter: parent.verticalCenter
            }

            visible: Properties.windows
            source: Properties.appIcon
            width: visible ? Properties.titleBarIconWidth : 0
            height: width
            fillMode: Image.PreserveAspectFit
            mipmap: true
            antialiasing: true
        }

        SigmaMenuBar {
            id: menuBar

            anchors {
                left: icon.right
                leftMargin: Properties.spacingXS
            }

            property bool fullScreen:
                window.visibility === Window.FullScreen
            property bool minimized: window.visibility === Window.Minimized
            property bool maximized: window.visibility === Window.Maximized
            property bool windowed: window.visibility === Window.Windowed

            SigmaMenu {
                title: Application.name
                implicitWidth: 220

                SigmaMenuBarMenuItem {
                    objectName: "settingsMenuItem"
                    // Moved to Application Menu on Mac by the OS
                    text: "Settings…"
                    // StandardKey.Preferences gives Cmd+, on macOS, but on
                    // Windows it's the (rare) dedicated Settings key
                    shortcut: Qt.platform.os === "osx" ? StandardKey.Preferences
                                                       : "Ctrl+,"
                    enabled: !Properties.windowOpen
                    onTriggered: { openSettings() }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "aboutMenuItem"
                    // Moved to Application Menu on Mac by the OS
                    text: "About " + Application.name
                    enabled: !Properties.windowOpen
                    onTriggered: { openAbout() }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "exitMenuItem"
                    // Moved to Application Menu on Mac by the OS
                    text: Properties.macOS ? "Quit" : "Exit"
                    shortcut: StandardKey.Close
                    enabled: !Properties.windowOpen
                    onTriggered: { closeWindow() }
                }
            }

            SigmaMenu {
                title: "Project"
                implicitWidth: 320

                SigmaMenuBarMenuItem {
                    objectName: "newMenuItem"
                    text: "New…"
                    shortcut: StandardKey.New
                    enabled: MenuState.canOpen( Properties.monteCarloRunning,
                                                Properties.windowOpen )
                    onTriggered: { newProject() }
                }

                SigmaMenuBarMenuItem {
                    objectName: "openMenuItem"
                    text: "Open…"
                    shortcut: StandardKey.Open
                    enabled: MenuState.canOpen( Properties.monteCarloRunning,
                                                Properties.windowOpen )
                    onTriggered: { openProject() }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "saveMenuItem"
                    text: "Save"
                    shortcut: StandardKey.Save
                    enabled: MenuState.canSave(
                                 Properties.monteCarloRunning,
                                 Properties.unsavedChanges,
                                 Properties.windowOpen
                             )
                    onTriggered: {
                        Properties.filePathNotEmpty ? saveProject() :
                                                      saveProjectAs()
                    }
                }

                SigmaMenuBarMenuItem {
                    objectName: "saveAsMenuItem"
                    text: "Save As…"
                    shortcut: StandardKey.SaveAs
                    enabled: MenuState.canOpen( Properties.monteCarloRunning,
                                                Properties.windowOpen )
                    onTriggered: { saveProjectAs() }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "autoSaveMenuItem"
                    text: "Auto Save"
                    checkable: true
                    checked: Properties.autoSaveProject
                    // Saves the project when switched on
                    enabled: !Properties.windowOpen
                    onTriggered: {
                        appSettings.setAutoSaveProject( this.checked )
                        // When Auto Save is switched on, save any unsaved changes
                        if ( this.checked && Properties.unsavedChanges ) {
                            calculation.saveProject()
                        }
                    }
                }

                SigmaMenuBarMenuItem {
                    objectName: "restoreLastProjectMenuItem"
                    text: "Restore last project on startup"
                    checkable: true
                    checked: Properties.restoreLastProject
                    onTriggered: { appSettings.setRestoreLastProject( this.checked ) }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "clearMenuItem"
                    text: "Clear…"
                    shortcut: "Ctrl+Delete"
                    onTriggered: { clearProject() }
                    enabled: MenuState.canOpen( Properties.monteCarloRunning,
                                                Properties.windowOpen )
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "exportCSVMenuItem"
                    text: "Export results to CSV file…"
                    shortcut: "Ctrl+E"
                    onTriggered: { openCSV() }
                    enabled: MenuState.canOpen( Properties.monteCarloRunning,
                                                Properties.windowOpen )
                }
            }

            SigmaMenu {
                title: "Edit"
                implicitWidth: 250

                SigmaMenuBarMenuItem {
                    objectName: "undoMenuItem"
                    text: Properties.buttonTextUndo
                    shortcut: StandardKey.Undo
                    enabled: Properties.canUndo
                    onTriggered: { undo() }
                }

                SigmaMenuBarMenuItem {
                    objectName: "redoMenuItem"
                    text: Properties.buttonTextRedo
                    shortcut: StandardKey.Redo
                    enabled: Properties.canRedo
                    onTriggered: { redo() }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "undoHistoryMenuItem"
                    text: "Undo history…"
                    shortcut: "Ctrl+Shift+H"
                    enabled: MenuState.canOpen( Properties.monteCarloRunning,
                                                Properties.windowOpen )
                    onTriggered: { openUndoHistory() }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "clearProjectMenuItem"
                    text: "Clear project…"
                    shortcut: "Ctrl+Delete"
                    onTriggered: { clearProject() }
                    enabled: MenuState.canOpen( Properties.monteCarloRunning,
                                                Properties.windowOpen )
                }
            }

            SigmaMenu {
                title: "Input parameters"
                implicitWidth: 270

                SigmaMenuBarMenuItem {
                    objectName: "addInputMenuItem"
                    text: "Add new…"
                    shortcut: "Ctrl+Shift+I"
                    enabled: !Properties.windowOpen
                    onTriggered: { openInputParam( false ) }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "editInputMenuItem"
                    text: "Edit" +
                          (
                               Properties.inputParamAvailable ?
                                  ( " " + Properties.inputName ) :
                                   ""
                          )
                          + "…"
                    enabled: MenuState.canEditParameter(
                                 Properties.inputLocked,
                                 Properties.inputParamAvailable,
                                 Properties.windowOpen
                             )
                    onTriggered:  { openInputParam( true ) }
                }

                SigmaMenuBarMenuItem {
                    objectName: "duplicateInputMenuItem"
                    text: "Duplicate" +
                          (
                              Properties.inputParamAvailable ?
                                  ( " " + Properties.inputName ) :
                                  ""
                          )
                    enabled: Properties.inputParamAvailable &&
                             !Properties.windowOpen
                    onTriggered: { calculation.duplicateInputParameter() }
                }

                SigmaMenuBarMenuItem {
                    objectName: "deleteInputMenuItem"
                    text: "Delete" +
                          (
                              Properties.inputParamAvailable ?
                                  ( " " + Properties.inputName ) :
                                  ""
                          ) +
                          "…"
                    enabled: MenuState.canEditParameter(
                                 Properties.inputLocked,
                                 Properties.inputParamAvailable,
                                 Properties.windowOpen
                             )
                    onTriggered: { deleteInputParam() }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "correlationsMenuItem"
                    text: "Correlations…"
                    shortcut: "Ctrl+Shift+C"
                    enabled: !Properties.windowOpen
                    onTriggered: { openCorrelations() }
                }
            }

            SigmaMenu {
                title: "Output parameters"
                implicitWidth: 270

                SigmaMenuBarMenuItem {
                    objectName: "addOutputMenuItem"
                    text: "Add new…"
                    shortcut: "Ctrl+Shift+O"
                    enabled: !Properties.windowOpen
                    onTriggered: { openOutputParam( false ) }
                }

                ContextMenuRule {}

                SigmaMenuBarMenuItem {
                    objectName: "editOutputMenuItem"
                    text: "Edit" +
                          (
                              Properties.outputParamAvailable ?
                                  ( " " + Properties.outputName ) :
                                  ""
                          ) +
                          "…"
                    enabled: MenuState.canEditParameter(
                                 Properties.outputLocked,
                                 Properties.outputParamAvailable,
                                 Properties.windowOpen
                             )
                    onTriggered: { openOutputParam( true ) }
                }

                SigmaMenuBarMenuItem {
                    objectName: "duplicateOutputMenuItem"
                    text: "Duplicate" +
                          (
                              Properties.outputParamAvailable ?
                                  ( " " + Properties.outputName ) :
                                  ""
                          )
                    enabled: Properties.outputParamAvailable &&
                             !Properties.windowOpen
                    onTriggered: { calculation.duplicateOutputParameter() }
                }

                SigmaMenuBarMenuItem {
                    objectName: "deleteOutputMenuItem"
                    text: "Delete" +
                          (
                              Properties.outputParamAvailable ?
                                  ( " " + Properties.outputName ) :
                                  ""
                          )
                          + "…"
                    enabled: MenuState.canEditParameter(
                                 Properties.outputLocked,
                                 Properties.outputParamAvailable,
                                 Properties.windowOpen
                             )
                    onTriggered: { deleteOutputParam() }
                }
            }

            SigmaMenu {
                title: "Monte Carlo simulation"
                implicitWidth: 345

                SigmaMenuBarMenuItem {
                    objectName: "startMenuItem"
                    text: Properties.menuTextStart
                    shortcut: "Ctrl+R"
                    enabled: MenuState.canStartMonteCarlo(
                        calculation.outputValid,
                        Properties.outputLocked,
                        Properties.windowOpen
                    )
                    onTriggered: calculation.runMonteCarlo()
                }

                SigmaMenuBarMenuItem {
                    objectName: "startExportMenuItem"
                    text: Properties.menuTextStartExport
                    enabled: MenuState.canStartMonteCarlo(
                        calculation.outputValid,
                        Properties.outputLocked,
                        Properties.windowOpen
                    )
                    onTriggered: samplesDialog.open()
                }

                SigmaMenuBarMenuItem {
                    objectName: "startAllMenuItem"
                    text: "Start all"
                    shortcut: "Ctrl+Shift+R"
                    enabled: MenuState.canStartAllMonteCarlo(
                        Properties.canStartAllMonteCarlo,
                        Properties.windowOpen
                    )
                    onTriggered: calculation.startAllMonteCarlo()
                }

                SigmaMenuBarMenuItem {
                    objectName: "stopMenuItem"
                    text: Properties.menuTextStop
                    shortcut: "Ctrl+T"
                    enabled: MenuState.canStopMonteCarlo(
                        calculation.outputValid,
                        Properties.outputLocked,
                        Properties.windowOpen
                    )
                    onTriggered: calculation.stopMonteCarlo()
                }

                SigmaMenuBarMenuItem {
                    objectName: "stopAllMenuItem"
                    text: "Stop all"
                    shortcut: "Ctrl+Shift+T"
                    enabled: MenuState.canStopAllMonteCarlo(
                        Properties.monteCarloRunning,
                        Properties.windowOpen
                    )
                    onTriggered: calculation.stopAllMonteCarlo()
                }
            }

            SigmaMenu {
                title: "Window"
                implicitWidth: 220

                SigmaMenuBarMenuItem {
                    text: "Minimize"
                    shortcut: "Ctrl+M"
                    enabled: !menuBar.minimized
                    onTriggered: { window.showMinimized() }
                }

                SigmaMenuBarMenuItem {
                    text: Properties.macOS ?
                                "Zoom" :
                                ( menuBar.maximized ? "Restore" : "Maximize" )
                    enabled: !menuBar.fullScreen
                    onTriggered: { captionHelper.toggleMaximize( window ) }
                }


                SigmaMenuBarMenuItem {
                    text: "Full Screen"
                    checkable: true
                    checked: menuBar.fullScreen
                    shortcut: StandardKey.FullScreen
                    onTriggered: { captionHelper.toggleFullScreen( window ) }
                }
            }
        }
    }

    SigmaSplitView {
        id: splitViewMain
        // Horizontal splitview with parameters and results on the left side and
        // Monte Carlo on the right side

        anchors {
            left: parent.left
            right: parent.right
            top: titleBar.bottom
            bottom: parent.bottom
            margins: Properties.spacingM
            topMargin: ( titleBar.height === 0 ) ? Properties.spacingM : 0
        }

        orientation: Qt.Horizontal
        Component.onCompleted: restoreState( settings.svMain )
        Component.onDestruction: settings.svMain = saveState()

        SigmaSplitView {
            id: splitViewVertical
            // Vertical split view with input/output parameters on the top and
            // results on the bottom

            orientation: Qt.Vertical
            SplitView.minimumWidth: Properties.minWidthParam
            SplitView.preferredWidth: Properties.preferredWidthParam
            Component.onCompleted: restoreState( settings.svVertical )
            Component.onDestruction: settings.svVertical = saveState()

            SigmaSplitView {
                id: splitViewParam
                // Horizontal split view with input parameters on the left and
                // output parameters on the right

                orientation: Qt.Horizontal
                SplitView.minimumHeight: Properties.minHeightParam
                SplitView.preferredHeight: Properties.preferredHeightParam
                Component.onCompleted: restoreState( settings.svParam )
                Component.onDestruction: settings.svParam = saveState()

                Item {
                    // Input parameters panel

                    SplitView.minimumWidth: Properties.minWidthInputParam
                    SplitView.preferredWidth:
                        Properties.preferredWidthInputParam

                    Card {
                        id: inputParamCard
                        objectName: "inputParamCard"

                        title: "Input parameters"
                        ContextMenu.menu: TableContextMenu {
                            label: "input parameter"
                            extra: "Correlations…"
                            addNewOnly: true
                            onOpenRequested: ( edit ) => openInputParam( edit )
                            onExtraRequested: { openCorrelations() }
                        }

                        Item {
                            id: inputParamButtons

                            anchors {
                                top: parent.top
                                right: parent.right
                                // Compensate for 'activefocus border' on button
                                topMargin: -2 * Properties.borderWidth
                                rightMargin: -2 * Properties.borderWidth
                            }

                            SecondaryButton {
                                id: addInputParamButton
                                objectName: "addInputParamButton"

                                text: Properties.buttonTextNew
                                backgroundColor: Properties.colorRaised
                                toolTipText: Properties.tipNewInputParameter
                                anchors {
                                    right: correlationsButton.left
                                    rightMargin: Properties.spacingButtons
                                }
                                onClicked: { openInputParam( false ) }
                                KeyNavigation.backtab: runMonteCarloButton
                                KeyNavigation.tab: correlationsButton
                                KeyNavigation.up: inputTable
                                KeyNavigation.down: inputTable
                                Component.onCompleted: forceActiveFocus()
                            }

                            SecondaryButton {
                                id: correlationsButton
                                objectName: "correlationsButton"

                                text: "Correlations"
                                backgroundColor: Properties.colorRaised
                                toolTipText: Properties.tipShowCorrelations
                                anchors {
                                    right: parent.right
                                }
                                onClicked: { openCorrelations() }
                                KeyNavigation.backtab: addInputParamButton
                                KeyNavigation.tab: addOutputParamButton
                                KeyNavigation.up: inputTable
                                KeyNavigation.down: inputTable
                            }
                        }

                        Table {
                            id: inputTable
                            objectName: "inputTable"

                            anchors {
                                top: inputParamCard.header.bottom
                            }
                            model: calculation.inputItemModel()
                            selectionModel: calculation.inputSelectionModel()
                            headerDelegate: HeaderDelegate {
                                // The first column shows the lock symbol
                                useLocked: column === 0
                                columnWidthProvider: window.getInputColumnWidth
                            }
                            delegate: DefaultTableDelegate {
                                // The first column shows the lock symbol
                                useLocked: column === 0
                                columnWidthProvider: window.getInputColumnWidth
                                TableView.editDelegate: Component {
                                    Item {
                                        Component.onCompleted:
                                            inputTable.tableView.requestEdit()
                                    }
                                }
                            }
                            label: "input parameter"
                            locked: Properties.inputLocked
                            extra: "Correlations…"
                            canDuplicate: true
                            onDuplicateRequested: {
                                calculation.duplicateInputParameter()
                            }
                            onDeleteRequested: { deleteInputParam() }
                            onOpenRequested: ( edit ) => openInputParam( edit )
                            onExtraRequested: { openCorrelations() }
                            upKeyFocusTarget: addInputParamButton
                            rightKeyFocusTarget: outputTable
                            // A disabled button can't get the focus
                            leftKeyFocusTarget: runMonteCarloButton.enabled ?
                                                    runMonteCarloButton :
                                                    addOutputParamButton
                            Component.onDestruction:
                                storeInputColumnWidths( tableView )
                        }
                    }
                }

                Item {
                    // Output parameters panel

                    SplitView.minimumWidth: Properties.minWidthOutputParam
                    SplitView.fillWidth: true

                    Card {
                        id: outputParamCard
                        objectName: "outputParamCard"

                        title: Properties.titleOutputParameters
                        ContextMenu.menu: TableContextMenu {
                            label: "output parameter"
                            addNewOnly: true
                            onOpenRequested: ( edit ) => openOutputParam( edit )
                        }

                        Item {
                            id: outputParamButtons

                            anchors {
                                top: parent.top
                                right: parent.right
                                // Compensate for 'activefocus border' on button
                                topMargin: -2 * Properties.borderWidth
                                rightMargin: -2 * Properties.borderWidth
                            }

                            SecondaryButton {
                                id: addOutputParamButton
                                objectName: "addOutputParamButton"

                                text: Properties.buttonTextNew
                                backgroundColor: Properties.colorRaised
                                toolTipText: Properties.tipNewOutputParameter
                                anchors {
                                    right: parent.right
                                }
                                onClicked: openOutputParam( false )
                                KeyNavigation.backtab: correlationsButton
                                KeyNavigation.tab: runMonteCarloButton
                                KeyNavigation.up: outputTable
                                KeyNavigation.down: outputTable
                            }
                        }

                        Table {
                            id: outputTable
                            objectName: "outputTable"

                            anchors {
                                top: outputParamCard.header.bottom
                            }
                            model: calculation.outputItemModel()
                            selectionModel: calculation.outputSelectionModel()
                            headerDelegate: HeaderDelegate {
                                // The first column header delegate shows the
                                // (in)valid icon
                                useStatus: column === 0

                                columnWidthProvider: window.getOutputColumnWidth
                            }
                            delegate: DefaultTableDelegate {
                                // The first column table delegate shows the
                                // (in)valid icon or the lock symbol
                                useStatus: column === 0
                                columnWidthProvider: window.getOutputColumnWidth
                                TableView.editDelegate: Component {
                                    Item {
                                        Component.onCompleted:
                                            outputTable.tableView.requestEdit()
                                    }
                                }
                            }
                            label: "output parameter"
                            locked: Properties.outputLocked
                            monteCarloItems: true
                            canDuplicate: true
                            onDuplicateRequested: {
                                calculation.duplicateOutputParameter()
                            }
                            onDeleteRequested: { deleteOutputParam() }
                            onOpenRequested: ( edit ) => openOutputParam( edit )
                            upKeyFocusTarget: addOutputParamButton
                            // A disabled button can't get the focus
                            rightKeyFocusTarget: runMonteCarloButton.enabled ?
                                                     runMonteCarloButton :
                                                     addInputParamButton
                            leftKeyFocusTarget: inputTable
                            Component.onDestruction:
                                storeOutputColumnWidths( tableView )
                        }
                    }
                }
            }

            Item {
                // Results panel: combined uncertainty results and uncertainty
                // components

                SplitView.minimumHeight: Properties.minHeightResults
                SplitView.fillHeight: true

                Card {
                    id: resultsCard
                    objectName: "resultsCard"

                    title: Properties.titleCombinedUncertainty
                    ContextMenu.menu: TableContextMenu {
                        extra: "Export results to CSV file…"
                        extraEnabled: !Properties.monteCarloRunning
                        onExtraRequested: { openCSV() }
                    }

                    Table {
                        id: resultsTable
                        objectName: "resultsTable"

                        anchors {
                            top: resultsCard.header.bottom
                            left: parent.left
                            right: parent.right
                            bottom: undefined
                        }
                        height: (
                                    Properties.rowHeight +
                                    Properties.borderWidth
                                ) * 2
                        model: calculation.resultsItemModel()
                        delegate: DefaultTableDelegate {
                            enableHover: false
                            columnWidthProvider: window.getResultsColumnWidth
                        }
                        headerDelegate: HeaderDelegate {
                            columnWidthProvider: window.getResultsColumnWidth
                        }
                        extra: "Export results to CSV file…"
                        extraEnabled: !Properties.monteCarloRunning
                        onExtraRequested: { openCSV() }
                        Component.onDestruction:
                            storeResultsColumnWidths( tableView )
                    }

                    Heading {
                        id: budgetHeader

                        text: Properties.titleUncertaintyComponents
                        anchors {
                            top: resultsTable.bottom
                            topMargin:
                                Properties.spacingM + Properties.spacingXS
                            left: parent.left
                            right: parent.right
                        }
                    }

                    Table {
                        id: budgetTable
                        objectName: "budgetTable"

                        anchors {
                            top: budgetHeader.bottom
                            topMargin: Properties.spacingM
                            left: parent.left
                            right: parent.right
                        }
                        model: calculation.budgetItemModel()
                        delegate: DefaultTableDelegate {
                            // The last column table delegate shows the color
                            // scale of the total contribution
                            useScale:
                                column === budgetTable.tableView.columns - 1
                            enableHover: false
                            columnWidthProvider: window.getBudgetColumnWidth
                        }
                        headerDelegate: HeaderDelegate {
                            columnWidthProvider: window.getBudgetColumnWidth

                        }
                        extra: "Export results to CSV file…"
                        extraEnabled: !Properties.monteCarloRunning
                        onExtraRequested: { openCSV() }
                        Component.onDestruction:
                            storeBudgetColumnWidths( tableView )
                    }
                }
            }
        }

        Item {
            // Monte Carlo panel

            SplitView.minimumWidth: Properties.minWidthMonteCarlo
            SplitView.fillWidth: true

            Card {
                id: monteCarloCard
                objectName: "monteCarloCard"

                title: Properties.titleMonteCarlo
                ContextMenu.menu: MonteCarloContextMenu {
                    onExtraRequested: { openCSV() }
                }

                Item {
                    id: monteCarloButton

                    anchors {
                        top: parent.top
                        right: parent.right
                        // Compensate for 'active focus border' on button
                        topMargin: -2 * Properties.borderWidth
                        rightMargin: -2 * Properties.borderWidth
                    }

                    SecondaryButton {
                        id: runMonteCarloButton
                        objectName: "runMonteCarloButton"

                        // Disabled, and not only while a window is open
                        readonly property bool unavailable:
                            !calculation.outputValid && !Properties.windowOpen

                        function leaveWhenUnavailable() {
                            // Move the focus to the next button: a disabled
                            // button loses it. Also while another window has
                            // the focus (e.g. undo in the undo history window):
                            // activeFocusItem is null then.
                            if (
                                unavailable &&
                                focus &&
                                monteCarloCard.focus &&
                                (
                                    monteCarloCard.activeFocus ||
                                    window.activeFocusItem === null
                                )
                            ) {
                                addInputParamButton.forceActiveFocus()
                            }
                        }

                        anchors {
                            right: parent.right
                        }
                        width: 62
                        text: !Properties.outputLocked ?
                                  Properties.buttonTextStart :
                                  Properties.buttonTextStop
                        backgroundColor: Properties.colorRaised
                        toolTipText:
                            !Properties.outputLocked ?
                                Properties.tipStartMonteCarlo :
                                Properties.tipStopMonteCarlo
                        toolTipTextDisabled: Properties.tipSelectValidOutput
                        // Start or stop (canStartMonteCarlo() or
                        // canStopMonteCarlo())
                        enabled: calculation.outputValid &&
                                 !Properties.windowOpen
                        onClicked: !Properties.outputLocked ?
                                       calculation.runMonteCarlo() :
                                       calculation.stopMonteCarlo()
                        // Later: the output can be invalid during a change
                        onUnavailableChanged:
                            Qt.callLater( leaveWhenUnavailable )
                        KeyNavigation.backtab: addOutputParamButton
                        KeyNavigation.tab: addInputParamButton
                    }
                }

                ScrollView {
                    // ScrollView containing the Monte Carlo results table and
                    // the histogram

                    anchors {
                        top: monteCarloCard.header.bottom
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                    }
                    clip: false
                    ScrollBar.vertical: SigmaScrollBar {
                        anchors {
                            top: parent.top
                            bottom: parent.bottom
                            left: parent.right
                            leftMargin:
                                ( Properties.spacingM - indicatorWidth ) / 2
                        }
                    }
                    ScrollBar.horizontal: SigmaScrollBar {
                        anchors {
                            top: parent.bottom
                            topMargin:
                                ( Properties.spacingM - indicatorWidth ) / 2
                            left: parent.left
                            right: parent.right
                        }
                    }

                    Flickable {
                        // Reserve space for the histogram/busyindicator?
                        property bool extended: calculation.histogramValid ||
                                                monteCarloBusyIndicator.running

                        contentHeight: monteCarloResultsTable.height + (
                                       extended ? (
                                           Properties.spacingL +
                                           histogramHeading.height +
                                           Properties.spacingM +
                                           histogram.height +
                                           Properties.spacingM
                                        ) : 0 )
                        contentWidth: width
                        clip: true
                        boundsMovement: Flickable.StopAtBounds

                        MonteCarloResultsTable {
                            id: monteCarloResultsTable

                            onExtraRequested: { openCSV() }
                        }

                        Heading {
                            id: histogramHeading

                            visible: calculation.histogramValid
                            text: Properties.titleEstimatedDistribution
                            anchors {
                                top: monteCarloResultsTable.bottom
                                topMargin: Properties.spacingL
                                left: parent.left
                                right: parent.right
                            }
                        }

                        GraphsView {
                            id: histogram
                            objectName: "histogram"

                            anchors {
                                top: histogramHeading.bottom
                                topMargin: Properties.spacingM
                                left: parent.left
}
                            visible: !monteCarloBusyIndicator.running &&
                                     calculation.histogramValid
                            width: parent.width
                            height: width * 0.8
                            // The labels of the y-axis make room for the
                            // first label of the x-axis. Room for half of the
                            // last label (the Flickable clips it), e.g.
                            // '-1.23e+07'.
                            marginLeft: 0
                            marginRight: Properties.spacingXL
                            marginTop: Properties.spacingXS
                            marginBottom: 0

                            axisX: ValueAxis {
                                id: histogramAxisX

                                property string title:
                                    Properties.outputName +
                                    " [" + Properties.outputUnit + "]"
                                titleText: Properties.outputParamAvailable ?
                                               title :
                                               ""
                                titleColor: Properties.colorTextWeak
                                min: calculation.histogramXMin
                                max: calculation.histogramXMax
                                // A tick in the middle and at the ends (for
                                // an even number of intervals). Slightly
                                // shorter, so rounding doesn't put the outer
                                // ticks past the ends.
                                tickInterval: (max - min) /
                                    Properties.graphTickIntervals *
                                    ( 1 - 1e-12 )
                                tickAnchor: (min + max) / 2
                                gridVisible: false
                                subGridVisible: false
                                labelFormat: "%.3g"
                                labelDelegate: GraphTickLabel {
                                    tickInterval: histogramAxisX.tickInterval
                                }
                                titleFont.family: window.font.family
                                titleFont.pixelSize: window.font.pixelSize
                            }

                            axisY: ValueAxis {
                                min: 0
                                max: calculation.histogramYMax
                                tickInterval: (max - min) / 5
                                gridVisible: false
                                subGridVisible: false
                                labelFormat: "%.3f"
                            }

                            BarSeries {
                                id: mySeries

                                // The 'active' property is used to show the
                                // animation on startup
                                property bool active: false

                                barWidth: 1
                                valuesMultiplier:
                                    histogram.visible && active ? 1 : 0
                                barDelegate: Item {
                                    property int barIndex
                                    property int l:
                                        calculation.histogramLowerIndex
                                    property int h:
                                        calculation.histogramHigherIndex
                                    property bool outside:
                                        barIndex < l || barIndex >= h
                                    Rectangle {
                                        color:
                                            outside ?
                                                Properties.colorStrokeStrong :
                                                Properties.colorBrand
                                        anchors {
                                            fill: parent
                                            bottomMargin: 1
                                        }
                                        antialiasing: true
                                    }
                                }

                                BarSet {
                                    id: histoValues

                                    values: calculation.histogramValues
                                }

                                Behavior on valuesMultiplier {
                                    NumberAnimation {
                                        duration: Properties.animationDuration
                                        easing.type: Easing.InOutQuad
                                    }
                                }

                                Component.onCompleted: active = true
                            }

                            theme: GraphsTheme {
                                    theme: GraphsTheme.Theme.UserDefined
                                    colorStyle: GraphsTheme.ColorStyle.Uniform
                                    backgroundVisible: false
                                    plotAreaBackgroundVisible: false

                                    axisX.labelTextColor:
                                        Properties.colorTextWeak
                                    axisX.mainColor:
                                        Properties.colorStrokeStrong
                                    axisX.mainWidth: Properties.borderWidth
                                    axisX.subColor: Properties.colorStrokeStrong
                                    axisXLabelFont.family: window.font.family
                                    axisXLabelFont.pixelSize:
                                        Properties.fontSizeHistogram

                                    // Set axisY properties equal to axisX
                                    axisY.labelTextColor: axisX.labelTextColor
                                    axisY.mainColor: axisX.mainColor
                                    axisY.mainWidth: axisX.mainWidth
                                    axisY.subColor: axisX.subColor
                                    axisYLabelFont.family: axisXLabelFont.family
                                    axisYLabelFont.pixelSize:
                                        axisXLabelFont.pixelSize
                                 }
                        }

                        SigmaBusyIndicator {
                            id: monteCarloBusyIndicator
                            objectName: "monteCarloBusyIndicator"

                            anchors.centerIn: histogram
                            anchors.verticalCenterOffset: -Properties.spacingXL
                            // Not while the simulation is queued
                            running: Properties.outputLocked &&
                                     !Properties.outputQueued
                            visible: monteCarloBusyIndicator.running
                        }

                        ProgressBar {
                            id: monteCarloProgressBar
                            objectName: "monteCarloProgressBar"

                            anchors {
                                left: parent.left
                                right: parent.right
                                top: histogram.bottom
                                topMargin: -Properties.spacingXL
                                margins: Properties.spacingL
                            }
                            height: Properties.progressBarHeight
                            value: calculation.monteCarloConvergenceFactor
                            visible: monteCarloBusyIndicator.running

                            background: Rectangle {
                                color: Properties.colorStrokeWeak
                                radius: height / 2
                            }

                            contentItem:  Rectangle {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    rightMargin: parent.width *
                                                 (1 - parent.visualPosition )
                                    top: parent.top
                                    bottom: parent.bottom
                                }
                                height: parent.height
                                color: Properties.colorBrand
                                radius: height / 2
                            }
                        }
                    }
                }
            }
        }
    }

    // Instantiate the various dialogs
    InputParamWindow {
        id: inputParamWindow
        objectName: "inputParamWindow"

        tableView: inputTable.tableView
    }

    OutputParamWindow {
        id: outputParamWindow
        objectName: "outputParamWindow"

        tableView: outputTable.tableView
    }

    CorrelationsWindow {
        id: correlationsWindow
        objectName: "correlationsWindow"

        tableView: inputTable.tableView
    }

    DeleteInputParameterDialog {
        id: deleteInputParamDialog
        objectName: "deleteInputParamDialog"

        transientParent: window
    }

    DeleteOutputParameterDialog {
        id: deleteOutputParamDialog
        objectName: "deleteOutputParamDialog"

        transientParent: window
    }

    SettingsWindow {
        id: settingsWindow
        objectName: "settingsWindow"
    }

    AboutWindow {
        id: aboutWindow
        objectName: "aboutWindow"
    }

    UndoHistoryWindow {
        id: undoHistoryWindow
        objectName: "undoHistoryWindow"
    }

    ProjectDialog {
        id: fileDialog
        objectName: "fileDialog"
    }

    ClearDialog {
        id: clearDialog
        objectName: "clearDialog"

        transientParent: window
    }

    DiscardUnsavedChanges {
        id: discardUnsavedChanges
        objectName: "discardUnsavedChanges"

        transientParent: window
    }

    ProjectFailed {
        id: projectFailed
        objectName: "projectFailed"

        transientParent: window
    }

    CSVDialog {
        id: csvDialog
        objectName: "csvDialog"
    }

    SamplesDialog {
        id: samplesDialog
        objectName: "samplesDialog"

        parentWindow: window
        otherWindowOpen: window.lockingWindowOpen ||
                         correlationsWindow.windowOpen ||
                         undoHistoryWindow.visible ||
                         projectFileChanged.visible
    }

    ProjectFileChanged {
        id: projectFileChanged
        objectName: "projectFileChanged"

        transientParent: window
    }
}
