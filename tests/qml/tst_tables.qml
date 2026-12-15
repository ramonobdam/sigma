// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of the tables: Table, SigmaTableView, TableDelegate and
// DefaultTableDelegate. A Table shows the real input parameter model and
// selection model (like the input table of the main window); two
// SigmaTableViews show a ListModel, to set the display and decoration of a
// cell freely. The internal items are found by their objectName. The tests
// aim for masking MC/DC coverage of the decisions of the tables: the comment
// of a test names the decision and the conditions it covers.
//
// Not reachable (masked): activeFocus in the key handling of SigmaTableView
// (the keys only reach the table when it has the focus), and
// item !== null && item.hovered in determineHoveredRow() on its own (only the
// resulting hovered row is checked).
//
// Not covered: the purely visual bindings (border colours, animations), the
// scroll bars, resizing the columns and the column widths (columnWidthProvider,
// covered by the windows that store them).
TestCase {
    id: testCase

    name: "Tables"
    when: windowShown

    // The settings of the Monte Carlo simulation, restored after the tests
    // (they're shared by all test files)
    property var initialSettings: ({})

    // The number of edit delegates created by the Table (opening the edit
    // window in the application)
    property int editCount: 0

    // The options of the delegates of scaleView
    property bool useScale: false
    property bool useStatus: false
    property bool useLocked: false

    // The window of the tables (like the main window in the application), with
    // the items that get the focus when the keys leave the table
    ParentWindow {
        id: parentWindow

        visible: true

        Item {
            id: upTarget

            width: 10
            height: 10
        }

        Item {
            id: downTarget

            x: 10
            width: 10
            height: 10
        }

        Item {
            id: leftTarget

            x: 20
            width: 10
            height: 10
        }

        Item {
            id: rightTarget

            x: 30
            width: 10
            height: 10
        }

        // The overlay of the window: the parent of the open context menus
        Item {
            id: overlayProbe

            readonly property Item overlay: Overlay.overlay
        }

        Item {
            x: 0
            y: 20
            width: 780
            height: 200

            Table {
                id: inputTable

                model: calculation.inputItemModel()
                selectionModel: calculation.inputSelectionModel()
                delegate: DefaultTableDelegate {
                    TableView.editDelegate: Component {
                        Item {
                            Component.onCompleted: testCase.editCount++
                        }
                    }
                }
                label: "input parameter"
                canDuplicate: true
                locked: Properties.inputLocked
                extra: "Correlations…"
                upKeyFocusTarget: upTarget
                downKeyFocusTarget: downTarget
                leftKeyFocusTarget: leftTarget
                rightKeyFocusTarget: rightTarget
            }
        }

        SigmaTableView {
            id: scaleView

            y: 240
            width: 300
            height: 60
            model: ListModel {
                id: scaleModel

                ListElement {
                    display: "1.5"; decoration: 2; locked: false; queued: false
                }
            }
            selectionModel: ItemSelectionModel {
                model: scaleModel
            }
            delegate: DefaultTableDelegate {
                useScale: testCase.useScale
                useStatus: testCase.useStatus
                useLocked: testCase.useLocked
            }
        }

        // Without a selection model, hover and context menu
        SigmaTableView {
            id: plainView

            y: 320
            width: 300
            height: 80
            model: ListModel {
                ListElement { display: "a"; decoration: 0 }
                ListElement { display: "b"; decoration: 0 }
            }
            delegate: DefaultTableDelegate {
                enableHover: false
                enableContextMenu: false
            }
        }
    }

    Component {
        id: spyComponent

        SignalSpy {}
    }

    // Used to add the parameters to the models
    InputParameter {
        id: inputFixture
    }

    OutputParameter {
        id: outputFixture
    }

    // ---------------------------------------------------------------- helpers

    function initTestCase() {
        testCase.initialSettings = {
            monteCarloDigits: appSettings.monteCarloDigits,
            monteCarloMaxNumOfBatches: appSettings.monteCarloMaxNumOfBatches
        }
    }

    function init() {
        stopSimulation()
        inputTable.tableView.closeEditor()
        inputTable.showHeader = true
        inputTable.extraEnabled = true
        testCase.editCount = 0
        testCase.useScale = false
        testCase.useStatus = false
        testCase.useLocked = false
        scaleModel.setProperty( 0, "display", "1.5" )
        scaleModel.setProperty( 0, "decoration", 2 )
        scaleModel.setProperty( 0, "locked", false )
        scaleModel.setProperty( 0, "queued", false )
        scaleView.selectionModel.clearCurrentIndex()
        verify( calculation.newProject() )
        tryCompare( inputTable, "rows", 0 )
        // Settings for a long simulation, stopped before it converges
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        moveMouseAway()
    }

    function cleanupTestCase() {
        stopSimulation()
        inputTable.tableView.closeEditor()
        appSettings.setMonteCarloDigits(
            testCase.initialSettings.monteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            testCase.initialSettings.monteCarloMaxNumOfBatches )
        calculation.newProject()
    }

    function stopSimulation() {
        if ( Properties.monteCarloRunning ) {
            calculation.stopAllMonteCarlo()
            tryVerify( () => !Properties.monteCarloRunning, 30000 )
        }
    }

    function addInputs( count ) {
        // The input parameters X1, X2, ...
        for ( let i = 1; i <= count; ++i ) {
            inputFixture.setName( "X" + i )
            inputFixture.setUnit( "m" )
            inputFixture.setNominalValue( 2 )
            inputFixture.setStdUncertainty( 0.5 )
            inputFixture.setDistribution( "normal" )
            calculation.addInputParameter( inputFixture )
        }
        tryCompare( inputTable, "rows", count )
    }

    function startSimulation() {
        // Locks the input parameter X1, which is needed
        outputFixture.setName( "Y1" )
        outputFixture.setFormula( "X1 * 2" )
        outputFixture.setUnit( "m" )
        outputFixture.setConfidence( 0.95 )
        calculation.addOutputParameter( outputFixture )
        tryVerify( () => calculation.outputValid )
        calculation.runMonteCarlo()
        tryVerify( () => Properties.outputLocked )
    }

    function spy( target, signalName ) {
        const s = createTemporaryObject( spyComponent, testCase,
                                         { target: target,
                                           signalName: signalName } )
        verify( s )
        return s
    }

    function item( parent, objectName ) {
        const i = findChild( parent, objectName )
        verify( i, objectName )
        return i
    }

    function cell( view, row, column ) {
        // The delegate of the cell
        let c = null
        tryVerify( () => ( c = view.itemAtCell( Qt.point( column, row ) ) )
                         !== null, 5000, "cell " + row + "," + column )
        return c
    }

    function focusCell( row, column ) {
        // Make the cell of the input table current and give the table the
        // focus (like a user clicking the cell)
        const tv = inputTable.tableView
        inputTable.selectionModel.setCurrentIndex(
            tv.index( row, column ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        tryCompare( tv, "currentRow", row )
        tryCompare( tv, "currentColumn", column )
        tv.forceActiveFocus()
        tryVerify( () => tv.activeFocus )
    }

    function moveMouseAway() {
        // Outside all tables
        mouseMove( parentWindow.contentItem, 790, 590 )
    }

    function visibleItem( parent, objectName ) {
        // The visible item with the objectName (the items of the open context
        // menus are in the overlay, closed menus are hidden)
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

    function openContextMenu( view, row, column ) {
        // Right-click the cell
        const c = cell( view, row, column )
        mouseClick( c, c.width / 2, c.height / 2, Qt.RightButton )
    }

    function menuItem( objectName ) {
        // The item of the open context menu
        let i = null
        tryVerify( () => ( i = visibleItem( overlayProbe.overlay,
                                            objectName ) ) !== null,
                   5000, objectName )
        return i
    }

    function clickMenuItem( objectName ) {
        // After the menu is opened: during its enter transition the click can
        // fall outside the menu, which closes it without triggering the item
        const i = menuItem( objectName )
        tryVerify( () => i.menu.opened )
        mouseClick( i )
        tryVerify( () => visibleItem( overlayProbe.overlay, objectName )
                         === null )
    }

    // ------------------------------------------------ SigmaTableView: keys

    // The arrow keys and (back)tab (masking MC/DC of the second condition,
    // activeFocus is always true):
    // - Up: currentRow === 0 (to upKeyFocusTarget, or up in the table)
    // - Down: currentRow === rows - 1 (to downKeyFocusTarget, or down)
    // - Right or Tab: currentColumn === columns - 1 (to rightKeyFocusTarget,
    //   or right)
    // - Left or Backtab: currentColumn === 0 (to leftKeyFocusTarget, or left)
    // Tab and Backtab inside the table are left to TableView and the focus
    // chain, so they're only checked at the edge.
    function test_keys_data() {
        return [
            { tag: "upFirstRow", key: Qt.Key_Up, row: 0, column: 0,
              target: "up" },
            { tag: "upOtherRow", key: Qt.Key_Up, row: 1, column: 0,
              toRow: 0, toColumn: 0 },
            { tag: "downLastRow", key: Qt.Key_Down, row: 2, column: 0,
              target: "down" },
            { tag: "downOtherRow", key: Qt.Key_Down, row: 0, column: 0,
              toRow: 1, toColumn: 0 },
            { tag: "rightLastColumn", key: Qt.Key_Right, row: 0, column: 5,
              target: "right" },
            { tag: "rightOtherColumn", key: Qt.Key_Right, row: 0, column: 0,
              toRow: 0, toColumn: 1 },
            { tag: "tabLastColumn", key: Qt.Key_Tab, row: 0, column: 5,
              target: "right" },
            { tag: "leftFirstColumn", key: Qt.Key_Left, row: 0, column: 0,
              target: "left" },
            { tag: "leftOtherColumn", key: Qt.Key_Left, row: 0, column: 1,
              toRow: 0, toColumn: 0 },
            { tag: "backtabFirstColumn", key: Qt.Key_Backtab,
              modifiers: Qt.ShiftModifier, row: 0, column: 0,
              target: "left" }
        ]
    }

    function test_keys( data ) {
        const targets = { up: upTarget, down: downTarget, left: leftTarget,
                          right: rightTarget }
        addInputs( 3 )
        compare( inputTable.columns, 6 )
        focusCell( data.row, data.column )
        const tv = inputTable.tableView
        keyClick( data.key, data.modifiers ?? Qt.NoModifier )
        if ( data.target ) {
            tryVerify( () => targets[ data.target ].activeFocus )
        }
        else {
            tryCompare( tv, "currentRow", data.toRow )
            tryCompare( tv, "currentColumn", data.toColumn )
            verify( tv.activeFocus )
        }
    }

    // Regression test: all keys leave a table without rows (rows === 0), it
    // kept the focus without showing it
    function test_keysEmpty_data() {
        return [
            { tag: "up", key: Qt.Key_Up },
            { tag: "down", key: Qt.Key_Down },
            { tag: "right", key: Qt.Key_Right },
            { tag: "tab", key: Qt.Key_Tab, target: "right" },
            { tag: "left", key: Qt.Key_Left },
            { tag: "backtab", key: Qt.Key_Backtab,
              modifiers: Qt.ShiftModifier, target: "left" }
        ]
    }

    function test_keysEmpty( data ) {
        const targets = { up: upTarget, down: downTarget, left: leftTarget,
                          right: rightTarget }
        compare( inputTable.rows, 0 )
        inputTable.tableView.forceActiveFocus()
        tryVerify( () => inputTable.tableView.activeFocus )
        keyClick( data.key, data.modifiers ?? Qt.NoModifier )
        tryVerify( () => targets[ data.target ?? data.tag ].activeFocus )
    }

    // Regression test: a click only moves the focus to a table with a current
    // cell that shows it (keyNavigationEnabled: selectionModel !== null &&
    // rows > 0, both true and each false), and never to the header
    function test_clickFocus_data() {
        return [
            { tag: "cell", rows: 2, focus: true },
            { tag: "header", rows: 2, header: true, focus: false },
            { tag: "noRows", rows: 0, focus: false },
            { tag: "noSelectionModel", rows: 0, plain: true, focus: false }
        ]
    }

    function test_clickFocus( data ) {
        addInputs( data.rows )
        const view = data.plain ? plainView : inputTable.tableView
        upTarget.forceActiveFocus()
        verify( upTarget.activeFocus )
        if ( data.header ) {
            mouseClick( item( inputTable, "headerView" ), 20, 10 )
        }
        else {
            mouseClick( view, 20, 10 )
        }
        if ( data.focus ) {
            tryVerify( () => view.activeFocus )
        }
        else {
            wait( 50 )
            verify( upTarget.activeFocus )
        }
    }

    // Delete: rows > 0 (deleteRequested, forwarded by the Table, or nothing
    // without rows)
    function test_delete_data() {
        return [
            { tag: "rows", rows: 1, count: 1 },
            { tag: "noRows", rows: 0, count: 0 }
        ]
    }

    function test_delete( data ) {
        if ( data.rows > 0 ) {
            addInputs( data.rows )
            focusCell( 0, 0 )
        }
        else {
            inputTable.tableView.forceActiveFocus()
            tryVerify( () => inputTable.tableView.activeFocus )
        }
        const tableSpy = spy( inputTable, "deleteRequested" )
        keyClick( Qt.Key_Delete )
        compare( tableSpy.count, data.count )
    }

    // --------------------------------- SigmaTableView: current and hovered row

    // setCurrent(): selectionModel !== null (the current cell is set, or
    // nothing happens without a selection model)
    function test_setCurrent() {
        failOnWarning( /TypeError|ReferenceError/ )
        addInputs( 3 )
        inputTable.tableView.setCurrent( 1, 2 )
        tryCompare( inputTable.tableView, "currentRow", 1 )
        tryCompare( inputTable.tableView, "currentColumn", 2 )

        compare( plainView.selectionModel, null )
        plainView.setCurrent( 1, 0 )
        compare( plainView.currentRow, -1 )
    }

    // The hovered row (the HoverHandler of TableDelegate, setHoveredRow() and
    // determineHoveredRow()): onto a row, onto another row, out of the table
    function test_hoveredRow() {
        addInputs( 3 )
        const tv = inputTable.tableView
        compare( tv.hoveredRow, -1 )
        mouseMove( cell( tv, 0, 1 ) )
        tryCompare( tv, "hoveredRow", 0 )
        mouseMove( cell( tv, 2, 3 ) )
        tryCompare( tv, "hoveredRow", 2 )
        moveMouseAway()
        tryCompare( tv, "hoveredRow", -1 )
    }

    // The HoverHandler of TableDelegate: enabled: enableHover (false: the
    // hovered row isn't changed)
    function test_hoverDisabled() {
        mouseMove( cell( plainView, 1, 0 ) )
        wait( 50 )
        compare( plainView.hoveredRow, -1 )
    }

    // ---------------------------------------------------------- TableDelegate

    // color: currentRow ? colorBrand : ( hoveredRow ? colorTextHover :
    // colorTransparent ) (the current row, the hovered row, neither)
    function test_rowColor() {
        addInputs( 3 )
        focusCell( 0, 0 )
        const tv = inputTable.tableView
        mouseMove( cell( tv, 1, 0 ) )
        tryCompare( tv, "hoveredRow", 1 )
        for ( let column of [ 0, 3 ] ) {
            verify( Qt.colorEqual( cell( tv, 0, column ).color,
                                   Properties.colorBrand ), "current" )
            verify( Qt.colorEqual( cell( tv, 1, column ).color,
                                   Properties.colorTextHover ), "hovered" )
            verify( Qt.colorEqual( cell( tv, 2, column ).color,
                                   Properties.colorTransparent ), "neither" )
        }
    }

    // hasFocus: current && tv.activeFocus (both true, and each false), shown
    // by the border of the text box. Also for a locked row.
    function test_hasFocus_data() {
        return [
            { tag: "focus", row: 0, focusTable: true, running: false,
              hasFocus: true },
            { tag: "notCurrent", row: 1, focusTable: true, running: false,
              hasFocus: false },
            { tag: "tableNotFocused", row: 0, focusTable: false,
              running: false, hasFocus: false },
            { tag: "lockedRow", row: 0, focusTable: true, running: true,
              hasFocus: true }
        ]
    }

    function test_hasFocus( data ) {
        addInputs( 3 )
        if ( data.running ) {
            startSimulation()
        }
        focusCell( 0, 0 )
        if ( !data.focusTable ) {
            upTarget.forceActiveFocus()
            tryVerify( () => !inputTable.tableView.activeFocus )
        }
        const c = cell( inputTable.tableView, data.row, 0 )
        compare( c.hasFocus, data.hasFocus )
        compare( item( c, "textBox" ).border.width,
                 data.hasFocus ? Properties.borderWidth : 0 )
    }

    // Selecting rows with the mouse and the keyboard while the simulation of
    // X1 * 2 runs: from a row that isn't locked (X2) to the locked row (X1)
    // and back
    function test_selectLockedRow_data() {
        return [
            { tag: "mouse", mouse: true },
            { tag: "keyboard", mouse: false }
        ]
    }

    function test_selectLockedRow( data ) {
        addInputs( 3 )
        startSimulation()
        focusCell( 1, 0 )
        const tv = inputTable.tableView
        for ( let row of [ 0, 1 ] ) {
            if ( data.mouse ) {
                mouseClick( cell( tv, row, 0 ) )
            }
            else {
                keyClick( row === 0 ? Qt.Key_Up : Qt.Key_Down )
            }
            tryCompare( tv, "currentRow", row )
            compare( inputTable.locked, row === 0 )
            compare( cell( tv, row, 0 ).locked, row === 0 )
            tryCompare( cell( tv, row, 0 ), "hasFocus", true )
        }
        compare( testCase.editCount, 0 )
    }

    // The context menu of a cell while a simulation runs: Edit and Delete
    // depend on the clicked row (the delegate's locked), not on the row that
    // was current before. The extra item follows extraEnabled of the table.
    function test_contextMenu_locked_data() {
        return [
            { tag: "lockedRow", current: 1, row: 0, extraEnabled: true },
            { tag: "otherRow", current: 0, row: 1, extraEnabled: false }
        ]
    }

    function test_contextMenu_locked( data ) {
        addInputs( 3 )
        startSimulation()
        focusCell( data.current, 0 )
        inputTable.extraEnabled = data.extraEnabled
        openContextMenu( inputTable.tableView, data.row, 0 )
        const locked = data.row === 0
        verify( menuItem( "addNewItem" ).enabled )
        compare( menuItem( "editItem" ).enabled, !locked )
        compare( menuItem( "deleteItem" ).enabled, !locked )
        compare( menuItem( "extraItem" ).enabled, data.extraEnabled )
        const menu = menuItem( "editItem" ).menu
        menu.close()
        tryVerify( () => !menu.visible )
    }

    // The context menu: if ( enableContextMenu ) (the cell becomes current
    // and the menu shows the value of the cell, the label, parameter and
    // extra of the table; or no menu). The signals of the items are forwarded
    // by the TableView and the Table.
    function test_contextMenu_data() {
        return [
            { tag: "edit", item: "editItem", signal: "openRequested",
              edit: true },
            { tag: "addNew", item: "addNewItem", signal: "openRequested",
              edit: false },
            { tag: "duplicate", item: "duplicateItem",
              signal: "duplicateRequested" },
            { tag: "delete", item: "deleteItem", signal: "deleteRequested" },
            { tag: "extra", item: "extraItem", signal: "extraRequested" }
        ]
    }

    function test_contextMenu( data ) {
        addInputs( 3 )
        focusCell( 0, 0 )
        const tableSpy = spy( inputTable, data.signal )
        openContextMenu( inputTable.tableView, 1, 0 )
        tryCompare( inputTable.tableView, "currentRow", 1 )
        compare( menuItem( "copyItem" ).text, "Copy value 'X2'" )
        compare( menuItem( "addNewItem" ).text, "Add new input parameter…" )
        compare( menuItem( "editItem" ).text, "Edit…" )
        compare( menuItem( "extraItem" ).text, "Correlations…" )
        clickMenuItem( data.item )
        compare( tableSpy.count, 1 )
        if ( data.edit !== undefined ) {
            compare( tableSpy.signalArguments[ 0 ][ 0 ], data.edit )
        }
    }

    function test_contextMenuDisabled() {
        openContextMenu( plainView, 1, 0 )
        wait( 50 )
        compare( visibleItem( overlayProbe.overlay, "copyItem" ), null )
    }

    // --------------------------------------------------- DefaultTableDelegate

    // icon and validColor: decoration ? ... (valid and invalid), and the valid
    // icon and its separator: useStatus ? ... (shown or not)
    function test_valid_data() {
        return [
            { tag: "valid", useStatus: true, decoration: 1 },
            { tag: "invalid", useStatus: true, decoration: 0 },
            { tag: "noValid", useStatus: false, decoration: 1 }
        ]
    }

    function test_valid( data ) {
        testCase.useStatus = data.useStatus
        scaleModel.setProperty( 0, "decoration", data.decoration )
        const c = cell( scaleView, 0, 0 )
        tryCompare( c, "decoration", data.decoration )
        compare( c.icon, data.decoration ? Properties.validIcon :
                                           Properties.invalidIcon )
        verify( Qt.colorEqual( c.validColor,
                               data.decoration ? Properties.colorSuccess500 :
                                                 Properties.colorError500 ) )
        const validRectangle = item( c, "validRectangle" )
        compare( validRectangle.visible, data.useStatus )
        compare( validRectangle.width,
                 data.useStatus ? Properties.validIconWidth : 0 )
        compare( item( c, "separatorLeft" ).width,
                 data.useStatus ? Properties.borderWidth : 0 )
    }

    // The lock symbol. useIcon: useStatus || useLocked, showLock: useIcon &&
    // locked, showIcon: useStatus || showLock (masking MC/DC). The lock symbol
    // replaces the (in)valid icon. With only useLocked, the space of the icon
    // is reserved, but empty when the row isn't locked.
    function test_locked_data() {
        return [
            { tag: "validLocked", useStatus: true, useLocked: false,
              locked: true, reserved: true, shown: true },
            { tag: "validNotLocked", useStatus: true, useLocked: false,
              locked: false, reserved: true, shown: true },
            { tag: "lockedOnly", useStatus: false, useLocked: true,
              locked: true, reserved: true, shown: true },
            { tag: "lockedOnlyNotLocked", useStatus: false, useLocked: true,
              locked: false, reserved: true, shown: false },
            { tag: "noIconLocked", useStatus: false, useLocked: false,
              locked: true, reserved: false, shown: false }
        ]
    }

    function test_locked( data ) {
        testCase.useStatus = data.useStatus
        testCase.useLocked = data.useLocked
        scaleModel.setProperty( 0, "decoration", 1 )
        scaleModel.setProperty( 0, "locked", data.locked )
        const c = cell( scaleView, 0, 0 )
        tryCompare( c, "decoration", 1 )
        tryCompare( c, "locked", data.locked )
        const lock = data.locked && data.reserved
        compare( c.icon, lock ? Properties.lockIcon : Properties.validIcon )
        verify( Qt.colorEqual( c.validColor,
                               lock ? Properties.colorWarning500 :
                                      Properties.colorSuccess500 ) )
        const validRectangle = item( c, "validRectangle" )
        const separator = item( c, "separatorLeft" )
        compare( validRectangle.visible, data.shown )
        compare( separator.visible, data.shown )
        compare( validRectangle.width,
                 data.reserved ? Properties.validIconWidth : 0 )
        compare( separator.width, data.reserved ? Properties.borderWidth : 0 )
    }

    // lockedIcon: queued ? clockIcon : lockIcon, only when the lock is shown
    // (useIcon)
    function test_queued_data() {
        return [
            { tag: "queued", useStatus: true, queued: true },
            { tag: "notQueued", useStatus: true, queued: false },
            { tag: "noIcon", useStatus: false, queued: true }
        ]
    }

    function test_queued( data ) {
        testCase.useStatus = data.useStatus
        scaleModel.setProperty( 0, "decoration", 1 )
        scaleModel.setProperty( 0, "locked", true )
        scaleModel.setProperty( 0, "queued", data.queued )
        const c = cell( scaleView, 0, 0 )
        tryCompare( c, "locked", true )
        tryCompare( c, "queued", data.queued )
        compare( c.icon, !data.useStatus ? Properties.validIcon :
                                           data.queued ? Properties.clockIcon :
                                                         Properties.lockIcon )
        compare( item( c, "validRectangle" ).visible, data.useStatus )
    }

    // locked: model?.locked ?? false (a model without the 'locked' role), and
    // the same for queued
    function test_locked_noRole() {
        compare( cell( plainView, 0, 0 ).locked, false )
        compare( cell( plainView, 0, 0 ).queued, false )
    }

    // The colour of the text: currentRow ? backgroundColor : colorTextWeak
    function test_textColor_data() {
        return [
            { tag: "current", current: true },
            { tag: "notCurrent", current: false }
        ]
    }

    function test_textColor( data ) {
        if ( data.current ) {
            scaleView.setCurrent( 0, 0 )
            tryCompare( scaleView, "currentRow", 0 )
        }
        const c = cell( scaleView, 0, 0 )
        compare( c.currentRow, data.current )
        verify( Qt.colorEqual( item( c, "displayText" ).color,
                               data.current ? c.backgroundColor :
                                              Properties.colorTextWeak ) )
    }

    // The colour scale: useScale && display != "-" && decoration >= 0 &&
    // decoration < Properties.colorScale.length (all true, and each false:
    // this guards the index into colorScale), and the scale and its separator:
    // useScale ? ... (shown or not)
    function test_scale_data() {
        return [
            { tag: "scale", useScale: true, display: "1.5", decoration: 2,
              colored: true },
            { tag: "noScale", useScale: false, display: "1.5", decoration: 2,
              colored: false },
            { tag: "noValue", useScale: true, display: "-", decoration: 2,
              colored: false },
            { tag: "negative", useScale: true, display: "1.5",
              decoration: -1, colored: false },
            { tag: "tooLarge", useScale: true, display: "1.5",
              decoration: Properties.colorScale.length, colored: false }
        ]
    }

    function test_scale( data ) {
        testCase.useScale = data.useScale
        scaleModel.setProperty( 0, "display", data.display )
        scaleModel.setProperty( 0, "decoration", data.decoration )
        const c = cell( scaleView, 0, 0 )
        tryCompare( c, "display", data.display )
        tryCompare( c, "decoration", data.decoration )
        const scale = item( c, "scaleRectangle" )
        compare( scale.visible, data.useScale )
        compare( scale.width, data.useScale ? Properties.colorScaleWidth : 0 )
        compare( item( c, "separatorRight" ).width,
                 data.useScale ? Properties.borderWidth : 0 )
        verify( Qt.colorEqual( scale.color,
                               data.colored ?
                                   Properties.colorScale[ data.decoration ] :
                                   Properties.colorTransparent ) )
    }

    // ------------------------------------------------------------------ Table

    // editTriggers: locked ? NoEditTriggers : ( DoubleTapped |
    // EditKeyPressed ) (a double-click and Return open the edit delegate, but
    // not for a locked row). While the simulation of X1 * 2 runs, only row 0
    // is locked. A double-click on another row than the current one first
    // makes it current.
    function test_editTriggers_data() {
        return [
            { tag: "doubleClick", key: false, running: false, current: 0,
              row: 0, count: 1 },
            { tag: "returnKey", key: true, running: false, current: 0,
              row: 0, count: 1 },
            { tag: "doubleClickLocked", key: false, running: true, current: 0,
              row: 0, count: 0 },
            { tag: "returnKeyLocked", key: true, running: true, current: 0,
              row: 0, count: 0 },
            { tag: "doubleClickNotLocked", key: false, running: true,
              current: 1, row: 1, count: 1 },
            { tag: "returnKeyNotLocked", key: true, running: true, current: 1,
              row: 1, count: 1 },
            { tag: "doubleClickFromOtherToLocked", key: false, running: true,
              current: 1, row: 0, count: 0 },
            { tag: "doubleClickFromLockedToOther", key: false, running: true,
              current: 0, row: 1, count: 1 }
        ]
    }

    function test_editTriggers( data ) {
        addInputs( 3 )
        if ( data.running ) {
            startSimulation()
        }
        focusCell( data.current, 0 )
        if ( data.key ) {
            keyClick( Qt.Key_Return )
        }
        else {
            // Not mouseDoubleClickSequence(): see TestInput in tst_qml.cpp
            testInput.doubleClick( cell( inputTable.tableView, data.row, 0 ) )
        }
        if ( data.count > 0 ) {
            tryCompare( testCase, "editCount", data.count )
        }
        else {
            wait( 50 )
            compare( testCase.editCount, 0 )
        }
    }

    // empty: rows === 0 (with and without rows)
    function test_empty() {
        verify( inputTable.empty )
        addInputs( 1 )
        verify( !inputTable.empty )
    }

    // showHeader, and the height of the header: visible ? contentHeight : 0
    function test_showHeader_data() {
        return [
            { tag: "shown", show: true },
            { tag: "hidden", show: false }
        ]
    }

    function test_showHeader( data ) {
        addInputs( 1 )
        inputTable.showHeader = data.show
        const header = item( inputTable, "headerView" )
        compare( header.visible, data.show )
        if ( data.show ) {
            tryVerify( () => header.contentHeight > 0 )
            compare( header.height, header.contentHeight )
        }
        else {
            compare( header.height, 0 )
        }
    }
}
