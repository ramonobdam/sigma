// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtCore
import QtTest
import Sigma

// Qt Quick tests of SettingsWindow, through its public interface and the user
// interface (mouse/keyboard) with the real application settings (stored in
// the settings of the tests, see tst_qml.cpp). The internal items are found
// by their objectName. The tests aim for masking MC/DC coverage of the
// decisions of SettingsWindow.qml: the comment of a test names the decision
// and the conditions it covers. The decisions of BaseWindow are covered by
// tst_basewindow.qml.
//
// Not covered:
// - allValid with the batch size or maximum number of batches unacceptable:
//   these StepperExp fields aren't editable, their text is always acceptable.
// - formActive false for the StepperExp fields: there is no typed text to
//   commit after Cancel.
// - onToggled of the radio buttons with checked false: a checked radio
//   button isn't unchecked by a click.
// - save() with no unsaved changes: saving a project without changes has no
//   observable effect.
// - The light/dark text of the 'Follow system setting' radio button: it
//   follows the system (one outcome per platform).
TestCase {
    id: testCase

    name: "SettingsWindow"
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

    // Without settings for the window position (it isn't stored)
    Component {
        id: windowComponent

        SettingsWindow {
            transientParent: parentWindow
            settingsObject: null
        }
    }

    // Used to make a change to the project (unsaved changes)
    InputParameter {
        id: fixture
    }

    SignalSpy {
        id: valueModifiedSpy

        signalName: "valueModified"
    }

    // The tab of each field
    readonly property var tabs: ( {
        radioButtonSystem: "colorSchemeTab",
        radioButtonLight: "colorSchemeTab",
        radioButtonDark: "colorSchemeTab",
        autoSaveCheckBox: "projectTab",
        restoreLastProjectCheckBox: "projectTab",
        displayPrecisionField: "significantDigitsTab",
        csvPrecisionField: "significantDigitsTab",
        truncateDOFCheckBox: "effectiveDOFTab",
        monteCarloDigitsField: "monteCarloTab",
        monteCarloBatchSizeField: "monteCarloTab",
        monteCarloMaxBatchesField: "monteCarloTab",
        monteCarloMaxSimulationsField: "monteCarloTab"
    } )

    // The settings before the tests, restored afterwards (appSettings is
    // shared by all test files)
    property var initialSettings: ({})

    // ---------------------------------------------------------------- helpers

    function initTestCase() {
        testCase.initialSettings = currentSettings()
    }

    function init() {
        calculation.newProject()
        appSettings.setToDefaults()
    }

    function cleanupTestCase() {
        const s = testCase.initialSettings
        appSettings.setDisplayTheme( s.displayTheme )
        appSettings.setAutoSaveProject( s.autoSaveProject )
        appSettings.setRestoreLastProject( s.restoreLastProject )
        appSettings.setDisplayPrecision( s.displayPrecision )
        appSettings.setCSVPrecision( s.csvPrecision )
        appSettings.setTruncateEffectiveDOF( s.truncateEffectiveDOF )
        appSettings.setMonteCarloDigits( s.monteCarloDigits )
        appSettings.setMonteCarloBatchSize( s.monteCarloBatchSize )
        appSettings.setMonteCarloMaxNumOfBatches( s.monteCarloMaxNumOfBatches )
        appSettings.setMonteCarloMaxSimulations( s.monteCarloMaxSimulations )
        // Without the project file path of test_saveAutoSave
        calculation.newProject()
    }

    function currentSettings() {
        return {
            displayTheme: appSettings.displayTheme,
            autoSaveProject: appSettings.autoSaveProject,
            restoreLastProject: appSettings.restoreLastProject,
            displayPrecision: appSettings.displayPrecision,
            csvPrecision: appSettings.csvPrecision,
            truncateEffectiveDOF: appSettings.truncateEffectiveDOF,
            monteCarloDigits: appSettings.monteCarloDigits,
            monteCarloBatchSize: appSettings.monteCarloBatchSize,
            monteCarloMaxNumOfBatches: appSettings.monteCarloMaxNumOfBatches,
            monteCarloMaxSimulations: appSettings.monteCarloMaxSimulations
        }
    }

    function compareSettings( expected ) {
        const actual = currentSettings()
        for ( let key in expected ) {
            compare( actual[ key ], expected[ key ], key )
        }
    }

    function createWindow() {
        const w = createTemporaryObject( windowComponent, testCase )
        verify( w )
        return w
    }

    function openWindow() {
        const w = createWindow()
        helpers.openWindow( w )
        return w
    }

    function showTab( w, objectName ) {
        // Click the tab
        const tab = helpers.item( w, objectName )
        mouseClick( tab )
        verify( tab.checked )
    }

    function pageItem( w, objectName ) {
        // The item on one of the pages, after showing its page
        showTab( w, testCase.tabs[ objectName ] )
        const item = helpers.item( w, objectName )
        tryVerify( () => item.visible )
        return item
    }

    function focusName( w ) {
        // The objectName of the item with the focus (or of its parent, e.g.
        // the stepper of a text field)
        let item = w.activeFocusItem
        while ( item && item.objectName === "" ) {
            item = item.parent
        }
        return item ? item.objectName : ""
    }

    function addParameter( name ) {
        fixture.setName( name )
        fixture.setUnit( "m" )
        fixture.setNominalValue( 2 )
        fixture.setStdUncertainty( 0.5 )
        fixture.setDistribution( "normal" )
        calculation.addInputParameter( fixture )
    }

    function stepUp( w, objectName ) {
        // Click the up indicator of a stepper (valueModified())
        const field = pageItem( w, objectName )
        mouseClick( field.up.indicator )
    }

    // ---------------------------------------------------------------- opening

    // onVisibleChanged, visible true: the fields show the current settings
    // (also changed while the window was hidden), the Save button has the
    // focus
    function test_open() {
        const w = openWindow()
        helpers.closeWindow( w )
        appSettings.setDisplayPrecision( 4 )
        helpers.openWindow( w )
        compare( helpers.item( w, "displayPrecisionField" ).text, "4" )
        verify( w.formActive )
        tryVerify( () => helpers.item( w, "saveButton" ).activeFocus )
    }

    // ------------------------------------------------------- allValid, save()

    // allValid: the acceptableInput of the 6 steppers (masking MC/DC: all
    // true, each editable stepper false), with the decision of save() (Save
    // button). When the click gives the Save button the focus (e.g. Windows),
    // the stepper commits the unacceptable text first: the value is clamped
    // to the minimum, the field is acceptable again and the window is hidden.
    // Otherwise (e.g. macOS) the window stays visible.
    function test_allValid_data() {
        return [
            { tag: "allValid", field: "", setting: "" },
            { tag: "displayPrecision", field: "displayPrecisionField",
              setting: "displayPrecision" },
            { tag: "csvPrecision", field: "csvPrecisionField",
              setting: "csvPrecision" },
            { tag: "monteCarloDigits", field: "monteCarloDigitsField",
              setting: "monteCarloDigits" },
            { tag: "monteCarloMaxSimulations",
              field: "monteCarloMaxSimulationsField",
              setting: "monteCarloMaxSimulations" }
        ]
    }

    function test_allValid( data ) {
        const w = openWindow()
        const saveButton = helpers.item( w, "saveButton" )
        if ( data.field === "" ) {
            verify( w.allValid )
            mouseClick( saveButton )
            tryVerify( () => !w.visible )
            return
        }
        // Below the minimum of 1
        const field = pageItem( w, data.field )
        helpers.replaceText( field, "0" )
        verify( !field.acceptableInput )
        verify( !w.allValid )
        mouseClick( saveButton )
        if ( saveButton.activeFocus ) {
            // Committed and clamped when the stepper lost the focus
            tryVerify( () => !w.visible )
            compare( appSettings[ data.setting ], 1 )
        }
        else {
            wait( 50 )
            verify( w.visible )
            verify( !w.allValid )
        }
    }

    // Return in a stepper saves the typed value and hides the window
    function test_acceptedByKey_data() {
        return [
            { tag: "displayPrecision", field: "displayPrecisionField",
              setting: "displayPrecision", text: "3" },
            { tag: "csvPrecision", field: "csvPrecisionField",
              setting: "csvPrecision", text: "3" },
            { tag: "monteCarloDigits", field: "monteCarloDigitsField",
              setting: "monteCarloDigits", text: "1" },
            { tag: "monteCarloBatchSize", field: "monteCarloBatchSizeField",
              setting: "monteCarloBatchSize", text: "" },
            { tag: "monteCarloMaxNumOfBatches",
              field: "monteCarloMaxBatchesField",
              setting: "monteCarloMaxNumOfBatches", text: "" },
            { tag: "monteCarloMaxSimulations",
              field: "monteCarloMaxSimulationsField",
              setting: "monteCarloMaxSimulations", text: "1" }
        ]
    }

    function test_acceptedByKey( data ) {
        const w = openWindow()
        const field = pageItem( w, data.field )
        const initial = appSettings[ data.setting ]
        if ( data.text === "" ) {
            // Not editable: no typed value
            field.forceActiveFocus()
            tryVerify( () => field.activeFocus )
        }
        else {
            verify( Number( data.text ) !== initial )
            helpers.replaceText( field, data.text )
        }
        keyClick( Qt.Key_Return )
        tryVerify( () => !w.visible )
        compare( appSettings[ data.setting ],
                 data.text === "" ? initial : Number( data.text ) )

        // The field still follows the setting
        if ( data.text !== "" ) {
            appSettings.setToDefaults()
            compare( field.value, initial )
        }
    }

    // Return doesn't save an unacceptable value
    function test_unacceptableNotAcceptedByKey() {
        const w = openWindow()
        const field = pageItem( w, "displayPrecisionField" )
        helpers.replaceText( field, "0" )
        verify( !field.acceptableInput )
        keyClick( Qt.Key_Return )
        wait( 50 )
        verify( w.visible )
    }

    // save(): !autoSaveCheckBox.initial && autoSaveCheckBox.checked &&
    // Properties.unsavedChanges (masking MC/DC: all true, initial true,
    // checked false). Switching Auto Save on in the window saves the unsaved
    // changes, like 'Project > Auto Save'.
    function test_saveAutoSave_data() {
        return [
            { tag: "switchedOn", initial: false, click: true, saved: true },
            { tag: "alreadyOn", initial: true, click: false, saved: false },
            { tag: "notSwitchedOn", initial: false, click: false,
              saved: false }
        ]
    }

    function test_saveAutoSave( data ) {
        // A project with a file and unsaved changes (Auto Save is switched on
        // afterwards for 'alreadyOn': switching it on doesn't save)
        const folder = StandardPaths.writableLocation(
                           StandardPaths.TempLocation )
        verify( calculation.saveProject(
                    folder + "/tst_settingswindow." + Properties.fileExtension
                ) )
        verify( !Properties.unsavedChanges )
        addParameter( "X1" )
        verify( Properties.unsavedChanges )
        appSettings.setAutoSaveProject( data.initial )
        verify( Properties.unsavedChanges )

        const w = openWindow()
        const checkBox = pageItem( w, "autoSaveCheckBox" )
        if ( data.click ) {
            mouseClick( checkBox )
        }
        compare( checkBox.checked, data.initial || data.click )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
        compare( Properties.unsavedChanges, !data.saved )
        appSettings.setAutoSaveProject( false )
    }

    // ------------------------------------------------------------------- tabs

    // Each tab shows its own page, and the window has the same size for all
    // tabs. The Tab key goes from the tab bar through the fields of the page
    // and the buttons, and back.
    function test_tabs_data() {
        return [
            { tag: "colorScheme", tab: "colorSchemeTab" },
            { tag: "project", tab: "projectTab" },
            { tag: "significantDigits", tab: "significantDigitsTab" },
            { tag: "effectiveDOF", tab: "effectiveDOFTab" },
            { tag: "monteCarlo", tab: "monteCarloTab" }
        ]
    }

    function test_tabs( data ) {
        const w = openWindow()
        const height = w.height
        showTab( w, data.tab )
        let fields = []
        for ( let name in testCase.tabs ) {
            const visible = testCase.tabs[ name ] === data.tab
            compare( helpers.item( w, name ).visible, visible, name )
            if ( visible ) {
                fields.push( name )
            }
        }
        compare( w.height, height )

        // The tabs fit in the window
        const tabBar = helpers.item( w, "tabBar" )
        const lastTab = tabBar.itemAt( tabBar.count - 1 )
        compare( lastTab.x + lastTab.width, tabBar.width )

        const order = fields.concat(
                  [ "saveButton", "cancelButton", "resetButton", "tabBar" ] )
        compare( focusName( w ), "tabBar" )
        for ( let name of order ) {
            keyClick( Qt.Key_Tab )
            compare( focusName( w ), name )
        }
        order.pop()
        for ( let name of order.reverse().concat( [ "tabBar" ] ) ) {
            keyClick( Qt.Key_Backtab, Qt.ShiftModifier )
            compare( focusName( w ), name )
        }
    }

    // Text typed in a stepper is committed (and clamped) when another tab is
    // chosen, so a field on a hidden page can't prevent saving
    function test_tabCommitsText_data() {
        return [
            { tag: "click", click: true },
            { tag: "ctrlTab", click: false }
        ]
    }

    function test_tabCommitsText( data ) {
        const w = openWindow()
        const field = pageItem( w, "displayPrecisionField" )
        helpers.replaceText( field, "0" )
        verify( !w.allValid )
        if ( data.click ) {
            showTab( w, "effectiveDOFTab" )
        }
        else {
            keyClick( Qt.Key_Tab, Properties.macOS ? Qt.MetaModifier :
                                                     Qt.ControlModifier )
        }
        verify( helpers.item( w, "effectiveDOFTab" ).checked )
        verify( !field.visible )
        verify( w.allValid )
        compare( appSettings.displayPrecision,
                 appSettings.minDisplayPrecision )
        mouseClick( helpers.item( w, "saveButton" ) )
        tryVerify( () => !w.visible )
    }

    // ----------------------------------------------------------- color scheme

    // The radio buttons: onToggled with checked true sets the theme, Cancel
    // restores the initial theme (restoreInitial(): initial true for the
    // radio button of the initial theme, false for the others)
    function test_theme_data() {
        return [
            { tag: "systemToLight", initial: DisplayTheme.System,
              click: "radioButtonLight", theme: DisplayTheme.Light },
            { tag: "lightToDark", initial: DisplayTheme.Light,
              click: "radioButtonDark", theme: DisplayTheme.Dark },
            { tag: "darkToSystem", initial: DisplayTheme.Dark,
              click: "radioButtonSystem", theme: DisplayTheme.System }
        ]
    }

    function test_theme( data ) {
        appSettings.setDisplayTheme( data.initial )
        const w = openWindow()
        const radioButton = pageItem( w, data.click )
        mouseClick( radioButton )
        verify( radioButton.checked )
        compare( appSettings.displayTheme, data.theme )
        mouseClick( helpers.item( w, "cancelButton" ) )
        tryVerify( () => !w.visible )
        compare( appSettings.displayTheme, data.initial )
    }

    // ------------------------------------------------------------ check boxes

    // onToggled sets the setting, Cancel restores it (restoreInitial())
    function test_checkBoxes_data() {
        return [
            { tag: "autoSave", item: "autoSaveCheckBox",
              setting: "autoSaveProject" },
            { tag: "restoreLastProject", item: "restoreLastProjectCheckBox",
              setting: "restoreLastProject" },
            { tag: "truncateDOF", item: "truncateDOFCheckBox",
              setting: "truncateEffectiveDOF" }
        ]
    }

    function test_checkBoxes( data ) {
        const initial = appSettings[ data.setting ]
        const w = openWindow()
        const checkBox = pageItem( w, data.item )
        compare( checkBox.checked, initial )
        mouseClick( checkBox )
        compare( appSettings[ data.setting ], !initial )
        mouseClick( helpers.item( w, "cancelButton" ) )
        tryVerify( () => !w.visible )
        compare( appSettings[ data.setting ], initial )
    }

    // --------------------------------------------------------------- steppers

    // onValueModified of the steppers: formActive true, the setting is
    // changed at once (the up indicator)
    function test_stepperUp_data() {
        return [
            { tag: "displayPrecision", item: "displayPrecisionField",
              setting: "displayPrecision", value: 7 },
            { tag: "csvPrecision", item: "csvPrecisionField",
              setting: "csvPrecision", value: 11 },
            { tag: "monteCarloDigits", item: "monteCarloDigitsField",
              setting: "monteCarloDigits", value: 3 },
            { tag: "monteCarloBatchSize", item: "monteCarloBatchSizeField",
              setting: "monteCarloBatchSize", value: 1000000 },
            { tag: "monteCarloMaxBatches", item: "monteCarloMaxBatchesField",
              setting: "monteCarloMaxNumOfBatches", value: 10000 },
            { tag: "monteCarloMaxSimulations",
              item: "monteCarloMaxSimulationsField",
              setting: "monteCarloMaxSimulations", value: 3 }
        ]
    }

    function test_stepperUp( data ) {
        const w = openWindow()
        stepUp( w, data.item )
        tryCompare( appSettings, data.setting, data.value )
    }

    // Regression test: the Up and Down keys in a stepper changed its value,
    // but not the setting. The text field of Stepper handles the keys with
    // increase()/decrease(), which don't emit valueModified() (only the
    // SpinBox itself does for user interaction): Stepper.step() emits it
    // when the value changed.
    function test_stepperArrowKeys_data() {
        return [
            { tag: "up_displayPrecision", key: Qt.Key_Up,
              item: "displayPrecisionField", setting: "displayPrecision",
              value: 7 },
            { tag: "up_csvPrecision", key: Qt.Key_Up,
              item: "csvPrecisionField", setting: "csvPrecision", value: 11 },
            { tag: "up_monteCarloDigits", key: Qt.Key_Up,
              item: "monteCarloDigitsField", setting: "monteCarloDigits",
              value: 3 },
            { tag: "up_monteCarloBatchSize", key: Qt.Key_Up,
              item: "monteCarloBatchSizeField",
              setting: "monteCarloBatchSize", value: 1000000 },
            { tag: "up_monteCarloMaxBatches", key: Qt.Key_Up,
              item: "monteCarloMaxBatchesField",
              setting: "monteCarloMaxNumOfBatches", value: 10000 },
            { tag: "up_monteCarloMaxSimulations", key: Qt.Key_Up,
              item: "monteCarloMaxSimulationsField",
              setting: "monteCarloMaxSimulations", value: 3 },
            { tag: "down_displayPrecision", key: Qt.Key_Down,
              item: "displayPrecisionField", setting: "displayPrecision",
              value: 5 },
            { tag: "down_csvPrecision", key: Qt.Key_Down,
              item: "csvPrecisionField", setting: "csvPrecision", value: 9 },
            { tag: "down_monteCarloDigits", key: Qt.Key_Down,
              item: "monteCarloDigitsField", setting: "monteCarloDigits",
              value: 1 },
            { tag: "down_monteCarloBatchSize", key: Qt.Key_Down,
              item: "monteCarloBatchSizeField",
              setting: "monteCarloBatchSize", value: 10000 },
            { tag: "down_monteCarloMaxBatches", key: Qt.Key_Down,
              item: "monteCarloMaxBatchesField",
              setting: "monteCarloMaxNumOfBatches", value: 100 },
            { tag: "down_monteCarloMaxSimulations", key: Qt.Key_Down,
              item: "monteCarloMaxSimulationsField",
              setting: "monteCarloMaxSimulations", value: 1 }
        ]
    }

    function test_stepperArrowKeys( data ) {
        const w = openWindow()
        const field = pageItem( w, data.item )
        const value = field.value
        field.forceActiveFocus()
        tryVerify( () => field.activeFocus )
        keyClick( data.key )
        compare( field.value, value + ( data.key === Qt.Key_Up ? 1 : -1 ) )
        compare( appSettings[ data.setting ], data.value )
    }

    // Stepper.step(): value !== previous false, valueModified() isn't
    // emitted at the limits (like the indicators)
    function test_stepperArrowKeysAtLimit_data() {
        return [
            { tag: "up_maximum", key: Qt.Key_Up,
              precision: appSettings.maxDisplayPrecision },
            { tag: "down_minimum", key: Qt.Key_Down,
              precision: appSettings.minDisplayPrecision }
        ]
    }

    function test_stepperArrowKeysAtLimit( data ) {
        appSettings.setDisplayPrecision( data.precision )
        const w = openWindow()
        const field = pageItem( w, "displayPrecisionField" )
        valueModifiedSpy.target = field
        valueModifiedSpy.clear()
        field.forceActiveFocus()
        tryVerify( () => field.activeFocus )
        keyClick( data.key )
        compare( field.value, data.precision )
        compare( valueModifiedSpy.count, 0 )
        compare( appSettings.displayPrecision, data.precision )
    }

    // onValueModified of the editable steppers: formActive false (set by
    // cancel()). An acceptable value that was typed but not committed isn't
    // saved when the field loses the focus while the window is hidden by
    // Escape.
    function test_stepperNotCommittedAfterCancel_data() {
        return [
            { tag: "displayPrecision", item: "displayPrecisionField",
              setting: "displayPrecision", text: "8" },
            { tag: "csvPrecision", item: "csvPrecisionField",
              setting: "csvPrecision", text: "12" },
            { tag: "monteCarloDigits", item: "monteCarloDigitsField",
              setting: "monteCarloDigits", text: "3" },
            { tag: "monteCarloMaxSimulations",
              item: "monteCarloMaxSimulationsField",
              setting: "monteCarloMaxSimulations", text: "5" }
        ]
    }

    function test_stepperNotCommittedAfterCancel( data ) {
        const initial = appSettings[ data.setting ]
        const w = openWindow()
        const field = pageItem( w, data.item )
        helpers.replaceText( field, data.text )
        verify( field.acceptableInput )
        keyClick( Qt.Key_Escape )
        tryVerify( () => !w.visible )
        wait( 50 )
        compare( appSettings[ data.setting ], initial )
        verify( !w.formActive )
    }

    // Regression test: text typed in a stepper but not committed before Escape
    // was shown again when the window was opened again (the value didn't
    // change) and committed when the Save button got the focus: the setting
    // was changed to the clamped value. Stepper discards it when the window
    // is hidden.
    function test_stepperTextDiscardedAfterEscape() {
        const w = openWindow()
        const field = pageItem( w, "displayPrecisionField" )
        const precision = appSettings.displayPrecision
        const text = field.text
        helpers.replaceText( field,
                             String( appSettings.minDisplayPrecision - 1 ) )
        verify( !field.acceptableInput )
        keyClick( Qt.Key_Escape )
        verify( !w.visible )
        compare( field.text, text )

        helpers.openWindow( w )
        compare( field.text, text )
        verify( field.acceptableInput )
        compare( appSettings.displayPrecision, precision )
    }

    // ------------------------------------------------------- cancel and reset

    // cancel() (Escape): restoreInitialValues() restores all settings changed
    // in the window
    function test_cancelRestoresAll() {
        const initial = currentSettings()
        const w = openWindow()
        mouseClick( pageItem( w, "radioButtonDark" ) )
        mouseClick( pageItem( w, "autoSaveCheckBox" ) )
        mouseClick( pageItem( w, "restoreLastProjectCheckBox" ) )
        mouseClick( pageItem( w, "truncateDOFCheckBox" ) )
        for ( let item of [ "displayPrecisionField", "csvPrecisionField",
                            "monteCarloDigitsField",
                            "monteCarloBatchSizeField",
                            "monteCarloMaxBatchesField",
                            "monteCarloMaxSimulationsField" ] ) {
            stepUp( w, item )
        }
        // All settings changed
        const changed = currentSettings()
        for ( let key in initial ) {
            verify( changed[ key ] !== initial[ key ], key )
        }
        keyClick( Qt.Key_Escape )
        tryVerify( () => !w.visible )
        compareSettings( initial )
    }

    // reset() (Reset all button): sets the defaults, kept by Save and undone
    // by Cancel (the initial values of the window)
    function test_reset_data() {
        return [
            { tag: "save", button: "saveButton", kept: true },
            { tag: "cancel", button: "cancelButton", kept: false }
        ]
    }

    function test_reset( data ) {
        const defaults = currentSettings()
        appSettings.setDisplayTheme( DisplayTheme.Dark )
        appSettings.setRestoreLastProject( true )
        appSettings.setDisplayPrecision( 3 )
        appSettings.setCSVPrecision( 15 )
        appSettings.setTruncateEffectiveDOF( false )
        appSettings.setMonteCarloDigits( 1 )
        appSettings.setMonteCarloBatchSize( 1000 )
        appSettings.setMonteCarloMaxNumOfBatches( 100 )
        appSettings.setMonteCarloMaxSimulations( 8 )
        const changed = currentSettings()

        const w = openWindow()
        mouseClick( helpers.item( w, "resetButton" ) )
        compareSettings( defaults )
        compare( helpers.item( w, "displayPrecisionField" ).text,
                 String( defaults.displayPrecision ) )
        verify( helpers.item( w, "radioButtonSystem" ).checked )
        mouseClick( helpers.item( w, data.button ) )
        tryVerify( () => !w.visible )
        compareSettings( data.kept ? defaults : changed )
    }
}
