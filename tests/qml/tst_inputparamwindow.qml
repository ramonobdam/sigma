// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of InputParamWindow, through its public interface
// (properties, functions) and the user interface (mouse/keyboard). The
// internal items are found by their objectName. The tests aim for masking
// MC/DC coverage of the decisions of InputParamWindow.qml: the comment of a
// test names the decision and the conditions it covers. The decisions of its
// base type BaseWindow are covered by tst_basewindow.qml. Known bugs are
// tested in the test_bug_* functions, marked with expectFailContinue().
TestCase {
    id: testCase

    name: "InputParamWindow"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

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

    // Without settings for the window position (it isn't stored)
    Component {
        id: windowComponent

        InputParamWindow {
            transientParent: parentWindow
            tableView: inputTable
            settingsObject: null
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

    // Used to lock an input parameter (by a running simulation)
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
        stopSimulation()
        appSettings.setMonteCarloDigits(
            testCase.initialSettings.monteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            testCase.initialSettings.monteCarloMaxNumOfBatches )
    }

    function startSimulation() {
        // Locks the input parameter A1. Settings for a long simulation, stopped
        // before it converges.
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        outputFixture.setName( "Y1" )
        outputFixture.setFormula( "A1 * 2" )
        outputFixture.setConfidence( 0.95 )
        calculation.addOutputParameter( outputFixture )
        tryVerify( () => calculation.outputValid )
        verify( calculation.runMonteCarlo() )
    }

    function stopSimulation() {
        if ( Properties.monteCarloRunning ) {
            calculation.stopAllMonteCarlo()
            tryVerify( () => !Properties.monteCarloRunning, 30000 )
        }
    }

    function init() {
        calculation.newProject()
        tryCompare( inputTable, "rows", 0 )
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

    function selectedParameter() {
        probe.setToSelected()
        return probe
    }

    function openCalculator( w ) {
        // Open the calculation window with the Calculate button
        mouseClick( helpers.item( w, "calculateButton" ) )
        const calculatorWindow = helpers.item( w, "inputCalculator" )
        tryVerify( () => calculatorWindow.visible && calculatorWindow.active )
        return calculatorWindow
    }

    // ---------------------------------------------------- defaults and title

    function test_defaults() {
        const w = createWindow( {}, defaultWindowComponent )
        compare( w.settingsKey, "inputParamWindow" )
        verify( w.settingsObject !== null )
        verify( w.persistentPosition )
        verify( w.edit )
        verify( !w.visible )
    }

    // windowTitle: edit ? ... : ...
    function test_title_data() {
        return [
            { tag: "edit", edit: true, windowTitle: "Edit input parameter" },
            { tag: "add", edit: false, windowTitle: "Add new input parameter" }
        ]
    }

    function test_title( data ) {
        const w = createWindow( { edit: data.edit } )
        compare( w.windowTitle, data.windowTitle )
        compare( w.titleBar.title, data.windowTitle )
    }

    // -------------------------------------------------- open() and getParam()

    // open() with the default editMode (true): the fields are set to the
    // selected parameter
    function test_open_edit() {
        addParameter( "A1", "m", 2.5, 0.25, "triangular", false, 7 )
        select( 0, 0 )
        const w = createWindow( { edit: false } )
        helpers.openWindow( w )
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
        // Its own name is valid
        verify( helpers.item( w, "nameField" ).valid )
        verify( w.allAcceptableInputs )
        // The ComboBoxes show the current unit/distribution
        compare( helpers.item( w, "unitCombo" ).currentIndex,
                 helpers.item( w, "unitCombo" ).find( "m" ) )
        compare( helpers.item( w, "distributionCombo" ).displayText,
                 "triangular" )
    }

    // open(): editMode && Properties.inputLocked (masking MC/DC: both true, a
    // new parameter, the selected parameter isn't locked). A locked parameter
    // can't be edited, the window stays hidden.
    function test_open_locked_data() {
        return [
            { tag: "editLocked", row: 0, edit: true, opened: false },
            { tag: "addLocked", row: 0, edit: false, opened: true },
            { tag: "editNotLocked", row: 1, edit: true, opened: true }
        ]
    }

    function test_open_locked( data ) {
        addParameter( "A1" )
        addParameter( "A2" )
        startSimulation()
        select( data.row, 0 )
        compare( Properties.inputLocked, data.row === 0 )
        const w = createWindow()
        if ( data.opened ) {
            helpers.openWindow( w, data.edit )
            compare( w.edit, data.edit )
            if ( !data.edit ) {
                // A new parameter can be saved
                mouseClick( helpers.item( w, "saveButton" ) )
                tryVerify( () => !w.visible )
                tryCompare( inputTable, "rows", 3 )
            }
        }
        else {
            w.open( data.edit )
            verify( !w.visible )
        }
    }

    // open( false ): a new name, the other fields are set to the selected
    // parameter
    function test_open_add() {
        addParameter( "X1", "kg", 3, 0.5, "arcsine", true, 1 )
        select( 0, 2 )
        const w = createWindow()
        helpers.openWindow( w, false )
        verify( !w.edit )
        compare( w.windowTitle, "Add new input parameter" )
        compare( w.name, "X2" )
        verify( helpers.item( w, "nameField" ).valid )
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
        helpers.openWindow( w, true )
        helpers.replaceText( helpers.item( w, "nominalField" ), "42" )
        helpers.closeWindow( w )
        compare( w.nominal, "42" )
        compare( w.name, "A1" )
        helpers.openWindow( w, true )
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
            { tag: "edit_column5Finite", edit: true, column: 5,
              item: "dofStepper", dofInfinite: false },
            // No current index: currentColumn -1
            { tag: "edit_noCurrentIndex", edit: true, column: -1,
              item: "nameField" },
            { tag: "add_column3", edit: false, column: 3, item: "nameField" }
        ]
    }

    function test_setActiveFocus( data ) {
        addParameter( "A1", "m", 2, 0.5, "uniform", data.dofInfinite ?? true )
        if ( data.column >= 0 ) {
            select( 0, data.column )
        }
        else {
            inputTable.selectionModel.clearCurrentIndex()
            tryCompare( inputTable, "currentColumn", -1 )
        }
        const w = createWindow()
        helpers.openWindow( w, data.edit )
        compare( w.tableView.currentColumn, data.column )
        const target = helpers.item( w, data.item )
        tryVerify( () => target.activeFocus )
        if ( data.item === "dofStepper" ) {
            // A new value can be typed
            verify( target.contentItem.activeFocus )
        }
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
        helpers.openWindow( w, false )
        compare( w.name, "X1" )
        const checkBox = helpers.item( w, "dofCheckBox" )
        const stepper = helpers.item( w, "dofStepper" )

        // Specified (finite) degrees of freedom
        mouseClick( checkBox )
        verify( !w.dofInfinite )
        verify( stepper.visible )

        if ( data.field === "nameField" ) {
            helpers.replaceText( helpers.item( w, "nameField" ).textField,
                                 data.text )
            verify( !helpers.item( w, "nameField" ).valid )
        }
        else if ( data.field !== "" ) {
            const field = helpers.item( w, data.field )
            helpers.replaceText( field, data.text )
            verify( !field.acceptableInput )
        }
        if ( data.infinite ) {
            mouseClick( checkBox )
            verify( w.dofInfinite )
            verify( !stepper.acceptableInput )
        }
        compare( w.allAcceptableInputs, data.expected )

        // saveAndReturn() by the Save button: only saved when acceptable
        mouseClick( helpers.item( w, "saveButton" ) )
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
        helpers.openWindow( w, false )
        const nameField = helpers.item( w, "nameField" )
        helpers.replaceText( nameField.textField, "A1" )
        verify( !nameField.valid )
        verify( !w.allAcceptableInputs )
        helpers.replaceText( nameField.textField, "B1" )
        verify( nameField.valid )
        helpers.closeWindow( w )

        helpers.openWindow( w, true )
        helpers.replaceText( nameField.textField, "B1" )
        verify( nameField.valid )
        helpers.replaceText( nameField.textField, "A1" )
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
        helpers.openWindow( w, false )
        const stdField = helpers.item( w, "stdUncertaintyField" )
        helpers.replaceText( stdField, "0.75" )
        helpers.chooseItem( helpers.item( w, "distributionCombo" ),
                            data.distribution )
        compare( w.distribution, data.distribution )
        compare( helpers.item( w, "distributionCombo" ).displayText,
                 data.distribution )
        compare( w.noneDistribution, data.none )
        compare( stdField.enabled, !data.none )
        compare( stdField.validator === null, data.none )
        verify( w.allAcceptableInputs )

        mouseClick( helpers.item( w, "saveButton" ) )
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
        helpers.openWindow( w, false )
        const stdField = helpers.item( w, "stdUncertaintyField" )
        helpers.replaceText( stdField, "1e" )
        verify( !stdField.acceptableInput )
        verify( !w.allAcceptableInputs )
        helpers.chooseItem( helpers.item( w, "distributionCombo" ),
                            "none" )
        compare( w.distribution, "none" )
        verify( stdField.acceptableInput )
        verify( w.allAcceptableInputs )
        helpers.chooseItem( helpers.item( w, "distributionCombo" ),
                            "student's t" )
        compare( w.distribution, "student's t" )
        verify( !stdField.acceptableInput )
    }

    // The largest value of the degrees of freedom fits in the field
    function test_dofStepperWidth() {
        addParameter( "A1", "m", 2, 0.5, "normal", false, 1000000 )
        select( 0, 0 )
        const w = createWindow()
        helpers.openWindow( w, true )
        const field = helpers.item( w, "dofStepper" ).contentItem
        compare( w.dof, 1000000 )
        verify( field.contentWidth <=
                field.width - field.leftPadding - field.rightPadding )
    }

    // The stepper is only visible for a specified (finite) number of degrees
    // of freedom, its value is saved
    function test_dofStepperVisible() {
        const w = createWindow()
        helpers.openWindow( w, false )
        const stepper = helpers.item( w, "dofStepper" )
        verify( w.dofInfinite )
        verify( !stepper.visible )
        mouseClick( helpers.item( w, "dofCheckBox" ) )
        verify( !w.dofInfinite )
        verify( stepper.visible )
        helpers.replaceText( stepper, "12" )
        mouseClick( helpers.item( w, "saveButton" ) )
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
        helpers.openWindow( w, false )
        const stdField = helpers.item( w, "stdUncertaintyField" )
        const toolTip = helpers.item( w, "stdUncertaintyToolTip" )
        compare( toolTip.text, Properties.tipNoDistribution )
        helpers.chooseItem( helpers.item( w, "distributionCombo" ),
                            data.none ? "none" : "normal" )
        compare( w.distribution, data.none ? "none" : "normal" )
        mouseMove( data.hovered ? stdField : helpers.item( w, "nominalField" ) )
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
        helpers.openWindow( w, true )
        helpers.replaceText( helpers.item( w, "nameField" ).textField, "B2" )
        helpers.replaceText( helpers.item( w, "nominalField" ), "3.5" )
        helpers.replaceText( helpers.item( w, "stdUncertaintyField" ), "0.125" )
        mouseClick( helpers.item( w, "saveButton" ) )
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
        helpers.openWindow( w, false )
        helpers.replaceText( helpers.item( w, "nominalField" ), "-7" )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( inputTable, "rows", 2 )
        compare( inputTable.currentColumn, 3 )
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
            { tag: "distribution", column: 4 },
            { tag: "dof", column: 5 }
        ]
    }

    function test_acceptedByKey( data ) {
        // Finite degrees of freedom: the stepper has the focus in column 5
        addParameter( "A1", "m", 2, 0.5, "uniform", false, 7 )
        select( 0, data.column )   // setActiveFocus(): focus on the field
        const w = createWindow()
        helpers.openWindow( w, true )
        select( 0, data.column === 5 ? 0 : 5 )
        keyClick( Qt.Key_Return )
        tryVerify( () => !w.visible )
        compare( inputTable.currentRow, 0 )
        compare( inputTable.currentColumn, data.column )
    }

    // Return, and Enter of the numeric keypad, save the degrees of freedom that
    // were just typed (not the previous value)
    function test_dofAcceptedByKey_data() {
        return [
            { tag: "return", key: Qt.Key_Return },
            { tag: "enter", key: Qt.Key_Enter }
        ]
    }

    function test_dofAcceptedByKey( data ) {
        addParameter( "A1", "m", 2, 0.5, "uniform", false, 7 )
        select( 0, 5 )
        const w = createWindow()
        helpers.openWindow( w, true )
        helpers.replaceText( helpers.item( w, "dofStepper" ), "1e3" )
        keyClick( data.key )
        tryVerify( () => !w.visible )
        compare( selectedParameter().getDOF(), 1000 )
    }

    // returnFocus(): only changes the current column in edit mode
    function test_returnFocus() {
        addParameter( "A1" )
        select( 0, 4 )
        const w = createWindow()
        helpers.openWindow( w, true )
        w.returnFocus()   // default column 0
        compare( inputTable.currentColumn, 0 )
        w.returnFocus( 3 )
        compare( inputTable.currentColumn, 3 )
        compare( inputTable.currentRow, 0 )
        helpers.closeWindow( w )

        helpers.openWindow( w, false )
        w.returnFocus( 1 )
        compare( inputTable.currentColumn, 3 )
    }

    // Cancel and Escape close the window without saving
    function test_cancelAndEscape() {
        addParameter( "A1" )
        select( 0, 2 )
        const w = createWindow()
        helpers.openWindow( w, true )
        helpers.replaceText( helpers.item( w, "nominalField" ), "9" )
        mouseClick( helpers.item( w, "cancelButton" ) )
        tryVerify( () => !w.visible )

        helpers.openWindow( w, true )
        helpers.replaceText( helpers.item( w, "nominalField" ), "9" )
        keyClick( Qt.Key_Escape )
        tryVerify( () => !w.visible )
        compare( inputTable.rows, 1 )
        compare( selectedParameter().getNominalValue(), 2 )
    }

    // ----------------------------------------------------------- calculation

    // applyCalculation(): hasEstimate, fillsDistribution, hasDistribution and
    // !dofInfinite (each true and false). Only the calculated values are
    // filled in, with full precision, and saved. none: the distribution before
    // the calculation is none. Other values keep the values of the parameter:
    // an estimate of 2, student's t or none and 7 degrees of freedom.
    function test_applyCalculation_data() {
        return [
            { tag: "readings", tab: "readingsTab", none: false,
              fields: { readingsArea: "10.12 10.08 10.15" },
              estimate: 30.35 / 3,
              stdUncertainty: Math.sqrt( 0.0037 / 9 ),
              distribution: "student's t", dofInfinite: false, dof: 2 },
            { tag: "halfWidth", tab: "halfWidthTab", none: false,
              fields: { halfWidthField: "0.5" },
              estimate: 2, stdUncertainty: 0.5 / Math.sqrt( 3 ),
              distribution: "uniform", dofInfinite: true },
            { tag: "limits", tab: "limitsTab", none: true,
              fields: { lowerLimitField: "18", upperLimitField: "22" },
              estimate: 20, stdUncertainty: 2 / Math.sqrt( 3 ),
              distribution: "uniform", dofInfinite: true },
            { tag: "coverageFactor", tab: "expandedTab", none: false,
              fields: { expandedField: "0.3" },
              estimate: 2, stdUncertainty: 0.15,
              distribution: "student's t", dofInfinite: false, dof: 7 },
            { tag: "coverageFactorNone", tab: "expandedTab", none: true,
              fields: { expandedField: "0.3" },
              estimate: 2, stdUncertainty: 0.15,
              distribution: "normal", dofInfinite: false, dof: 7 }
        ]
    }

    function test_applyCalculation( data ) {
        addParameter( "A1", "m", 2, 0.5, data.none ? "none" : "student's t",
                      false, 7 )
        select( 0, 0 )
        const w = createWindow()
        helpers.openWindow( w, true )
        const calculatorWindow = openCalculator( w )
        compare( calculatorWindow.unit, "m" )
        compare( calculatorWindow.currentDistribution, w.distribution )
        mouseClick( helpers.item( calculatorWindow, data.tab ) )
        for ( const name in data.fields ) {
            helpers.item( calculatorWindow, name ).text = data.fields[ name ]
        }
        mouseClick( helpers.item( calculatorWindow, "applyButton" ) )
        tryVerify( () => !calculatorWindow.visible )
        verify( w.visible )
        helpers.reactivate( w )

        fuzzyCompare( Number( w.nominal ), data.estimate, 1e-14 )
        fuzzyCompare( Number( w.stdUncertainty ), data.stdUncertainty, 1e-14 )
        compare( w.distribution, data.distribution )
        compare( helpers.item( w, "distributionCombo" ).displayText,
                 data.distribution )
        compare( w.dofInfinite, data.dofInfinite )
        verify( w.allAcceptableInputs )

        // Nothing is saved before the Save button is clicked
        compare( selectedParameter().getDOF(), 7 )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        const p = selectedParameter()
        fuzzyCompare( p.getNominalValue(), data.estimate, 1e-14 )
        fuzzyCompare( p.getStdUncertainty(), data.stdUncertainty, 1e-14 )
        compare( p.getDistributionAsString(), data.distribution )
        compare( p.getDOFInfinite(), data.dofInfinite )
        if ( !data.dofInfinite ) {
            compare( p.getDOF(), data.dof )
        }
    }

    // Cancel of the calculation window doesn't change the fields, the focus
    // returns to the Calculate button
    function test_cancelCalculation() {
        const w = createWindow()
        helpers.openWindow( w, false )
        helpers.replaceText( helpers.item( w, "nominalField" ), "3" )
        const calculatorWindow = openCalculator( w )
        helpers.item( calculatorWindow, "readingsArea" ).text = "1 2 3 4"
        verify( calculatorWindow.calculator.valid )
        mouseClick( helpers.item( calculatorWindow,
                                  "cancelCalculationButton" ) )
        tryVerify( () => !calculatorWindow.visible )
        verify( w.visible )
        helpers.reactivate( w )
        compare( w.nominal, "3" )
        verify( w.dofInfinite )
        verify( helpers.item( w, "calculateButton" ).activeFocus )
    }

    // The entered data of the calculation is kept after Apply and Cancel while
    // the window is open, and cleared when the window is opened again
    function test_calculationDataKept() {
        addParameter( "A1" )
        select( 0, 0 )
        const w = createWindow()
        helpers.openWindow( w, true )
        for ( const button of [ "applyButton", "cancelCalculationButton" ] ) {
            const calculatorWindow = openCalculator( w )
            const area = helpers.item( calculatorWindow, "readingsArea" )
            if ( button === "applyButton" ) {
                compare( area.text, "" )
                area.text = "1 2 3 4"
            }
            else {
                compare( area.text, "1 2 3 4" )
                verify( calculatorWindow.calculator.valid )
            }
            mouseClick( helpers.item( calculatorWindow, button ) )
            tryVerify( () => !calculatorWindow.visible )
            helpers.reactivate( w )
        }
        const calculatorWindow = openCalculator( w )
        const area = helpers.item( calculatorWindow, "readingsArea" )
        compare( area.text, "1 2 3 4" )
        helpers.closeWindow( calculatorWindow )
        helpers.reactivate( w )
        helpers.closeWindow( w )

        helpers.openWindow( w, true )
        openCalculator( w )
        compare( area.text, "" )
        verify( !calculatorWindow.calculator.valid )
    }

    // The Calculate properties button is between the degrees of freedom and
    // the Save button in the tab order. The stepper is skipped when the
    // degrees of freedom are infinite (it's hidden). Enter opens the
    // calculation window.
    function test_calculateButtonKeys_data() {
        return [
            { tag: "infinite", dofInfinite: true, previous: "dofCheckBox" },
            { tag: "finite", dofInfinite: false, previous: "dofStepper" }
        ]
    }

    function test_calculateButtonKeys( data ) {
        addParameter( "A1", "m", 2, 0.5, "normal", data.dofInfinite, 5 )
        select( 0, 5 )
        const w = createWindow()
        helpers.openWindow( w, true )
        const checkBox = helpers.item( w, "dofCheckBox" )
        const previous = helpers.item( w, data.previous )
        const button = helpers.item( w, "calculateButton" )
        const saveButton = helpers.item( w, "saveButton" )
        // setActiveFocus(): focus on the checkbox or the stepper
        tryVerify( () => previous.activeFocus )
        if ( !data.dofInfinite ) {
            keyClick( Qt.Key_Backtab )
            verify( checkBox.activeFocus )
            keyClick( Qt.Key_Tab )
            verify( previous.activeFocus )
        }
        keyClick( Qt.Key_Tab )
        verify( button.activeFocus )
        keyClick( Qt.Key_Tab )
        verify( saveButton.activeFocus )
        keyClick( Qt.Key_Backtab )
        verify( button.activeFocus )
        keyClick( Qt.Key_Backtab )
        verify( previous.activeFocus )
        keyClick( Qt.Key_Tab )
        keyClick( Qt.Key_Return )
        const calculatorWindow = helpers.item( w, "inputCalculator" )
        tryVerify( () => calculatorWindow.visible && calculatorWindow.active )
        keyClick( Qt.Key_Escape )
        tryVerify( () => !calculatorWindow.visible )
        verify( w.visible )
    }

    // ---------------------------------------------------------------- layout

    // The name and unit are in the left column, the other fields and the
    // Calculate properties button in the right column, on both sides of the
    // separator. The separator runs from the top of the columns to their
    // bottom, above the horizontal rule and the Save button.
    function test_columns_data() {
        return [
            { tag: "nameField", left: true },
            { tag: "unitCombo", left: true },
            { tag: "nominalField", left: false },
            { tag: "stdUncertaintyField", left: false },
            { tag: "distributionCombo", left: false },
            { tag: "dofCheckBox", left: false },
            { tag: "dofStepper", left: false },
            { tag: "calculateButton", left: false }
        ]
    }

    function test_columns( data ) {
        addParameter( "A1", "m", 2, 0.5, "normal", false, 5 )
        select( 0, 0 )
        const w = createWindow()
        helpers.openWindow( w, true )
        const separator = helpers.item( w, "columnSeparator" )
        const separatorLeft = separator.mapToItem( null, 0, 0 ).x
        const separatorRight = separatorLeft + separator.width
        const item = helpers.item( w, data.tag )
        verify( item.visible )
        const itemLeft = item.mapToItem( null, 0, 0 ).x
        const itemRight = itemLeft + item.width
        if ( data.left ) {
            verify( itemLeft >= 0 )
            verify( itemRight < separatorLeft )
        }
        else {
            verify( itemLeft > separatorRight )
            verify( itemRight <= w.width )
        }

        // The separator is as high as the columns, above the Save button
        const leftColumn = helpers.item( w, "leftColumn" )
        const rightColumn = helpers.item( w, "rightColumn" )
        const top = separator.mapToItem( null, 0, 0 ).y
        const bottom = top + separator.height
        compare( top, leftColumn.mapToItem( null, 0, 0 ).y )
        compare( top, rightColumn.mapToItem( null, 0, 0 ).y )
        compare( bottom, top + rightColumn.height )
        verify( item.mapToItem( null, 0, item.height ).y <= bottom )
        const saveButton = helpers.item( w, "saveButton" )
        verify( bottom < saveButton.mapToItem( null, 0, 0 ).y )
    }

    // The unacceptable input message of a field fits in its column
    function test_messageFits_data() {
        return [
            { tag: "nameField", text: "A1", left: true },
            { tag: "nominalField", text: "1e", left: false },
            { tag: "stdUncertaintyField", text: "1e", left: false },
            { tag: "dofStepper", text: "0", left: false }
        ]
    }

    function test_messageFits( data ) {
        addParameter( "A1" )
        const w = createWindow()
        helpers.openWindow( w, false )
        const field = helpers.item( w, data.tag )
        const isStepper = data.tag === "dofStepper"
        if ( isStepper ) {
            mouseClick( helpers.item( w, "dofCheckBox" ) )
            verify( field.visible )
        }
        helpers.replaceText( field.textField ?? field, data.text )
        // The text field of the stepper has its own (hidden) message
        const message = findChild( field, isStepper ?
                                             "stepperMessage" :
                                             "unacceptableInputMessage" )
        verify( message.visible )
        verify( message.width > 0 )
        const right = message.mapToItem( null, message.width, 0 ).x
        const column = helpers.item( w, data.left ? "leftColumn" :
                                                    "rightColumn" )
        verify( right <= column.mapToItem( null, column.width, 0 ).x )
    }

    // --------------------------------------------------------- density graph

    // Masking MC/DC of the valid binding of the graph:
    // nominalField.acceptableInput && ( noneDistribution ||
    // stdUncertaintyField.acceptableInput ) && ( dofInfinite ||
    // dofStepper.acceptableInput ). Not covered: noneDistribution true with
    // an unacceptable standard uncertainty (the field has no validator then,
    // test_noneDistribution_disablesValidator).
    function test_densityGraphValid_data() {
        return [
            { tag: "allAcceptable", field: "", text: "", infinite: false,
              expected: true },
            { tag: "nominalUnacceptable", field: "nominalField", text: "1e",
              infinite: false, expected: false },
            { tag: "stdUncertaintyUnacceptable", field: "stdUncertaintyField",
              text: "1e", infinite: false, expected: false },
            { tag: "dofUnacceptable", field: "dofStepper", text: "0",
              infinite: false, expected: false },
            { tag: "dofUnacceptableButInfinite", field: "dofStepper",
              text: "0", infinite: true, expected: true }
        ]
    }

    function test_densityGraphValid( data ) {
        const w = createWindow()
        helpers.openWindow( w, false )
        const checkBox = helpers.item( w, "dofCheckBox" )
        const graph = helpers.item( w, "densityGraph" )
        mouseClick( checkBox )
        verify( !w.dofInfinite )
        if ( data.field !== "" ) {
            helpers.replaceText( helpers.item( w, data.field ), data.text )
        }
        if ( data.infinite ) {
            mouseClick( checkBox )
            verify( w.dofInfinite )
        }
        compare( graph.valid, data.expected )
        compare( graph.showGraph, data.expected )
        compare( findChild( graph, "invalidMessage" ).visible,
                 !data.expected )
    }

    // The graph follows the fields while typing (before Enter or leaving a
    // field), with the name and unit as the title. An invalid name doesn't
    // hide the graph. The graph grows from the x-axis when the window opens.
    function test_densityGraphFollowsFields() {
        addParameter( "A1", "m", 2, 0.5, "uniform", false, 3 )
        select( 0, 0 )
        const w = createWindow()
        helpers.openWindow( w, true )
        const graph = helpers.item( w, "densityGraph" )
        tryCompare( graph, "growth", 1 )
        const curve = graph.curve
        compare( curve.distribution, "uniform" )
        compare( curve.mean, 2 )
        compare( curve.stdDev, 0.5 )
        verify( !curve.dofInfinite )
        compare( curve.dof, 3 )
        compare( graph.title, "A1 [m]" )

        helpers.replaceText( helpers.item( w, "nominalField" ), "5" )
        compare( curve.mean, 5 )
        helpers.replaceText( helpers.item( w, "stdUncertaintyField" ), "2" )
        compare( curve.stdDev, 2 )
        const stepper = helpers.item( w, "dofStepper" )
        helpers.replaceText( stepper, "7" )
        compare( stepper.value, 3 )
        compare( curve.dof, 7 )
        helpers.replaceText( stepper, "1e2" )
        compare( curve.dof, 100 )
        const unitCombo = helpers.item( w, "unitCombo" )
        helpers.replaceText( unitCombo.comboBox.contentItem, "mm" )
        compare( graph.title, "A1 [mm]" )

        helpers.replaceText( helpers.item( w, "nameField" ).textField, "1x" )
        verify( !helpers.item( w, "nameField" ).valid )
        compare( graph.title, "1x [mm]" )
        verify( graph.showGraph )
    }

    // The distribution none is a constant: the standard uncertainty isn't
    // used (0)
    function test_densityGraphNone() {
        addParameter( "A1", "m", 2, 0.5, "none" )
        select( 0, 0 )
        const w = createWindow()
        helpers.openWindow( w, true )
        const curve = helpers.item( w, "densityGraph" ).curve
        compare( curve.stdDev, 0 )
        verify( curve.valid )
        verify( curve.constant )
    }

    // ----------------------------------------------------------------- units

    // Adding or updating a parameter adds its unit to the units (if it isn't
    // in them yet, UncertaintyCalculation), so the unit is selected in the
    // ComboBox when the parameter is edited again. A new unit gets a name
    // that isn't in the units yet (helpers.newUnit()).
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
        const unit = data.added ? helpers.newUnit( data.unit ) : data.unit
        const count = helpers.units().length
        compare( helpers.units().indexOf( unit ) === -1, data.added )
        const w = createWindow()
        helpers.openWindow( w, data.edit )
        const unitCombo = helpers.item( w, "unitCombo" )
        helpers.replaceText( unitCombo.comboBox.contentItem, unit )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        const row = data.edit ? 0 : 1
        tryCompare( inputTable, "rows", row + 1 )
        select( row, 1 )
        compare( selectedParameter().getUnit(), unit )
        compare( helpers.units().length, data.added ? count + 1 : count )
        verify( helpers.units().indexOf( unit ) !== -1 )

        helpers.openWindow( w, true )
        compare( w.unit, unit )
        compare( unitCombo.currentIndex, unitCombo.find( unit ) )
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
        const stdLabel = helpers.item( w, "stdUncertaintyLabel" )
        const dofLabel = helpers.item( w, "dofLabel" )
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
        helpers.openWindow( w, false )
        const nominalField = helpers.item( w, "nominalField" )
        const stdField = helpers.item( w, "stdUncertaintyField" )
        helpers.replaceText( nominalField, "1,000" )
        helpers.replaceText( stdField, "1,000" )
        verify( nominalField.acceptableInput )
        verify( stdField.acceptableInput )
        verify( w.allAcceptableInputs )
        mouseClick( helpers.item( w, "saveButton" ) )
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
        helpers.openWindow( w, true )
        verify( !helpers.item( w, "stdUncertaintyField" ).enabled )
        tryVerify( () => helpers.item( w, "distributionCombo" ).activeFocus )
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
        helpers.openWindow( w, false )
        mouseClick( helpers.item( w, "dofCheckBox" ) )
        verify( !w.dofInfinite )
        const stepper = helpers.item( w, "dofStepper" )
        helpers.replaceText( stepper, data.text )
        verify( stepper.acceptableInput )
        verify( w.allAcceptableInputs )
        mouseClick( helpers.item( w, "saveButton" ) )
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
        helpers.openWindow( w, true )
        const stepper = helpers.item( w, "dofStepper" )
        compare( stepper.text, "7" )
        helpers.replaceText( stepper, "0" )
        keyClick( Qt.Key_Escape )
        verify( !w.visible )

        helpers.openWindow( w, true )
        compare( stepper.text, "7" )
        compare( w.dof, 7 )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        select( 0, 0 )
        compare( selectedParameter().getDOF(), 7 )
    }

    // Regression test: a unit with leading/trailing white space was added
    // untrimmed to the units (the parameter gets the trimmed unit). The
    // trimmed unit wasn't in the units, so it was cleared when the parameter
    // was edited.
    function test_untrimmedUnit() {
        const unit = helpers.newUnit( "furlong" )
        const w = createWindow()
        helpers.openWindow( w, false )
        helpers.replaceText(
            helpers.item( w, "unitCombo" ).comboBox.contentItem,
            " " + unit + " "
        )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( inputTable, "rows", 1 )
        select( 0, 0 )
        compare( selectedParameter().getUnit(), unit )
        verify( helpers.units().indexOf( unit ) !== -1,
                "units without the unit" )
        verify( helpers.units().indexOf( " " + unit + " " ) === -1,
                "units contain the untrimmed unit" )

        helpers.openWindow( w, true )
        compare( w.unit, unit )
        const unitCombo = helpers.item( w, "unitCombo" )
        compare( unitCombo.currentIndex, unitCombo.find( unit ) )
    }
}
