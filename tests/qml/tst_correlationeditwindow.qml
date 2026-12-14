// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of CorrelationEditWindow, through its public interface and
// the user interface (mouse/keyboard). The internal items are found by their
// objectName. The state is set through the user interface where possible
// (choosing a parameter with the arrow keys, typing the coefficient). The
// tests aim for masking MC/DC coverage of the decisions of
// CorrelationEditWindow.qml: the comment of a test names the decision and the
// conditions it covers. The decisions of BaseWindow are covered by
// tst_basewindow.qml.
//
// Not covered: unAcceptableCorrelation.warning with valid false and consistent
// false. showValid() returns before the consistency check when the
// correlation isn't valid, so consistent is always true then.
TestCase {
    id: testCase

    name: "CorrelationEditWindow"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

    // The transient parent of the window (like the correlations window in the
    // application) with a stand-in for the correlations table, using the real
    // model and selection model of the calculation
    ParentWindow {
        id: parentWindow

        visible: true

        TableView {
            id: correlationTable

            anchors.fill: parent
            model: calculation.correlationItemModel()
            selectionModel: calculation.correlationSelectionModel()
            delegate: Item {
                implicitWidth: 60
                implicitHeight: 20

                Text { text: display ?? "" }
            }
        }
    }

    // Without settings (the window position isn't stored)
    Component {
        id: windowComponent

        CorrelationEditWindow {
            transientParent: parentWindow
            tableView: correlationTable
            settingsObject: null
        }
    }

    // Without a table view (the current column isn't used)
    Component {
        id: noTableComponent

        CorrelationEditWindow {
            transientParent: parentWindow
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

    // Used to read the saved correlation of the model
    Correlation {
        id: probe
    }

    // Used to lock a correlation (by a running simulation)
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
        // Locks the correlation A1-A2. Settings for a long simulation, stopped
        // before it converges.
        appSettings.setMonteCarloDigits( appSettings.maxMonteCarloDigits )
        appSettings.setMonteCarloMaxNumOfBatches(
            appSettings.maxMonteCarloMaxNumOfBatches )
        outputFixture.setName( "Y1" )
        outputFixture.setFormula( "A1 + A2" )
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
        tryCompare( correlationTable, "rows", 0 )
        compare( calculation.inputItemModel().rowCount(), 0 )
        // Three input parameters with a distribution (constants can't be
        // correlated)
        for ( let name of [ "A1", "A2", "A3" ] ) {
            addParameter( name )
        }
    }

    function addParameter( name, distribution = "normal" ) {
        fixture.setName( name )
        fixture.setUnit( "m" )
        fixture.setNominalValue( 2 )
        fixture.setStdUncertainty( 0.5 )
        fixture.setDistribution( distribution )
        const model = calculation.inputItemModel()
        const rows = model.rowCount()
        calculation.addInputParameter( fixture )
        tryVerify( () => model.rowCount() === rows + 1 )
    }

    function addCorrelation( a, b, coef ) {
        correlationFixture.setInputParameterAByName( a )
        correlationFixture.setInputParameterBByName( b )
        correlationFixture.setCorrelation( coef )
        const rows = correlationTable.rows
        calculation.addCorrelation( correlationFixture )
        tryCompare( correlationTable, "rows", rows + 1 )
    }

    function select( row, column ) {
        correlationTable.selectionModel.setCurrentIndex(
            correlationTable.index( row, column ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        tryCompare( correlationTable, "currentRow", row )
        tryCompare( correlationTable, "currentColumn", column )
    }

    function clearCurrentIndex() {
        // No selected correlation: the window is opened with the first and
        // second input parameter and coefficient 0
        correlationTable.selectionModel.clearCurrentIndex()
        tryCompare( correlationTable, "currentRow", -1 )
    }

    function createWindow( properties = {}, component = windowComponent ) {
        const w = createTemporaryObject( component, testCase, properties )
        verify( w )
        return w
    }

    function savedCorrelation( row ) {
        // Through the selection model itself, not select(): after adding the
        // first correlation the current index can already be ( row, 0 ), so
        // setting it again doesn't update the currentRow of the TableView
        const model = calculation.correlationItemModel()
        calculation.correlationSelectionModel().setCurrentIndex(
            model.index( row, 0 ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        return selectedCorrelation()
    }

    function selectedCorrelation() {
        probe.setToSelected()
        return probe
    }

    function compareMessage( w, message, warning ) {
        // The message below the coefficient: hidden without a message, an
        // error or a warning (color and icon)
        const messageItem = helpers.item( w, "unAcceptableCorrelation" )
        compare( w.unacceptableInputMessage, message )
        compare( messageItem.visible, message !== "" )
        compare( messageItem.warning, warning )
        verify( Qt.colorEqual( messageItem.messageColor,
                               warning ? Properties.colorWarning500 :
                                         Properties.colorError500 ) )
    }

    // ---------------------------------------------------------------- title

    // windowTitle: edit ? "Edit" : "Add new"
    function test_title_data() {
        return [
            { tag: "edit", edit: true, windowTitle: "Edit correlation" },
            { tag: "add", edit: false, windowTitle: "Add new correlation" }
        ]
    }

    function test_title( data ) {
        const w = createWindow( { edit: data.edit } )
        compare( w.windowTitle, data.windowTitle )
        compare( w.titleBar.title, data.windowTitle )
    }

    // -------------------------------------------- open() and getCorrelation()

    // open() with the default editMode (true): the fields are set to the
    // selected correlation (getCurrentIndexParamA/B(), index < 0 false)
    function test_open_edit() {
        addCorrelation( "A2", "A3", -0.5 )
        select( 0, 0 )
        const w = createWindow( { edit: false } )
        helpers.openWindow( w )
        verify( w.edit )
        compare( w.paramA, "A2" )
        compare( w.paramB, "A3" )
        compare( helpers.item( w, "paramACombo" ).currentIndex, 1 )
        compare( helpers.item( w, "paramBCombo" ).currentIndex, 2 )
        compare( w.coef, "-0.5" )
        // Its own correlation is unique (edit mode)
        verify( w.valid )
        verify( w.allAcceptableInputs )
        compareMessage( w, "", false )
    }

    // Without a selected correlation: the first and second input parameter
    // (getCurrentIndexParamA/B(), index < 0 true) and coefficient 0
    function test_open_add() {
        addCorrelation( "A2", "A3", -0.5 )
        clearCurrentIndex()
        const w = createWindow()
        helpers.openWindow( w, false )
        verify( !w.edit )
        compare( w.paramA, "A1" )
        compare( w.paramB, "A2" )
        compare( helpers.item( w, "paramACombo" ).currentIndex, 0 )
        compare( helpers.item( w, "paramBCombo" ).currentIndex, 1 )
        compare( w.coef, "0" )
        verify( w.allAcceptableInputs )
        compareMessage( w, "", false )
    }

    // paramACombo.enabled and paramBCombo.enabled: count > 0
    function test_comboEnabled_data() {
        return [
            { tag: "noInputParameters", inputs: false, enabled: false },
            { tag: "inputParameters", inputs: true, enabled: true }
        ]
    }

    function test_comboEnabled( data ) {
        if ( !data.inputs ) {
            calculation.newProject()
            tryVerify( () => calculation.inputItemModel().rowCount() === 0 )
        }
        const w = createWindow()
        // Not helpers.openWindow(): without input parameters no item can take
        // the focus
        w.open( false )
        tryVerify( () => w.visible )
        compare( helpers.item( w, "paramACombo" ).enabled, data.enabled )
        compare( helpers.item( w, "paramBCombo" ).enabled, data.enabled )
    }

    // ------------------------------------------------------- setActiveFocus()

    // edit && tableView (masking MC/DC: edit false, tableView null, both
    // true) and the switch on the current column (1, 2 and default)
    function test_setActiveFocus_data() {
        return [
            { tag: "edit_column0", edit: true, table: true, column: 0,
              item: "paramACombo" },
            { tag: "edit_column1", edit: true, table: true, column: 1,
              item: "paramBCombo" },
            { tag: "edit_column2", edit: true, table: true, column: 2,
              item: "coefField" },
            // No current index: currentColumn -1 (default branch)
            { tag: "edit_noCurrentIndex", edit: true, table: true, column: -1,
              item: "paramACombo" },
            { tag: "add_column2", edit: false, table: true, column: 2,
              item: "paramACombo" },
            { tag: "edit_noTableView_column2", edit: true, table: false,
              column: 2, item: "paramACombo" }
        ]
    }

    function test_setActiveFocus( data ) {
        addCorrelation( "A1", "A2", 0.5 )
        if ( data.column >= 0 ) {
            select( 0, data.column )
        }
        else {
            clearCurrentIndex()
            tryCompare( correlationTable, "currentColumn", -1 )
        }
        const w = createWindow( {}, data.table ? windowComponent :
                                                 noTableComponent )
        helpers.openWindow( w, data.edit )
        const target = helpers.item( w, data.item )
        tryVerify( () => target.activeFocus )
    }

    // ------------------------------------------------- allAcceptableInputs

    // paramACombo.valid && paramBCombo.valid && coefField.acceptableInput &&
    // valid (masking MC/DC: all true, each condition false) with the decision
    // of saveAndReturn() (Save button): only saved when acceptable. A
    // constant (distribution none) can't be correlated.
    function test_allAcceptableInputs_data() {
        return [
            { tag: "allAcceptable", a: "A1", b: "A2", coef: "0.5",
              acceptable: true },
            { tag: "paramAConstant", a: "C1", b: "A2", coef: "0.5",
              acceptable: false },
            { tag: "paramBConstant", a: "A1", b: "C1", coef: "0.5",
              acceptable: false },
            { tag: "coefficientUnacceptable", a: "A1", b: "A2", coef: "1e",
              acceptable: false },
            // Identical input parameters
            { tag: "invalid", a: "A1", b: "A1", coef: "0.5",
              acceptable: false }
        ]
    }

    function test_allAcceptableInputs( data ) {
        addParameter( "C1", "none" )
        clearCurrentIndex()
        const w = createWindow()
        helpers.openWindow( w, false )
        const paramACombo = helpers.item( w, "paramACombo" )
        const paramBCombo = helpers.item( w, "paramBCombo" )
        const coefField = helpers.item( w, "coefField" )
        helpers.replaceText( coefField, data.coef )
        helpers.chooseItem( paramACombo, data.a )
        helpers.chooseItem( paramBCombo, data.b )
        compare( paramACombo.valid, data.a !== "C1" )
        compare( paramBCombo.valid, data.b !== "C1" )
        compare( coefField.acceptableInput, data.coef !== "1e" )
        compare( w.valid, data.a !== data.b )
        compare( w.allAcceptableInputs, data.acceptable )

        mouseClick( helpers.item( w, "saveButton" ) )
        if ( data.acceptable ) {
            tryVerify( () => !w.visible )
            tryCompare( correlationTable, "rows", 1 )
            const correlation = savedCorrelation( 0 )
            compare( correlation.getInputParameterNameA(), "A1" )
            compare( correlation.getInputParameterNameB(), "A2" )
            compare( correlation.getCorrelation(), 0.5 )
        }
        else {
            verify( w.visible )
            compare( correlationTable.rows, 0 )
        }
    }

    // ------------------------------------------------------------ showValid()

    // The decisions of showValid(): paramA == paramB, !isUnique( edit ) in
    // add and edit mode (its own correlation is unique), with the message
    // (unAcceptableCorrelation.visible: !valid true and both false)
    function test_showValid_data() {
        const identical = Properties.errorIdenticalInputParam
        const notUnique = Properties.errorCorrelationNotUnique
        return [
            { tag: "identical", edit: false, a: "A1", b: "A1",
              message: identical },
            { tag: "notUnique", edit: false, a: "A2", b: "A3",
              message: notUnique },
            { tag: "unique", edit: false, a: "A1", b: "A2", message: "" },
            { tag: "edit_ownCorrelation", edit: true, a: "A1", b: "A3",
              message: "" },
            { tag: "edit_otherCorrelation", edit: true, a: "A2", b: "A3",
              message: notUnique }
        ]
    }

    function test_showValid( data ) {
        addCorrelation( "A1", "A3", 0.5 )
        addCorrelation( "A2", "A3", 0.2 )
        if ( data.edit ) {
            select( 0, 0 )   // A1 and A3
        }
        else {
            clearCurrentIndex()
        }
        const w = createWindow()
        helpers.openWindow( w, data.edit )
        helpers.chooseItem( helpers.item( w, "paramACombo" ), data.a )
        helpers.chooseItem( helpers.item( w, "paramBCombo" ), data.b )
        compare( w.paramA, data.a )
        compare( w.paramB, data.b )
        compare( w.valid, data.message === "" )
        compare( w.allAcceptableInputs, data.message === "" )
        compareMessage( w, data.message, false )
    }

    // showValid(): correlation.getLocked(). A correlation of both input
    // parameters of a running simulation can't be saved, until the simulation
    // has finished (inputParametersChanged()). Another correlation can.
    function test_affectsSimulation_data() {
        return [
            { tag: "add", edit: false },
            { tag: "edit", edit: true }
        ]
    }

    function test_affectsSimulation( data ) {
        addCorrelation( "A1", "A3", 0.5 )
        if ( data.edit ) {
            select( 0, 0 )
        }
        else {
            clearCurrentIndex()
        }
        startSimulation()
        const w = createWindow()
        helpers.openWindow( w, data.edit )
        const paramBCombo = helpers.item( w, "paramBCombo" )
        helpers.chooseItem( helpers.item( w, "paramACombo" ), "A2" )
        helpers.chooseItem( paramBCombo, "A3" )
        verify( w.allAcceptableInputs )
        compareMessage( w, "", false )

        helpers.chooseItem( paramBCombo, "A1" )
        verify( !w.allAcceptableInputs )
        compareMessage( w, Properties.errorCorrelationLocked, false )
        mouseClick( helpers.item( w, "saveButton" ) )
        verify( w.visible )
        compare( correlationTable.rows, 1 )

        // Accepted once the simulation has finished
        stopSimulation()
        tryVerify( () => w.allAcceptableInputs )
        compareMessage( w, "", false )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( correlationTable, "rows", data.edit ? 1 : 2 )
        const correlation = savedCorrelation( data.edit ? 0 : 1 )
        compare( correlation.getInputParameterNameA(), "A2" )
        compare( correlation.getInputParameterNameB(), "A1" )
    }

    // onVisibleChanged: setCorrelation() after getCorrelation(). Without a
    // selected correlation, the working copy has no input parameters while
    // the ComboBoxes show the first two. The message is shown every time the
    // same window is opened, also when the coefficient doesn't change.
    function test_affectsSimulation_openedAgain() {
        clearCurrentIndex()
        const w = createWindow()
        helpers.openWindow( w, false )
        verify( w.allAcceptableInputs )
        helpers.closeWindow( w )

        startSimulation()
        for ( let i = 0; i < 2; ++i ) {
            helpers.openWindow( w, false )
            compare( w.paramA, "A1" )
            compare( w.paramB, "A2" )
            compareMessage( w, Properties.errorCorrelationLocked, false )
            verify( !w.allAcceptableInputs )
            helpers.closeWindow( w )
        }
    }

    // open(): editMode && Properties.correlationLocked (masking MC/DC: both
    // true, a new correlation, the selected correlation isn't locked). A
    // locked correlation can't be edited, the window stays hidden.
    function test_open_locked_data() {
        return [
            { tag: "editLocked", row: 0, edit: true, opened: false },
            { tag: "addLocked", row: 0, edit: false, opened: true },
            { tag: "editNotLocked", row: 1, edit: true, opened: true }
        ]
    }

    function test_open_locked( data ) {
        addCorrelation( "A1", "A2", 0.5 )
        addCorrelation( "A2", "A3", 0.2 )
        startSimulation()
        select( data.row, 0 )
        compare( Properties.correlationLocked, data.row === 0 )
        const w = createWindow()
        if ( data.opened ) {
            helpers.openWindow( w, data.edit )
            compare( w.edit, data.edit )
        }
        else {
            w.open( data.edit )
            verify( !w.visible )
        }
    }

    // showValid(): paramA.length === 0 || paramB.length === 0 (masking MC/DC:
    // each condition true, both false in the other tests). The chosen input
    // parameter is removed by undo while the window is open (not available in
    // the application: undo is disabled while another window is open), so
    // its ComboBox is empty. The correlation is checked again
    // (inputParametersChanged()) and can't be saved.
    function test_inputParameterRemoved_data() {
        return [
            { tag: "paramA", a: "A3", b: "A1" },
            { tag: "paramB", a: "A1", b: "A3" }
        ]
    }

    function test_inputParameterRemoved( data ) {
        clearCurrentIndex()
        const w = createWindow()
        helpers.openWindow( w, false )
        helpers.chooseItem( helpers.item( w, "paramACombo" ), data.a )
        helpers.chooseItem( helpers.item( w, "paramBCombo" ), data.b )
        verify( w.allAcceptableInputs )

        // Undo the last change of init(): adding A3
        calculation.undo()
        tryVerify( () => calculation.inputItemModel().rowCount() === 2 )
        tryVerify( () => !w.valid )
        compare( data.a === "A3" ? w.paramA : w.paramB, "" )
        compareMessage( w, Properties.errorInputParamMissing, false )
        verify( !w.allAcceptableInputs )

        mouseClick( helpers.item( w, "saveButton" ) )
        verify( w.visible )
        compare( correlationTable.rows, 0 )
    }

    // The consistency check of showValid():coefField.acceptableInput &&
    // !isConsistent() (masking MC/DC: both true, the coefficient unacceptable,
    // consistent), with the message (unAcceptableCorrelation.visible: warning
    // true). An inconsistent correlation is a warning only: it can be saved.
    // The correlations of A1 and A2 with A3 are 0.9, so a strong negative
    // correlation of A1 and A2 is inconsistent.
    function test_consistency_data() {
        const warning = Properties.warningCorrelationInconsistent
        return [
            { tag: "inconsistent", coef: "-0.9", acceptable: true,
              message: warning },
            { tag: "consistent", coef: "0.8", acceptable: true, message: "" },
            // The previous (inconsistent) value -0.9 is kept, but not checked
            { tag: "coefficientUnacceptable", coef: "-0.9e",
              acceptable: false, message: "" }
        ]
    }

    function test_consistency( data ) {
        addCorrelation( "A1", "A3", 0.9 )
        addCorrelation( "A2", "A3", 0.9 )
        clearCurrentIndex()
        const w = createWindow()
        helpers.openWindow( w, false )
        helpers.replaceText( helpers.item( w, "coefField" ), data.coef )
        // Choose parameter B again (A3 and back to A2), so showValid() also
        // runs when the coefficient is unacceptable (it only runs for the
        // text when it's acceptable)
        const paramBCombo = helpers.item( w, "paramBCombo" )
        helpers.chooseItem( paramBCombo, "A3" )
        helpers.chooseItem( paramBCombo, "A2" )
        verify( w.valid )
        compare( w.consistent, data.message === "" )
        compare( w.allAcceptableInputs, data.acceptable )
        compareMessage( w, data.message, data.message !== "" )

        mouseClick( helpers.item( w, "saveButton" ) )
        if ( data.acceptable ) {
            tryVerify( () => !w.visible )
            tryCompare( correlationTable, "rows", 3 )
        }
        else {
            verify( w.visible )
            compare( correlationTable.rows, 2 )
        }
    }

    // -------------------------------------- saveAndReturn() and returnFocus()

    // Edit mode: the selected correlation is updated, the window closed and
    // the current column set (returnFocus(), edit && tableView true; Save
    // button: default column 0)
    function test_saveAndReturn_edit() {
        addCorrelation( "A1", "A2", 0.5 )
        addCorrelation( "A1", "A3", 0.5 )
        select( 1, 2 )
        const w = createWindow()
        helpers.openWindow( w, true )
        helpers.chooseItem( helpers.item( w, "paramACombo" ), "A2" )
        helpers.replaceText( helpers.item( w, "coefField" ), "-0.25" )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        compare( correlationTable.rows, 2 )
        compare( correlationTable.currentRow, 1 )
        compare( correlationTable.currentColumn, 0 )
        const correlation = selectedCorrelation()
        compare( correlation.getInputParameterNameA(), "A2" )
        compare( correlation.getInputParameterNameB(), "A3" )
        compare( correlation.getCorrelation(), -0.25 )
    }

    // Add mode: the fields are set to the selected correlation (not unique),
    // a new correlation is added, the current column isn't changed
    // (returnFocus(), edit false)
    function test_saveAndReturn_add() {
        addCorrelation( "A1", "A2", 0.5 )
        select( 0, 2 )
        const w = createWindow()
        helpers.openWindow( w, false )
        compare( w.paramA, "A1" )
        compare( w.paramB, "A2" )
        verify( !w.valid )
        helpers.chooseItem( helpers.item( w, "paramBCombo" ), "A3" )
        helpers.replaceText( helpers.item( w, "coefField" ), "0.3" )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        tryCompare( correlationTable, "rows", 2 )
        compare( correlationTable.currentColumn, 2 )
        const correlation = savedCorrelation( 1 )
        compare( correlation.getInputParameterNameA(), "A1" )
        compare( correlation.getInputParameterNameB(), "A3" )
        compare( correlation.getCorrelation(), 0.3 )
    }

    // Edit mode without a table view: the correlation is updated, the current
    // column isn't changed (returnFocus(), tableView null)
    function test_saveAndReturn_noTableView() {
        failOnWarning( /TypeError/ )
        addCorrelation( "A1", "A2", 0.5 )
        select( 0, 2 )
        const w = createWindow( {}, noTableComponent )
        helpers.openWindow( w, true )
        helpers.replaceText( helpers.item( w, "coefField" ), "0.25" )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        compare( correlationTable.rows, 1 )
        compare( correlationTable.currentColumn, 2 )
        compare( selectedCorrelation().getCorrelation(), 0.25 )
    }

    // Return in a field saves the correlation and returns the focus to the
    // column of that field (accepted() of the ComboBoxes and the TextField)
    function test_acceptedByKey_data() {
        return [
            { tag: "paramA", column: 0, item: "paramACombo" },
            { tag: "paramB", column: 1, item: "paramBCombo" },
            { tag: "coefficient", column: 2, item: "coefField" }
        ]
    }

    function test_acceptedByKey( data ) {
        addCorrelation( "A1", "A2", 0.5 )
        select( 0, data.column )   // setActiveFocus(): focus on the field
        const w = createWindow()
        helpers.openWindow( w, true )
        const target = helpers.item( w, data.item )
        tryVerify( () => target.activeFocus )
        select( 0, data.column === 0 ? 1 : 0 )
        keyClick( Qt.Key_Return )
        tryVerify( () => !w.visible )
        compare( correlationTable.currentRow, 0 )
        compare( correlationTable.currentColumn, data.column )
    }

    // Cancel and Escape close the window without saving
    function test_cancelAndEscape() {
        addCorrelation( "A1", "A2", 0.5 )
        select( 0, 2 )
        const w = createWindow()
        helpers.openWindow( w, true )
        helpers.replaceText( helpers.item( w, "coefField" ), "0.25" )
        mouseClick( helpers.item( w, "cancelButton" ) )
        tryVerify( () => !w.visible )

        helpers.openWindow( w, true )
        helpers.replaceText( helpers.item( w, "coefField" ), "0.25" )
        keyClick( Qt.Key_Escape )
        tryVerify( () => !w.visible )
        compare( correlationTable.rows, 1 )
        compare( selectedCorrelation().getCorrelation(), 0.5 )
    }

    // -------------------------------------------------- coefficient (locale)

    // Regression test: the coefficient is converted with the locale, like the
    // validator accepts it. With a group separator ("1,000e-3" in the US
    // number format) it was converted like Number(), so NaN was saved.
    function test_coefficient_data() {
        return [
            { tag: "decimal", text: "0.5", value: 0.5 },
            { tag: "negative", text: "-0.25", value: -0.25 },
            { tag: "scientific", text: "5e-1", value: 0.5 },
            { tag: "groupSeparator", text: "1,000e-3", value: 1 }
        ]
    }

    function test_coefficient( data ) {
        const w = createWindow()
        helpers.openWindow( w, false )
        compare( w.paramA, "A1" )
        compare( w.paramB, "A2" )
        const coefField = helpers.item( w, "coefField" )
        helpers.replaceText( coefField, data.text )
        verify( coefField.acceptableInput )
        verify( w.allAcceptableInputs )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        compare( calculation.correlationItemModel().rowCount(), 1 )
        const correlation = savedCorrelation( 0 )
        compare( correlation.getInputParameterNameA(), "A1" )
        compare( correlation.getInputParameterNameB(), "A2" )
        compare( correlation.getCorrelation(), data.value )
    }

    // Choosing a parameter while the coefficient isn't acceptable (e.g. "1e")
    // doesn't convert it (Number.fromLocaleString() would throw)
    function test_chooseParameter_unacceptableCoefficient() {
        failOnWarning( /Error/ )
        const w = createWindow()
        helpers.openWindow( w, false )
        const coefField = helpers.item( w, "coefField" )
        helpers.replaceText( coefField, "1e" )
        verify( !coefField.acceptableInput )
        verify( !w.allAcceptableInputs )

        helpers.chooseItem( helpers.item( w, "paramBCombo" ), "A3" )
        compare( w.paramB, "A3" )

        // The correlation still can't be saved
        mouseClick( helpers.item( w, "saveButton" ) )
        verify( w.visible )
        compare( calculation.correlationItemModel().rowCount(), 0 )
    }
}
