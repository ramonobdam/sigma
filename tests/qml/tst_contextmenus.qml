// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of the context menus: TableContextMenu, MonteCarloContextMenu,
// TextContextMenu and their base type BaseContextMenu. The menus are opened with
// popup() in a stand-in for the main window (TextContextMenu: with a right
// click) and their items are clicked with the mouse.
// The items are found by their objectName. The tests aim for masking MC/DC
// coverage of the decisions of the menus: the comment of a test names the
// decision and the conditions it covers.
//
// Not reachable (masked):
// - TableContextMenu, the rule above Edit (editItem.visible &&
//   addNewItem.visible): without a label Add new is hidden, but so is Edit,
//   so addNewItem.visible false can't be shown on its own.
// - TableContextMenu, the rule above Copy (deleteItem.visible ||
//   addNewItem.visible): Delete is never visible without Add new.
//
// - BaseContextMenu, the interactive list (Window.window ? ... : false):
//   the menu is only shown in a window, so the list never lacks one.
//
// Not covered: "Start and export samples…" of TableContextMenu and
// MonteCarloContextMenu (it opens samplesDialog, an id of the main window that
// doesn't exist here) and the purely visual bindings (colours, animations).
// Copy uses the real clipboard of the system.
TestCase {
    id: testCase

    name: "ContextMenus"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

    // The settings of the Monte Carlo simulation, restored after the tests
    // (they're shared by all test files)
    property var initialSettings: ({})

    // The parent of the menus (like the main window in the application), with
    // a table that receives the forwarded signals, a table item for
    // MonteCarloContextMenu, a text field to paste the copied value in and a
    // card with a context menu (like the cards of the main window)
    ParentWindow {
        id: parentWindow

        visible: true

        SigmaTableView {
            id: tableView

            width: 100
            height: 100
        }

        Item {
            id: table

            signal extraRequested()
        }

        TextEdit {
            id: pasteTarget

            y: 120
            width: 100
            height: 20
        }

        SigmaTextField {
            id: textField

            y: 160
            width: 100
        }

        SigmaTextArea {
            id: textArea

            y: 200
            width: 100
            height: 60
        }

        Item {
            id: card

            x: 200
            width: 300
            height: 300
            ContextMenu.menu: TableContextMenu {
                id: cardMenu

                label: "input parameter"
                addNewOnly: true
            }
        }
    }

    // A window too low for a menu with all its items
    Component {
        id: smallWindowComponent

        Window {
            transientParent: null
            width: 300
            height: 60
            visible: true
        }
    }

    Component {
        id: tableMenuComponent

        TableContextMenu {
            parent: parentWindow.contentItem
        }
    }

    Component {
        id: monteCarloMenuComponent

        MonteCarloContextMenu {
            parent: parentWindow.contentItem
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
        verify( calculation.newProject() )
        // Settings for a long simulation, stopped before it converges
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        verify( !Properties.windowOpen )
    }

    function cleanupTestCase() {
        stopSimulation()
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

    function addValidOutput() {
        // An input and a valid output parameter: a simulation can be started
        inputFixture.setName( "X1" )
        inputFixture.setUnit( "m" )
        inputFixture.setNominalValue( 2 )
        inputFixture.setStdUncertainty( 0.5 )
        inputFixture.setDistribution( "normal" )
        calculation.addInputParameter( inputFixture )
        outputFixture.setName( "Y1" )
        outputFixture.setFormula( "X1 * 2" )
        outputFixture.setUnit( "m" )
        outputFixture.setConfidence( 0.95 )
        calculation.addOutputParameter( outputFixture )
        tryVerify( () => calculation.outputValid )
    }

    function startSimulation() {
        addValidOutput()
        calculation.runMonteCarlo()
        tryVerify( () => Properties.outputLocked )
    }

    function tableMenu( properties ) {
        const menu = createTemporaryObject( tableMenuComponent, testCase,
                                            properties )
        verify( menu )
        return menu
    }

    function monteCarloMenu( properties ) {
        const menu = createTemporaryObject( monteCarloMenuComponent, testCase,
                                            properties )
        verify( menu )
        return menu
    }

    function spy( target, signalName ) {
        const s = createTemporaryObject( spyComponent, testCase,
                                         { target: target,
                                           signalName: signalName } )
        verify( s )
        return s
    }

    function menuItem( menu, objectName ) {
        // The item of the menu with the objectName (the items of a menu
        // aren't its children, findChild() doesn't find them)
        for ( let i = 0; i < menu.count; ++i ) {
            const entry = menu.itemAt( i )
            if ( entry && entry.objectName === objectName ) {
                return entry
            }
        }
        fail( "No menu item " + objectName )
    }

    function openMenu( menu ) {
        menu.popup( 20, 20 )
        tryVerify( () => menu.opened )
    }

    function clickItem( menu, objectName ) {
        // Open the menu and click the item like a user: the menu is closed
        openMenu( menu )
        const i = menuItem( menu, objectName )
        verify( i.visible, objectName )
        verify( i.enabled, objectName )
        mouseClick( i )
        tryVerify( () => !menu.visible )
    }

    function pasted() {
        // The text on the clipboard
        pasteTarget.clear()
        pasteTarget.paste()
        return pasteTarget.text
    }

    // ----------------------------------------------------- BaseContextMenu

    // The list of items scrolls when the menu doesn't fit in its window:
    // contentHeight + topPadding + bottomPadding > control.height (true in a
    // small window, false in the window of the other tests)
    function test_interactive_data() {
        return [
            { tag: "fits", small: false, interactive: false },
            { tag: "tooLow", small: true, interactive: true }
        ]
    }

    function test_interactive( data ) {
        let w = parentWindow
        if ( data.small ) {
            w = createTemporaryObject( smallWindowComponent, testCase )
            verify( w )
            tryVerify( () => w.visible )
        }
        const menu = tableMenu( { parent: w.contentItem,
                                  label: "input parameter",
                                  value: "1.5",
                                  extra: "Correlations…" } )
        openMenu( menu )
        const list = menu.contentItem
        // The menu is limited to the window only when it's too low for it
        compare( list.contentHeight + menu.topPadding + menu.bottomPadding >
                 menu.height, data.interactive )
        compare( list.interactive, data.interactive )
    }

    // ContextMenu.onRequested: {} of the list: a right-click on an open menu
    // doesn't open the context menu of the item below it again (the menu stays
    // open where it is)
    function test_noContextMenuOnMenu() {
        const shownSpy = spy( cardMenu, "aboutToShow" )
        mouseClick( card, 50, 50, Qt.RightButton )
        tryVerify( () => cardMenu.opened )
        compare( shownSpy.count, 1 )
        const x = cardMenu.x
        const y = cardMenu.y

        const addNew = menuItem( cardMenu, "addNewItem" )
        mouseClick( addNew, addNew.width - 5, addNew.height / 2,
                    Qt.RightButton )
        wait( 50 )
        verify( cardMenu.opened )
        compare( shownSpy.count, 1 )
        compare( cardMenu.x, x )
        compare( cardMenu.y, y )

        cardMenu.close()
        tryVerify( () => !cardMenu.visible )
    }

    // ------------------------------------------- TableContextMenu: visibility

    // The visibility of the items and the rules (the separators):
    // - addNewItem: labelAvailable (true: all, false: noLabel)
    // - editItem, deleteItem: !addNewOnly && labelAvailable (both true: all,
    //   addNewOnly, noLabel)
    // - copyItem: value.length > 0 (all, noValue)
    // - extraItem: extra.length > 0 (all, noExtra)
    // - editRule: editItem.visible && addNewItem.visible (both true: all,
    //   editItem false: addNewOnly)
    // - copyRule: copyItem.visible && ( deleteItem.visible ||
    //   addNewItem.visible ) (Delete and Add new: all, Add new alone:
    //   addNewOnly, neither: noLabel, copyItem false: noValue)
    // - extraRule: extraItem.visible && ( addNewItem.visible ||
    //   deleteItem.visible || copyItem.visible ) (Add new alone:
    //   addNewOnlyNoValue, Delete (and Add new): noValue, Copy alone:
    //   noLabel, none: extraOnly, extraItem false: noExtra)
    function test_visibility_data() {
        const label = "input parameter"
        return [
            { tag: "all", label: label, addNewOnly: false, value: "1.5",
              extra: "Export", addNew: true, edit: true, copy: true,
              extraItem: true, editRule: true, copyRule: true,
              extraRule: true },
            { tag: "addNewOnly", label: label, addNewOnly: true, value: "1.5",
              extra: "Export", addNew: true, edit: false, copy: true,
              extraItem: true, editRule: false, copyRule: true,
              extraRule: true },
            { tag: "noLabel", label: "", addNewOnly: false, value: "1.5",
              extra: "Export", addNew: false, edit: false, copy: true,
              extraItem: true, editRule: false, copyRule: false,
              extraRule: true },
            { tag: "noValue", label: label, addNewOnly: false, value: "",
              extra: "Export", addNew: true, edit: true, copy: false,
              extraItem: true, editRule: true, copyRule: false,
              extraRule: true },
            { tag: "addNewOnlyNoValue", label: label, addNewOnly: true,
              value: "", extra: "Export", addNew: true, edit: false,
              copy: false, extraItem: true, editRule: false, copyRule: false,
              extraRule: true },
            { tag: "noExtra", label: label, addNewOnly: false, value: "1.5",
              extra: "", addNew: true, edit: true, copy: true,
              extraItem: false, editRule: true, copyRule: true,
              extraRule: false },
            { tag: "extraOnly", label: "", addNewOnly: false, value: "",
              extra: "Export", addNew: false, edit: false, copy: false,
              extraItem: true, editRule: false, copyRule: false,
              extraRule: false },
            { tag: "empty", label: "", addNewOnly: false, value: "",
              extra: "", addNew: false, edit: false, copy: false,
              extraItem: false, editRule: false, copyRule: false,
              extraRule: false }
        ]
    }

    function test_visibility( data ) {
        const menu = tableMenu( { label: data.label,
                                  addNewOnly: data.addNewOnly,
                                  value: data.value,
                                  extra: data.extra } )
        openMenu( menu )
        compare( menuItem( menu, "addNewItem" ).visible, data.addNew )
        compare( menuItem( menu, "editItem" ).visible, data.edit )
        compare( menuItem( menu, "deleteItem" ).visible, data.edit )
        compare( menuItem( menu, "copyItem" ).visible, data.copy )
        compare( menuItem( menu, "extraItem" ).visible, data.extraItem )
        compare( menuItem( menu, "editRule" ).visible, data.editRule )
        compare( menuItem( menu, "copyRule" ).visible, data.copyRule )
        compare( menuItem( menu, "extraRule" ).visible, data.extraRule )
    }

    // ------------------------------------------------ TableContextMenu: texts

    // Without the name of the parameter: the menu belongs to the clicked row
    function test_texts() {
        const menu = tableMenu( { label: "input parameter",
                                  value: "1.5",
                                  extra: "Correlations…" } )
        compare( menuItem( menu, "addNewItem" ).text,
                 "Add new input parameter…" )
        compare( menuItem( menu, "editItem" ).text, "Edit…" )
        compare( menuItem( menu, "duplicateItem" ).text, "Duplicate" )
        compare( menuItem( menu, "deleteItem" ).text, "Delete…" )
        compare( menuItem( menu, "startItem" ).text,
                 "Start Monte Carlo simulation" )
        compare( menuItem( menu, "startExportItem" ).text,
                 "Start and export samples…" )
        compare( menuItem( menu, "stopItem" ).text,
                 "Stop Monte Carlo simulation" )
        compare( menuItem( menu, "copyItem" ).text, "Copy value '1.5'" )
        compare( menuItem( menu, "extraItem" ).text, "Correlations…" )
    }

    // ---------------------------------------------- TableContextMenu: actions

    // The signal of each item, and BaseContextMenu forwarding it to the
    // tableView: if ( tableView ) (with a tableView, and without one, like the
    // menus of the cards: no error)
    function test_signals_data() {
        let data = []
        const items = [
            { item: "addNewItem", signal: "openRequested", edit: false },
            { item: "editItem", signal: "openRequested", edit: true },
            { item: "duplicateItem", signal: "duplicateRequested" },
            { item: "deleteItem", signal: "deleteRequested" },
            { item: "extraItem", signal: "extraRequested" }
        ]
        for ( let withTable of [ true, false ] ) {
            for ( let i of items ) {
                data.push( { tag: i.item + ( withTable ? "" : "NoTableView" ),
                             item: i.item, signal: i.signal, edit: i.edit,
                             withTable: withTable } )
            }
        }
        return data
    }

    function test_signals( data ) {
        failOnWarning( /TypeError|ReferenceError/ )
        const menu = tableMenu( { label: "input parameter",
                                  extra: "Correlations…",
                                  canDuplicate: true } )
        if ( data.withTable ) {
            menu.tableView = tableView
        }
        const menuSpy = spy( menu, data.signal )
        const tableSpy = spy( tableView, data.signal )
        let otherSpies = []
        for ( let s of [ "openRequested", "duplicateRequested",
                         "deleteRequested", "extraRequested" ] ) {
            if ( s !== data.signal ) {
                otherSpies.push( spy( menu, s ), spy( tableView, s ) )
            }
        }

        clickItem( menu, data.item )
        compare( menuSpy.count, 1 )
        compare( tableSpy.count, data.withTable ? 1 : 0 )
        if ( data.edit !== undefined ) {
            compare( menuSpy.signalArguments[ 0 ][ 0 ], data.edit )
            if ( data.withTable ) {
                compare( tableSpy.signalArguments[ 0 ][ 0 ], data.edit )
            }
        }
        for ( let s of otherSpies ) {
            compare( s.count, 0, s.signalName )
        }
    }

    // Copy puts the value on the clipboard
    function test_copy() {
        const menu = tableMenu( { label: "input parameter",
                                  value: "12.345" } )
        pasteTarget.text = "before"
        clickItem( menu, "copyItem" )
        compare( pasted(), "12.345" )
    }

    // --------------------------------------------------------- TextContextMenu

    function openTextMenu( field ) {
        // Open the context menu of a text input with a right click
        mouseClick( field, field.width / 2, field.height / 2, Qt.RightButton )
        // It creates a new menu each time, found by one of its items
        const overlay = parentWindow.Overlay.overlay
        tryVerify( () => findChild( overlay, "undoItem" ) )
        const menu = findChild( overlay, "undoItem" ).menu
        tryVerify( () => menu.opened )
        return menu
    }

    function chooseTextItem( field, objectName ) {
        const menu = openTextMenu( field )
        const i = menuItem( menu, objectName )
        verify( i.enabled, objectName )
        mouseClick( i )
        tryVerify( () => !menu.visible )
    }

    function checkTextItems( field, enabledItems ) {
        const menu = openTextMenu( field )
        for ( let name of [ "undoItem", "redoItem", "cutItem", "copyItem",
                            "pasteItem", "deleteItem", "selectAllItem" ] ) {
            compare( menuItem( menu, name ).enabled,
                     enabledItems.indexOf( name ) !== -1, name )
        }
        menu.close()
        tryVerify( () => !menu.visible )
    }

    // The enabled items (canUndo, canRedo, selected text, text: true and
    // false) and the actions of the context menu of a text field and a text
    // area. The selection is kept when the menu is opened again.
    function test_textMenu_data() {
        return [
            { tag: "textField", field: textField },
            { tag: "textArea", field: textArea.textArea }
        ]
    }

    function test_textMenu( data ) {
        const field = data.field
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        pasteTarget.text = "clipboard"
        pasteTarget.selectAll()
        pasteTarget.copy()
        field.clear()
        field.forceActiveFocus()
        for ( let c of "123" ) {
            keyClick( c )
        }
        checkTextItems( field, [ "undoItem", "pasteItem", "selectAllItem" ] )

        chooseTextItem( field, "selectAllItem" )
        compare( field.selectedText, "123" )
        checkTextItems( field, [ "undoItem", "cutItem", "copyItem",
                                 "pasteItem", "deleteItem",
                                 "selectAllItem" ] )

        chooseTextItem( field, "copyItem" )
        compare( field.text, "123" )
        compare( pasted(), "123" )

        chooseTextItem( field, "cutItem" )
        compare( field.text, "" )
        compare( pasted(), "123" )

        chooseTextItem( field, "undoItem" )
        compare( field.text, "123" )
        verify( field.canRedo )
        chooseTextItem( field, "redoItem" )
        compare( field.text, "" )
        chooseTextItem( field, "pasteItem" )
        compare( field.text, "123" )

        field.selectAll()
        chooseTextItem( field, "deleteItem" )
        compare( field.text, "" )
        compare( pasted(), "123" )
    }

    // ----------------------------------------- TableContextMenu: canDuplicate

    // The visibility of Duplicate: canDuplicate (true, and false by default)
    function test_duplicateVisible_data() {
        return [
            { tag: "default", properties: {}, visible: false },
            { tag: "shown", properties: { canDuplicate: true }, visible: true }
        ]
    }

    function test_duplicateVisible( data ) {
        const menu = tableMenu( Object.assign( { label: "input parameter" },
                                               data.properties ) )
        openMenu( menu )
        compare( menuItem( menu, "duplicateItem" ).visible, data.visible )
    }

    // -------------------------------------- TableContextMenu: monteCarloItems

    // The visibility of the items to start and stop a simulation and of the
    // rule above them: monteCarloItems (true, and false by default)
    function test_monteCarloItemsVisible_data() {
        return [
            { tag: "default", properties: {}, visible: false },
            { tag: "shown", properties: { monteCarloItems: true },
              visible: true }
        ]
    }

    function test_monteCarloItemsVisible( data ) {
        const menu = tableMenu( Object.assign( { label: "output parameter",
                                                 value: "1.5" },
                                               data.properties ) )
        openMenu( menu )
        for ( let name of [ "monteCarloRule", "startItem", "startExportItem",
                            "stopItem" ] ) {
            compare( menuItem( menu, name ).visible, data.visible, name )
        }
    }

    // The enabled bindings of the items (see test_monteCarloEnabled)
    function test_monteCarloItemsEnabled_data() {
        return test_monteCarloEnabled_data()
    }

    function test_monteCarloItemsEnabled( data ) {
        if ( data.running ) {
            startSimulation()
        }
        else if ( data.output ) {
            addValidOutput()
        }
        const menu = tableMenu( { label: "output parameter",
                                  monteCarloItems: true } )
        openMenu( menu )
        compare( menuItem( menu, "startItem" ).enabled, data.start )
        compare( menuItem( menu, "startExportItem" ).enabled, data.start )
        compare( menuItem( menu, "stopItem" ).enabled, data.stop )
    }

    // ------------------------------------------------- MonteCarloContextMenu

    // copyItem.visible: value.length > 0 and the height of the rule below it:
    // copyItem.visible ? Properties.borderWidth : 0 (with and without a value)
    function test_monteCarloCopy_data() {
        return [
            { tag: "value", value: "0.25", visible: true },
            { tag: "noValue", value: "", visible: false }
        ]
    }

    function test_monteCarloCopy( data ) {
        const menu = monteCarloMenu( { value: data.value } )
        openMenu( menu )
        const copyItem = menuItem( menu, "copyItem" )
        compare( copyItem.visible, data.visible )
        compare( menuItem( menu, "copyRule" ).height,
                 data.visible ? Properties.borderWidth : 0 )
        if ( data.visible ) {
            compare( copyItem.text, "Copy value '0.25'" )
            pasteTarget.text = "before"
            mouseClick( copyItem )
            tryVerify( () => !menu.visible )
            compare( pasted(), "0.25" )
        }
    }

    // Export emits extraRequested, forwarded to the table: if ( table ) (with
    // a table, and without one, like the menu of the Monte Carlo card)
    function test_monteCarloExport_data() {
        return [
            { tag: "table", withTable: true },
            { tag: "noTable", withTable: false }
        ]
    }

    function test_monteCarloExport( data ) {
        failOnWarning( /TypeError|ReferenceError/ )
        const menu = monteCarloMenu( {} )
        if ( data.withTable ) {
            menu.table = table
        }
        const menuSpy = spy( menu, "extraRequested" )
        const tableSpy = spy( table, "extraRequested" )
        clickItem( menu, "exportItem" )
        compare( menuSpy.count, 1 )
        compare( tableSpy.count, data.withTable ? 1 : 0 )
    }

    // The enabled bindings of Start, Start and export, Start all, Stop and
    // Stop all (the arguments of the functions of MenuState, whose decisions
    // are covered by tst_menustate.qml): no valid output, a valid output, a
    // running simulation
    function test_monteCarloEnabled_data() {
        return [
            { tag: "noValidOutput", output: false, running: false,
              start: false, stop: false },
            { tag: "validOutput", output: true, running: false,
              start: true, stop: false },
            { tag: "running", output: true, running: true,
              start: false, stop: true }
        ]
    }

    function test_monteCarloEnabled( data ) {
        if ( data.running ) {
            startSimulation()
        }
        else if ( data.output ) {
            addValidOutput()
        }
        const menu = monteCarloMenu( {} )
        openMenu( menu )
        compare( menuItem( menu, "startItem" ).enabled, data.start )
        compare( menuItem( menu, "startExportItem" ).enabled, data.start )
        compare( menuItem( menu, "startAllItem" ).enabled, data.start )
        compare( menuItem( menu, "stopItem" ).enabled, data.stop )
        compare( menuItem( menu, "stopAllItem" ).enabled, data.stop )
    }

    // Start starts a simulation, Stop stops it
    function test_monteCarloStartStop() {
        addValidOutput()
        const menu = monteCarloMenu( {} )
        clickItem( menu, "startItem" )
        tryVerify( () => Properties.outputLocked )
        clickItem( menu, "stopItem" )
        tryVerify( () => !Properties.outputLocked, 30000 )
    }

    // Start all starts the simulations of both output parameters, Stop all
    // stops them
    function test_monteCarloStartStopAll() {
        addValidOutput()
        outputFixture.setName( "Y2" )
        calculation.addOutputParameter( outputFixture )
        tryCompare( Properties, "outputName", "Y2" )
        const menu = monteCarloMenu( {} )
        clickItem( menu, "startAllItem" )
        tryVerify( () => Properties.outputLocked )
        verify( !Properties.canStartAllMonteCarlo )
        compare( Properties.outputName, "Y2" )
        clickItem( menu, "stopAllItem" )
        tryVerify( () => !Properties.monteCarloRunning, 30000 )
    }

    // ------------------------------------------------- a running simulation

    // editItem.enabled and deleteItem.enabled: !locked, extraItem.enabled:
    // extraEnabled, while a simulation runs. Add new, Duplicate and Copy stay
    // enabled.
    function test_locked_data() {
        return [
            { tag: "locked", locked: true, extraEnabled: true },
            { tag: "notLocked", locked: false, extraEnabled: true },
            { tag: "extraDisabled", locked: false, extraEnabled: false }
        ]
    }

    function test_locked( data ) {
        startSimulation()
        const menu = tableMenu( { label: "input parameter",
                                  value: "1.5",
                                  extra: "Correlations…",
                                  extraEnabled: data.extraEnabled,
                                  canDuplicate: true,
                                  locked: data.locked } )
        openMenu( menu )
        verify( menuItem( menu, "addNewItem" ).enabled )
        verify( menuItem( menu, "duplicateItem" ).enabled )
        compare( menuItem( menu, "editItem" ).enabled, !data.locked )
        compare( menuItem( menu, "deleteItem" ).enabled, !data.locked )
        verify( menuItem( menu, "copyItem" ).enabled )
        compare( menuItem( menu, "extraItem" ).enabled, data.extraEnabled )
    }

    // MonteCarloContextMenu while the simulation of Y1 runs: exporting the
    // results isn't available (enabled: !Properties.monteCarloRunning), also
    // when another output parameter is selected. Start and Stop apply to the
    // selected output parameter, Start all and Stop all to all of them.
    function test_monteCarloRunning_data() {
        return [
            { tag: "runningSelected", selectOther: false },
            { tag: "otherSelected", selectOther: true }
        ]
    }

    function test_monteCarloRunning( data ) {
        startSimulation()
        if ( data.selectOther ) {
            // Selected after adding it
            outputFixture.setName( "Y2" )
            calculation.addOutputParameter( outputFixture )
            tryCompare( Properties, "outputName", "Y2" )
        }
        const menu = monteCarloMenu( { value: "0.25" } )
        openMenu( menu )
        verify( !menuItem( menu, "exportItem" ).enabled )
        verify( menuItem( menu, "copyItem" ).enabled )
        compare( menuItem( menu, "startItem" ).enabled, data.selectOther )
        compare( menuItem( menu, "startExportItem" ).enabled,
                 data.selectOther )
        compare( menuItem( menu, "startAllItem" ).enabled, data.selectOther )
        compare( menuItem( menu, "stopItem" ).enabled, !data.selectOther )
        verify( menuItem( menu, "stopAllItem" ).enabled )
    }
}
