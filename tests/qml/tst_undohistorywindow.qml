// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of UndoHistoryWindow, through its public interface and the
// user interface (mouse/keyboard) with the real undo stack of the
// calculation. The internal items are found by their objectName. The tests
// aim for masking MC/DC coverage of the decisions of UndoHistoryWindow.qml:
// the comment of a test names the decision and the conditions it covers. The
// decisions of BaseWindow are covered by tst_basewindow.qml.
//
// Not covered: restoreState() with monteCarloRunning true (the window can't
// be opened while a simulation runs). restoreState() with row === undoCursor
// (called by syncSelection()) has no observable effect of its own:
// UndoStack::restoreState() ignores the cursor position as well.
TestCase {
    id: testCase

    name: "UndoHistoryWindow"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

    // The transient parent of the window (like the main window in the
    // application)
    ParentWindow {
        id: parentWindow

        visible: true
    }

    // Without settings (the window position isn't stored)
    Component {
        id: windowComponent

        UndoHistoryWindow {
            transientParent: parentWindow
            settingsObject: null
        }
    }

    // Used to add input parameters (each one a step of the undo stack)
    InputParameter {
        id: fixture
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        calculation.newProject()
        compare( calculation.undoCursor, 0 )
        verify( !Properties.undoRedoLocked )
    }

    function addParameter( name ) {
        fixture.setName( name )
        fixture.setUnit( "m" )
        fixture.setNominalValue( 2 )
        fixture.setStdUncertainty( 0.5 )
        fixture.setDistribution( "normal" )
        const cursor = calculation.undoCursor
        calculation.addInputParameter( fixture )
        compare( calculation.undoCursor, cursor + 1 )
    }

    function inputCount() {
        return calculation.inputItemModel().rowCount()
    }

    function setState( state ) {
        // The undo/redo state: neither, undoOnly, redoOnly or both (undo and
        // redo available). Set before the window is created.
        if ( state === "undoOnly" ) {
            addParameter( "X1" )
        }
        else if ( state === "redoOnly" ) {
            addParameter( "X1" )
            calculation.undo()
        }
        else if ( state === "both" ) {
            addParameter( "X1" )
            addParameter( "X2" )
            calculation.undo()
        }
        compare( Properties.canUndo, state === "undoOnly" || state === "both" )
        compare( Properties.canRedo, state === "redoOnly" || state === "both" )
    }

    function openWindow() {
        // Shown with the focus on the table and the current row at the undo
        // cursor (syncSelection())
        const w = createTemporaryObject( windowComponent, testCase )
        verify( w )
        helpers.openWindow( w )
        const table = helpers.item( w, "undoHistoryTable" )
        tryCompare( table.tableView, "currentRow", calculation.undoCursor )
        return w
    }

    function focusTable( w ) {
        const table = helpers.item( w, "undoHistoryTable" )
        table.tableView.forceActiveFocus()
        tryVerify( () => table.tableView.activeFocus )
        return table
    }

    function focusItem( w, objectName ) {
        const item = helpers.item( w, objectName )
        item.forceActiveFocus()
        tryVerify( () => item.activeFocus )
        return item
    }

    function verifyFocus( w, objectName, key ) {
        const target = helpers.item( w, objectName )
        tryVerify( () => target.activeFocus, 5000,
                   "key " + key + ": focus on " + objectName )
    }

    // --------------------------------------------------- opening and contents

    // onVisibleChanged, visible true: the table gets the focus, the current
    // row is the undo cursor
    function test_open() {
        setState( "both" )
        const w = openWindow()
        const table = helpers.item( w, "undoHistoryTable" )
        verify( table.activeFocus )
        compare( table.tableView.currentRow, 1 )
    }

    // The rows: the initial state and the steps of the undo stack
    function test_rows() {
        setState( "both" )
        const w = openWindow()
        const table = helpers.item( w, "undoHistoryTable" )
        compare( table.rows, 3 )
        const model = calculation.undoHistoryModel()
        compare( model.data( model.index( 0, 0 ) ), "[Initial state]" )
        compare( model.data( model.index( 1, 0 ) ), "Add input parameter X1" )
        compare( model.data( model.index( 2, 0 ) ), "Add input parameter X2" )
    }

    // Escape (onEscapePressed of the container) and the Close button hide the
    // window (close())
    function test_escapeAndClose() {
        const w = openWindow()
        keyClick( Qt.Key_Escape )
        tryVerify( () => !w.visible )

        helpers.openWindow( w )
        mouseClick( helpers.item( w, "closeButton" ) )
        tryVerify( () => !w.visible )
    }

    // -------------------------------------- the selection and the undo cursor

    // syncSelection() (undoCursorChanged): the current row follows the undo
    // cursor for the Undo and Redo buttons and an undo outside the window
    // (e.g. the Edit menu)
    function test_selectionFollowsCursor() {
        addParameter( "X1" )
        addParameter( "X2" )
        const w = openWindow()
        const table = helpers.item( w, "undoHistoryTable" )
        compare( table.tableView.currentRow, 2 )

        mouseClick( helpers.item( w, "undoButton" ) )
        tryCompare( calculation, "undoCursor", 1 )
        tryCompare( table.tableView, "currentRow", 1 )
        compare( inputCount(), 1 )

        mouseClick( helpers.item( w, "redoButton" ) )
        tryCompare( calculation, "undoCursor", 2 )
        tryCompare( table.tableView, "currentRow", 2 )
        compare( inputCount(), 2 )

        calculation.undo()
        tryCompare( table.tableView, "currentRow", 1 )
        // Not restored to the previous row by restoreState()
        wait( 100 )
        compare( calculation.undoCursor, 1 )
        compare( inputCount(), 1 )
    }

    // restoreState() (currentRowChanged): row !== undoCursor true, the state
    // of the chosen row is restored. With Up from the last row and with a
    // click on the first row (the initial state).
    function test_restoreState_data() {
        return [
            { tag: "upKey", click: false, cursor: 1, inputs: 1 },
            { tag: "clickInitialState", click: true, cursor: 0, inputs: 0 }
        ]
    }

    function test_restoreState( data ) {
        addParameter( "X1" )
        addParameter( "X2" )
        const w = openWindow()
        const table = focusTable( w )
        if ( data.click ) {
            const cell = table.tableView.itemAtCell( Qt.point( 0, 0 ) )
            verify( cell )
            mouseClick( cell )
        }
        else {
            keyClick( Qt.Key_Up )
        }
        tryCompare( table.tableView, "currentRow", data.cursor )
        tryCompare( calculation, "undoCursor", data.cursor )
        compare( inputCount(), data.inputs )
    }

    // ---------------------------------------------------------------- buttons

    // undoButton.enabled: Properties.canUndo, redoButton.enabled:
    // Properties.canRedo
    function test_buttonsEnabled_data() {
        return [
            { tag: "neither", state: "neither", undo: false, redo: false },
            { tag: "undoOnly", state: "undoOnly", undo: true, redo: false },
            { tag: "redoOnly", state: "redoOnly", undo: false, redo: true },
            { tag: "both", state: "both", undo: true, redo: true }
        ]
    }

    function test_buttonsEnabled( data ) {
        setState( data.state )
        const w = openWindow()
        compare( helpers.item( w, "undoButton" ).enabled, data.undo )
        compare( helpers.item( w, "redoButton" ).enabled, data.redo )
    }

    // ---------------------------------------------------- keyboard navigation

    // Leaving the table forward: downKeyFocusTarget and rightKeyFocusTarget,
    // undoButton.enabled ? undoButton : ( redoButton.enabled ? redoButton :
    // closeButton ) (all outcomes). Tab and Right on any row (the table has
    // one column), Down on the last row (only when the undo cursor is at the
    // last row: moving the current row restores a state).
    function test_leaveTableForward_data() {
        return [
            { tag: "undoEnabled", state: "undoOnly", down: true,
              target: "undoButton" },
            { tag: "redoEnabled", state: "redoOnly", down: false,
              target: "redoButton" },
            { tag: "noneEnabled", state: "neither", down: true,
              target: "closeButton" }
        ]
    }

    function test_leaveTableForward( data ) {
        setState( data.state )
        const w = openWindow()
        let keys = [ Qt.Key_Tab, Qt.Key_Right ]
        if ( data.down ) {
            keys.push( Qt.Key_Down )
        }
        for ( let key of keys ) {
            focusTable( w )
            keyClick( key )
            verifyFocus( w, data.target, key )
        }
        // The state isn't changed
        compare( Properties.canUndo, data.state === "undoOnly" )
        compare( Properties.canRedo, data.state === "redoOnly" )
    }

    // Leaving the table backward: upKeyFocusTarget and leftKeyFocusTarget
    // (closeButton). Backtab and Left on any row, Up on the first row.
    function test_leaveTableBackward() {
        setState( "neither" )
        const w = openWindow()
        for ( let key of [ Qt.Key_Backtab, Qt.Key_Left, Qt.Key_Up ] ) {
            focusTable( w )
            keyClick( key )
            verifyFocus( w, "closeButton", key )
        }
    }

    // undoButton KeyNavigation.tab (and down): redoButton.enabled ?
    // redoButton : closeButton
    function test_tabFromUndo_data() {
        return [
            { tag: "redoEnabled", state: "both", target: "redoButton" },
            { tag: "redoDisabled", state: "undoOnly", target: "closeButton" }
        ]
    }

    function test_tabFromUndo( data ) {
        setState( data.state )
        const w = openWindow()
        for ( let key of [ Qt.Key_Tab, Qt.Key_Down ] ) {
            focusItem( w, "undoButton" )
            keyClick( key )
            verifyFocus( w, data.target, key )
        }
    }

    // redoButton KeyNavigation.backtab (and up): undoButton.enabled ?
    // undoButton : undoHistoryTable
    function test_backtabFromRedo_data() {
        return [
            { tag: "undoEnabled", state: "both", target: "undoButton" },
            { tag: "undoDisabled", state: "redoOnly",
              target: "undoHistoryTable" }
        ]
    }

    function test_backtabFromRedo( data ) {
        setState( data.state )
        const w = openWindow()
        for ( let key of [ Qt.Key_Backtab, Qt.Key_Up ] ) {
            focusItem( w, "redoButton" )
            keyClick( key )
            verifyFocus( w, data.target, key )
        }
    }

    // Regression test: Return on a button, which loses the focus when nothing
    // is left to undo or redo. leaveDisabledButton(): focus && !enabled of
    // undoButton or redoButton (masking MC/DC: each button disabled with the
    // focus, still enabled with the focus, and disabled without the focus).
    function test_disabledButtonFocus_data() {
        return [
            { tag: "undoDisabled", button: "undoButton", undoFirst: 0,
              steps: 2, target: "undoHistoryTable" },
            { tag: "undoEnabled", button: "undoButton", undoFirst: 0,
              steps: 1, target: "undoButton" },
            { tag: "redoDisabled", button: "redoButton", undoFirst: 2,
              steps: 2, target: "undoHistoryTable" },
            { tag: "redoEnabled", button: "redoButton", undoFirst: 2,
              steps: 1, target: "redoButton" },
            { tag: "otherFocus", button: "closeButton", undoFirst: 0,
              steps: 0, target: "closeButton" }
        ]
    }

    function test_disabledButtonFocus( data ) {
        addParameter( "X1" )
        addParameter( "X2" )
        for ( let i = 0; i < data.undoFirst; ++i ) {
            calculation.undo()
        }
        const w = openWindow()
        focusItem( w, data.button )
        for ( let i = 0; i < data.steps; ++i ) {
            keyClick( Qt.Key_Return )
        }
        if ( data.steps === 0 ) {
            // Undone outside the window, the focus isn't on a disabled button
            calculation.undo()
            calculation.undo()
            verify( !helpers.item( w, "undoButton" ).enabled )
        }
        wait( 50 )
        verifyFocus( w, data.target, "Return" )
    }

    // closeButton KeyNavigation.backtab (and up): redoButton.enabled ?
    // redoButton : ( undoButton.enabled ? undoButton : undoHistoryTable ) (all
    // outcomes) and KeyNavigation.tab (and down): undoHistoryTable
    function test_navigationFromClose_data() {
        return [
            { tag: "redoEnabled", state: "both", target: "redoButton" },
            { tag: "undoEnabled", state: "undoOnly", target: "undoButton" },
            { tag: "noneEnabled", state: "neither",
              target: "undoHistoryTable" }
        ]
    }

    function test_navigationFromClose( data ) {
        setState( data.state )
        const w = openWindow()
        for ( let key of [ Qt.Key_Backtab, Qt.Key_Up ] ) {
            focusItem( w, "closeButton" )
            keyClick( key )
            verifyFocus( w, data.target, key )
        }
        for ( let key of [ Qt.Key_Tab, Qt.Key_Down ] ) {
            focusItem( w, "closeButton" )
            keyClick( key )
            verifyFocus( w, "undoHistoryTable", key )
        }
    }
}
