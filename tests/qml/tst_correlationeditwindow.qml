// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtTest
import Sigma

// Qt Quick tests of CorrelationEditWindow, through its public interface and
// the user interface (mouse/keyboard). The internal items are found by their
// objectName.
TestCase {
    id: testCase

    name: "CorrelationEditWindow"
    when: windowShown

    // The transient parent of the window (like the correlations window in the
    // application)
    ParentWindow {
        id: parentWindow

        visible: true
    }

    // Without a table view (the current row and column aren't used when a
    // correlation is added) and without settings (the window position isn't
    // stored)
    Component {
        id: windowComponent

        CorrelationEditWindow {
            transientParent: parentWindow
            settingsObject: null
        }
    }

    // Used to add the input parameters to the model
    InputParameter {
        id: fixture
    }

    // Used to read the saved correlation of the model
    Correlation {
        id: probe
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        calculation.newProject()
        compare( calculation.inputItemModel().rowCount(), 0 )
        // Three input parameters with a distribution (constants can't be
        // correlated)
        for ( let name of [ "A1", "A2", "A3" ] ) {
            fixture.setName( name )
            fixture.setUnit( "m" )
            fixture.setNominalValue( 2 )
            fixture.setStdUncertainty( 0.5 )
            fixture.setDistribution( "normal" )
            calculation.addInputParameter( fixture )
        }
        compare( calculation.inputItemModel().rowCount(), 3 )
    }

    function createWindow() {
        const w = createTemporaryObject( windowComponent, testCase )
        verify( w )
        return w
    }

    function openWindow( w, edit ) {
        w.open( edit )
        tryVerify( () => w.visible && w.active && w.activeFocusItem !== null )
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

    function savedCorrelation( row ) {
        const model = calculation.correlationItemModel()
        calculation.correlationSelectionModel().setCurrentIndex(
            model.index( row, 0 ),
            ItemSelectionModel.ClearAndSelect | ItemSelectionModel.Rows
        )
        probe.setToSelected()
        return probe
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
        openWindow( w, false )
        compare( w.paramA, "A1" )
        compare( w.paramB, "A2" )
        const coefField = item( w, "coefField" )
        replaceText( coefField, data.text )
        verify( coefField.acceptableInput )
        verify( w.allAcceptableInputs )
        mouseClick( item( w, "saveButton" ) )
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
        openWindow( w, false )
        const coefField = item( w, "coefField" )
        replaceText( coefField, "1e" )
        verify( !coefField.acceptableInput )
        verify( !w.allAcceptableInputs )

        // Choose the third input parameter as parameter B
        const paramBCombo = item( w, "paramBCombo" )
        paramBCombo.forceActiveFocus()
        tryVerify( () => paramBCombo.activeFocus )
        keyClick( Qt.Key_Down )
        compare( w.paramB, "A3" )

        // The correlation still can't be saved
        mouseClick( item( w, "saveButton" ) )
        verify( w.visible )
        compare( calculation.correlationItemModel().rowCount(), 0 )
    }
}
