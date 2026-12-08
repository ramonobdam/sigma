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
// Known bugs are tested in the test_bug_* functions, marked with
// expectFailContinue().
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

    // ---------------------------------------------------------------- helpers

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

    // Bug: Tab (or Right) on the last column and Backtab (or Left) on the
    // first column of the table keep the focus in the table, so the keyboard
    // focus can only leave it with Up and Down. The table doesn't set
    // rightKeyFocusTarget and leftKeyFocusTarget (the default is the table
    // itself), while the New and Close buttons do lead to the table.
    function test_bug_tabLeavesTable() {
        addCorrelation( "A1", "A2", 0.5 )
        const w = createWindow()
        helpers.openWindow( w )
        const closeButton = helpers.item( w, "closeButton" )
        const addButton = helpers.item( w, "addCorrelationButton" )

        focusTableCell( w, 0, 2 )
        keyClick( Qt.Key_Tab )
        wait( 50 )
        expectFailContinue( "", "Tab on the last column stays in the table" )
        verify( closeButton.activeFocus )

        focusTableCell( w, 0, 0 )
        keyClick( Qt.Key_Backtab )
        wait( 50 )
        expectFailContinue( "",
                            "Backtab on the first column stays in the table" )
        verify( addButton.activeFocus )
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
    // (editDelegate: openCorrelation( true )) with the selected correlation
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
