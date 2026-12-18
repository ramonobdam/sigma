// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of InputCalculatorWindow, through its public interface and
// the user interface (mouse/keyboard). The internal items are found by their
// objectName. The tests aim for masking MC/DC coverage of the decisions of
// InputCalculatorWindow.qml: the comment of a test names the decision and the
// conditions it covers. The calculations are covered by
// tst_inputcalculator.cpp and the decisions of BaseWindow by
// tst_basewindow.qml.
TestCase {
    id: testCase

    name: "InputCalculatorWindow"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

    // The transient parent of the window (like InputParamWindow in the
    // application)
    ParentWindow {
        id: parentWindow

        visible: true
    }

    // Without settings for the window position (it isn't stored)
    Component {
        id: windowComponent

        InputCalculatorWindow {
            transientParent: parentWindow
            settingsObject: null
            unit: "mm"
        }
    }

    // With the default settingsObject (never shown, so the real settings
    // aren't touched)
    Component {
        id: defaultWindowComponent

        InputCalculatorWindow {
            transientParent: parentWindow
        }
    }

    Component {
        id: spyComponent

        SignalSpy {
            signalName: "applied"
        }
    }

    // The fields of each tab, in the order of the keyboard navigation
    readonly property var fields: ( {
        readingsTab: [ "readingsArea" ],
        halfWidthTab: [ "halfWidthField", "halfWidthCombo" ],
        limitsTab: [ "lowerLimitField", "upperLimitField", "limitsCombo" ],
        expandedTab: [ "expandedField", "coverageFactorButton",
                       "coverageFactorField", "confidenceButton",
                       "confidenceField" ]
    } )

    // ---------------------------------------------------------------- helpers

    function openWindow( properties = {} ) {
        const w = createTemporaryObject( windowComponent, testCase,
                                         properties )
        verify( w )
        helpers.openWindow( w )
        return w
    }

    function appliedSpy( w ) {
        const spy = createTemporaryObject( spyComponent, testCase,
                                           { target: w } )
        verify( spy )
        return spy
    }

    function showTab( w, objectName ) {
        // Click the tab
        const tab = helpers.item( w, objectName )
        mouseClick( tab )
        verify( tab.checked )
    }

    function enter( w, objectName, text ) {
        // Replace the text of a field like a user
        helpers.replaceText( helpers.item( w, objectName ), text )
    }

    function enterReadings( w, text ) {
        const area = helpers.item( w, "readingsArea" )
        mouseClick( area )
        for ( let c of text ) {
            keyClick( c )
        }
        compare( area.text, text )
    }

    function focusName( w ) {
        // The objectName of the item with the focus (or of its parent, e.g.
        // the text area of a text input)
        let item = w.activeFocusItem
        const inner = [ "", "textAreaFlickable" ]
        while ( item && inner.indexOf( item.objectName ) !== -1 ) {
            item = item.parent
        }
        return item ? item.objectName : ""
    }

    function displayed( value ) {
        // The value as text with the display precision, without trailing zeros
        return "" + Number( value.toPrecision( appSettings.displayPrecision ) )
    }

    function compareFieldError( w, objectName, text ) {
        // The field shows the error, or is valid when it's undefined
        const field = helpers.item( w, objectName )
        const message = findChild( field, "unacceptableInputMessage" )
        compare( message.visible, text !== undefined, objectName )
        compare( Qt.colorEqual( field.border.color, Properties.colorError500 ),
                 text !== undefined, objectName )
        if ( text !== undefined ) {
            compare( field.unacceptableInputMessage, text )
            // It fits in the window
            verify( message.width > 0 )
            verify( message.mapToItem( null, message.width, 0 ).x <= w.width )
        }
    }

    function compareDefaults( w ) {
        // The fields are empty or have their defaults, without a result
        comparePreview( w, {} )
        for ( const name of [ "readingsArea", "halfWidthField",
                              "lowerLimitField", "upperLimitField",
                              "expandedField" ] ) {
            compare( helpers.item( w, name ).text, "", name )
        }
        compare( helpers.item( w, "halfWidthCombo" ).currentText, "uniform" )
        compare( helpers.item( w, "limitsCombo" ).currentText, "uniform" )
        verify( helpers.item( w, "coverageFactorButton" ).checked )
        compare( helpers.item( w, "coverageFactorField" ).text, "2" )
        compare( helpers.item( w, "confidenceField" ).text, "95" )
    }

    function compareEmptyError( w, objectName, text ) {
        // The field or text area shows the error, or no error when it's
        // undefined
        const message = findChild( helpers.item( w, objectName ),
                                   "unacceptableInputMessage" )
        compare( message.visible, text !== undefined, objectName )
        if ( text !== undefined ) {
            compare( helpers.item( w, objectName ).unacceptableInputMessage,
                     text, objectName )
        }
    }

    function comparePreview( w, expected ) {
        // The visible rows of the preview with their values, and the message
        // below them
        for ( let name of [ "estimateRow", "stdUncertaintyRow",
                            "distributionRow", "dofRow" ] ) {
            const row = helpers.item( w, name )
            compare( row.visible, expected[ name ] !== undefined, name )
            if ( row.visible ) {
                compare( row.value, expected[ name ], name )
            }
        }
        const message = helpers.item( w, "previewMessage" )
        compare( message.text, expected.message ?? "" )
        compare( message.warning, w.calculator.valid )
    }

    // ---------------------------------------------------------------- opening

    function test_defaults() {
        const w = createTemporaryObject( defaultWindowComponent, testCase )
        compare( w.settingsKey, "inputCalculatorWindow" )
        verify( w.settingsObject !== null )
        compare( w.windowTitle, "Calculate input parameter properties" )
        verify( !w.visible )
    }

    // onVisibleChanged, visible true: the first field of the current tab has
    // the focus. The tab, the entered data and the result are kept when the
    // window is opened again. reset() empties the fields or sets them to their
    // defaults, like in a new window, and keeps the tab.
    function test_openAndReset() {
        const w = openWindow()
        verify( helpers.item( w, "readingsTab" ).checked )
        compare( focusName( w ), "readingsArea" )
        compareDefaults( w )

        enterReadings( w, "1 2" )
        showTab( w, "halfWidthTab" )
        enter( w, "halfWidthField", "3" )
        helpers.chooseItem( helpers.item( w, "halfWidthCombo" ), "arcsine" )
        showTab( w, "limitsTab" )
        enter( w, "lowerLimitField", "4" )
        enter( w, "upperLimitField", "5" )
        helpers.chooseItem( helpers.item( w, "limitsCombo" ), "triangular" )
        showTab( w, "expandedTab" )
        enter( w, "expandedField", "6" )
        enter( w, "coverageFactorField", "7" )
        mouseClick( helpers.item( w, "confidenceButton" ) )
        enter( w, "confidenceField", "80" )
        const stdUncertainty = w.calculator.stdUncertainty
        verify( w.calculator.valid )
        helpers.closeWindow( w )

        helpers.openWindow( w )
        verify( helpers.item( w, "expandedTab" ).checked )
        compare( focusName( w ), "expandedField" )
        verify( w.calculator.valid )
        compare( w.calculator.stdUncertainty, stdUncertainty )
        const texts = { readingsArea: "1 2", halfWidthField: "3",
                        lowerLimitField: "4", upperLimitField: "5",
                        expandedField: "6", coverageFactorField: "7",
                        confidenceField: "80" }
        for ( const name in texts ) {
            compare( helpers.item( w, name ).text, texts[ name ], name )
        }
        compare( helpers.item( w, "halfWidthCombo" ).currentText, "arcsine" )
        compare( helpers.item( w, "limitsCombo" ).currentText, "triangular" )
        verify( helpers.item( w, "confidenceButton" ).checked )

        w.reset()
        verify( helpers.item( w, "expandedTab" ).checked )
        compareDefaults( w )
    }

    // ------------------------------------------------------------ calculation

    // Readings: the values, the warning below them and the error below the
    // text area. Message below the values: fewReadings ? ... : (
    // readingsTab.checked ? "" : error ) (few readings, readings, and
    // test_resultTooLarge). The text area keeps its size.
    function test_readings_data() {
        return [
            { tag: "valid", text: "1 2 3 4 5", valid: true,
              expected: { estimateRow: "3",
                          stdUncertaintyRow: displayed( Math.sqrt( 0.5 ) ),
                          distributionRow: "student's t", dofRow: "4" } },
            { tag: "fewReadings", text: "1 3", valid: true,
              expected: { estimateRow: "2", stdUncertaintyRow: "1",
                          distributionRow: "student's t", dofRow: "1",
                          message: "Too few readings for a reliable Monte " +
                                   "Carlo simulation" } },
            { tag: "error", text: "1 a", valid: false, expected: {},
              error: "'a' is not a valid number" }
        ]
    }

    function test_readings( data ) {
        const w = openWindow()
        const area = helpers.item( w, "readingsArea" )
        const height = area.height
        verify( area.valid )
        enterReadings( w, data.text )
        compare( area.height, height )
        compare( w.calculator.valid, data.valid )
        compare( area.valid, data.valid )
        comparePreview( w, data.expected )
        const message = findChild( area, "unacceptableInputMessage" )
        compare( message.text, data.error ?? "" )
    }

    // Half-width: hasNumber() (acceptableInput && text.length > 0: both true,
    // an unacceptable number, an empty field). The distribution is used.
    function test_halfWidth() {
        const w = openWindow()
        showTab( w, "halfWidthTab" )
        comparePreview( w, {} )
        enter( w, "halfWidthField", "3" )
        comparePreview( w, { stdUncertaintyRow: displayed( 3 / Math.sqrt( 3 ) ),
                             distributionRow: "uniform",
                             dofRow: "infinite" } )
        helpers.chooseItem( helpers.item( w, "halfWidthCombo" ),
                            "triangular" )
        compare( w.calculator.distribution, "triangular" )
        fuzzyCompare( w.calculator.stdUncertainty, 3 / Math.sqrt( 6 ), 1e-12 )
        enter( w, "halfWidthField", "3e" )
        comparePreview( w, {} )
        enter( w, "halfWidthField", "" )
        comparePreview( w, {} )
    }

    // The distributions with limits can be chosen on both tabs
    function test_distributions_data() {
        return [
            { tag: "halfWidth", tab: "halfWidthTab", combo: "halfWidthCombo",
              values: { halfWidthField: "1" } },
            { tag: "limits", tab: "limitsTab", combo: "limitsCombo",
              values: { lowerLimitField: "1", upperLimitField: "2" } }
        ]
    }

    function test_distributions( data ) {
        const w = openWindow()
        showTab( w, data.tab )
        for ( let name in data.values ) {
            enter( w, name, data.values[ name ] )
        }
        const combo = helpers.item( w, data.combo )
        const names = w.calculator.limitDistributionsModel
        compare( combo.count, names.rowCount() )
        verify( combo.count > 0 )
        for ( let i = 0; i < combo.count; ++i ) {
            const name = names.data( names.index( i, 0 ) )
            helpers.chooseItem( combo, name )
            verify( w.calculator.valid, name )
            compare( w.calculator.distribution, name )
        }
    }

    // Limits: complete (lowerLimitField.hasNumber() &&
    // upperLimitField.hasNumber()) && upperLimitField.valid (all true, and each
    // false), upperLimitField.valid: !complete || upper >= lower (each true,
    // both false)
    function test_limits() {
        const w = openWindow()
        showTab( w, "limitsTab" )
        enter( w, "lowerLimitField", "18" )
        comparePreview( w, {} )
        enter( w, "upperLimitField", "24" )
        comparePreview( w, { estimateRow: "21",
                             stdUncertaintyRow: displayed( 3 / Math.sqrt( 3 ) ),
                             distributionRow: "uniform",
                             dofRow: "infinite" } )
        enter( w, "lowerLimitField", "" )
        comparePreview( w, {} )
        enter( w, "lowerLimitField", "25" )
        comparePreview( w, {} )
        compareFieldError( w, "lowerLimitField", undefined )
        compareFieldError( w, "upperLimitField",
                           "Must not be below the lower limit" )
        enter( w, "upperLimitField", "25" )
        verify( w.calculator.valid )
        compareFieldError( w, "upperLimitField", undefined )
        enter( w, "upperLimitField", "2e" )
        compareFieldError( w, "upperLimitField",
                           Properties.unacceptableInputValueText )
    }

    // Expanded uncertainty: !expandedField.hasNumber() ||
    // !factorField.hasNumber() || !factorField.valid (all false, and each
    // true), for both coverage buttons. coverageFactorField.valid:
    // !hasNumber() || number() > 0 (each true, both false). Only the field of
    // the chosen button is enabled and used.
    function test_expanded() {
        const w = openWindow()
        showTab( w, "expandedTab" )
        const factorField = helpers.item( w, "coverageFactorField" )
        const confidenceField = helpers.item( w, "confidenceField" )
        verify( factorField.enabled )
        verify( !confidenceField.enabled )
        comparePreview( w, {} )
        enter( w, "expandedField", "6" )
        comparePreview( w, { stdUncertaintyRow: "3" } )
        enter( w, "coverageFactorField", "" )
        comparePreview( w, {} )
        compareFieldError( w, "coverageFactorField",
                           Properties.unacceptableInputValueText )
        enter( w, "coverageFactorField", "0" )
        comparePreview( w, {} )
        compareFieldError( w, "coverageFactorField", "Must be above 0" )

        // The level of confidence, the coverage factor isn't used
        mouseClick( helpers.item( w, "confidenceButton" ) )
        verify( !factorField.enabled )
        verify( confidenceField.enabled )
        fuzzyCompare( w.calculator.stdUncertainty, 6 / 1.959963984540054,
                      1e-12 )
        comparePreview( w, {
            stdUncertaintyRow: displayed( w.calculator.stdUncertainty ),
            distributionRow: "normal",
            dofRow: "infinite"
        } )
        // An empty level of confidence is an error, unless it isn't used
        enter( w, "confidenceField", "" )
        comparePreview( w, {} )
        compareFieldError( w, "confidenceField",
                           Properties.unacceptableInputValueText )
        mouseClick( helpers.item( w, "coverageFactorButton" ) )
        compareFieldError( w, "confidenceField", undefined )
        mouseClick( helpers.item( w, "confidenceButton" ) )
        enter( w, "confidenceField", "50" )
        verify( w.calculator.valid )
        compareFieldError( w, "confidenceField", undefined )
        enter( w, "expandedField", "" )
        comparePreview( w, {} )
    }

    // The label column of the preview: half of the width for a short unit,
    // wider for a long unit, and limited for a unit that is too long. The
    // values always fit.
    function test_longUnit_data() {
        return [
            { tag: "short", unit: "mm", minimum: 0.5, maximum: 0.5,
              truncated: false },
            { tag: "long", unit: "kg·m²/(s³·A·mol·K·W)", minimum: 0.51,
              maximum: 0.7, truncated: false },
            { tag: "too long", unit: "W".repeat( 20 ), minimum: 0.7,
              maximum: 0.7, truncated: true }
        ]
    }

    function test_longUnit( data ) {
        const w = openWindow()
        w.unit = data.unit
        enterReadings( w, "-1.01e-100 -1.02345e-100 -1.03e-100 -1.04e-100" )
        verify( w.calculator.valid )
        const row = helpers.item( w, "stdUncertaintyRow" )
        compare( row.truncated, data.truncated )
        const fraction = row.labelWidth / row.width
        verify( fraction > data.minimum - 0.001, fraction )
        verify( fraction < data.maximum + 0.001, fraction )
        for ( const name of [ "estimateRow", "distributionRow", "dofRow" ] ) {
            compare( helpers.item( w, name ).labelWidth, row.labelWidth )
        }
        verify( !helpers.item( w, "dofRow" ).truncated )
    }

    // An error that isn't caused by a single field is shown in the preview
    function test_resultTooLarge() {
        const w = openWindow()
        showTab( w, "limitsTab" )
        enter( w, "lowerLimitField", "-1.5e308" )
        enter( w, "upperLimitField", "1.5e308" )
        comparePreview( w, { message: "The result is too large" } )
        compareFieldError( w, "upperLimitField", undefined )
    }

    // The maximum level of confidence is accepted (99.9 / 100 is just above
    // 0.999), a higher level can't be typed
    function test_maxConfidence() {
        const w = openWindow()
        showTab( w, "expandedTab" )
        enter( w, "expandedField", "1" )
        mouseClick( helpers.item( w, "confidenceButton" ) )
        enter( w, "confidenceField", "99.9" )
        compare( helpers.item( w, "confidenceField" ).fraction(), 0.999 )
        verify( w.calculator.valid )
        helpers.replaceText( helpers.item( w, "confidenceField" ), "100",
                             "10" )
    }

    // fillsDistribution: calculator.hasDistribution || currentDistribution
    // === "none" (each true, both false: test_expanded). The degrees of
    // freedom aren't filled in with the default distribution.
    function test_noneDistribution() {
        const w = openWindow( { currentDistribution: "none" } )
        showTab( w, "expandedTab" )
        enter( w, "expandedField", "6" )
        verify( w.fillsDistribution )
        comparePreview( w, { stdUncertaintyRow: "3",
                             distributionRow: "normal" } )
        showTab( w, "halfWidthTab" )
        enter( w, "halfWidthField", "0" )
        comparePreview( w, { stdUncertaintyRow: "0",
                             distributionRow: "uniform",
                             dofRow: "infinite" } )
    }

    // Another tab shows the result of its own fields
    function test_changeTab() {
        const w = openWindow()
        enterReadings( w, "1 2 3 4 5" )
        showTab( w, "halfWidthTab" )
        comparePreview( w, {} )
        enter( w, "halfWidthField", "0" )
        compare( w.calculator.stdUncertainty, 0 )
        showTab( w, "readingsTab" )
        compare( w.calculator.estimate, 3 )
    }

    // An empty field isn't marked as invalid, unacceptable text is.
    // SigmaTextField, showError: ( !acceptableInput || !valid ) && (
    // errorWhenEmpty || text.length > 0 )
    function test_showError() {
        const w = openWindow()
        showTab( w, "halfWidthTab" )
        const field = helpers.item( w, "halfWidthField" )
        verify( !field.acceptableInput )
        verify( !field.showError )
        field.errorWhenEmpty = true
        verify( field.showError )
        field.errorWhenEmpty = false
        enter( w, "halfWidthField", "3" )
        verify( !field.showError )
        field.valid = false
        verify( field.showError )
        field.valid = true
        enter( w, "halfWidthField", "3e" )
        verify( field.showError )
        verify( Qt.colorEqual( field.border.color, Properties.colorError500 ) )
    }

    // The unit of the input parameter is shown
    function test_unit() {
        const w = openWindow()
        enterReadings( w, "1 2 3 4 5" )
        compare( helpers.item( w, "estimateRow" ).label,
                 "Input estimate [mm]" )
        compare( helpers.item( w, "stdUncertaintyRow" ).label,
                 "Standard uncertainty [mm]" )
    }

    // ------------------------------------------------------- apply and cancel

    // The fields that start empty aren't marked as invalid (errorWhenEmpty)
    // when the window is opened or after reset(), but they are when their text
    // has been removed or when Apply is used, until a value is entered. Only
    // the fields of the current tab are marked.
    function test_emptyFields_data() {
        const value = Properties.unacceptableInputValueText
        const readings = "At least 2 readings are needed"
        return [
            { tag: "readings", tab: "readingsTab", error: readings,
              fields: [ "readingsArea" ], other: "halfWidthField",
              otherTab: "halfWidthTab", text: "1 2" },
            { tag: "halfWidth", tab: "halfWidthTab", error: value,
              fields: [ "halfWidthField" ], other: "expandedField",
              otherTab: "expandedTab", text: "1" },
            { tag: "limits", tab: "limitsTab", error: value,
              fields: [ "lowerLimitField", "upperLimitField" ],
              other: "readingsArea", otherTab: "readingsTab", text: "1" },
            { tag: "expanded", tab: "expandedTab", error: value,
              fields: [ "expandedField" ], other: "lowerLimitField",
              otherTab: "limitsTab", text: "1" }
        ]
    }

    function test_emptyFields( data ) {
        const w = openWindow()
        const compareErrors = error => {
            for ( const name of data.fields ) {
                compareEmptyError( w, name, error )
            }
        }
        showTab( w, data.tab )
        compareErrors( undefined )
        mouseClick( helpers.item( w, "applyButton" ) )
        verify( w.visible )
        compareErrors( data.error )
        showTab( w, data.otherTab )
        compareEmptyError( w, data.other, undefined )
        showTab( w, data.tab )
        compareErrors( data.error )
        w.reset()
        compareErrors( undefined )

        // Entering a value and removing it
        for ( const name of data.fields ) {
            enter( w, name, data.text )
        }
        compareErrors( undefined )
        verify( w.calculator.valid )
        for ( const name of data.fields ) {
            enter( w, name, "" )
        }
        compareErrors( data.error )
        w.reset()
        compareErrors( undefined )
    }

    // apply(): calculator.valid (true: the window is closed and applied() is
    // emitted, false: the window stays open). The result is still available.
    function test_apply() {
        const w = openWindow()
        const spy = appliedSpy( w )
        mouseClick( helpers.item( w, "applyButton" ) )
        wait( 50 )
        verify( w.visible )
        compare( spy.count, 0 )

        enterReadings( w, "1 2 3 4 5" )
        mouseClick( helpers.item( w, "applyButton" ) )
        tryVerify( () => !w.visible )
        compare( spy.count, 1 )
        verify( w.calculator.valid )
        compare( w.calculator.estimate, 3 )
    }

    // Enter applies the values in all fields but the text area
    function test_enter_data() {
        return [
            { tag: "halfWidthField", tab: "halfWidthTab",
              values: { halfWidthField: "1" } },
            { tag: "halfWidthCombo", tab: "halfWidthTab",
              values: { halfWidthField: "1" } },
            { tag: "lowerLimitField", tab: "limitsTab",
              values: { lowerLimitField: "1", upperLimitField: "2" } },
            { tag: "upperLimitField", tab: "limitsTab",
              values: { lowerLimitField: "1", upperLimitField: "2" } },
            { tag: "limitsCombo", tab: "limitsTab",
              values: { lowerLimitField: "1", upperLimitField: "2" } },
            { tag: "expandedField", tab: "expandedTab",
              values: { expandedField: "1" } },
            { tag: "coverageFactorField", tab: "expandedTab",
              values: { expandedField: "1" } },
            { tag: "confidenceField", tab: "expandedTab",
              button: "confidenceButton", values: { expandedField: "1" } }
        ]
    }

    function test_enter( data ) {
        const w = openWindow()
        const spy = appliedSpy( w )
        showTab( w, data.tab )
        if ( data.button !== undefined ) {
            mouseClick( helpers.item( w, data.button ) )
        }
        const field = helpers.item( w, data.tag )
        field.forceActiveFocus()
        keyClick( Qt.Key_Return )
        wait( 10 )
        verify( w.visible )
        compare( spy.count, 0 )
        for ( let name in data.values ) {
            enter( w, name, data.values[ name ] )
        }
        field.forceActiveFocus()
        keyClick( Qt.Key_Return )
        tryVerify( () => !w.visible )
        compare( spy.count, 1 )
    }

    function test_enter_readings() {
        const w = openWindow()
        enterReadings( w, "1" )
        keyClick( Qt.Key_Return )
        keyClick( "3" )
        compare( helpers.item( w, "readingsArea" ).text, "1\n3" )
        compare( w.calculator.estimate, 2 )
        verify( w.visible )
    }

    // Cancel and Escape close the window without applied()
    function test_cancel_data() {
        return [
            { tag: "button", action: w => {
                mouseClick( helpers.item( w, "cancelCalculationButton" ) )
            } },
            { tag: "escape", action: w => { keyClick( Qt.Key_Escape ) } }
        ]
    }

    function test_cancel( data ) {
        const w = openWindow()
        const spy = appliedSpy( w )
        enterReadings( w, "1 2 3 4 5" )
        data.action( w )
        tryVerify( () => !w.visible )
        compare( spy.count, 0 )
    }

    // ------------------------------------------------------------------- tabs

    // Each tab shows its own page, and the window has the same size for all
    // tabs. The Tab key goes from the tab bar through the fields of the page
    // and the buttons, and back. A disabled field is skipped.
    function test_tabs_data() {
        return [
            { tag: "readings", tab: "readingsTab" },
            { tag: "halfWidth", tab: "halfWidthTab" },
            { tag: "limits", tab: "limitsTab" },
            { tag: "coverageFactor", tab: "expandedTab",
              disabled: "confidenceField" },
            { tag: "confidence", tab: "expandedTab",
              button: "confidenceButton", disabled: "coverageFactorField" }
        ]
    }

    function test_tabs( data ) {
        const w = openWindow()
        const height = w.height
        showTab( w, data.tab )
        for ( let tab in testCase.fields ) {
            for ( let name of testCase.fields[ tab ] ) {
                compare( helpers.item( w, name ).visible, tab === data.tab,
                         name )
            }
        }
        compare( w.height, height )

        // The tabs fit in the window
        const tabBar = helpers.item( w, "tabBar" )
        const lastTab = tabBar.itemAt( tabBar.count - 1 )
        compare( lastTab.x + lastTab.width, tabBar.width )

        if ( data.button !== undefined ) {
            mouseClick( helpers.item( w, data.button ) )
        }
        const order = testCase.fields[ data.tab ].filter(
            name => name !== data.disabled
        ).concat( [ "applyButton", "cancelCalculationButton", "tabBar" ] )
        tabBar.forceActiveFocus()
        for ( let name of order ) {
            keyClick( Qt.Key_Tab )
            compare( focusName( w ), name )
        }
        for ( let name of order.slice( 0, -1 ).reverse().concat(
                  [ "tabBar" ] ) ) {
            keyClick( Qt.Key_Backtab, Qt.ShiftModifier )
            compare( focusName( w ), name )
        }
    }

    // Ctrl+Tab shows the next tab, also from the text area
    function test_ctrlTab() {
        const w = openWindow()
        const ctrl = Properties.macOS ? Qt.MetaModifier : Qt.ControlModifier
        enterReadings( w, "1" )
        keyClick( Qt.Key_Tab, ctrl )
        verify( helpers.item( w, "halfWidthTab" ).checked )
        compare( helpers.item( w, "readingsArea" ).text, "1" )
    }

    // The longest error of the readings fits in the space below the text area,
    // and the message of the field furthest to the right in the window
    function test_messagesFit() {
        const w = openWindow()
        enterReadings( w, "10.12345,10.12345" )
        const message = findChild( helpers.item( w, "readingsArea" ),
                                   "unacceptableInputMessage" )
        verify( message.visible )
        verify( message.lineCount <= 2 )

        showTab( w, "expandedTab" )
        mouseClick( helpers.item( w, "confidenceButton" ) )
        enter( w, "confidenceField", "." )
        compareFieldError( w, "confidenceField",
                           Properties.unacceptableInputValueText )
    }
}
