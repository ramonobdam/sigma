// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of OutputParamWindow, through its public interface
// (properties, functions) and the user interface (mouse/keyboard). The
// internal items are found by their objectName. The tests aim for masking
// MC/DC coverage of the decisions of OutputParamWindow.qml: the comment of a
// test names the decision and the conditions it covers. The decisions of
// BaseWindow are covered by tst_inputparamwindow.qml. Known bugs are tested
// in the test_bug_* functions, marked with expectFailContinue().
//
// Not covered: statusMessage.visible false (error.length === 0). evaluate()
// runs whenever the window is shown, and OutputParameter always sets an
// error text when it compiles, also for a valid expression.
TestCase {
    id: testCase

    name: "OutputParamWindow"
    when: windowShown

    // The transient parent of the window (like the main window in the
    // application) with a stand-in for the output parameter table of the main
    // window, using the real model and selection model of the calculation
    ParentWindow {
        id: parentWindow

        visible: true

        TableView {
            id: outputTable

            anchors.fill: parent
            model: calculation.outputItemModel()
            selectionModel: calculation.outputSelectionModel()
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

        OutputParamWindow {
            transientParent: parentWindow
            tableView: outputTable
            settingsObject: null
        }
    }

    // Used to add fixture parameters to the models, to read the selected
    // output parameter of the model and to evaluate a formula
    InputParameter {
        id: inputFixture
    }

    OutputParameter {
        id: outputFixture
    }

    OutputParameter {
        id: probe
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        calculation.newProject()
        tryCompare( outputTable, "rows", 0 )
        tryVerify( () => calculation.inputItemModel().rowCount() === 0 )
    }

    function addInputParameter( name, nominal = 2 ) {
        inputFixture.setName( name )
        inputFixture.setUnit( "m" )
        inputFixture.setNominalValue( nominal )
        inputFixture.setStdUncertainty( 0.5 )
        inputFixture.setDistribution( "normal" )
        const model = calculation.inputItemModel()
        const rows = model.rowCount()
        calculation.addInputParameter( inputFixture )
        tryVerify( () => model.rowCount() === rows + 1 )
    }

    function addOutputParameter( name, formula, unit = "m",
                                 confidence = 0.95 ) {
        outputFixture.setName( name )
        outputFixture.setFormula( formula )
        outputFixture.setUnit( unit )
        outputFixture.setConfidence( confidence )
        const rows = outputTable.rows
        calculation.addOutputParameter( outputFixture )
        tryCompare( outputTable, "rows", rows + 1 )
    }

    function select( row, column ) {
        outputTable.selectionModel.setCurrentIndex(
            outputTable.index( row, column ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        tryCompare( outputTable, "currentRow", row )
        tryCompare( outputTable, "currentColumn", column )
    }

    function createWindow( properties = {} ) {
        const w = createTemporaryObject( windowComponent, testCase,
                                         properties )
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

    function replaceText( target, text, shown = text ) {
        // Replace the text of a text input like a user: click it, remove the
        // text and type the new text. Backspace and Delete remove the text on
        // both sides of the cursor, wherever the click put it (no End: on
        // macOS it doesn't move the cursor to the end of the line). shown:
        // the text when the validator rejects some of the typed characters.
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
        compare( target.text, shown )
    }

    function selectedParameter() {
        probe.setToSelected()
        return probe
    }

    function nominalOf( formula ) {
        // The nominal value text of a formula, like evaluate() shows it
        probe.setFormula( formula )
        probe.compile( false )
        return probe.getNominalValueAsString()
    }

    function units() {
        const model = calculation.unitsModel()
        let list = []
        for ( let i = 0; i < model.rowCount(); ++i ) {
            list.push( model.data( model.index( i, 0 ) ) )
        }
        return list
    }

    // ----------------------------------------------------------------- title

    // windowTitle: edit ? ... : ...
    function test_title_data() {
        return [
            { tag: "edit", edit: true, windowTitle: "Edit output parameter" },
            { tag: "add", edit: false,
              windowTitle: "Add new output parameter" }
        ]
    }

    function test_title( data ) {
        const w = createWindow( { edit: data.edit } )
        compare( w.windowTitle, data.windowTitle )
    }

    // -------------------------------------------------- open() and getParam()

    // onVisibleChanged, !edit false: the fields are set to the selected
    // parameter and evaluated
    function test_open_edit() {
        addInputParameter( "X1", 2 )
        addOutputParameter( "Y1", "X1*2", "kg", 0.99 )
        select( 0, 0 )
        const w = createWindow( { edit: false } )
        openWindow( w )
        verify( w.edit )
        compare( w.name, "Y1" )
        compare( w.formula, "X1*2" )
        compare( w.unit, "kg" )
        compare( w.confidence, "99" )
        compare( w.nominal, nominalOf( "X1*2" ) )
        verify( w.valid )
        verify( item( w, "statusMessage" ).visible )
        verify( item( w, "nameField" ).valid )   // its own name is valid
        verify( w.allAcceptableInputs )
        compare( item( w, "unitCombo" ).currentIndex,
                 item( w, "unitCombo" ).find( "kg" ) )
    }

    // onVisibleChanged, !edit true: a new name and an empty formula, the
    // other fields are set to the selected parameter
    function test_open_add() {
        addInputParameter( "X1" )
        addOutputParameter( "Y1", "X1*2", "kg", 0.99 )
        select( 0, 2 )
        const w = createWindow()
        openWindow( w, false )
        verify( !w.edit )
        compare( w.name, "Y2" )
        verify( item( w, "nameField" ).valid )
        compare( w.formula, "" )
        compare( w.unit, "kg" )
        compare( w.confidence, "99" )
        verify( !w.valid )   // empty formula
    }

    // ------------------------------------------------------- setActiveFocus()

    function test_setActiveFocus_data() {
        return [
            { tag: "edit_column0", edit: true, column: 0, item: "nameField" },
            { tag: "edit_column1", edit: true, column: 1,
              item: "formulaField" },
            { tag: "edit_column2", edit: true, column: 2, item: "unitCombo" },
            { tag: "edit_column3", edit: true, column: 3,
              item: "confidenceField" },
            // No current index: currentColumn -1 (default branch)
            { tag: "edit_noCurrentIndex", edit: true, column: -1,
              item: "nameField" },
            { tag: "add_column3", edit: false, column: 3, item: "nameField" }
        ]
    }

    function test_setActiveFocus( data ) {
        addInputParameter( "X1" )
        addOutputParameter( "Y1", "X1" )
        if ( data.column >= 0 ) {
            select( 0, data.column )
        }
        else {
            outputTable.selectionModel.clearCurrentIndex()
            tryCompare( outputTable, "currentColumn", -1 )
        }
        const w = createWindow()
        openWindow( w, data.edit )
        compare( w.tableView.currentColumn, data.column )
        const target = item( w, data.item )
        tryVerify( () => target.activeFocus )
    }

    // ------------------------------------------- insert an input parameter

    // setCurrentIndexParam(): editText.length === 0 true (the window was
    // created before there were input parameters: no current item) and false
    // (the chosen input parameter is kept)
    function test_paramComboIndex() {
        const w = createWindow()
        const paramCombo = item( w, "paramCombo" )
        addInputParameter( "X1" )
        addInputParameter( "X2" )
        openWindow( w, false )
        compare( paramCombo.currentIndex, 0 )
        compare( w.insertParam, "X1" )

        paramCombo.currentIndex = 1
        closeWindow( w )
        openWindow( w, false )
        compare( paramCombo.currentIndex, 1 )
        compare( w.insertParam, "X2" )
    }

    // paramCombo.enabled and insertButton.enabled: count > 0
    function test_insertEnabled_data() {
        return [
            { tag: "noInputParameters", inputs: 0, enabled: false },
            { tag: "inputParameters", inputs: 1, enabled: true }
        ]
    }

    function test_insertEnabled( data ) {
        if ( data.inputs > 0 ) {
            addInputParameter( "X1" )
        }
        const w = createWindow()
        openWindow( w, false )
        compare( item( w, "paramCombo" ).enabled, data.enabled )
        compare( item( w, "insertButton" ).enabled, data.enabled )
    }

    // The Insert button and Return in the ComboBox (accepted()) insert the
    // chosen input parameter at the cursor of the formula field
    function test_insertParam_data() {
        return [
            { tag: "insertButton", returnKey: false },
            { tag: "returnKey", returnKey: true }
        ]
    }

    function test_insertParam( data ) {
        addInputParameter( "X1" )
        addInputParameter( "X2" )
        const w = createWindow()
        openWindow( w, false )
        replaceText( item( w, "formulaField" ).textField, "2*" )
        const paramCombo = item( w, "paramCombo" )
        paramCombo.currentIndex = 1
        if ( data.returnKey ) {
            paramCombo.forceActiveFocus()
            tryVerify( () => paramCombo.activeFocus )
            keyClick( Qt.Key_Return )
        }
        else {
            mouseClick( item( w, "insertButton" ) )
        }
        compare( w.formula, "2*X2" )
    }

    // --------------------------------------------------------------- evaluate

    // The Evaluate button: the nominal value, valid (the icon) and the error
    // of the formula
    function test_evaluate_data() {
        return [
            { tag: "valid", formula: "X1*3", valid: true },
            { tag: "emptyFormula", formula: "", valid: false },
            { tag: "syntaxError", formula: "X1*", valid: false }
        ]
    }

    function test_evaluate( data ) {
        addInputParameter( "X1", 2 )
        addOutputParameter( "Y1", "X1*2" )
        select( 0, 1 )
        const w = createWindow()
        openWindow( w, true )
        verify( w.valid )
        const error = w.error
        replaceText( item( w, "formulaField" ).textField, data.formula )
        mouseClick( item( w, "evaluateButton" ) )
        compare( w.valid, data.valid )
        verify( w.error.length > 0 )
        verify( item( w, "statusMessage" ).visible )
        compare( w.nominal, nominalOf( data.formula ) )
        if ( !data.valid ) {
            verify( w.error !== error, w.error )
        }
    }

    // --------------------------------------------------- allAcceptableInputs

    // Masking MC/DC of nameField.valid && confidenceField.acceptableInput,
    // with the decision of saveAndReturn() (Save button)
    function test_allAcceptableInputs_data() {
        return [
            { tag: "allAcceptable", field: "", text: "", expected: true },
            // An output name only has to be unique and not empty
            { tag: "nameInvalid", field: "nameField", text: "",
              expected: false },
            // The validator doesn't accept typing a value outside the range
            { tag: "confidenceUnacceptable", field: "confidenceField",
              text: "", expected: false }
        ]
    }

    function test_allAcceptableInputs( data ) {
        addInputParameter( "X1" )
        const w = createWindow()
        openWindow( w, false )
        compare( w.name, "Y1" )
        replaceText( item( w, "formulaField" ).textField, "X1" )

        if ( data.field === "nameField" ) {
            replaceText( item( w, "nameField" ).textField, data.text )
            verify( !item( w, "nameField" ).valid )
        }
        else if ( data.field !== "" ) {
            const field = item( w, data.field )
            replaceText( field, data.text )
            verify( !field.acceptableInput )
        }
        compare( w.allAcceptableInputs, data.expected )

        // saveAndReturn() by the Save button: only saved when acceptable
        mouseClick( item( w, "saveButton" ) )
        if ( data.expected ) {
            tryVerify( () => !w.visible )
            tryCompare( outputTable, "rows", 1 )
            select( 0, 0 )
            compare( selectedParameter().getName(), "Y1" )
        }
        else {
            // Save closes the window synchronously
            verify( w.visible )
            compare( outputTable.rows, 0 )
        }
    }

    // A name that already exists is invalid when adding, the own name of the
    // selected parameter is valid when editing (showValidName() on textEdited)
    function test_showValidName() {
        addInputParameter( "X1" )
        addOutputParameter( "Y1", "X1" )
        select( 0, 0 )
        const w = createWindow()
        openWindow( w, false )
        const nameField = item( w, "nameField" )
        replaceText( nameField.textField, "Y1" )
        verify( !nameField.valid )
        verify( !w.allAcceptableInputs )
        replaceText( nameField.textField, "Z1" )
        verify( nameField.valid )
        closeWindow( w )

        openWindow( w, true )
        replaceText( nameField.textField, "Z1" )
        verify( nameField.valid )
        replaceText( nameField.textField, "Y1" )
        verify( nameField.valid )
    }

    // ------------------------------------------------------------ confidence

    // The validator of the level of confidence (min 0, max 99.9, 1 decimal)
    // and the conversion to a fraction when saved
    function test_confidence_data() {
        return [
            { tag: "minimum", text: "0", acceptable: true, confidence: 0 },
            { tag: "maximum", text: "99.9", acceptable: true,
              confidence: 0.999 },
            { tag: "decimal", text: "95.5", acceptable: true,
              confidence: 0.955 },
            // The validator rejects the characters that would make the text
            // invalid
            { tag: "aboveMaximum", text: "100", shown: "10", acceptable: true,
              confidence: 0.1 },
            { tag: "tooManyDecimals", text: "95.55", shown: "95.5",
              acceptable: true, confidence: 0.955 },
            { tag: "empty", text: "", acceptable: false }
        ]
    }

    function test_confidence( data ) {
        addInputParameter( "X1" )
        const w = createWindow()
        openWindow( w, false )
        replaceText( item( w, "formulaField" ).textField, "X1" )
        const field = item( w, "confidenceField" )
        replaceText( field, data.text, data.shown ?? data.text )
        compare( field.acceptableInput, data.acceptable )
        mouseClick( item( w, "saveButton" ) )
        if ( data.acceptable ) {
            tryVerify( () => !w.visible )
            tryCompare( outputTable, "rows", 1 )
            select( 0, 0 )
            fuzzyCompare( selectedParameter().getConfidence(),
                          data.confidence, 1e-12 )
        }
        else {
            verify( w.visible )
            compare( outputTable.rows, 0 )
        }
    }

    // -------------------------------------- saveAndReturn() and returnFocus()

    // edit true: the selected parameter is updated, the current column is
    // set (returnFocus(), edit true)
    function test_saveAndReturn_edit() {
        addInputParameter( "X1" )
        addOutputParameter( "Y1", "X1*2" )
        select( 0, 3 )
        const w = createWindow()
        openWindow( w, true )
        replaceText( item( w, "formulaField" ).textField, "X1*3" )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        compare( outputTable.rows, 1 )
        compare( outputTable.currentRow, 0 )
        compare( outputTable.currentColumn, 0 )
        compare( selectedParameter().getFormula(), "X1*3" )
    }

    // edit false: a parameter is added, the current column isn't changed
    // (returnFocus(), edit false)
    function test_saveAndReturn_add() {
        addInputParameter( "X1" )
        addOutputParameter( "Y1", "X1*2" )
        select( 0, 3 )
        const w = createWindow()
        openWindow( w, false )
        replaceText( item( w, "formulaField" ).textField, "X1*5" )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( outputTable, "rows", 2 )
        compare( outputTable.currentColumn, 3 )
        select( 1, 0 )
        compare( selectedParameter().getName(), "Y2" )
        compare( selectedParameter().getFormula(), "X1*5" )
    }

    // Return in a field saves the parameter and returns the focus to the
    // column of that field
    function test_acceptedByKey_data() {
        return [
            { tag: "name", column: 0 },
            { tag: "formula", column: 1 },
            { tag: "unit", column: 2 },
            { tag: "confidence", column: 3 }
        ]
    }

    function test_acceptedByKey( data ) {
        addInputParameter( "X1" )
        addOutputParameter( "Y1", "X1" )
        select( 0, data.column )   // setActiveFocus(): focus on the field
        const w = createWindow()
        openWindow( w, true )
        select( 0, data.column === 0 ? 1 : 0 )
        keyClick( Qt.Key_Return )
        tryVerify( () => !w.visible )
        compare( outputTable.currentRow, 0 )
        compare( outputTable.currentColumn, data.column )
    }

    // Cancel and Escape close the window without saving
    function test_cancelAndEscape() {
        addInputParameter( "X1" )
        addOutputParameter( "Y1", "X1*2" )
        select( 0, 1 )
        const w = createWindow()
        openWindow( w, true )
        replaceText( item( w, "formulaField" ).textField, "X1*9" )
        mouseClick( item( w, "cancelButton" ) )
        tryVerify( () => !w.visible )

        openWindow( w, true )
        replaceText( item( w, "formulaField" ).textField, "X1*9" )
        keyClick( Qt.Key_Escape )
        tryVerify( () => !w.visible )
        compare( outputTable.rows, 1 )
        compare( selectedParameter().getFormula(), "X1*2" )
    }

    // ----------------------------------------------------------------- units

    // Adding or updating a parameter adds its unit to the units, so the unit
    // is selected in the ComboBox when the parameter is edited again. The
    // units aren't cleared by newProject(), so each test file uses its own
    // new units.
    function test_saveUnit_data() {
        return [
            { tag: "add_newUnit", edit: false, unit: "cubit" },
            { tag: "edit_newUnit", edit: true, unit: "span" }
        ]
    }

    function test_saveUnit( data ) {
        addInputParameter( "X1" )
        addOutputParameter( "Y1", "X1" )
        select( 0, 2 )
        verify( units().indexOf( data.unit ) === -1 )
        const w = createWindow()
        openWindow( w, data.edit )
        const unitCombo = item( w, "unitCombo" )
        replaceText( unitCombo.comboBox.contentItem, data.unit )
        mouseClick( item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        const row = data.edit ? 0 : 1
        tryCompare( outputTable, "rows", row + 1 )
        select( row, 2 )
        compare( selectedParameter().getUnit(), data.unit )
        verify( units().indexOf( data.unit ) !== -1 )

        openWindow( w, true )
        compare( w.unit, data.unit )
        compare( unitCombo.currentIndex, unitCombo.find( data.unit ) )
    }

    // ------------------------------------------------------------------ bugs

    // Regression test: the sub text of the level of confidence label uses
    // Qt.locale() ('locale' isn't defined in its scope)
    function test_subTextLocale() {
        failOnWarning( /locale is not defined/ )
        const w = createWindow()
        compare( item( w, "confidenceLabel" ).subText,
                 "Required coverage probability of the expanded uncertainty " +
                 "(0.0% to 99.9%)" )
    }

    // Bug: Evaluate with an empty (unacceptable) level of confidence set the
    // confidence of the working copy to NaN. Adding a parameter with nothing
    // selected keeps the working copy, so the field showed "nan" when the
    // window was opened again.
    function test_bug_evaluateEmptyConfidence() {
        addInputParameter( "X1" )
        compare( outputTable.rows, 0 )   // nothing selected
        const w = createWindow()
        openWindow( w, false )
        compare( w.confidence, "95" )
        replaceText( item( w, "confidenceField" ), "" )
        replaceText( item( w, "formulaField" ).textField, "1" )
        mouseClick( item( w, "evaluateButton" ) )
        verify( w.valid )
        compare( w.nominal, nominalOf( "1" ) )
        mouseClick( item( w, "cancelButton" ) )
        tryVerify( () => !w.visible )

        openWindow( w, false )
        expectFailContinue( "", "Evaluate sets the confidence to NaN" )
        compare( w.confidence, "95" )
    }
}
