// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of InputParamWindow and its base type BaseWindow, through
// their public interface (properties, functions) and the user interface
// (mouse/keyboard). The internal items are found by their objectName. The
// tests aim for masking MC/DC coverage of the decisions of
// InputParamWindow.qml and BaseWindow.qml: the comment of a test names the
// decision and the conditions it covers. Known bugs are tested in the
// test_bug_* functions, marked with expectFailContinue().
TestCase {
    id: testCase

    name: "InputParamWindow"
    when: windowShown

    // The transient parent of the window (like the main window in the
    // application) with a stand-in for the input parameter table of the main
    // window, using the real model and selection model of the calculation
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

    // Stand-in for the Settings object of the window position (value() and
    // setValue() like QtCore Settings), so the real settings aren't used
    QtObject {
        id: mockSettings

        property var store: ({})
        property int valueCalls: 0
        property int setValueCalls: 0

        function value( key, defaultValue ) {
            mockSettings.valueCalls++
            return key in mockSettings.store ? mockSettings.store[ key ] :
                                               defaultValue
        }

        function setValue( key, value ) {
            mockSettings.setValueCalls++
            mockSettings.store[ key ] = value
        }

        function reset() {
            mockSettings.store = {}
            mockSettings.valueCalls = 0
            mockSettings.setValueCalls = 0
        }
    }

    Component {
        id: windowComponent

        InputParamWindow {
            transientParent: parentWindow
            tableView: inputTable
            settingsObject: mockSettings
        }
    }

    // With the default settingsObject of InputParamWindow (never shown, so the
    // real settings aren't touched)
    Component {
        id: defaultWindowComponent

        InputParamWindow {
            transientParent: parentWindow
            tableView: inputTable
        }
    }

    // Used to add fixture parameters to the model and to read the selected
    // parameter of the model
    InputParameter {
        id: fixture
    }

    InputParameter {
        id: probe
    }

    readonly property string key: "inputParamWindow"

    // ---------------------------------------------------------------- helpers

    function init() {
        calculation.newProject()
        tryCompare( inputTable, "rows", 0 )
        mockSettings.reset()
    }

    function addParameter( name, unit = "m", nominal = 2, std = 0.5,
                           distribution = "uniform", dofInfinite = true,
                           dof = 1 ) {
        fixture.setName( name )
        fixture.setUnit( unit )
        fixture.setNominalValue( nominal )
        fixture.setStdUncertainty( std )
        fixture.setDistribution( distribution )
        fixture.setDOFInfinite( dofInfinite )
        fixture.setDOF( dof )
        const rows = inputTable.rows
        calculation.addInputParameter( fixture )
        tryCompare( inputTable, "rows", rows + 1 )
    }

    function select( row, column ) {
        inputTable.selectionModel.setCurrentIndex(
            inputTable.index( row, column ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        tryCompare( inputTable, "currentRow", row )
        tryCompare( inputTable, "currentColumn", column )
    }

    function createWindow( properties = {}, component = windowComponent ) {
        const w = createTemporaryObject( component, testCase, properties )
        verify( w )
        return w
    }

    function openWindow( w, edit ) {
        if ( edit === undefined ) {
            w.open()
        }
        else {
            w.open( edit )
        }
        tryVerify( () => w.visible && w.active && w.activeFocusItem !== null )
    }

    function closeWindow( w ) {
        w.close()
        tryVerify( () => !w.visible )
    }

    function item( w, objectName ) {
        const i = findChild( w, objectName )
        verify( i, objectName )
        return i
    }

    function replaceText( target, text ) {
        // Replace the text of a text input like a user: click it, remove the
        // text and type the new text. Backspace and Delete remove the text on
        // both sides of the cursor, wherever the click put it (no End: on
        // macOS it doesn't move the cursor to the end of the line).
        mouseClick( target )
        tryVerify( () => target.activeFocus )
        const length = target.text.length
        for ( let i = 0; i < length; ++i ) {
            keyClick( Qt.Key_Backspace )
            keyClick( Qt.Key_Delete )
        }
        for ( let c of text ) {
            keyClick( c )
        }
        compare( target.text, text )
    }

    function chooseDistribution( w, distribution ) {
        // Choose the distribution in the ComboBox like a user: give it the
        // focus and step to the distribution with the arrow keys
        const combo = item( w, "distributionCombo" )
        const index = combo.find( distribution )
        verify( index !== -1, distribution )
        combo.forceActiveFocus()
        tryVerify( () => combo.activeFocus )
        while ( combo.currentIndex !== index ) {
            const currentIndex = combo.currentIndex
            keyClick( combo.currentIndex < index ? Qt.Key_Down : Qt.Key_Up )
            verify( combo.currentIndex !== currentIndex,
                    "currentIndex not changed by the arrow key" )
        }
        compare( w.distribution, distribution )
    }

    function selectedParameter() {
        probe.setToSelected()
        return probe
    }

    function units() {
        const model = calculation.unitsModel()
        let list = []
        for ( let i = 0; i < model.rowCount(); ++i ) {
            list.push( model.data( model.index( i, 0 ) ) )
        }
        return list
    }

    function comparePosition( w, x, y ) {
        tryVerify( () => Math.abs( w.position[ 0 ] - x ) <= 1 &&
                         Math.abs( w.position[ 1 ] - y ) <= 1,
                   5000,
                   "position " + w.position + " expected " + [ x, y ] )
    }

    function parentCenteredPosition( w ) {
        // The default position (binding of BaseWindow): centered on the
        // transient parent
        return [ parentWindow.x + ( parentWindow.width - w.width ) / 2,
                 parentWindow.y + ( parentWindow.height - w.height ) / 2 ]
    }

    function primaryCenteredPosition( w ) {
        const s = Qt.application.screens[ 0 ]
        return [ s.virtualX + ( s.desktopAvailableWidth - w.width ) / 2,
                 s.virtualY + ( s.desktopAvailableHeight - w.height ) / 2 ]
    }

    // A position outside all screens, to the left and above
    function offScreenPosition() {
        const screens = Qt.application.screens
        let x = screens[ 0 ].virtualX
        let y = screens[ 0 ].virtualY
        for ( let i = 0; i < screens.length; ++i ) {
            x = Math.min( x, screens[ i ].virtualX )
            y = Math.min( y, screens[ i ].virtualY )
        }
        return [ x - 1000, y - 1000 ]
    }

    // ---------------------------------------------------- defaults and title

    function test_defaults() {
        const w = createWindow( {}, defaultWindowComponent )
        compare( w.settingsKey, key )
        verify( w.settingsObject !== null )
        verify( w.persistentPosition )
        verify( w.edit )
        verify( !w.visible )
        compare( captionHelper.captionHeight, w.titleBarHeightWindow )
    }

    // windowTitle: edit ? ... : ..., title: Properties.macOS ? "" : ...
    function test_title_data() {
        return [
            { tag: "edit", edit: true, windowTitle: "Edit input parameter" },
            { tag: "add", edit: false, windowTitle: "Add new input parameter" }
        ]
    }

    function test_title( data ) {
        const w = createWindow( { edit: data.edit } )
        compare( w.windowTitle, data.windowTitle )
        // Only one outcome per platform: "" on macOS (integrated titlebar),
        // the window title on Windows and Linux
        compare( w.title, Properties.macOS ? "" : data.windowTitle )
        compare( w.titleBar.title, data.windowTitle )
    }

    // ------------------------------------------- BaseWindow: window position

    // The 4 conditions of findScreenForPosition() (masking MC/DC) and both
    // outcomes of the loop condition
    function test_findScreenForPosition_data() {
        const screens = Qt.application.screens
        const s = screens[ 0 ]
        let right = s.virtualX + s.width
        let bottom = s.virtualY + s.height
        let left = s.virtualX
        let top = s.virtualY
        for ( let i = 0; i < screens.length; ++i ) {
            right = Math.max( right,
                              screens[ i ].virtualX + screens[ i ].width )
            bottom = Math.max( bottom,
                               screens[ i ].virtualY + screens[ i ].height )
            left = Math.min( left, screens[ i ].virtualX )
            top = Math.min( top, screens[ i ].virtualY )
        }
        const x = s.virtualX + 10
        const y = s.virtualY + 10
        return [
            { tag: "inside", position: [ x, y ], found: true },
            { tag: "topLeftCorner", position: [ s.virtualX, s.virtualY ],
              found: true },
            { tag: "leftOfScreens", position: [ left - 1, y ], found: false },
            { tag: "rightOfScreens", position: [ right, y ], found: false },
            { tag: "aboveScreens", position: [ x, top - 1 ], found: false },
            { tag: "belowScreens", position: [ x, bottom ], found: false }
        ]
    }

    function test_findScreenForPosition( data ) {
        const w = createWindow()
        const screen = w.findScreenForPosition( data.position )
        if ( data.found ) {
            verify( screen )
            compare( screen.virtualX, Qt.application.screens[ 0 ].virtualX )
            compare( screen.virtualY, Qt.application.screens[ 0 ].virtualY )
        }
        else {
            compare( screen, null )
        }
    }

    // restorePosition(): all early return conditions false, a stored position
    // on a screen is restored
    function test_restorePosition_onScreen() {
        const s = Qt.application.screens[ 0 ]
        mockSettings.store[ key ] = [ s.virtualX + 20, s.virtualY + 30 ]
        const w = createWindow()
        openWindow( w )
        verify( mockSettings.valueCalls > 0 )
        comparePosition( w, s.virtualX + 20, s.virtualY + 30 )
    }

    // restorePosition(): a stored position outside the screens centers the
    // window on the primary screen
    function test_restorePosition_offScreen() {
        mockSettings.store[ key ] = offScreenPosition()
        const w = createWindow()
        openWindow( w )
        verify( mockSettings.valueCalls > 0 )
        const center = primaryCenteredPosition( w )
        comparePosition( w, center[ 0 ], center[ 1 ] )
    }

    // restorePosition() and storePosition(): each early return condition
    // (masking MC/DC of the 3 conditions)
    function test_positionNotPersistent_data() {
        return [
            { tag: "persistentPositionFalse",
              properties: { persistentPosition: false } },
            { tag: "settingsObjectNull", properties: { settingsObject: null } },
            { tag: "settingsKeyEmpty", properties: { settingsKey: "" } }
        ]
    }

    function test_positionNotPersistent( data ) {
        // E.g. a null settingsObject that is used anyway
        failOnWarning( /TypeError/ )
        const s = Qt.application.screens[ 0 ]
        // Would be restored if the position was persistent (and is stored
        // under the empty key for settingsKeyEmpty)
        mockSettings.store[ key ] = [ s.virtualX + 20, s.virtualY + 30 ]
        mockSettings.store[ "" ] = [ s.virtualX + 20, s.virtualY + 30 ]
        const w = createWindow( data.properties )
        openWindow( w )
        // Not moved by restorePosition(): still at the default position of
        // the binding (centered on the transient parent, the y coordinate
        // isn't compared since it depends on the platform's handling of the
        // height of the window while it's created)
        tryVerify( () => Math.abs( w.x - parentCenteredPosition( w )[ 0 ] ) <=
                         1 )
        verify( w.x !== s.virtualX + 20 )
        closeWindow( w )
        compare( mockSettings.valueCalls, 0 )
        compare( mockSettings.setValueCalls, 0 )
    }

    // storePosition() when the window is hidden (onVisibleChanged of
    // BaseWindow, visible false)
    function test_storePosition() {
        const s = Qt.application.screens[ 0 ]
        const w = createWindow()
        openWindow( w )
        compare( mockSettings.setValueCalls, 0 )
        w.x = s.virtualX + 40
        w.y = s.virtualY + 50
        comparePosition( w, s.virtualX + 40, s.virtualY + 50 )
        closeWindow( w )
        compare( mockSettings.setValueCalls, 1 )
        compare( mockSettings.store[ key ][ 0 ], s.virtualX + 40 )
        compare( mockSettings.store[ key ][ 1 ], s.virtualY + 50 )

        // Restored by the next window
        const w2 = createWindow()
        openWindow( w2 )
        comparePosition( w2, s.virtualX + 40, s.virtualY + 50 )
    }

    // -------------------------------------------------- open() and getParam()

    // open() with the default editMode (true): the fields are set to the
    // selected parameter
    function test_open_edit() {
        addParameter( "A1", "m", 2.5, 0.25, "triangular", false, 7 )
        select( 0, 0 )
        const w = createWindow( { edit: false } )
        openWindow( w )
        verify( w.edit )
        compare( w.windowTitle, "Edit input parameter" )
        compare( w.name, "A1" )
        compare( w.unit, "m" )
        compare( w.nominal, "2.5" )
        compare( w.stdUncertainty, "0.25" )
        compare( w.distribution, "triangular" )
        verify( !w.dofInfinite )
        compare( w.dof, 7 )
        verify( !w.noneDistribution )
        verify( item( w, "nameField" ).valid )   // its own name is valid
        verify( w.allAcceptableInputs )
        // The ComboBoxes show the current unit/distribution
        compare( item( w, "unitCombo" ).currentIndex,
                 item( w, "unitCombo" ).find( "m" ) )
        compare( item( w, "distributionCombo" ).displayText, "triangular" )
    }

    // open( false ): a new name, the other fields are set to the selected
    // parameter
    function test_open_add() {
        addParameter( "X1", "kg", 3, 0.5, "arcsine", true, 1 )
        select( 0, 2 )
        const w = createWindow()
        openWindow( w, false )
        verify( !w.edit )
        compare( w.windowTitle, "Add new input parameter" )
        compare( w.name, "X2" )
        verify( item( w, "nameField" ).valid )
        compare( w.unit, "kg" )
        compare( w.distribution, "arcsine" )
        verify( w.dofInfinite )
    }

    // Hiding the window (onVisibleChanged, visible false) doesn't reload the
    // fields, showing it again does
    function test_close_keepsFields() {
        addParameter( "A1" )
        select( 0, 0 )
        const w = createWindow()
        openWindow( w, true )
        replaceText( item( w, "nominalField" ), "42" )
        closeWindow( w )
        compare( w.nominal, "42" )
        compare( w.name, "A1" )
        openWindow( w, true )
        compare( w.nominal, "2" )
    }

    // ------------------------------------------------------- setActiveFocus()

    function test_setActiveFocus_data() {
        return [
            { tag: "edit_column0", edit: true, column: 0, item: "nameField" },
            { tag: "edit_column1", edit: true, column: 1, item: "unitCombo" },
            { tag: "edit_column2", edit: true, column: 2,
              item: "nominalField" },
            { tag: "edit_column3", edit: true, column: 3,
              item: "stdUncertaintyField" },
            { tag: "edit_column4", edit: true, column: 4,
              item: "distributionCombo" },
            { tag: "edit_column5", edit: true, column: 5,
              item: "dofCheckBox" },
            // No current index: currentColumn -1
            { tag: "edit_noCurrentIndex", edit: true, column: -1,
              item: "nameField" },
            { tag: "add_column3", edit: false, column: 3, item: "nameField" }
        ]
    }

    function test_setActiveFocus( data ) {
        addParameter( "A1" )
        if ( data.column >= 0 ) {
            select( 0, data.column )
        }
        else {
            inputTable.selectionModel.clearCurrentIndex()
            tryCompare( inputTable, "currentColumn", -1 )
        }
        const w = createWindow()
        openWindow( w, data.edit )
        compare( w.tableView.currentColumn, data.column )
        const target = item( w, data.item )
        tryVerify( () => target.activeFocus )
    }

    // --------------------------------------------------- allAcceptableInputs

    // Masking MC/DC of nameField.valid && nominalField.acceptableInput &&
    // stdUncertaintyField.acceptableInput && ( dofStepper.acceptableInput ||
    // dofInfinite ), with the decision of saveAndReturn() (Save button)
    function test_allAcceptableInputs_data() {
        return [
            // All conditions true (dofStepper.acceptableInput true)
            { tag: "allAcceptable", field: "", text: "", infinite: false,
              expected: true },
            { tag: "nameInvalid", field: "nameField", text: "1x",
              infinite: false, expected: false },
            { tag: "nominalUnacceptable", field: "nominalField", text: "1e",
              infinite: false, expected: false },
            { tag: "stdUncertaintyUnacceptable", field: "stdUncertaintyField",
              text: "1e", infinite: false, expected: false },
            { tag: "dofUnacceptable", field: "dofStepper", text: "0",
              infinite: false, expected: false },
            // dofStepper.acceptableInput false, dofInfinite true
            { tag: "dofUnacceptableButInfinite", field: "dofStepper",
              text: "0", infinite: true, expected: true }
        ]
    }

    function test_allAcceptableInputs( data ) {
        const w = createWindow()
        openWindow( w, false )
        compare( w.name, "X1" )
        const checkBox = item( w, "dofCheckBox" )
        const stepper = item( w, "dofStepper" )

        // Specified (finite) degrees of freedom
        mouseClick( checkBox )
        verify( !w.dofInfinite )
        verify( stepper.visible )

        if ( data.field === "nameField" ) {
            replaceText( item( w, "nameField" ).textField, data.text )
            verify( !item( w, "nameField" ).valid )
        }
        else if ( data.field !== "" ) {
            const field = item( w, data.field )
            replaceText( field, data.text )
            verify( !field.acceptableInput )
        }
        if ( data.infinite ) {
            mouseClick( checkBox )
            verify( w.dofInfinite )
            verify( !stepper.acceptableInput )
        }
        compare( w.allAcceptableInputs, data.expected )

        // saveAndReturn() by the Save button: only saved when acceptable
        mouseClick( item( w, "saveButton" ) )
        if ( data.expected ) {
            tryVerify( () => !w.visible )
            tryCompare( inputTable, "rows", 1 )
            select( 0, 0 )
            compare( selectedParameter().getName(), "X1" )
            compare( selectedParameter().getDOFInfinite(), data.infinite )
        }
        else {
            // Save closes the window synchronously
            verify( w.visible )
            compare( inputTable.rows, 0 )
        }
    }

    // A name that already exists is invalid when adding, the own name of the
    // selected parameter is valid when editing (showValidName() on textEdited)
    function test_showValidName() {
        addParameter( "A1" )
        select( 0, 0 )
        const w = createWindow()
        openWindow( w, false )
        const nameField = item( w, "nameField" )
        replaceText( nameField.textField, "A1" )
        verify( !nameField.valid )
        verify( !w.allAcceptableInputs )
        replaceText( nameField.textField, "B1" )
        verify( nameField.valid )
        closeWindow( w )

        openWindow( w, true )
        replaceText( nameField.textField, "B1" )
        verify( nameField.valid )
        replaceText( nameField.textField, "A1" )
        verify( nameField.valid )
    }

    // ------------------------------------------------ distribution and DOF

    // noneDistribution, the enabled state and validator of the standard
    // uncertainty field and the standard uncertainty that setParam() saves
    function test_noneDistribution_data() {
        return [
            { tag: "normal", distribution: "normal", none: false },
            { tag: "none", distribution: "none", none: true }
        ]
    }

    function test_noneDistribution( data ) {
        const w = createWindow()
        openWindow( w, false )
        const stdField = item( w, "stdUncertaintyField" )
        replaceText( stdField, "0.75" )
        chooseDistribution( w, data.distribution )
        compare( item( w, "distributionCombo" ).displayText,
                 data.distribution )
        compare( w.noneDistribution, data.none )
        compare( stdField.enabled, !data.none )
        compare( stdField.validator === null, data.none )
        verify( w.allAcceptableInputs )

        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( inputTable, "rows", 1 )
        select( 0, 0 )
        compare( selectedParameter().getDistributionAsString(),
                 data.distribution )
        compare( selectedParameter().getStdUncertainty(),
                 data.none ? 0 : 0.75 )
    }

    // Without a validator (distribution none) an unacceptable standard
    // uncertainty doesn't block saving
    function test_noneDistribution_disablesValidator() {
        const w = createWindow()
        openWindow( w, false )
        const stdField = item( w, "stdUncertaintyField" )
        replaceText( stdField, "1e" )
        verify( !stdField.acceptableInput )
        verify( !w.allAcceptableInputs )
        chooseDistribution( w, "none" )
        verify( stdField.acceptableInput )
        verify( w.allAcceptableInputs )
        chooseDistribution( w, "student's t" )
        verify( !stdField.acceptableInput )
    }

    // The stepper is only visible for a specified (finite) number of degrees
    // of freedom, its value is saved
    function test_dofStepperVisible() {
        const w = createWindow()
        openWindow( w, false )
        const stepper = item( w, "dofStepper" )
        verify( w.dofInfinite )
        verify( !stepper.visible )
        mouseClick( item( w, "dofCheckBox" ) )
        verify( !w.dofInfinite )
        verify( stepper.visible )
        replaceText( stepper, "12" )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( inputTable, "rows", 1 )
        select( 0, 0 )
        verify( !selectedParameter().getDOFInfinite() )
        compare( selectedParameter().getDOF(), 12 )
    }

    // The tooltip of the standard uncertainty field: hovered && !enabled
    function test_stdUncertaintyToolTip_data() {
        return [
            { tag: "hoveredEnabled", hovered: true, none: false,
              visible: false },
            { tag: "hoveredDisabled", hovered: true, none: true,
              visible: true },
            { tag: "notHoveredDisabled", hovered: false, none: true,
              visible: false }
        ]
    }

    function test_stdUncertaintyToolTip( data ) {
        const w = createWindow()
        openWindow( w, false )
        const stdField = item( w, "stdUncertaintyField" )
        const toolTip = item( w, "stdUncertaintyToolTip" )
        compare( toolTip.text, Properties.tipNoDistribution )
        chooseDistribution( w, data.none ? "none" : "normal" )
        mouseMove( data.hovered ? stdField : item( w, "nominalField" ) )
        tryCompare( stdField, "hovered", data.hovered )
        if ( data.visible ) {
            tryVerify( () => toolTip.visible )
        }
        else {
            wait( Properties.toolTipDelay + 200 )
            verify( !toolTip.visible )
        }
    }

    // -------------------------------------- saveAndReturn() and returnFocus()

    // Edit mode: the selected parameter is updated, the window closed and the
    // current column set (Save button: default column 0)
    function test_saveAndReturn_edit() {
        addParameter( "A1" )
        addParameter( "A2" )
        select( 1, 3 )
        const w = createWindow()
        openWindow( w, true )
        replaceText( item( w, "nameField" ).textField, "B2" )
        replaceText( item( w, "nominalField" ), "3.5" )
        replaceText( item( w, "stdUncertaintyField" ), "0.125" )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        compare( inputTable.rows, 2 )
        compare( inputTable.currentRow, 1 )
        compare( inputTable.currentColumn, 0 )
        const p = selectedParameter()
        compare( p.getName(), "B2" )
        compare( p.getNominalValue(), 3.5 )
        compare( p.getStdUncertainty(), 0.125 )
        compare( p.getUnit(), "m" )
    }

    // Add mode: a new parameter is added, the current column isn't changed
    function test_saveAndReturn_add() {
        addParameter( "A1" )
        select( 0, 3 )
        const w = createWindow()
        openWindow( w, false )
        replaceText( item( w, "nominalField" ), "-7" )
        w.saveAndReturn( 2 )
        tryVerify( () => !w.visible )
        tryCompare( inputTable, "rows", 2 )
        select( 1, 3 )
        const p = selectedParameter()
        compare( p.getName(), "X1" )
        compare( p.getNominalValue(), -7 )
        compare( p.getUnit(), "m" )
    }

    // Return/Enter in an input field saves and sets the current column to the
    // column of the field (edit mode)
    function test_acceptedByKey_data() {
        return [
            { tag: "name", column: 0 },
            { tag: "unit", column: 1 },
            { tag: "nominal", column: 2 },
            { tag: "stdUncertainty", column: 3 },
            { tag: "distribution", column: 4 }
        ]
    }

    function test_acceptedByKey( data ) {
        addParameter( "A1" )
        select( 0, data.column )   // setActiveFocus(): focus on the field
        const w = createWindow()
        openWindow( w, true )
        select( 0, 5 )
        keyClick( Qt.Key_Return )
        tryVerify( () => !w.visible )
        compare( inputTable.currentRow, 0 )
        compare( inputTable.currentColumn, data.column )
    }

    // returnFocus(): only changes the current column in edit mode
    function test_returnFocus() {
        addParameter( "A1" )
        select( 0, 4 )
        const w = createWindow()
        openWindow( w, true )
        w.returnFocus()   // default column 0
        compare( inputTable.currentColumn, 0 )
        w.returnFocus( 3 )
        compare( inputTable.currentColumn, 3 )
        compare( inputTable.currentRow, 0 )
        closeWindow( w )

        openWindow( w, false )
        w.returnFocus( 1 )
        compare( inputTable.currentColumn, 3 )
    }

    // Cancel and Escape close the window without saving
    function test_cancelAndEscape() {
        addParameter( "A1" )
        select( 0, 2 )
        const w = createWindow()
        openWindow( w, true )
        replaceText( item( w, "nominalField" ), "9" )
        mouseClick( item( w, "cancelButton" ) )
        tryVerify( () => !w.visible )

        openWindow( w, true )
        replaceText( item( w, "nominalField" ), "9" )
        keyClick( Qt.Key_Escape )
        tryVerify( () => !w.visible )
        compare( inputTable.rows, 1 )
        compare( selectedParameter().getNominalValue(), 2 )
    }

    // ----------------------------------------------------------------- units

    // Adding or updating a parameter adds its unit to the units (if it isn't
    // in them yet, UncertaintyCalculation), so the unit is selected in the
    // ComboBox when the parameter is edited again
    function test_saveUnit_data() {
        return [
            { tag: "add_newUnit", edit: false, unit: "parsec", added: true },
            { tag: "edit_newUnit", edit: true, unit: "lightyear",
              added: true },
            { tag: "add_existingUnit", edit: false, unit: "kg", added: false }
        ]
    }

    function test_saveUnit( data ) {
        addParameter( "A1" )
        select( 0, 1 )
        const count = units().length
        compare( units().indexOf( data.unit ) === -1, data.added )
        const w = createWindow()
        openWindow( w, data.edit )
        const unitCombo = item( w, "unitCombo" )
        replaceText( unitCombo.comboBox.contentItem, data.unit )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        const row = data.edit ? 0 : 1
        tryCompare( inputTable, "rows", row + 1 )
        select( row, 1 )
        compare( selectedParameter().getUnit(), data.unit )
        compare( units().length, data.added ? count + 1 : count )
        verify( units().indexOf( data.unit ) !== -1 )

        openWindow( w, true )
        compare( w.unit, data.unit )
        compare( unitCombo.currentIndex, unitCombo.find( data.unit ) )
        verify( unitCombo.currentIndex !== -1 )
    }

    // ----------------------------------------------------------------- bugs

    // Regression test: the sub texts of the labels of the standard uncertainty
    // and the degrees of freedom used 'locale', which isn't defined in their
    // scope (FormSubHeading is an Item, InputParamWindow a Window): the
    // bindings threw a ReferenceError and the sub texts stayed empty
    function test_subTextLocale() {
        failOnWarning( /locale is not defined/ )
        const w = createWindow()
        const stdLabel = item( w, "stdUncertaintyLabel" )
        const dofLabel = item( w, "dofLabel" )
        compare( stdLabel.subText,
                 "Estimated standard deviation of the input parameter (≥0)" )
        compare( dofLabel.subText,
                 "Infinite or a specified value (" + fixture.minDOF + " to " +
                 Number( fixture.maxDOF ).toLocaleString( Qt.locale(), 'e',
                                                          0 ) +
                 ")" )
    }

    // Regression test: a number with a group separator ("1,000" in the US
    // number format) is accepted by the DoubleValidators, but setParam()
    // converted the text like Number(), so NaN was saved
    function test_groupSeparator() {
        const w = createWindow()
        openWindow( w, false )
        const nominalField = item( w, "nominalField" )
        const stdField = item( w, "stdUncertaintyField" )
        replaceText( nominalField, "1,000" )
        replaceText( stdField, "1,000" )
        verify( nominalField.acceptableInput )
        verify( stdField.acceptableInput )
        verify( w.allAcceptableInputs )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( inputTable, "rows", 1 )
        select( 0, 0 )
        compare( selectedParameter().getNominalValue(), 1000 )
        compare( selectedParameter().getStdUncertainty(), 1000 )
    }

    // Regression test: editing the standard uncertainty (column 3) of a
    // parameter with the distribution none. setActiveFocus() can't give the
    // focus to the disabled standard uncertainty field, so the distribution
    // gets it. Before, no item in the window had the focus and Escape didn't
    // close the window.
    function test_escapeColumn3NoneDistribution() {
        addParameter( "A1", "m", 2, 0.5, "none" )
        select( 0, 3 )
        const w = createWindow()
        openWindow( w, true )
        verify( !item( w, "stdUncertaintyField" ).enabled )
        tryVerify( () => item( w, "distributionCombo" ).activeFocus )
        // Escape closes the window synchronously
        keyClick( Qt.Key_Escape )
        verify( !w.visible )
    }

    // Regression test: the validator of the DOF stepper accepts scientific
    // notation ("1e3"), but the stepper converted the text as an integer
    // (default valueFromText): the previous value was saved
    function test_dofText_data() {
        return [
            { tag: "integer", text: "12", dof: 12 },
            { tag: "scientific", text: "1e3", dof: 1000 },
            { tag: "groupSeparator", text: "1,000", dof: 1000 }
        ]
    }

    function test_dofText( data ) {
        const w = createWindow()
        openWindow( w, false )
        mouseClick( item( w, "dofCheckBox" ) )
        verify( !w.dofInfinite )
        const stepper = item( w, "dofStepper" )
        replaceText( stepper, data.text )
        verify( stepper.acceptableInput )
        verify( w.allAcceptableInputs )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( inputTable, "rows", 1 )
        select( 0, 0 )
        verify( !selectedParameter().getDOFInfinite() )
        compare( selectedParameter().getDOF(), data.dof )
    }

    // Regression test: DOF text that was typed but not committed before
    // Escape was shown again when the parameter was edited again (the value
    // didn't change, so the text wasn't updated) and committed when the
    // stepper lost the focus: the DOF was clamped to 1. Reproduced on
    // Windows, maybe not on every platform.
    function test_dofTextDiscardedAfterEscape() {
        addParameter( "A1", "m", 2, 0.5, "normal", false, 7 )
        select( 0, 5 )
        const w = createWindow()
        openWindow( w, true )
        const stepper = item( w, "dofStepper" )
        compare( stepper.text, "7" )
        replaceText( stepper, "0" )
        keyClick( Qt.Key_Escape )
        verify( !w.visible )

        openWindow( w, true )
        compare( stepper.text, "7" )
        compare( w.dof, 7 )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        select( 0, 0 )
        compare( selectedParameter().getDOF(), 7 )
    }

    // Regression test: a unit with leading/trailing white space was added
    // untrimmed to the units (the parameter gets the trimmed unit). The
    // trimmed unit wasn't in the units, so it was cleared when the parameter
    // was edited.
    function test_untrimmedUnit() {
        const w = createWindow()
        openWindow( w, false )
        replaceText( item( w, "unitCombo" ).comboBox.contentItem, " furlong " )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( inputTable, "rows", 1 )
        select( 0, 0 )
        compare( selectedParameter().getUnit(), "furlong" )
        verify( units().indexOf( "furlong" ) !== -1, "units without 'furlong'" )
        verify( units().indexOf( " furlong " ) === -1,
                "units contain ' furlong '" )

        openWindow( w, true )
        compare( w.unit, "furlong" )
        const unitCombo = item( w, "unitCombo" )
        compare( unitCombo.currentIndex, unitCombo.find( "furlong" ) )
    }
}
