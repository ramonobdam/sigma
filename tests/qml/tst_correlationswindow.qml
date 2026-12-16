// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of CorrelationsWindow, through its public interface and the
// user interface (mouse/keyboard). The internal items are found by their
// objectName. The tests aim for masking MC/DC coverage of the decisions of
// CorrelationsWindow.qml: the comment of a test names the decision and the
// conditions it covers. The decisions of CorrelationEditWindow are covered by
// tst_correlationeditwindow.qml, those of BaseWindow by tst_basewindow.qml.
//
// Not reachable through the user interface (set by the functions of the
// window): openDelete() while the window is hidden or without correlations
// (the table only requests a delete when it has rows), and the edit window or
// delete dialog open while the window itself is hidden (windowOpen and
// editOrDeleteOpen).
TestCase {
    id: testCase

    name: "CorrelationsWindow"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

    // The transient parent of the window (like the main window in the
    // application) with a stand-in for the input parameter table of the main
    // window (tableView of the window: the New button needs two input
    // parameters)
    ParentWindow {
        id: parentWindow

        visible: true

        TableView {
            id: inputTable

            anchors.fill: parent
            model: calculation.inputItemModel()
            selectionModel: calculation.inputSelectionModel()
            delegate: Item {
                implicitWidth: 60
                implicitHeight: 20

                Text { text: display ?? "" }
            }
        }
    }

    // Without settings for the window position (it isn't stored). The column
    // widths are stored in the settings of the tests (tst_qml.cpp).
    Component {
        id: windowComponent

        CorrelationsWindow {
            transientParent: parentWindow
            tableView: inputTable
            settingsObject: null
        }
    }

    // Used to add the input parameters and correlations to the models
    InputParameter {
        id: fixture
    }

    Correlation {
        id: correlationFixture
    }

    OutputParameter {
        id: outputFixture
    }

    // The settings of the Monte Carlo simulation, restored after each test
    // (they're shared by all test files)
    property var initialSettings: ({})

    // ---------------------------------------------------------------- helpers

    function initTestCase() {
        testCase.initialSettings = {
            monteCarloDigits: appSettings.monteCarloDigits,
            monteCarloMaxNumOfBatches: appSettings.monteCarloMaxNumOfBatches
        }
    }

    function cleanup() {
        // Also after a failed test
        if ( calculation.monteCarloRunning ) {
            calculation.stopAllMonteCarlo()
            tryVerify( () => !calculation.monteCarloRunning, 30000 )
        }
        appSettings.setMonteCarloDigits(
            testCase.initialSettings.monteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            testCase.initialSettings.monteCarloMaxNumOfBatches )
    }

    function init() {
        calculation.newProject()
        tryCompare( inputTable, "rows", 0 )
        compare( calculation.correlationItemModel().rowCount(), 0 )
        for ( let name of [ "A1", "A2", "A3" ] ) {
            addParameter( name )
        }
    }

    function addParameter( name ) {
        fixture.setName( name )
        fixture.setUnit( "m" )
        fixture.setNominalValue( 2 )
        fixture.setStdUncertainty( 0.5 )
        fixture.setDistribution( "normal" )
        const rows = inputTable.rows
        calculation.addInputParameter( fixture )
        tryCompare( inputTable, "rows", rows + 1 )
    }

    function addCorrelation( a, b, coef ) {
        correlationFixture.setInputParameterAByName( a )
        correlationFixture.setInputParameterBByName( b )
        correlationFixture.setCorrelation( coef )
        const model = calculation.correlationItemModel()
        const rows = model.rowCount()
        calculation.addCorrelation( correlationFixture )
        tryVerify( () => model.rowCount() === rows + 1 )
    }

    function createWindow() {
        const w = createTemporaryObject( windowComponent, testCase )
        verify( w )
        return w
    }

    function focusTableCell( w, row, column ) {
        // Make the cell current and give the table the focus (like a user
        // clicking the cell)
        const table = helpers.item( w, "correlationsTable" )
        const rows = calculation.correlationItemModel().rowCount()
        tryCompare( table, "rows", rows )
        table.selectionModel.setCurrentIndex(
            table.tableView.index( row, column ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        tryCompare( table.tableView, "currentRow", row )
        tryCompare( table.tableView, "currentColumn", column )
        table.tableView.forceActiveFocus()
        tryVerify( () => table.tableView.activeFocus )
        return table
    }

    // ------------------------------------------------------ title and opening

    function test_title() {
        const w = createWindow()
        compare( w.windowTitle, "Input parameter correlations" )
        compare( w.titleBar.title, "Input parameter correlations" )
    }

    // onVisibleChanged, visible true: the New button gets the focus
    function test_open() {
        const w = createWindow()
        helpers.openWindow( w )
        const button = helpers.item( w, "addCorrelationButton" )
        tryVerify( () => button.activeFocus )
    }

    // addCorrelationButton.enabled: tableView.rows > 1 (the input parameter
    // table) with toolTipText: enabled ? tipNewCorrelation :
    // tipAdd2InputParamFirst
    function test_addEnabled_data() {
        return [
            { tag: "oneInputParameter", inputs: 1, enabled: false,
              toolTip: Properties.tipAdd2InputParamFirst },
            { tag: "twoInputParameters", inputs: 2, enabled: true,
              toolTip: Properties.tipNewCorrelation }
        ]
    }

    function test_addEnabled( data ) {
        calculation.newProject()
        tryCompare( inputTable, "rows", 0 )
        for ( let i = 1; i <= data.inputs; ++i ) {
            addParameter( "B" + i )
        }
        const w = createWindow()
        // Not helpers.openWindow(): the disabled New button can't take the
        // focus
        w.show()
        tryVerify( () => w.visible && w.active )
        const button = helpers.item( w, "addCorrelationButton" )
        compare( button.enabled, data.enabled )
        compare( button.toolTipText, data.toolTip )
    }

    // The lock symbol of the correlations table: in the first column of the
    // header, and of the correlation A1-A2 while the simulation of
    // Y1 = A1 + A2 runs (also when its row isn't selected)
    function test_lockSymbols() {
        addCorrelation( "A1", "A2", 0.5 )
        addCorrelation( "A2", "A3", 0.2 )       // selected
        outputFixture.setName( "Y1" )
        outputFixture.setFormula( "A1 + A2" )
        outputFixture.setConfidence( 0.95 )
        calculation.addOutputParameter( outputFixture )
        tryVerify( () => calculation.outputValid )
        const w = createWindow()
        helpers.openWindow( w )
        const table = helpers.item( w, "correlationsTable" )
        tryCompare( table, "rows", 2 )

        const header = helpers.item( table, "headerView" )
        for ( let column of [ 0, 1 ] ) {
            let c = null
            tryVerify( () => ( c = header.itemAtCell( Qt.point( column, 0 ) ) )
                             !== null )
            const icon = helpers.item( c, "headerIcon" )
            compare( icon.visible, column === 0 )
            if ( column === 0 ) {
                compare( icon.text, Properties.lockIcon )
            }
        }
        checkLockSymbols( table, [ false, false ] )

        // Settings for a long simulation, stopped before it converges
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        verify( calculation.runMonteCarlo() )
        checkLockSymbols( table, [ true, false ] )

        calculation.stopAllMonteCarlo()
        tryVerify( () => !calculation.monteCarloRunning, 30000 )
        checkLockSymbols( table, [ false, false ] )
    }

    function checkLockSymbols( table, locked ) {
        // Whether the rows are locked: only these show a symbol
        for ( let row = 0; row < locked.length; ++row ) {
            let c = null
            tryVerify( () => ( c = table.tableView.itemAtCell(
                                   Qt.point( 0, row ) ) ) !== null )
            tryCompare( c, "locked", locked[ row ] )
            compare( helpers.item( c, "validRectangle" ).visible,
                     locked[ row ] )
            if ( locked[ row ] ) {
                compare( c.icon, Properties.lockIcon )
            }
        }
    }

    // A locked correlation can't be edited or deleted: correlationsTable.locked
    // and openDelete(), !Properties.correlationLocked (Return and Delete on
    // the locked correlation A1-A2 and on A2-A3, while Y1 = A1 + A2 runs).
    // Adding a correlation remains possible.
    function test_lockedCorrelation_data() {
        return [
            { tag: "editLocked", row: 0, key: Qt.Key_Return, window: "" },
            { tag: "deleteLocked", row: 0, key: Qt.Key_Delete, window: "" },
            { tag: "editNotLocked", row: 1, key: Qt.Key_Return,
              window: "editCorrelation" },
            { tag: "deleteNotLocked", row: 1, key: Qt.Key_Delete,
              window: "deleteCorrelation" }
        ]
    }

    function test_lockedCorrelation( data ) {
        addCorrelation( "A1", "A2", 0.5 )
        addCorrelation( "A2", "A3", 0.2 )
        outputFixture.setName( "Y1" )
        outputFixture.setFormula( "A1 + A2" )
        outputFixture.setConfidence( 0.95 )
        calculation.addOutputParameter( outputFixture )
        tryVerify( () => calculation.outputValid )
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        verify( calculation.runMonteCarlo() )

        const w = createWindow()
        helpers.openWindow( w )
        const table = focusTableCell( w, data.row, 0 )
        compare( table.locked, data.row === 0 )
        verify( helpers.item( w, "addCorrelationButton" ).enabled )
        keyClick( data.key )
        if ( data.window !== "" ) {
            const opened = helpers.item( w, data.window )
            tryVerify( () => opened.visible )
        }
        else {
            wait( 50 )
            verify( !w.editOrDeleteOpen )
        }
    }

    // Escape (onEscapePressed of the container) and the Close button hide the
    // window (close())
    function test_escapeAndClose() {
        const w = createWindow()
        helpers.openWindow( w )
        keyClick( Qt.Key_Escape )
        tryVerify( () => !w.visible )

        helpers.openWindow( w )
        mouseClick( helpers.item( w, "closeButton" ) )
        tryVerify( () => !w.visible )
    }

    // ---------------------------------------------------- keyboard navigation

    // correlationAvailable: correlationsTable.rows > 0, in
    // addCorrelationButton KeyNavigation.tab: correlationAvailable ?
    // correlationsTable : closeButton
    function test_tabFromAddButton_data() {
        return [
            { tag: "noCorrelations", correlations: false,
              target: "closeButton" },
            { tag: "correlations", correlations: true,
              target: "correlationsTable" }
        ]
    }

    function test_tabFromAddButton( data ) {
        if ( data.correlations ) {
            addCorrelation( "A1", "A2", 0.5 )
        }
        const w = createWindow()
        helpers.openWindow( w )
        compare( w.correlationAvailable, data.correlations )
        const button = helpers.item( w, "addCorrelationButton" )
        tryVerify( () => button.activeFocus )
        keyClick( Qt.Key_Tab )
        const target = helpers.item( w, data.target )
        tryVerify( () => target.activeFocus )
    }

    // closeButton KeyNavigation.backtab: correlationAvailable ?
    // correlationsTable : addCorrelationButton
    function test_backtabFromCloseButton_data() {
        return [
            { tag: "noCorrelations", correlations: false,
              target: "addCorrelationButton" },
            { tag: "correlations", correlations: true,
              target: "correlationsTable" }
        ]
    }

    function test_backtabFromCloseButton( data ) {
        if ( data.correlations ) {
            addCorrelation( "A1", "A2", 0.5 )
        }
        const w = createWindow()
        helpers.openWindow( w )
        compare( w.correlationAvailable, data.correlations )
        const closeButton = helpers.item( w, "closeButton" )
        closeButton.forceActiveFocus()
        tryVerify( () => closeButton.activeFocus )
        keyClick( Qt.Key_Backtab )
        const target = helpers.item( w, data.target )
        tryVerify( () => target.activeFocus )
    }

    // Leaving the table with the keyboard: Tab and Right on the last column
    // go to the Close button (rightKeyFocusTarget), Backtab and Left on the
    // first column go to the New button (leftKeyFocusTarget). Regression
    // test: the targets weren't set, so the focus stayed in the table and
    // could only leave it with Up and Down.
    function test_leaveTable_data() {
        return [
            { tag: "tab", key: Qt.Key_Tab, column: 2,
              target: "closeButton" },
            { tag: "right", key: Qt.Key_Right, column: 2,
              target: "closeButton" },
            { tag: "backtab", key: Qt.Key_Backtab, column: 0,
              target: "addCorrelationButton" },
            { tag: "left", key: Qt.Key_Left, column: 0,
              target: "addCorrelationButton" }
        ]
    }

    function test_leaveTable( data ) {
        addCorrelation( "A1", "A2", 0.5 )
        const w = createWindow()
        helpers.openWindow( w )
        focusTableCell( w, 0, data.column )
        keyClick( data.key )
        const target = helpers.item( w, data.target )
        tryVerify( () => target.activeFocus )
    }

    // --------------------------------------------------- add, edit and delete

    // The New button opens the edit window in add mode (openCorrelation(
    // false )), saving adds a correlation and the window stays open
    function test_addCorrelation() {
        const w = createWindow()
        helpers.openWindow( w )
        mouseClick( helpers.item( w, "addCorrelationButton" ) )
        const editWindow = helpers.item( w, "editCorrelation" )
        tryVerify( () => editWindow.visible && editWindow.active )
        verify( !editWindow.edit )
        compare( editWindow.paramA, "A1" )
        compare( editWindow.paramB, "A2" )
        mouseClick( helpers.item( editWindow, "saveButton" ) )
        tryVerify( () => !editWindow.visible )
        tryCompare( helpers.item( w, "correlationsTable" ), "rows", 1 )
        verify( w.visible )
    }

    // The edit key on a cell of the table opens the edit window in edit mode
    // (editDelegate: requestEdit()) with the selected correlation
    function test_editCorrelation() {
        addCorrelation( "A1", "A3", 0.5 )
        const w = createWindow()
        helpers.openWindow( w )
        focusTableCell( w, 0, 2 )
        keyClick( Qt.Key_Return )
        const editWindow = helpers.item( w, "editCorrelation" )
        tryVerify( () => editWindow.visible && editWindow.active )
        verify( editWindow.edit )
        compare( editWindow.paramA, "A1" )
        compare( editWindow.paramB, "A3" )
        compare( editWindow.coef, "0.5" )
    }

    // Regression test: the arrow keys work again after closing the edit window
    // (on Windows, the table ignored them because its editor wasn't closed)
    function test_navigationAfterEdit() {
        addCorrelation( "A1", "A2", 0.5 )
        addCorrelation( "A1", "A3", 0.5 )
        const w = createWindow()
        helpers.openWindow( w )
        focusTableCell( w, 0, 2 )
        keyClick( Qt.Key_Return )
        const editWindow = helpers.item( w, "editCorrelation" )
        tryVerify( () => editWindow.visible && editWindow.active )
        keyClick( Qt.Key_Escape )
        tryVerify( () => !editWindow.visible )
        helpers.reactivate( w )
        const tv = helpers.item( w, "correlationsTable" ).tableView
        tryVerify( () => tv.activeFocus )
        keyClick( Qt.Key_Down )
        compare( tv.currentRow, 1 )
    }

    // The Delete key on the table opens the delete dialog with the selected
    // correlation (openDelete(), visible && correlationAvailable true),
    // deleting removes it
    function test_deleteCorrelation() {
        addCorrelation( "A1", "A2", 0.5 )
        const w = createWindow()
        helpers.openWindow( w )
        const table = focusTableCell( w, 0, 0 )
        keyClick( Qt.Key_Delete )
        const dialog = helpers.item( w, "deleteCorrelation" )
        tryVerify( () => dialog.visible && dialog.active )
        compare( dialog.paramA, "A1" )
        compare( dialog.paramB, "A2" )
        mouseClick( dialog.primaryButton )
        tryVerify( () => !dialog.visible )
        tryCompare( table, "rows", 0 )
        verify( w.visible )
    }

    // openDelete(): control.visible && correlationAvailable (masking MC/DC:
    // both true, each condition false)
    function test_openDelete_data() {
        return [
            { tag: "available", show: true, correlations: true,
              opened: true },
            { tag: "windowHidden", show: false, correlations: true,
              opened: false },
            { tag: "noCorrelations", show: true, correlations: false,
              opened: false }
        ]
    }

    function test_openDelete( data ) {
        if ( data.correlations ) {
            addCorrelation( "A1", "A2", 0.5 )
        }
        const w = createWindow()
        if ( data.show ) {
            helpers.openWindow( w )
        }
        tryCompare( w, "correlationAvailable", data.correlations )
        w.openDelete()
        const dialog = helpers.item( w, "deleteCorrelation" )
        if ( data.opened ) {
            tryVerify( () => dialog.visible )
        }
        else {
            wait( 50 )
            verify( !dialog.visible )
        }
    }

    // ---------------------------------------- windowOpen and editOrDeleteOpen

    // windowOpen: control.visible || editCorrelation.visible ||
    // deleteCorrelation.visible and editOrDeleteOpen: editCorrelation.visible
    // || deleteCorrelation.visible (masking MC/DC: each condition true, all
    // false). The edit window and delete dialog are opened while the window
    // itself is hidden (not possible in the application).
    function test_openFlags_data() {
        return [
            { tag: "nothingOpen", open: "", windowOpen: false,
              editOrDeleteOpen: false },
            { tag: "windowOnly", open: "window", windowOpen: true,
              editOrDeleteOpen: false },
            { tag: "editOnly", open: "edit", windowOpen: true,
              editOrDeleteOpen: true },
            { tag: "deleteOnly", open: "delete", windowOpen: true,
              editOrDeleteOpen: true }
        ]
    }

    function test_openFlags( data ) {
        addCorrelation( "A1", "A2", 0.5 )
        const w = createWindow()
        const editWindow = helpers.item( w, "editCorrelation" )
        const dialog = helpers.item( w, "deleteCorrelation" )
        if ( data.open === "window" ) {
            helpers.openWindow( w )
        }
        else if ( data.open === "edit" ) {
            w.openCorrelation( false )
            tryVerify( () => editWindow.visible )
        }
        else if ( data.open === "delete" ) {
            dialog.show()
            tryVerify( () => dialog.visible )
        }
        compare( w.visible, data.open === "window" )
        compare( w.windowOpen, data.windowOpen )
        compare( w.editOrDeleteOpen, data.editOrDeleteOpen )
    }

    // ---------------------------------------------------------- column widths

    // storeCorrelationColumnWidths(): columnWidth( i ) > 0 true and false (a
    // hidden column keeps its stored width), read back with
    // getCorrelationColumnWidth()
    function test_storeColumnWidths() {
        const w = createWindow()
        // Stand-ins for the table view (columns and columnWidth())
        const widths = [ 120, 80, 60 ]
        w.storeCorrelationColumnWidths( {
            columns: 3,
            columnWidth: ( i ) => widths[ i ]
        } )
        const newWidths = [ 100, 0, 50 ]
        w.storeCorrelationColumnWidths( {
            columns: 3,
            columnWidth: ( i ) => newWidths[ i ]
        } )
        compare( w.getCorrelationColumnWidth( 0 ), 100 )
        compare( w.getCorrelationColumnWidth( 1 ), 80 )
        compare( w.getCorrelationColumnWidth( 2 ), 50 )
    }
}
