// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtCore
import QtTest
import Sigma

// Qt Quick tests of the main window (Main.qml) with all its windows and
// dialogs, through the user interface (shortcuts, mouse and keyboard) with the
// real calculation and settings (stored in the settings of the tests, see
// tst_qml.cpp). One instance of Main is used by all tests: init() hides all
// windows and dialogs and starts a new project. The internal items are found
// by their objectName. The menu items without a shortcut are triggered
// through their action (the menu bar is native on macOS). The tests aim for
// masking MC/DC coverage of the decisions of Main.qml: the comment of a test
// names the decision and the conditions it covers. The functions of MenuState
// are covered by tst_menustate.qml, the windows and dialogs by their own test
// files.
//
// Not covered:
// - The branches that open the native file dialog (it can't be driven by a
//   test): openProject() and newProject() without unsaved changes,
//   saveProjectAs(), Save without a project file and the fileDialog.visible
//   term of undoRedoLockingOpen (and the file dialogs of csvDialog.windowOpen
//   and samplesDialog.windowOpen: their result dialogs are covered).
// - saveProject() when saving fails: needs a locked or unwritable project
//   file.
// - onActiveChanged in isolation: the file watcher also reports a changed
//   project file. checkProjectFile() is called directly.
// - The Window menu (minimize, maximize, full screen): depends on the
//   platform and the window manager (offscreen on Linux).
// - store*ColumnWidths(): only called when Main is destroyed.
// - The bar colors of the histogram (the 'outside' delegate property).
// - Export results to CSV file… in the context menus: it opens the native
//   file dialog (only its enabled state is checked).
//
// The context menus and tables themselves are covered by
// tst_contextmenus.qml and tst_tables.qml; here only their wiring in Main.
TestCase {
    id: testCase

    name: "Main"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

    Component {
        id: mainComponent

        Main {}
    }

    // Used to add the parameters and correlations to the models
    InputParameter {
        id: inputFixture
    }

    OutputParameter {
        id: outputFixture
    }

    Correlation {
        id: correlationFixture
    }

    // The main window used by all tests
    property var main: null

    // The settings before the tests, restored afterwards (appSettings is
    // shared by all test files)
    property var initialSettings: ({})

    // The files of the tests (overwritten by each run)
    readonly property url samplesFile:
        StandardPaths.writableLocation( StandardPaths.TempLocation ) +
        "/tst_main_samples.csv"
    readonly property url otherSamplesFile:
        StandardPaths.writableLocation( StandardPaths.TempLocation ) +
        "/tst_main_samples_other.csv"
    readonly property url projectFile:
        StandardPaths.writableLocation( StandardPaths.TempLocation ) +
        "/tst_main." + Properties.fileExtension

    // The windows and dialogs hidden by init(), the nested ones before their
    // parent window. Not the native file dialogs: they're never shown.
    readonly property var windowNames: [
        "editCorrelation",
        "deleteCorrelation",
        "inputCalculator",
        "inputParamWindow",
        "outputParamWindow",
        "correlationsWindow",
        "deleteInputParamDialog",
        "deleteOutputParamDialog",
        "settingsWindow",
        "aboutWindow",
        "undoHistoryWindow",
        "clearDialog",
        "discardUnsavedChanges",
        "projectFailed",
        "csvFailedDialog",
        "samplesResultDialog",
        "projectFileChanged"
    ]

    // ---------------------------------------------------------------- helpers

    function initTestCase() {
        testCase.initialSettings = {
            autoSaveProject: appSettings.autoSaveProject,
            monteCarloDigits: appSettings.monteCarloDigits,
            monteCarloBatchSize: appSettings.monteCarloBatchSize,
            monteCarloMaxNumOfBatches: appSettings.monteCarloMaxNumOfBatches,
            monteCarloMaxSimulations: appSettings.monteCarloMaxSimulations
        }
        appSettings.setAutoSaveProject( false )
        calculation.newProject()
        testCase.main = mainComponent.createObject( null )
        verify( testCase.main )
    }

    function init() {
        stopSimulation()
        hideAll()
        item( "discardUnsavedChanges" ).discardChanges = false
        item( "projectFileChanged" ).resetCancelled()
        appSettings.setAutoSaveProject( false )
        appSettings.setMonteCarloDigits(
            testCase.initialSettings.monteCarloDigits )
        appSettings.setMonteCarloBatchSize(
            testCase.initialSettings.monteCarloBatchSize )
        appSettings.setMonteCarloMaxNumOfBatches(
            testCase.initialSettings.monteCarloMaxNumOfBatches )
        appSettings.setMonteCarloMaxSimulations(
            testCase.initialSettings.monteCarloMaxSimulations )
        verify( calculation.newProject() )
        showMain()
        verify( !Properties.windowOpen )
        verify( !Properties.undoRedoLocked )
    }

    function cleanupTestCase() {
        stopSimulation()
        hideAll()
        testCase.main.destroy()
        wait( 0 )
        const s = testCase.initialSettings
        appSettings.setAutoSaveProject( s.autoSaveProject )
        appSettings.setMonteCarloDigits( s.monteCarloDigits )
        appSettings.setMonteCarloBatchSize( s.monteCarloBatchSize )
        appSettings.setMonteCarloMaxNumOfBatches( s.monteCarloMaxNumOfBatches )
        appSettings.setMonteCarloMaxSimulations( s.monteCarloMaxSimulations )
        // Without the project file path of the tests
        calculation.newProject()
    }

    function item( objectName ) {
        // The item with the objectName in the main window
        return helpers.item( testCase.main, objectName )
    }

    function stopSimulation() {
        if ( Properties.monteCarloRunning ) {
            calculation.stopAllMonteCarlo()
            tryVerify( () => !Properties.monteCarloRunning, 30000 )
        }
    }

    function hideAll() {
        for ( let name of testCase.windowNames ) {
            const w = item( name )
            // Repeated: samplesResultDialog can show the next export result
            while ( w.visible ) {
                w.hide()
                tryVerify( () => !w.visible, 5000, name )
                wait( 0 )
            }
        }
        const dialog = item( "projectFileChanged" )
        tryVerify( () => !dialog.closing )
    }

    function showMain() {
        if ( !testCase.main.visible ) {
            testCase.main.show()
        }
        testCase.main.requestActivate()
        tryVerify( () => testCase.main.active )
    }

    function waitShown( objectName ) {
        const w = item( objectName )
        tryVerify( () => w.visible, 5000, objectName )
        return w
    }

    function trigger( objectName ) {
        // Trigger a menu item like a click (through its action)
        const menuItem = item( objectName )
        verify( menuItem.enabled, objectName )
        menuItem.action.trigger()
    }

    function addInput( name ) {
        inputFixture.setName( name )
        inputFixture.setUnit( "m" )
        inputFixture.setNominalValue( 2 )
        inputFixture.setStdUncertainty( 0.5 )
        inputFixture.setDistribution( "normal" )
        const model = calculation.inputItemModel()
        const rows = model.rowCount()
        calculation.addInputParameter( inputFixture )
        tryVerify( () => model.rowCount() === rows + 1 )
    }

    function addOutput( name, formula ) {
        // Selected after adding it: a valid output parameter
        outputFixture.setName( name )
        outputFixture.setFormula( formula )
        outputFixture.setUnit( "m" )
        outputFixture.setConfidence( 0.95 )
        const model = calculation.outputItemModel()
        const rows = model.rowCount()
        calculation.addOutputParameter( outputFixture )
        tryVerify( () => model.rowCount() === rows + 1 )
        tryVerify( () => calculation.outputValid )
    }

    function addCorrelation( a, b, coefficient ) {
        correlationFixture.setInputParameterAByName( a )
        correlationFixture.setInputParameterBByName( b )
        correlationFixture.setCorrelation( coefficient )
        const model = calculation.correlationItemModel()
        const rows = model.rowCount()
        calculation.addCorrelation( correlationFixture )
        tryVerify( () => model.rowCount() === rows + 1 )
    }

    function setLongSimulation() {
        // Settings for a long simulation, stopped before it converges
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
    }

    function addTwoOutputs() {
        // Y1 = X1 * 2 and Y2 = X2 * 2 (selected)
        addInput( "X1" )
        addInput( "X2" )
        addOutput( "Y1", "X1 * 2" )
        addOutput( "Y2", "X2 * 2" )
    }

    function selectRow( row ) {
        // Select the input parameter (X1, X2) and output parameter (Y1, Y2)
        focusTable( item( "inputTable" ), row )
        focusTable( item( "outputTable" ), row )
        compare( Properties.inputName, "X" + ( row + 1 ) )
        compare( Properties.outputName, "Y" + ( row + 1 ) )
    }

    function selectOutput( row ) {
        // Select the output parameter (Y1, Y2) without giving the table the
        // focus: a dialog can already be open
        calculation.outputSelectionModel().setCurrentIndex(
            calculation.outputItemModel().index( row, 0 ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        compare( Properties.outputName, "Y" + ( row + 1 ) )
    }

    function inputCount() {
        return calculation.inputItemModel().rowCount()
    }

    function focusTable( table, row ) {
        // Make the row current and give the table the focus (like a user
        // clicking a cell)
        tryVerify( () => table.rows > row )
        table.selectionModel.setCurrentIndex(
            table.tableView.index( row, 0 ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        tryCompare( table.tableView, "currentRow", row )
        table.tableView.forceActiveFocus()
        tryVerify( () => table.tableView.activeFocus )
    }

    function saveProjectFile() {
        verify( calculation.saveProject( testCase.projectFile ) )
        verify( !Properties.unsavedChanges )
        compare( Properties.projectFilePath, testCase.projectFile )
    }

    function changeProjectFile() {
        // Overwrite the project file with a CSV file (it can no longer be
        // loaded): the ProjectFileChanged dialog is shown
        verify( calculation.saveCSV( testCase.projectFile ) )
        calculation.checkProjectFile()
        const dialog = waitShown( "projectFileChanged" )
        compare( dialog.mode, ProjectFileChanged.Changed )
        return dialog
    }

    function ignoreLoadFailed() {
        // The failed load is logged (and the test fails when it isn't)
        testLog.ignoreCritical( "Project file '.*' could not be loaded" )
    }

    function failReload() {
        // Reload the project file that can no longer be loaded: the
        // ProjectFailed dialog is shown
        addInput( "X1" )
        saveProjectFile()
        const dialog = changeProjectFile()
        ignoreLoadFailed()
        mouseClick( dialog.primaryButton )
        tryVerify( () => !dialog.visible )
        return waitShown( "projectFailed" )
    }

    function cell( table, row, column ) {
        // The delegate of the cell of a Table, after the pending rebuild of
        // the table: a model reset (e.g. of the results and budget models
        // after a change of a parameter) replaces all delegates at the next
        // polish, together with a context menu opened on one of them
        const tv = table.tableView
        tryVerify( () => tv.rows > row, 5000, "rows" )
        waitForItemPolished( tv )
        let c = null
        tryVerify( () => ( c = tv.itemAtCell( Qt.point( column, row ) ) )
                         !== null, 5000, "cell " + row + "," + column )
        return c
    }

    function rightClick( target ) {
        // Request the context menu of the item like a user (on the left of
        // the item: the buttons of the cards are on the right)
        mouseClick( target, Math.min( 20, target.width / 2 ),
                    target.height / 2, Qt.RightButton )
    }

    function visibleItem( parent, objectName ) {
        // The visible item with the objectName (the items of an open context
        // menu are in the overlay of the window, closed menus are hidden)
        for ( let child of parent.children ) {
            if ( !child.visible ) {
                continue
            }
            if ( child.objectName === objectName ) {
                return child
            }
            const found = visibleItem( child, objectName )
            if ( found ) {
                return found
            }
        }
        return null
    }

    function rootItem( w ) {
        // The root item of the window w: the parent of its overlay
        let root = w.contentItem
        while ( root.parent ) {
            root = root.parent
        }
        return root
    }

    function contextMenuItem( w, objectName ) {
        // The item of the open context menu of the window w, once the menu is
        // opened (a click during its enter transition can miss the item).
        // Looked up again until then: a menu can be replaced (see cell()).
        let i = null
        tryVerify( () => {
                       i = visibleItem( rootItem( w ), objectName )
                       return i !== null && !!i.menu && i.menu.opened
                   }, 5000, objectName )
        return i
    }

    function clickContextMenuItem( w, objectName ) {
        const i = contextMenuItem( w, objectName )
        verify( i.enabled, objectName )
        mouseClick( i )
        tryVerify( () => !i.menu.visible )
    }

    function closeContextMenu( menuItem ) {
        menuItem.menu.close()
        tryVerify( () => !menuItem.menu.visible )
    }

    function openWindow( name ) {
        // Open a window or dialog through the user interface (shortcuts,
        // keys, menu items without a shortcut) and return it
        switch ( name ) {
        case "inputParamWindow":
            keyClick( Qt.Key_I, Qt.ControlModifier | Qt.ShiftModifier )
            break
        case "outputParamWindow":
            keyClick( Qt.Key_O, Qt.ControlModifier | Qt.ShiftModifier )
            break
        case "correlationsWindow":
            keyClick( Qt.Key_C, Qt.ControlModifier | Qt.ShiftModifier )
            break
        case "undoHistoryWindow":
            keyClick( Qt.Key_H, Qt.ControlModifier | Qt.ShiftModifier )
            break
        case "editCorrelation": {
            addInput( "A1" )
            addInput( "A2" )
            const correlations = openWindow( "correlationsWindow" )
            // Enabled once the input table has two rows (TableView updates
            // its rows later)
            const addButton = helpers.item( correlations,
                                            "addCorrelationButton" )
            tryVerify( () => addButton.enabled )
            mouseClick( addButton )
            break
        }
        case "deleteCorrelation": {
            addInput( "A1" )
            addInput( "A2" )
            addCorrelation( "A1", "A2", 0.5 )
            const correlations = openWindow( "correlationsWindow" )
            focusTable( helpers.item( correlations, "correlationsTable" ), 0 )
            keyClick( Qt.Key_Delete )
            break
        }
        case "deleteInputParamDialog":
            addInput( "A1" )
            focusTable( item( "inputTable" ), 0 )
            keyClick( Qt.Key_Delete )
            break
        case "deleteOutputParamDialog":
            addInput( "A1" )
            addOutput( "Y1", "A1" )
            focusTable( item( "outputTable" ), 0 )
            keyClick( Qt.Key_Delete )
            break
        case "settingsWindow":
            // Not its shortcut: see test_settingsShortcut()
            trigger( "settingsMenuItem" )
            break
        case "aboutWindow":
            trigger( "aboutMenuItem" )
            break
        case "clearDialog":
            trigger( "clearMenuItem" )
            break
        case "discardUnsavedChanges":
            // New project with unsaved changes
            addInput( "A1" )
            verify( Properties.unsavedChanges )
            keyClick( Qt.Key_N, Qt.ControlModifier )
            break
        case "projectFailed":
            return failReload()
        case "csvFailedDialog":
        case "samplesResultDialog":
            // The non-native dialogs of the file dialogs: shown after a
            // failed export
            item( name ).show()
            break
        case "projectFileChanged":
            addInput( "A1" )
            saveProjectFile()
            return changeProjectFile()
        default:
            fail( "unknown window " + name )
        }
        return waitShown( name )
    }

    // ------------------------------------------- undoRedoLocked, windowOpen

    // undoRedoLockingOpen (the Binding of Properties.undoRedoLocked):
    // masking MC/DC of the OR, each window or dialog open on its own and none
    // open. They also make Properties.windowOpen true (otherWindowOpen).
    // Undo isn't available while one is open.
    function test_undoRedoLocked_data() {
        return [
            { tag: "none", window: "" },
            { tag: "inputParamWindow", window: "inputParamWindow" },
            { tag: "outputParamWindow", window: "outputParamWindow" },
            { tag: "editCorrelation", window: "editCorrelation" },
            { tag: "deleteCorrelation", window: "deleteCorrelation" },
            { tag: "deleteInputParamDialog",
              window: "deleteInputParamDialog" },
            { tag: "deleteOutputParamDialog",
              window: "deleteOutputParamDialog" },
            { tag: "settingsWindow", window: "settingsWindow" },
            { tag: "aboutWindow", window: "aboutWindow" },
            { tag: "clearDialog", window: "clearDialog" },
            { tag: "discardUnsavedChanges", window: "discardUnsavedChanges" },
            { tag: "projectFailed", window: "projectFailed" },
            { tag: "csvDialog", window: "csvFailedDialog" },
            { tag: "samplesDialog", window: "samplesResultDialog" }
        ]
    }

    function test_undoRedoLocked( data ) {
        // A step to undo
        addInput( "X0" )
        const locked = data.window !== ""
        if ( locked ) {
            openWindow( data.window )
        }
        compare( Properties.undoRedoLocked, locked )
        compare( Properties.windowOpen, locked )
        verify( calculation.canUndo )
        compare( Properties.canUndo, !locked )
        compare( item( "undoMenuItem" ).enabled, !locked )
    }

    // otherWindowOpen (the Binding of Properties.windowOpen): the windows
    // that don't lock undo/redo (correlationsWindow.windowOpen,
    // undoHistoryWindow.visible) and the extra term of both Bindings
    // (projectFileChanged.visible)
    function test_windowOpen_data() {
        return [
            { tag: "correlationsWindow", window: "correlationsWindow",
              locked: false },
            { tag: "undoHistoryWindow", window: "undoHistoryWindow",
              locked: false },
            { tag: "projectFileChanged", window: "projectFileChanged",
              locked: true }
        ]
    }

    function test_windowOpen( data ) {
        addInput( "X0" )
        openWindow( data.window )
        verify( Properties.windowOpen )
        compare( Properties.undoRedoLocked, data.locked )
        compare( Properties.canUndo, !data.locked )
    }

    // ------------------------------------------------------------- the menu

    // The menu items that are disabled while another window is open
    // (!Properties.windowOpen or MenuState with Properties.windowOpen)
    function test_menuItemsEnabled_data() {
        return [
            { tag: "noWindowOpen", window: "" },
            { tag: "windowOpen", window: "undoHistoryWindow" }
        ]
    }

    function test_menuItemsEnabled( data ) {
        // Unsaved changes in a project file, a selected input and output
        // parameter and a valid output: everything can be enabled
        addInput( "X1" )
        saveProjectFile()
        addOutput( "Y1", "X1" )
        verify( Properties.unsavedChanges )
        const windowOpen = data.window !== ""
        if ( windowOpen ) {
            openWindow( data.window )
        }
        for ( let name of [ "settingsMenuItem", "aboutMenuItem",
                            "exitMenuItem", "newMenuItem", "openMenuItem",
                            "saveMenuItem", "saveAsMenuItem",
                            "autoSaveMenuItem", "clearMenuItem",
                            "exportCSVMenuItem", "undoHistoryMenuItem",
                            "clearProjectMenuItem", "addInputMenuItem",
                            "editInputMenuItem", "duplicateInputMenuItem",
                            "deleteInputMenuItem",
                            "correlationsMenuItem", "addOutputMenuItem",
                            "editOutputMenuItem", "duplicateOutputMenuItem",
                            "deleteOutputMenuItem",
                            "startMenuItem", "startExportMenuItem",
                            "startAllMenuItem" ] ) {
            compare( item( name ).enabled, !windowOpen, name )
        }
        compare( item( "runMonteCarloButton" ).enabled, !windowOpen )
    }

    // The shortcuts of the menu don't work while a (modal) window is open:
    // their menu items are disabled
    function test_shortcutsWhileWindowOpen() {
        addInput( "X1" )
        openWindow( "settingsWindow" )
        keyClick( Qt.Key_I, Qt.ControlModifier | Qt.ShiftModifier )
        keyClick( Qt.Key_H, Qt.ControlModifier | Qt.ShiftModifier )
        keyClick( Qt.Key_Z, Qt.ControlModifier )
        wait( 100 )
        verify( !item( "inputParamWindow" ).visible )
        verify( !item( "undoHistoryWindow" ).visible )
        compare( inputCount(), 1 )
    }

    // Undo (Ctrl+Z) and redo (Ctrl+Shift+Z or Ctrl+Y) when no window is open
    function test_undoRedoShortcuts() {
        addInput( "X1" )
        keyClick( Qt.Key_Z, Qt.ControlModifier )
        tryVerify( () => inputCount() === 0 )
        verify( Properties.canRedo )
        trigger( "redoMenuItem" )
        tryVerify( () => inputCount() === 1 )
    }

    // The Settings… menu item (Ctrl+,) opens the settings window. Skipped
    // on macOS: Cmd+, is handled by the application menu, only when the test
    // application is the active application (not when CTest runs it from a
    // terminal).
    function test_settingsShortcut() {
        if ( Properties.macOS ) {
            skip( "Cmd+, depends on the active application on macOS" )
        }
        keyClick( Qt.Key_Comma, Qt.ControlModifier )
        waitShown( "settingsWindow" )
    }

    // Regression test: Ctrl+Tab and Ctrl+Shift+Tab didn't switch the tabs of
    // the settings and calculation windows on Windows, because both tab bars
    // have these shortcuts. Each window is also opened after the other one.
    function test_ctrlTabShortcuts() {
        const ctrl = Properties.macOS ? Qt.MetaModifier : Qt.ControlModifier
        const settingsWindow = item( "settingsWindow" )
        const inputParamWindow = item( "inputParamWindow" )
        const inputCalculator = item( "inputCalculator" )
        for ( let w of [ settingsWindow, inputCalculator,
                         settingsWindow, inputCalculator ] ) {
            if ( w === inputCalculator ) {
                helpers.openWindow( inputParamWindow, false )
            }
            helpers.openWindow( w )
            const tabBar = helpers.item( w, "tabBar" )
            tabBar.setCurrentIndex( 0 )
            keyClick( Qt.Key_Tab, ctrl )
            compare( tabBar.currentIndex, 1 )
            keyClick( Qt.Key_Backtab, ctrl | Qt.ShiftModifier )
            compare( tabBar.currentIndex, 0 )
            helpers.closeWindow( w )
            if ( w === inputCalculator ) {
                helpers.closeWindow( inputParamWindow )
            }
        }
    }

    // The Clear… menu item (Ctrl+Delete) opens the clear dialog. The
    // shortcut is also used by 'Clear project…' in the Edit menu.
    function test_clearShortcut() {
        keyClick( Qt.Key_Delete, Qt.ControlModifier )
        waitShown( "clearDialog" )
    }

    // The text of the Edit, Duplicate and Delete menu items:
    // inputParamAvailable ? name : "" and outputParamAvailable ? name : "".
    // Duplicate is enabled with a parameter: ...ParamAvailable && !windowOpen
    // (see also test_menuItemsEnabled).
    function test_editDeleteText_data() {
        return [
            { tag: "noParameters", parameters: false },
            { tag: "parameters", parameters: true }
        ]
    }

    function test_editDeleteText( data ) {
        if ( data.parameters ) {
            addInput( "X1" )
            addOutput( "Y1", "X1" )
        }
        const input = data.parameters ? " X1" : ""
        const output = data.parameters ? " Y1" : ""
        compare( item( "editInputMenuItem" ).text, "Edit" + input + "…" )
        compare( item( "deleteInputMenuItem" ).text,
                 "Delete" + input + "…" )
        compare( item( "editOutputMenuItem" ).text, "Edit" + output + "…" )
        compare( item( "deleteOutputMenuItem" ).text,
                 "Delete" + output + "…" )
        compare( item( "duplicateInputMenuItem" ).text, "Duplicate" + input )
        compare( item( "duplicateOutputMenuItem" ).text, "Duplicate" + output )
        compare( item( "duplicateInputMenuItem" ).enabled, data.parameters )
        compare( item( "duplicateOutputMenuItem" ).enabled, data.parameters )
    }

    // Duplicate of the menus and of the context menus of the tables: the copy
    // is added to the table without opening a window, and becomes the
    // selected parameter. The context menu duplicates the clicked row.
    function test_duplicate_data() {
        return [
            { tag: "inputMenu", menuItem: "duplicateInputMenuItem",
              table: "inputTable", name: "X3" },
            { tag: "outputMenu", menuItem: "duplicateOutputMenuItem",
              table: "outputTable", name: "Y3" },
            { tag: "inputContextMenu", table: "inputTable", name: "X3" },
            { tag: "outputContextMenu", table: "outputTable", name: "Y3" }
        ]
    }

    function test_duplicate( data ) {
        addTwoOutputs()
        const table = item( data.table )
        if ( data.menuItem ) {
            selectRow( 0 )
            trigger( data.menuItem )
        }
        else {
            focusTable( table, 1 )
            rightClick( cell( table, 0, 0 ) )
            clickContextMenuItem( testCase.main, "duplicateItem" )
        }
        tryCompare( table, "rows", 3 )
        tryCompare( table.tableView, "currentRow", 2 )
        verify( !Properties.windowOpen )
        if ( data.table === "inputTable" ) {
            compare( Properties.inputName, data.name )
        }
        else {
            // The measurement function of Y1
            compare( Properties.outputName, data.name )
            verify( calculation.outputValid )
            outputFixture.setToSelected()
            compare( outputFixture.getFormula(), "X1 * 2" )
        }
    }

    // The window title: Properties.macOS ? "" : Properties.windowTitle (one
    // outcome per platform)
    function test_title() {
        compare( testCase.main.title,
                 Properties.macOS ? "" : Properties.windowTitle )
    }

    // ------------------------------------------------------ the project file

    // reloadProject(): !calculation.loadProject( url ) (Reload in the
    // ProjectFileChanged dialog). Failed: the ProjectFailed dialog is shown
    // for opening the project file. Loaded: the project of the file.
    function test_reloadProject_data() {
        return [
            { tag: "failed", valid: false },
            { tag: "loaded", valid: true }
        ]
    }

    function test_reloadProject( data ) {
        addInput( "X1" )
        saveProjectFile()
        const dialog = changeProjectFile()
        if ( data.valid ) {
            // The file is changed again: a valid project with X2, while the
            // project itself doesn't have X2
            addInput( "X2" )
            verify( calculation.saveProject( testCase.projectFile ) )
            calculation.undo()
            compare( inputCount(), 1 )
        }
        else {
            ignoreLoadFailed()
        }
        mouseClick( dialog.primaryButton )
        tryVerify( () => !dialog.visible )
        if ( data.valid ) {
            tryVerify( () => inputCount() === 2 )
            verify( !Properties.unsavedChanges )
            wait( 50 )
            verify( !item( "projectFailed" ).visible )
        }
        else {
            const failed = waitShown( "projectFailed" )
            verify( !failed.save )
            compare( failed.fileURL, testCase.projectFile )
            compare( failed.afterSave, null )
            compare( inputCount(), 1 )
        }
    }

    // saveProject( afterSave ): success && afterSave (masking MC/DC of the
    // success outcomes): saved with Ctrl+S (no next step) and saved before
    // closing the window (Save in the DiscardUnsavedChanges dialog: closing
    // is the next step)
    function test_saveProject_data() {
        return [
            { tag: "noNextStep", close: false },
            { tag: "closeAfterSave", close: true }
        ]
    }

    function test_saveProject( data ) {
        addInput( "X1" )
        saveProjectFile()
        addInput( "X2" )
        verify( Properties.unsavedChanges )
        if ( data.close ) {
            testCase.main.close()
            const dialog = waitShown( "discardUnsavedChanges" )
            compare( dialog.mode, DiscardUnsavedChanges.Close )
            mouseClick( dialog.primaryButton )
            tryVerify( () => !testCase.main.visible )
        }
        else {
            keyClick( Qt.Key_S, Qt.ControlModifier )
            verify( testCase.main.visible )
        }
        tryVerify( () => !Properties.unsavedChanges )
        verify( !item( "projectFailed" ).visible )
    }

    // openProject() and newProject(): checkForUnsavedChanges &&
    // Properties.unsavedChanges true, the DiscardUnsavedChanges dialog is
    // shown in the mode of the action (Ctrl+O and Ctrl+N)
    function test_unsavedChangesDialog_data() {
        return [
            { tag: "openProject", key: Qt.Key_O,
              mode: DiscardUnsavedChanges.OpenProject },
            { tag: "newProject", key: Qt.Key_N,
              mode: DiscardUnsavedChanges.NewProject }
        ]
    }

    function test_unsavedChangesDialog( data ) {
        addInput( "X1" )
        verify( Properties.unsavedChanges )
        keyClick( data.key, Qt.ControlModifier )
        const dialog = waitShown( "discardUnsavedChanges" )
        compare( dialog.mode, data.mode )
        // Cancel: the project is kept
        mouseClick( dialog.tertiaryButton )
        tryVerify( () => !dialog.visible )
        compare( inputCount(), 1 )
        verify( Properties.unsavedChanges )
    }

    // onClosing: Properties.unsavedChanges &&
    // !discardUnsavedChanges.discardChanges (masking MC/DC: both true, no
    // unsaved changes, the changes discarded in the dialog)
    function test_closing_data() {
        return [
            { tag: "unsavedChanges", unsaved: true, discard: false,
              closed: false },
            { tag: "noUnsavedChanges", unsaved: false, discard: false,
              closed: true },
            { tag: "changesDiscarded", unsaved: true, discard: true,
              closed: true }
        ]
    }

    function test_closing( data ) {
        if ( data.unsaved ) {
            addInput( "X1" )
        }
        compare( Properties.unsavedChanges, data.unsaved )
        testCase.main.close()
        if ( data.unsaved ) {
            const dialog = waitShown( "discardUnsavedChanges" )
            compare( dialog.mode, DiscardUnsavedChanges.Close )
            verify( testCase.main.visible )
            if ( data.discard ) {
                // Discard changes: the window is closed again
                mouseClick( dialog.secondaryButton )
            }
        }
        if ( data.closed ) {
            tryVerify( () => !testCase.main.visible )
        }
        else {
            wait( 50 )
            verify( testCase.main.visible )
        }
    }

    // Auto Save menu item: this.checked && Properties.unsavedChanges
    // (masking MC/DC: both true, switched off, no unsaved changes). Without a
    // project file Auto Save can't save, so changes stay unsaved while it's
    // on.
    function test_autoSave_data() {
        return [
            { tag: "switchedOnUnsaved", initial: false, file: true,
              unsaved: true, unsavedAfter: false },
            { tag: "switchedOff", initial: true, file: false,
              unsaved: true, unsavedAfter: true },
            { tag: "switchedOnSaved", initial: false, file: true,
              unsaved: false, unsavedAfter: false }
        ]
    }

    function test_autoSave( data ) {
        appSettings.setAutoSaveProject( data.initial )
        addInput( "X1" )
        if ( data.file ) {
            saveProjectFile()
            if ( data.unsaved ) {
                addInput( "X2" )
            }
        }
        compare( Properties.unsavedChanges, data.unsaved )
        const menuItem = item( "autoSaveMenuItem" )
        compare( menuItem.checked, data.initial )
        trigger( "autoSaveMenuItem" )
        compare( appSettings.autoSaveProject, !data.initial )
        tryCompare( menuItem, "checked", !data.initial )
        tryCompare( Properties, "unsavedChanges", data.unsavedAfter )
    }

    // ------------------------------------------------ Monte Carlo simulation

    // runMonteCarloButton.enabled: calculation.outputValid &&
    // !Properties.windowOpen (masking MC/DC: both true, each false)
    function test_monteCarloButtonEnabled_data() {
        return [
            { tag: "enabled", output: true, window: "", enabled: true },
            { tag: "noValidOutput", output: false, window: "",
              enabled: false },
            { tag: "windowOpen", output: true, window: "correlationsWindow",
              enabled: false }
        ]
    }

    function test_monteCarloButtonEnabled( data ) {
        addInput( "X1" )
        if ( data.output ) {
            addOutput( "Y1", "X1 * 2" )
        }
        if ( data.window !== "" ) {
            openWindow( data.window )
        }
        compare( item( "runMonteCarloButton" ).enabled, data.enabled )
    }

    // A running simulation (Properties.outputLocked true and false): the text
    // and action of runMonteCarloButton (start or stop), the busy indicator
    // and the progress bar. The buttons that add parameters and show the
    // correlations remain enabled. Settings for a long simulation, stopped
    // before it converges.
    function test_monteCarloRunning() {
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        addInput( "X1" )
        addOutput( "Y1", "X1 * 2" )
        const button = item( "runMonteCarloButton" )
        compare( button.text, Properties.buttonTextStart )
        verify( !item( "monteCarloBusyIndicator" ).visible )
        verify( !item( "monteCarloProgressBar" ).visible )

        mouseClick( button )
        tryVerify( () => Properties.outputLocked )
        compare( button.text, Properties.buttonTextStop )
        verify( button.enabled )
        verify( item( "addInputParamButton" ).enabled )
        verify( item( "correlationsButton" ).enabled )
        verify( item( "addOutputParamButton" ).enabled )
        verify( item( "monteCarloBusyIndicator" ).visible )
        verify( item( "monteCarloProgressBar" ).visible )
        verify( !item( "histogram" ).visible )

        mouseClick( button )
        tryVerify( () => !Properties.outputLocked, 30000 )
        compare( button.text, Properties.buttonTextStart )
        verify( !item( "monteCarloBusyIndicator" ).visible )
    }

    // Two simultaneous simulations: the Monte Carlo panel, and Start and Stop
    // (button and Ctrl+T) follow the selected output parameter
    function test_simultaneousSimulations() {
        setLongSimulation()
        addTwoOutputs()
        const button = item( "runMonteCarloButton" )
        const busyIndicator = item( "monteCarloBusyIndicator" )
        const progressBar = item( "monteCarloProgressBar" )
        const checkPanel = ( running ) => {
            compare( Properties.outputLocked, running )
            compare( button.text, running ? Properties.buttonTextStop :
                                            Properties.buttonTextStart )
            verify( button.enabled )
            compare( busyIndicator.visible, running )
            compare( progressBar.visible, running )
        }

        // Y2 runs, Y1 doesn't
        mouseClick( button )
        tryVerify( () => Properties.outputLocked )
        checkPanel( true )
        selectRow( 0 )
        checkPanel( false )

        // Both run
        mouseClick( button )
        tryVerify( () => Properties.outputLocked )
        checkPanel( true )
        selectRow( 1 )
        checkPanel( true )

        // Stop Y2: Y1 still runs
        keyClick( Qt.Key_T, Qt.ControlModifier )
        tryVerify( () => !Properties.outputLocked, 30000 )
        checkPanel( false )
        verify( Properties.monteCarloRunning )
        selectRow( 0 )
        checkPanel( true )

        // Stop Y1
        mouseClick( button )
        tryVerify( () => !Properties.monteCarloRunning, 30000 )
        checkPanel( false )
    }

    // A queued simulation (a maximum of 1 simulation): the clock symbol in the
    // output table, and the Monte Carlo panel shows Stop and the status, but no
    // busy indicator (running: outputLocked && !outputQueued) and progress bar.
    // The simulation starts when the other one has finished, and Stop removes a
    // queued simulation.
    function test_queuedSimulation() {
        setLongSimulation()
        appSettings.setMonteCarloMaxSimulations( 1 )
        addTwoOutputs()
        const button = item( "runMonteCarloButton" )
        const busyIndicator = item( "monteCarloBusyIndicator" )
        const progressBar = item( "monteCarloProgressBar" )
        const icon = ( row ) => cell( item( "outputTable" ), row, 0 ).icon
        const checkRuns = ( row ) => {
            // The selected output parameter runs
            verify( Properties.outputLocked )
            verify( !Properties.outputQueued )
            tryVerify( () => icon( row ) === Properties.lockIcon )
            verify( busyIndicator.visible )
            verify( progressBar.visible )
        }
        const checkQueued = ( row ) => {
            // The selected output parameter is queued
            verify( Properties.outputLocked )
            verify( Properties.outputQueued )
            tryVerify( () => icon( row ) === Properties.clockIcon )
            compare( button.text, Properties.buttonTextStop )
            verify( button.enabled )
            verify( !busyIndicator.visible )
            verify( !progressBar.visible )
            verify( calculation.monteCarloResultsList[ 2 ]
                    .startsWith( "Waiting" ) )
        }

        // Y2 runs, Y1 is queued. Its input parameter X1 shows the lock symbol.
        mouseClick( button )
        tryVerify( () => Properties.outputLocked )
        checkRuns( 1 )
        selectRow( 0 )
        mouseClick( button )
        checkQueued( 0 )
        compare( cell( item( "inputTable" ), 0, 0 ).icon, Properties.lockIcon )

        // Stop Y1 while it's queued: Y2 isn't affected
        mouseClick( button )
        verify( !Properties.outputLocked )
        compare( button.text, Properties.buttonTextStart )
        tryVerify( () => icon( 0 ) === Properties.validIcon )
        verify( Properties.monteCarloRunning )

        // Y1 starts when Y2 has finished
        mouseClick( button )
        checkQueued( 0 )
        selectRow( 1 )
        checkRuns( 1 )
        mouseClick( button )
        tryVerify( () => !Properties.outputLocked, 30000 )
        selectRow( 0 )
        tryVerify( () => !Properties.outputQueued )
        checkRuns( 0 )
        mouseClick( button )
        tryVerify( () => !Properties.monteCarloRunning, 30000 )
    }

    // The histogram of the last simulation remains visible while the next
    // simulation of the output parameter is queued, and is hidden when that
    // simulation starts
    function test_queuedSimulationKeepsHistogram() {
        appSettings.setMonteCarloDigits( appSettings.minMonteCarloDigits )
        appSettings.setMonteCarloMaxSimulations( 1 )
        addTwoOutputs()
        const button = item( "runMonteCarloButton" )
        const histogram = item( "histogram" )
        mouseClick( button )
        tryVerify( () => calculation.histogramValid, 30000 )
        tryVerify( () => histogram.visible )
        const estimate = calculation.monteCarloResultsList[ 4 ]
        verify( estimate !== "" )

        // Y1 runs, Y2 is queued
        setLongSimulation()
        selectRow( 0 )
        mouseClick( button )
        tryVerify( () => Properties.outputLocked )
        verify( !histogram.visible )
        selectRow( 1 )
        mouseClick( button )
        verify( Properties.outputQueued )
        tryVerify( () => histogram.visible )
        compare( calculation.monteCarloResultsList[ 4 ], estimate )

        // Y2 starts when Y1 is stopped
        selectRow( 0 )
        mouseClick( button )
        tryVerify( () => !Properties.outputLocked, 30000 )
        selectRow( 1 )
        verify( Properties.outputLocked )
        verify( !Properties.outputQueued )
        tryVerify( () => !histogram.visible )
        tryVerify( () => calculation.monteCarloResultsList[ 4 ] === "" )
    }

    // Start all (Ctrl+Shift+R) and Stop all (Ctrl+Shift+T): both simulations,
    // and the selection doesn't change. Not while a window is open.
    function test_startStopAllShortcuts() {
        const modifiers = Qt.ControlModifier | Qt.ShiftModifier
        setLongSimulation()
        addTwoOutputs()
        verify( item( "startAllMenuItem" ).enabled )
        verify( !item( "stopAllMenuItem" ).enabled )
        const settings = openWindow( "settingsWindow" )
        keyClick( Qt.Key_R, modifiers )
        wait( 100 )
        verify( !Properties.monteCarloRunning )
        settings.hide()
        tryVerify( () => !Properties.windowOpen )
        showMain()

        keyClick( Qt.Key_R, modifiers )
        tryVerify( () => Properties.monteCarloRunning )
        compare( Properties.outputName, "Y2" )
        for ( let row of [ 0, 1 ] ) {
            selectOutput( row )
            verify( Properties.outputLocked )
        }
        verify( !item( "startAllMenuItem" ).enabled )
        verify( item( "stopAllMenuItem" ).enabled )

        openWindow( "settingsWindow" )
        verify( !item( "stopAllMenuItem" ).enabled )
        keyClick( Qt.Key_T, modifiers )
        wait( 100 )
        for ( let row of [ 0, 1 ] ) {
            selectOutput( row )
            verify( Properties.outputLocked )
        }
        settings.hide()
        tryVerify( () => !Properties.windowOpen )
        showMain()

        keyClick( Qt.Key_T, modifiers )
        tryVerify( () => !Properties.monteCarloRunning, 30000 )
        verify( item( "startAllMenuItem" ).enabled )
        verify( !item( "stopAllMenuItem" ).enabled )
    }

    // The main menu and the context menu of the Monte Carlo card have the same
    // items to start and stop simulations, in the same order. The context menu
    // also contains an item without an objectName: the hidden TextEdit of
    // BaseContextMenu. Start, Start and export and Stop contain the name of the
    // selected output parameter (menuTextOutputName: outputParamAvailable ?
    // name : "").
    function test_monteCarloMenuTexts_data() {
        return [
            { tag: "noParameter", outputs: 0, row: 0, name: "" },
            { tag: "first", outputs: 2, row: 0, name: "Y1" },
            { tag: "second", outputs: 2, row: 1, name: "Y2" }
        ]
    }

    function test_monteCarloMenuTexts( data ) {
        if ( data.outputs > 0 ) {
            addTwoOutputs()
            focusTable( item( "outputTable" ), data.row )
        }
        compare( Properties.outputName, data.name )
        const name = data.name === "" ? "" : " " + data.name
        const texts = [ "Start" + name,
                        "Start" + name + " and export samples…", "Start all",
                        "Stop" + name, "Stop all" ]
        const firstTexts = ( menu ) => {
            const result = []
            for ( let i = 0; i < menu.count; ++i ) {
                if ( menu.itemAt( i ).objectName !== "" ) {
                    result.push( menu.itemAt( i ).text )
                }
            }
            return result.slice( 0, texts.length )
        }
        compare( firstTexts( item( "startMenuItem" ).menu ), texts )
        rightClick( item( "monteCarloCard" ).header )
        const startItem = contextMenuItem( testCase.main, "startItem" )
        compare( firstTexts( startItem.menu ), texts )
        closeContextMenu( startItem )
    }

    // The menu items and buttons while the simulation of Y1 = X1 * 2 runs,
    // with the locked parameters (X1 and Y1) or the others (X2 and Y2)
    // selected. The project actions, undo and redo aren't available while any
    // simulation runs.
    function test_enabledWhileRunning_data() {
        return [
            { tag: "lockedSelected", row: 0 },
            { tag: "othersSelected", row: 1 }
        ]
    }

    function test_enabledWhileRunning( data ) {
        setLongSimulation()
        addTwoOutputs()
        saveProjectFile()
        // Unsaved changes, a step to undo and a step to redo
        addInput( "X3" )
        addInput( "X4" )
        calculation.undo()
        tryVerify( () => inputCount() === 3 )
        verify( Properties.unsavedChanges )
        verify( Properties.canUndo )
        verify( Properties.canRedo )
        selectRow( 0 )
        verify( calculation.runMonteCarlo() )
        selectRow( data.row )
        const locked = data.row === 0
        const enabled = {
            settingsMenuItem: true,
            aboutMenuItem: true,
            exitMenuItem: true,
            newMenuItem: false,
            openMenuItem: false,
            saveMenuItem: false,
            saveAsMenuItem: false,
            autoSaveMenuItem: true,
            clearMenuItem: false,
            exportCSVMenuItem: false,
            undoMenuItem: false,
            redoMenuItem: false,
            undoHistoryMenuItem: false,
            clearProjectMenuItem: false,
            addInputMenuItem: true,
            editInputMenuItem: !locked,
            duplicateInputMenuItem: true,
            deleteInputMenuItem: !locked,
            correlationsMenuItem: true,
            addOutputMenuItem: true,
            editOutputMenuItem: !locked,
            duplicateOutputMenuItem: true,
            deleteOutputMenuItem: !locked,
            startMenuItem: !locked,
            startExportMenuItem: !locked,
            startAllMenuItem: true,
            stopMenuItem: locked,
            stopAllMenuItem: true,
            addInputParamButton: true,
            correlationsButton: true,
            addOutputParamButton: true,
            runMonteCarloButton: true
        }
        for ( let name in enabled ) {
            compare( item( name ).enabled, enabled[ name ], name )
        }
    }

    // Regression test: the keys that leave the input table on the left and the
    // output table on the right move the focus to runMonteCarloButton, or skip
    // it when it's disabled (runMonteCarloButton.enabled ? ...: with and
    // without a valid output parameter)
    function test_tableFocusTargets_data() {
        return [
            { tag: "enabled", output: true, left: "runMonteCarloButton",
              right: "runMonteCarloButton" },
            { tag: "disabled", output: false, left: "addOutputParamButton",
              right: "addInputParamButton" }
        ]
    }

    function test_tableFocusTargets( data ) {
        const inputTable = item( "inputTable" )
        const outputTable = item( "outputTable" )
        if ( data.output ) {
            addInput( "X1" )
            addOutput( "Y1", "X1" )
            focusTable( outputTable, 0 )
            keyClick( Qt.Key_End )
            focusTable( inputTable, 0 )
        }
        else {
            tryCompare( inputTable, "rows", 0 )
            tryCompare( outputTable, "rows", 0 )
            inputTable.tableView.forceActiveFocus()
        }
        keyClick( Qt.Key_Left )
        tryVerify( () => item( data.left ).activeFocus )
        outputTable.tableView.forceActiveFocus()
        keyClick( Qt.Key_Right )
        tryVerify( () => item( data.right ).activeFocus )
    }

    // Regression test: the focus of runMonteCarloButton moves to
    // addInputParamButton when undo disables the button, in the main window or
    // while the undo history window is open (leaveWhenUnavailable()). It
    // returns to the button after a window that only disables it while it's
    // open. The focus of another item isn't moved.
    function test_startButtonFocus_data() {
        return [
            { tag: "undo", window: "", undo: true,
              focus: "runMonteCarloButton", target: "addInputParamButton" },
            { tag: "undoInWindow", window: "undoHistoryWindow", undo: true,
              focus: "runMonteCarloButton", target: "addInputParamButton" },
            { tag: "windowOnly", window: "undoHistoryWindow", undo: false,
              focus: "runMonteCarloButton", target: "runMonteCarloButton" },
            { tag: "otherFocus", window: "", undo: true,
              focus: "correlationsButton", target: "correlationsButton" }
        ]
    }

    function test_startButtonFocus( data ) {
        addInput( "X1" )
        addOutput( "Y1", "X1" )
        const button = item( "runMonteCarloButton" )
        button.forceActiveFocus()
        tryVerify( () => button.activeFocus )
        item( data.focus ).forceActiveFocus()
        tryVerify( () => item( data.focus ).activeFocus )
        if ( data.window !== "" ) {
            const w = openWindow( data.window )
            tryVerify( () => w.active )
            if ( data.undo ) {
                calculation.undo()
            }
            w.hide()
            helpers.reactivate( testCase.main )
        }
        else {
            keyClick( Qt.Key_Z, Qt.ControlModifier )
        }
        tryCompare( button, "enabled", !data.undo )
        wait( 50 )
        tryVerify( () => item( data.target ).activeFocus )
    }

    // Regression test: a click on the results and budget tables or on a header
    // doesn't take the focus from the input table
    function test_clickKeepsFocus() {
        addInput( "X1" )
        addOutput( "Y1", "X1" )
        const inputTable = item( "inputTable" )
        for ( let name of [ "resultsTable", "budgetTable" ] ) {
            focusTable( inputTable, 0 )
            const table = item( name )
            mouseClick( cell( table, 0, 0 ) )
            wait( 50 )
            verify( inputTable.tableView.activeFocus, name )
            mouseClick( table, 20, 10 )
            wait( 50 )
            verify( inputTable.tableView.activeFocus, name + " header" )
        }
    }

    // Regression test: the arrow keys work again after editing a parameter,
    // opened with Return or a double-click, saved (Return) or cancelled
    // (Escape). On Windows, the table ignored them because its editor wasn't
    // closed.
    function test_navigationAfterEdit_data() {
        const rows = []
        for ( let table of [ "input", "output" ] ) {
            for ( let doubleClick of [ false, true ] ) {
                for ( let save of [ false, true ] ) {
                    rows.push( {
                        tag: table + ( doubleClick ? "_doubleClick" :
                                                     "_return" ) +
                             ( save ? "_save" : "_cancel" ),
                        table: table,
                        doubleClick: doubleClick,
                        save: save
                    } )
                }
            }
        }
        return rows
    }

    function test_navigationAfterEdit( data ) {
        addTwoOutputs()
        const table = item( data.table + "Table" )
        focusTable( table, 0 )
        if ( data.doubleClick ) {
            testInput.doubleClick( cell( table, 0, 0 ) )
        }
        else {
            keyClick( Qt.Key_Return )
        }
        const w = waitShown( data.table + "ParamWindow" )
        tryVerify( () => w.active )
        keyClick( data.save ? Qt.Key_Return : Qt.Key_Escape )
        tryVerify( () => !w.visible )
        helpers.reactivate( testCase.main )
        tryVerify( () => table.tableView.activeFocus )
        compare( table.tableView.currentRow, 0 )
        keyClick( Qt.Key_Down )
        compare( table.tableView.currentRow, 1 )
    }

    // Return, a double-click and Delete in the tables while the simulation of
    // Y1 = X1 * 2 runs: no window is opened for a locked parameter (the locked
    // property of the tables, deleteInputParam() and deleteOutputParam())
    function test_lockedParameter_data() {
        const rows = []
        for ( let table of [ "input", "output" ] ) {
            for ( let action of [ "return", "doubleClick", "delete" ] ) {
                for ( let row of [ 0, 1 ] ) {
                    rows.push( {
                        tag: table + "_" + action +
                             ( row === 0 ? "_locked" : "_notLocked" ),
                        table: table,
                        action: action,
                        row: row
                    } )
                }
            }
        }
        return rows
    }

    function test_lockedParameter( data ) {
        setLongSimulation()
        addTwoOutputs()
        selectRow( 0 )
        verify( calculation.runMonteCarlo() )
        const table = item( data.table + "Table" )
        focusTable( table, data.row )
        compare( table.locked, data.row === 0 )
        if ( data.action === "return" ) {
            keyClick( Qt.Key_Return )
        }
        else if ( data.action === "doubleClick" ) {
            testInput.doubleClick( cell( table, data.row, 0 ) )
        }
        else {
            keyClick( Qt.Key_Delete )
        }
        if ( data.row === 0 ) {
            wait( 50 )
            verify( !Properties.windowOpen )
        }
        else {
            const input = data.table === "input"
            if ( data.action === "delete" ) {
                waitShown( input ? "deleteInputParamDialog" :
                                   "deleteOutputParamDialog" )
            }
            else {
                waitShown( input ? "inputParamWindow" : "outputParamWindow" )
            }
        }
    }

    // SamplesDialog: the results of two simulations with sample export are
    // shown one after the other (pendingResults). Settings for short
    // simulations.
    function test_sampleExportResults() {
        appSettings.setMonteCarloDigits( appSettings.minMonteCarloDigits )
        appSettings.setMonteCarloBatchSize( appSettings.minMonteCarloBatchSize )
        addTwoOutputs()
        verify( calculation.runMonteCarlo( testCase.samplesFile ) )
        selectOutput( 0 )
        verify( calculation.runMonteCarlo( testCase.otherSamplesFile ) )
        tryVerify( () => !Properties.monteCarloRunning, 30000 )

        const dialog = waitShown( "samplesResultDialog" )
        const first = dialog.subText
        verify( first.length > 0 )
        verify( Properties.windowOpen )
        mouseClick( dialog.primaryButton )
        tryVerify( () => dialog.visible && dialog.subText !== first )
        verify( Properties.windowOpen )
        const files = [ first, dialog.subText ].sort()
        verify( files[ 0 ].includes( "tst_main_samples.csv" ) )
        verify( files[ 1 ].includes( "tst_main_samples_other.csv" ) )
        mouseClick( dialog.primaryButton )
        tryVerify( () => !Properties.windowOpen )
        verify( !dialog.visible )
    }

    // SamplesDialog: a result is postponed while another window or dialog is
    // open (otherWindowOpen: masking MC/DC of the OR, each term true on its
    // own) and shown when it's closed. A postponed result doesn't lock undo
    // and redo itself. The signal of the calculation is emitted by the test.
    function test_sampleExportPostponed_data() {
        return [
            { tag: "inputParamWindow", window: "inputParamWindow",
              locked: true },
            { tag: "correlationsWindow", window: "correlationsWindow",
              locked: false },
            { tag: "undoHistoryWindow", window: "undoHistoryWindow",
              locked: false },
            { tag: "projectFileChanged", window: "projectFileChanged",
              locked: true }
        ]
    }

    function test_sampleExportPostponed( data ) {
        const w = openWindow( data.window )
        calculation.sampleExportFinished( true, "exported" )
        wait( 50 )
        const dialog = item( "samplesResultDialog" )
        verify( !dialog.visible )
        verify( w.visible )
        compare( Properties.undoRedoLocked, data.locked )

        w.hide()
        waitShown( "samplesResultDialog" )
        compare( dialog.subText, "exported" )
        verify( dialog.exported )
        mouseClick( dialog.primaryButton )
        tryVerify( () => !Properties.windowOpen )
    }

    // A postponed result isn't shown anymore when the main window is closed
    // (parentWindow.visible false): the application would keep running
    function test_sampleExportClosing() {
        addInput( "X1" )
        testCase.main.close()
        const discard = waitShown( "discardUnsavedChanges" )
        calculation.sampleExportFinished( false, "not exported" )
        mouseClick( discard.secondaryButton )
        tryVerify( () => !testCase.main.visible )
        wait( 50 )
        verify( !item( "samplesResultDialog" ).visible )
        verify( !Properties.windowOpen )
    }

    // An export to the file of a running simulation is refused: the result
    // dialog shows which output parameter uses the file
    function test_sampleExportFileInUse() {
        setLongSimulation()
        addTwoOutputs()
        verify( calculation.runMonteCarlo( testCase.samplesFile ) )
        selectOutput( 0 )
        testLog.ignoreCritical( "is used by the simulation" )
        verify( !calculation.runMonteCarlo( testCase.samplesFile ) )
        verify( !Properties.outputLocked )
        const dialog = waitShown( "samplesResultDialog" )
        verify( !dialog.exported )
        verify( dialog.subText.includes( "'Y2'" ) )
        mouseClick( dialog.primaryButton )
        tryVerify( () => !Properties.windowOpen )

        // Stopping Y2 gives its own result: the samples aren't exported
        stopSimulation()
        waitShown( "samplesResultDialog" )
        verify( !dialog.exported )
        verify( !dialog.subText.includes( "is used by" ) )
    }

    // The headers of the input and output table: the lock symbol and the info
    // symbol, only in the first column (HeaderDelegate useIcon: useStatus ||
    // useLocked, with each true and both false)
    function test_headerIcons_data() {
        return [
            { tag: "input", table: "inputTable",
              icon: Properties.lockIcon },
            { tag: "output", table: "outputTable",
              icon: Properties.infoIcon }
        ]
    }

    function test_headerIcons( data ) {
        addInput( "X1" )
        addOutput( "Y1", "X1 * 2" )
        const header = helpers.item( item( data.table ), "headerView" )
        for ( let column of [ 0, 1 ] ) {
            let c = null
            tryVerify( () => ( c = header.itemAtCell( Qt.point( column, 0 ) ) )
                             !== null )
            const icon = helpers.item( c, "headerIcon" )
            compare( icon.visible, column === 0 )
            compare( helpers.item( c, "headerIconSeparator" ).visible,
                     column === 0 )
            if ( column === 0 ) {
                compare( icon.text, data.icon )
            }
            else {
                compare( icon.width, 0 )
            }
        }
    }

    // The lock symbols while the simulation of Y2 = X2 * 2 runs, also of a row
    // that isn't selected (X2), and after it has finished
    function test_lockSymbols() {
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        addInput( "X1" )
        addInput( "X2" )
        addOutput( "Y1", "X1 * 2" )
        addOutput( "Y2", "X2 * 2" )
        focusTable( item( "inputTable" ), 0 )
        checkLockSymbols( [ false, false ] )

        calculation.runMonteCarlo()
        tryVerify( () => Properties.outputLocked )
        checkLockSymbols( [ false, true ] )

        stopSimulation()
        checkLockSymbols( [ false, false ] )
    }

    function checkLockSymbols( locked ) {
        // Whether the rows of the input and output table are locked. Only the
        // first column shows a symbol.
        for ( let row = 0; row < locked.length; ++row ) {
            const input = cell( item( "inputTable" ), row, 0 )
            tryCompare( input, "locked", locked[ row ] )
            compare( helpers.item( input, "validRectangle" ).visible,
                     locked[ row ] )
            if ( locked[ row ] ) {
                compare( input.icon, Properties.lockIcon )
            }
            const unit = cell( item( "inputTable" ), row, 1 )
            verify( !helpers.item( unit, "validRectangle" ).visible )

            const output = cell( item( "outputTable" ), row, 0 )
            tryCompare( output, "locked", locked[ row ] )
            verify( helpers.item( output, "validRectangle" ).visible )
            compare( output.icon, locked[ row ] ? Properties.lockIcon :
                                                  Properties.validIcon )
        }
    }

    // onClosing: Properties.monteCarloRunning true, closing the window stops
    // all running simulations (started with Ctrl+R), also when the selected
    // output parameter isn't running. The unsaved changes keep the window
    // open.
    function test_closingStopsSimulations() {
        setLongSimulation()
        addTwoOutputs()
        addOutput( "Y3", "X1 + X2" )
        for ( let row of [ 0, 1 ] ) {
            selectRow( row )
            keyClick( Qt.Key_R, Qt.ControlModifier )
            tryVerify( () => Properties.outputLocked )
        }
        focusTable( item( "outputTable" ), 2 )
        verify( !Properties.outputLocked )
        testCase.main.close()
        tryVerify( () => !Properties.monteCarloRunning, 30000 )
        waitShown( "discardUnsavedChanges" )
        verify( testCase.main.visible )
    }

    // histogram.visible: !monteCarloBusyIndicator.running &&
    // calculation.histogramValid (masking MC/DC: both true, no valid
    // histogram before the simulation, running during the simulation in
    // test_monteCarloRunning). Settings for a short simulation.
    function test_histogram() {
        appSettings.setMonteCarloDigits( appSettings.minMonteCarloDigits )
        addInput( "X1" )
        addOutput( "Y1", "X1 * 2" )
        const histogram = item( "histogram" )
        verify( !calculation.histogramValid )
        verify( !histogram.visible )
        keyClick( Qt.Key_R, Qt.ControlModifier )
        tryVerify( () => calculation.histogramValid, 30000 )
        // The bindings follow the notification of histogramValid
        tryVerify( () => histogram.visible )
        verify( !item( "monteCarloBusyIndicator" ).running )

        // The x-axis is a GraphAxisX of the histogram, with the range of the
        // histogram
        const axisX = histogram.axisX
        compare( axisX.graph, histogram )
        compare( axisX.min, calculation.histogramXMin )
        compare( axisX.max, calculation.histogramXMax )
        verify( axisX.intervals >= 2 )
        // Room for half of the last label
        compare( histogram.marginRight, Properties.spacingXL )
    }

    // ---------------------------------------------------------- context menus

    // The context menu of a cell of the input table (TableDelegate with the
    // label, parameter and extra of inputTable): the clicked row becomes
    // current and each item opens its window or dialog (the connections
    // onOpenRequested, onDeleteRequested and onExtraRequested of inputTable)
    function test_inputTableContextMenu_data() {
        return [
            { tag: "addNew", item: "addNewItem", window: "inputParamWindow",
              edit: false },
            { tag: "edit", item: "editItem", window: "inputParamWindow",
              edit: true },
            { tag: "delete", item: "deleteItem",
              window: "deleteInputParamDialog" },
            { tag: "correlations", item: "extraItem",
              window: "correlationsWindow" }
        ]
    }

    function test_inputTableContextMenu( data ) {
        addInput( "X1" )
        addInput( "X2" )
        const table = item( "inputTable" )
        focusTable( table, 0 )
        rightClick( cell( table, 1, 0 ) )
        tryCompare( table.tableView, "currentRow", 1 )
        compare( contextMenuItem( testCase.main, "editItem" ).text,
                 "Edit…" )
        compare( contextMenuItem( testCase.main, "deleteItem" ).text,
                 "Delete…" )
        compare( contextMenuItem( testCase.main, "extraItem" ).text,
                 "Correlations…" )
        clickContextMenuItem( testCase.main, data.item )
        const w = waitShown( data.window )
        if ( data.edit !== undefined ) {
            compare( w.edit, data.edit )
        }
    }

    // A double-click on a cell of the input table opens the InputParamWindow
    // in edit mode for that row (the editDelegate of inputTable)
    function test_inputTableDoubleClick() {
        addInput( "X1" )
        addInput( "X2" )
        const table = item( "inputTable" )
        focusTable( table, 0 )
        testInput.doubleClick( cell( table, 1, 0 ) )
        const w = waitShown( "inputParamWindow" )
        verify( w.edit )
        compare( table.tableView.currentRow, 1 )
    }

    // The context menu of a cell of the output table: each item opens its
    // window or dialog (the connections of outputTable)
    function test_outputTableContextMenu_data() {
        return [
            { tag: "addNew", item: "addNewItem", window: "outputParamWindow",
              edit: false },
            { tag: "edit", item: "editItem", window: "outputParamWindow",
              edit: true },
            { tag: "delete", item: "deleteItem",
              window: "deleteOutputParamDialog" }
        ]
    }

    function test_outputTableContextMenu( data ) {
        addInput( "X1" )
        addOutput( "Y1", "X1 * 2" )
        const table = item( "outputTable" )
        focusTable( table, 0 )
        rightClick( cell( table, 0, 0 ) )
        compare( contextMenuItem( testCase.main, "editItem" ).text,
                 "Edit…" )
        compare( contextMenuItem( testCase.main, "deleteItem" ).text,
                 "Delete…" )
        clickContextMenuItem( testCase.main, data.item )
        const w = waitShown( data.window )
        if ( data.edit !== undefined ) {
            compare( w.edit, data.edit )
        }
    }

    // The context menus of the input and output cards (without a table):
    // Add new opens the window to add a parameter, Correlations… of the
    // input card opens the CorrelationsWindow. Only Add new and the extra
    // item are shown (addNewOnly).
    function test_cardContextMenu_data() {
        return [
            { tag: "inputAddNew", card: "inputParamCard", item: "addNewItem",
              window: "inputParamWindow", edit: false },
            { tag: "inputCorrelations", card: "inputParamCard",
              item: "extraItem", window: "correlationsWindow" },
            { tag: "outputAddNew", card: "outputParamCard",
              item: "addNewItem", window: "outputParamWindow", edit: false }
        ]
    }

    function test_cardContextMenu( data ) {
        rightClick( item( data.card ).header )
        contextMenuItem( testCase.main, "addNewItem" )
        const root = rootItem( testCase.main )
        compare( visibleItem( root, "editItem" ), null )
        compare( visibleItem( root, "duplicateItem" ), null )
        compare( visibleItem( root, "deleteItem" ), null )
        clickContextMenuItem( testCase.main, data.item )
        const w = waitShown( data.window )
        if ( data.edit !== undefined ) {
            compare( w.edit, data.edit )
        }
    }

    // The context menu of the CorrelationsWindow (outside its table): Add new
    // opens the CorrelationEditWindow to add a correlation
    function test_correlationsContextMenu() {
        addInput( "A1" )
        addInput( "A2" )
        const correlations = openWindow( "correlationsWindow" )
        rightClick( helpers.item( correlations, "container" ) )
        clickContextMenuItem( correlations, "addNewItem" )
        const w = waitShown( "editCorrelation" )
        verify( !w.edit )
    }

    // Export results to CSV file… in the context menus of the results card,
    // the results and budget tables and the Monte Carlo card: shown, and
    // enabled unless a simulation runs (also when another output parameter is
    // selected)
    function test_exportEnabled_data() {
        const items = [
            { tag: "resultsCard", card: "resultsCard",
              item: "extraItem" },
            { tag: "resultsTable", table: "resultsTable",
              item: "extraItem" },
            { tag: "budgetTable", table: "budgetTable",
              item: "extraItem" },
            { tag: "monteCarloCard", card: "monteCarloCard",
              item: "exportItem" }
        ]
        const rows = []
        for ( let i of items ) {
            rows.push( Object.assign( { running: false }, i ) )
            rows.push( Object.assign( {}, i, { tag: i.tag + "_running",
                                               running: true } ) )
        }
        return rows
    }

    function test_exportEnabled( data ) {
        addTwoOutputs()
        if ( data.running ) {
            setLongSimulation()
            verify( calculation.runMonteCarlo() )
            selectRow( 0 )
        }
        if ( data.card ) {
            rightClick( item( data.card ).header )
        }
        else {
            rightClick( cell( item( data.table ), 0, 0 ) )
        }
        const i = contextMenuItem( testCase.main, data.item )
        compare( i.text, "Export results to CSV file…" )
        compare( i.enabled, !data.running )
        closeContextMenu( i )
    }

    // Start and Stop in the context menu of the Monte Carlo card start and
    // stop a simulation. Settings for a long simulation, stopped before it
    // converges.
    function test_monteCarloContextMenu() {
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        addInput( "X1" )
        addOutput( "Y1", "X1 * 2" )
        const card = item( "monteCarloCard" )
        rightClick( card.header )
        clickContextMenuItem( testCase.main, "startItem" )
        tryVerify( () => Properties.outputLocked )
        rightClick( card.header )
        clickContextMenuItem( testCase.main, "stopItem" )
        tryVerify( () => !Properties.outputLocked, 30000 )
    }

    // Start and Stop in the context menu of the output parameters table apply
    // to the clicked row, which is selected (Y1, while Y2 was selected). The
    // input parameters table doesn't have them.
    function test_outputTableMonteCarloItems() {
        setLongSimulation()
        addTwoOutputs()
        const root = rootItem( testCase.main )
        rightClick( cell( item( "inputTable" ), 0, 0 ) )
        const editItem = contextMenuItem( testCase.main, "editItem" )
        compare( visibleItem( root, "startItem" ), null )
        compare( visibleItem( root, "startExportItem" ), null )
        compare( visibleItem( root, "stopItem" ), null )
        closeContextMenu( editItem )

        const table = item( "outputTable" )
        compare( Properties.outputName, "Y2" )
        rightClick( cell( table, 0, 0 ) )
        clickContextMenuItem( testCase.main, "startItem" )
        tryVerify( () => Properties.monteCarloRunning )
        compare( Properties.outputName, "Y1" )
        verify( Properties.outputLocked )
        selectOutput( 1 )
        verify( !Properties.outputLocked )

        rightClick( cell( table, 0, 0 ) )
        clickContextMenuItem( testCase.main, "stopItem" )
        tryVerify( () => !Properties.monteCarloRunning, 30000 )
        compare( Properties.outputName, "Y1" )
    }
}
