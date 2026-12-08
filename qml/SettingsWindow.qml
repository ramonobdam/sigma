// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtCore
import Sigma

// Window with a form to change the persistent settings
BaseWindow {
    id: control

    // 'formActive' is used to make sure settings are not updated after a field
    // loses focus when the cancel button is clicked.
    property bool formActive

    // Do all form fields contain valid (acceptable) input?
    property bool allValid: displayPrecisionField.acceptableInput &&
                            csvPrecisionField.acceptableInput &&
                            monteCarloDigitsField.acceptableInput &&
                            monteCarloBatchSizeField.acceptableInput &&
                            monteCarloMaxBatchesField.acceptableInput

    function cancel() {
        control.formActive = false
        control.restoreInitialValues()
        control.hide()
    }

    function reset() {
        appSettings.setToDefaults()
    }

    function save() {
        if ( control.allValid ) {
            // When Auto Save is switched on in this window (it was off when
            // the window opened), save any unsaved changes, like 'Project >
            // Auto Save'. Saving the other settings doesn't save the project
            // (e.g. while Auto Save is paused after the project file was
            // changed or removed outside of Sigma).
            if (
                !autoSaveCheckBox.initial &&
                autoSaveCheckBox.checked &&
                Properties.unsavedChanges
            ) {
                calculation.saveProject()
            }
            control.hide();
        }
    }

    function storeInitialValues() {
        autoSaveCheckBox.storeInitial()
        restoreLastProjectCheckBox.storeInitial()
        radioButtonSystem.storeInitial()
        radioButtonLight.storeInitial()
        radioButtonDark.storeInitial()
        displayPrecisionField.storeInitial()
        csvPrecisionField.storeInitial()
        truncateDOFCheckBox.storeInitial()
        monteCarloDigitsField.storeInitial()
        monteCarloBatchSizeField.storeInitial()
        monteCarloMaxBatchesField.storeInitial()
    }

    function restoreInitialValues() {
        autoSaveCheckBox.restoreInitial()
        restoreLastProjectCheckBox.restoreInitial()
        radioButtonSystem.restoreInitial()
        radioButtonLight.restoreInitial()
        radioButtonDark.restoreInitial()
        displayPrecisionField.restoreInitial()
        csvPrecisionField.restoreInitial()
        truncateDOFCheckBox.restoreInitial()
        monteCarloDigitsField.restoreInitial()
        monteCarloBatchSizeField.restoreInitial()
        monteCarloMaxBatchesField.restoreInitial()
    }

    windowTitle: "Settings"
    width: 380
    height: container.childrenRect.height +
            titleBar.height +
            container.anchors.margins * 2
    settingsKey: "settingsWindow"
    settingsObject: Settings {}

    onVisibleChanged: {
        // In addition to the handler of BaseWindow (frameless window and
        // position)
        if ( control.visible ) {
            // Make sure all input field have the currently stores values
            appSettings.notifyAllChanged()
            control.storeInitialValues()
            control.formActive = true
            saveButton.forceActiveFocus()
        }
    }

    Item {
        id: container
        anchors {
            left: parent.left
            right: parent.right
            top: titleBar.bottom
            bottom: parent.bottom
            margins: Properties.spacingM        }

        focus: true
        Keys.onEscapePressed: { control.cancel() }

        FormSubHeading {
            id: displayThemeLabel

            anchors {
                topMargin: 0
            }

            text: "Color scheme"
        }

        SigmaRadioButton {
            id: radioButtonSystem
            objectName: "radioButtonSystem"

            property bool initial
            property int theme: DisplayTheme.System

            function storeInitial() {
                initial = checked
            }

            function restoreInitial() {
                if ( initial ) {
                    appSettings.setDisplayTheme( theme )
                }
            }

            anchors {
                top: displayThemeLabel.bottom
                topMargin: control.interLabelSpacing
                left: parent.left
            }

            text: "Follow system setting (" +
                  ( Properties.systemThemeLight ? "light" : "dark") +
                  ")"
            checked: Properties.displayTheme === theme
            onToggled: {
                if ( checked ) {
                    appSettings.setDisplayTheme( theme )
                }
            }

            KeyNavigation.backtab: resetButton
            KeyNavigation.tab: radioButtonLight
        }

        SigmaRadioButton {
            id: radioButtonLight
            objectName: "radioButtonLight"

            property bool initial
            property int theme: DisplayTheme.Light

            function storeInitial() {
                initial = checked
            }

            function restoreInitial() {
                if ( initial ) {
                    appSettings.setDisplayTheme( theme )
                }
            }

            anchors {
                top: radioButtonSystem.bottom
                topMargin: control.interLabelSpacing
                left: parent.left
            }

            text: "Light"
            checked: Properties.displayTheme === theme
            onToggled: {
                if ( checked ) {
                    appSettings.setDisplayTheme( theme )
                }
            }

            KeyNavigation.backtab: radioButtonSystem
            KeyNavigation.tab: radioButtonDark
        }

        SigmaRadioButton {
            id: radioButtonDark
            objectName: "radioButtonDark"

            property bool initial
            property int theme: DisplayTheme.Dark

            function storeInitial() {
                initial = checked
            }

            function restoreInitial() {
                if ( initial ) {
                    appSettings.setDisplayTheme( theme )
                }
            }

            anchors {
                top: radioButtonLight.bottom
                topMargin: control.interLabelSpacing
                left: parent.left
            }

            text: "Dark"
            checked: Properties.displayTheme === theme
            onToggled: {
                if ( checked ) {
                    appSettings.setDisplayTheme( theme )
                }
            }

            KeyNavigation.backtab: radioButtonLight
            KeyNavigation.tab: autoSaveCheckBox
        }

        FormSubHeading {
            id: projectLabel

            anchors {
                top: radioButtonDark.bottom
            }

            text: "Project"
        }

        SigmaCheckBox {
            id: autoSaveCheckBox
            objectName: "autoSaveCheckBox"

            property bool initial

            function storeInitial() {
                initial = checked
            }

            function restoreInitial() {
                appSettings.setAutoSaveProject( initial )
            }

            anchors {
                top: projectLabel.bottom
                topMargin: interLabelSpacing
                left: parent.left
            }

            checked: Properties.autoSaveProject
            text: "Auto Save project"
            onToggled: { appSettings.setAutoSaveProject( checked ) }

            KeyNavigation.backtab: radioButtonDark
            KeyNavigation.tab: restoreLastProjectCheckBox
        }

        SigmaCheckBox {
            id: restoreLastProjectCheckBox
            objectName: "restoreLastProjectCheckBox"

            property bool initial

            function storeInitial() {
                initial = checked
            }

            function restoreInitial() {
                appSettings.setRestoreLastProject( initial )
            }

            anchors {
                top: autoSaveCheckBox.bottom
                topMargin: control.interLabelSpacing
                left: parent.left
            }

            checked: Properties.restoreLastProject
            text: "Restore last project on startup"
            onToggled: { appSettings.setRestoreLastProject( checked ) }

            KeyNavigation.backtab: autoSaveCheckBox
            KeyNavigation.tab: displayPrecisionField
        }

        FormSubHeading {
            id: numericalPrecisionLabel

            anchors {
                top: restoreLastProjectCheckBox.bottom
            }

            text: "Significant numerical digits"
            subText: "Interface (" +
                     displayPrecisionField.from +
                     " to " +
                     displayPrecisionField.to +
                     ")"
        }

        Stepper {
            id: displayPrecisionField
            objectName: "displayPrecisionField"

            property int initial

            function storeInitial() {
                initial = value
            }
            function restoreInitial() {
                appSettings.setDisplayPrecision( initial )
            }

            anchors {
                top: numericalPrecisionLabel.bottom
                topMargin: control.bottomLabelSpacing
                left: parent.left
            }

            from: appSettings.minDisplayPrecision
            to: appSettings.maxDisplayPrecision
            value: appSettings.displayPrecision
            onValueModified: {
                if ( control.formActive ) {
                    appSettings.setDisplayPrecision( value )
                }
            }

            KeyNavigation.backtab: restoreLastProjectCheckBox
            KeyNavigation.tab: csvPrecisionField
        }

        SigmaText {
            id: csvPrecisionLabel

            anchors {
                top: displayPrecisionField.bottom
                topMargin: control.interFieldSpacing
                left: parent.left
            }

            text: "CSV export (" +
                  csvPrecisionField.from +
                  " to " +
                  csvPrecisionField.to +
                  ")"
        }

        Stepper {
            id: csvPrecisionField
            objectName: "csvPrecisionField"

            property int initial

            function storeInitial() {
                initial = value
            }

            function restoreInitial() {
                appSettings.setCSVPrecision( initial )
            }

            anchors {
                top: csvPrecisionLabel.bottom
                topMargin: control.bottomLabelSpacing
                left: parent.left
            }

            from: appSettings.minCSVPrecision
            to: appSettings.maxCSVPrecision
            value: appSettings.csvPrecision
            onValueModified: {
                if ( formActive ) {
                    appSettings.setCSVPrecision( value )
                }
            }

            KeyNavigation.backtab: displayPrecisionField
            KeyNavigation.tab: truncateDOFCheckBox
        }

        FormSubHeading {
            id: effectiveDOFLabel

            anchors {
                top: csvPrecisionField.bottom
            }

            text: "Effective degrees of freedom (combined uncertainty)"
        }

        SigmaCheckBox {
            id: truncateDOFCheckBox
            objectName: "truncateDOFCheckBox"

            property bool initial

            function storeInitial() {
                initial = checked
            }

            function restoreInitial() {
                appSettings.setTruncateEffectiveDOF( initial )
            }

            anchors {
                top: effectiveDOFLabel.bottom
                topMargin: control.interLabelSpacing
                left: parent.left
            }

            checked: appSettings.truncateEffectiveDOF
            text: "Truncate to the next lower integer"
            onToggled: { appSettings.setTruncateEffectiveDOF( checked ) }

            KeyNavigation.backtab: csvPrecisionField
            KeyNavigation.tab: monteCarloDigitsField
        }

        FormSubHeading {
            id: monteCarloLabel

            anchors {
                top: truncateDOFCheckBox.bottom
            }

            text: "Monte Carlo simulation"
            subText: "Convergence significant digits (" +
                     monteCarloDigitsField.from +
                     " to " +
                     monteCarloDigitsField.to +
                     ")"
        }

        Stepper {
            id: monteCarloDigitsField
            objectName: "monteCarloDigitsField"

            property int initial

            function storeInitial() {
                initial = value
            }

            function restoreInitial() {
                appSettings.setMonteCarloDigits( initial )
            }

            anchors {
                top: monteCarloLabel.bottom
                topMargin: control.bottomLabelSpacing
                left: parent.left
            }

            from: appSettings.minMonteCarloDigits
            to: appSettings.maxMonteCarloDigits
            value: appSettings.monteCarloDigits
            onValueModified: {
                if ( control.formActive ) {
                    appSettings.setMonteCarloDigits( value )
                }
            }

            KeyNavigation.backtab: truncateDOFCheckBox
            KeyNavigation.tab: monteCarloBatchSizeField
        }

        SigmaText {
            id: monteCarloBatchSizeLabel

            anchors {
                top: monteCarloDigitsField.bottom
                topMargin: control.interFieldSpacing
                left: parent.left
            }

            text: "Batch size (" +
                  monteCarloBatchSizeField.fromString +
                  " to " +
                  monteCarloBatchSizeField.toString +
                  ")"
        }

        StepperExp {
            id: monteCarloBatchSizeField
            objectName: "monteCarloBatchSizeField"

            property int initial

            function storeInitial() {
                initial = number
            }

            function restoreInitial() {
                appSettings.setMonteCarloBatchSize( initial )
            }

            anchors {
                top: monteCarloBatchSizeLabel.bottom
                topMargin: control.bottomLabelSpacing
                left: parent.left
            }

            numberFrom: appSettings.minMonteCarloBatchSize
            numberTo: appSettings.maxMonteCarloBatchSize
            value: numberToValue( appSettings.monteCarloBatchSize )
            onValueModified: {
                if ( control.formActive) {
                    appSettings.setMonteCarloBatchSize( number )
                }
            }

            KeyNavigation.backtab: monteCarloDigitsField
            KeyNavigation.tab: monteCarloMaxBatchesField
        }

        SigmaText {
            id: monteCarloMaxBatchesLabel

            anchors {
                top: monteCarloBatchSizeField.bottom
                topMargin: control.interFieldSpacing
                left: parent.left
            }

            text: "Maximum number of batches (" +
                  monteCarloMaxBatchesField.fromString +
                  " to " +
                  monteCarloMaxBatchesField.toString +
                  ")"
        }

        StepperExp {
            id: monteCarloMaxBatchesField
            objectName: "monteCarloMaxBatchesField"

            property int initial

            function storeInitial() {
                initial = number
            }
            function restoreInitial() {
                appSettings.setMonteCarloMaxNumOfBatches( initial )
            }

            anchors {
                top: monteCarloMaxBatchesLabel.bottom
                topMargin: control.bottomLabelSpacing
                left: parent.left
            }

            numberFrom: appSettings.minMonteCarloMaxNumOfBatches
            numberTo: appSettings.maxMonteCarloMaxNumOfBatches
            value: numberToValue( appSettings.monteCarloMaxNumOfBatches )
            onValueModified: {
                if ( control.formActive ) {
                    appSettings.setMonteCarloMaxNumOfBatches( number )
                }
            }

            KeyNavigation.backtab: monteCarloBatchSizeField
            KeyNavigation.tab: saveButton
        }

        FormSubHeading {
            id: horizontalRule

            anchors {
                top: monteCarloMaxBatchesField.bottom
            }
        }

        PrimaryButton {
            id: saveButton
            objectName: "saveButton"

            anchors {
                top: horizontalRule.bottom
                topMargin: control.interFieldSpacing
                left: parent.left
            }

            text: "Save settings"
            onClicked: { control.save() }

            KeyNavigation.backtab: monteCarloMaxBatchesField
            KeyNavigation.tab: cancelButton
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }

        SecondaryButton {
            id: cancelButton
            objectName: "cancelButton"

            anchors {
                top: saveButton.top
                left: saveButton.right
                leftMargin: Properties.spacingButtons
            }

            text: Properties.buttonTextCancel
            onClicked: { control.cancel() }

            KeyNavigation.backtab: saveButton
            KeyNavigation.tab: resetButton
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }

        SecondaryButton {
            id: resetButton
            objectName: "resetButton"

            anchors {
                top: saveButton.top
                right: parent.right
            }

            text: "Reset all"
            onClicked: { control.reset() }

            KeyNavigation.backtab: cancelButton
            KeyNavigation.tab: radioButtonSystem
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }
    }
}
