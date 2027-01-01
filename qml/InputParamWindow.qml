// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtCore
import QtQuick.Controls
import Sigma

// Window component to add a new input parameter or to edit an existing one
BaseWindow {
    id: control

    property bool edit: true
    property bool allAcceptableInputs: nameField.valid &&
                                       nominalField.acceptableInput &&
                                       stdUncertaintyField.acceptableInput &&
                                       (
                                            dofStepper.acceptableInput ||
                                            dofInfinite
                                       )
    property bool noneDistribution: distribution === "none"
    property TableView tableView
    property alias name: nameField.text
    property alias unit: unitCombo.editText
    property alias nominal: nominalField.text
    property alias stdUncertainty: stdUncertaintyField.text
    property alias distribution: distributionCombo.editText
    property alias dofInfinite: dofCheckBox.checked
    property alias dof: dofStepper.value

    function open( editMode = true ) {
        // Show the window and set editMode (i.e. edit an existing parameter or
        // add a new one). A locked parameter can't be edited.
        if ( editMode && Properties.inputLocked ) {
            return
        }
        control.edit = editMode
        control.show()
    }

    function getParam() {
        // Set the input field values to the selected parameter in the
        // TableView
        param.setToSelected();
        control.name = param.getName()
        control.unit = param.getUnit()
        control.getCurrentIndexUnit()
        control.nominal = param.getNominalValue()
        control.stdUncertainty = param.getStdUncertainty()
        control.distribution = param.getDistributionAsString()
        control.getCurrentIndexDistribution()
        control.dofInfinite = param.getDOFInfinite()
        control.dof = param.getDOF()
    }

    function setParam() {
        // Set param to the current input field values. The numbers are
        // converted with the locale, like the validators accept them (e.g.
        // with a group separator).
        param.setName( control.name )
        param.setUnit( control.unit )
        param.setNominalValue(
            Number.fromLocaleString( Qt.locale(), control.nominal )
        )

        // stdUncertainty is set to zero when the 'none' distribution type is
        // chosen
        let std = control.noneDistribution ?
                0 :
                Number.fromLocaleString( Qt.locale(), control.stdUncertainty )

        param.setStdUncertainty( std )
        param.setDistribution( control.distribution )
        param.setDOFInfinite( control.dofInfinite )
        param.setDOF( control.dof )
    }

    function updateParam() {
        // Update the selected parameter in the model to the current input field
        // values
        control.setParam()
        calculation.updateInputParameter( param )
    }

    function addParam() {
        // Add a new InputParameter
        control.setParam()
        calculation.addInputParameter( param )
    }

    function getCurrentIndexUnit() {
        // Update the currentIndex of the ComboBox to the current unit
        unitCombo.currentIndex = unitCombo.indexOfValue( control.unit )
    }

    function getCurrentIndexDistribution() {
        // Update the currentIndex of the ComboBox to the current distribution
        distributionCombo.currentIndex = distributionCombo.indexOfValue(
                                             control.distribution
                                         )
    }

    function applyCalculation() {
        // Set the input fields to the result of the calculation window, with
        // full precision. Fields without a calculated value are not changed.
        const calculator = inputCalculator.calculator
        if ( calculator.hasEstimate ) {
            control.nominal = calculator.estimate
        }
        control.stdUncertainty = calculator.stdUncertainty
        if ( inputCalculator.fillsDistribution ) {
            control.distribution = calculator.distribution
            control.getCurrentIndexDistribution()
        }
        if ( calculator.hasDistribution ) {
            control.dofInfinite = calculator.dofInfinite
            if ( !calculator.dofInfinite ) {
                control.dof = calculator.dof
            }
        }
    }

    function saveAndReturn( currentColumn = 0 ) {
        // Save the parameter (when it is valid), close the popup and return
        // focus to TableView
        if ( control.allAcceptableInputs ) {
            // Adding or updating the parameter adds its unit to the units
            if ( control.edit ) {
                control.updateParam()
            }
            else {
                control.addParam()
            }
            control.close()
            control.returnFocus( currentColumn )
        }
    }

    function returnFocus( currentColumn = 0 ) {
        // Return the active focus to the TableView and set the current column
        // to the active input field when in edit mode
        if ( control.edit ) {
            let currentRow = control.tableView.currentRow
            let index = control.tableView.index( currentRow, currentColumn )
            control.tableView.selectionModel.setCurrentIndex(
                                                 index,
                                                 ItemSelectionModel.Rows
                                             )
        }
    }

    function setActiveFocus() {
        // Set activeFocus to current column of the table view when in editing
        // mode or to name field when adding a new parameter (!edit)
        let focusReason = Qt.PopupFocusReason
        if ( control.edit ) {
            switch ( control.tableView.currentColumn ) {
                case 1:
                    unitCombo.forceActiveFocus( focusReason )
                    break
                case 2:
                    nominalField.forceActiveFocus( focusReason )
                    break
                case 3:
                    // The standard uncertainty field is disabled for the
                    // distribution none (it can't get the focus): the
                    // distribution gets the focus instead
                    if ( stdUncertaintyField.enabled ) {
                        stdUncertaintyField.forceActiveFocus( focusReason )
                    }
                    else {
                        distributionCombo.forceActiveFocus( focusReason )
                    }
                    break
                case 4:
                    distributionCombo.forceActiveFocus( focusReason )
                    break
                case 5:
                    // The stepper is only visible for finite degrees of freedom
                    if ( control.dofInfinite ) {
                        dofCheckBox.forceActiveFocus( focusReason )
                    }
                    else {
                        dofStepper.forceActiveFocus( focusReason )
                    }
                    break
                default:
                    nameField.forceActiveFocus( focusReason )
            }
        }
        else {
            nameField.forceActiveFocus( focusReason )
        }
    }

    function toNumber( text ) {
        // The number of the text of an input field with the locale, or NaN
        // when it isn't a number
        try {
            return Number.fromLocaleString( Qt.locale(), text )
        }
        catch ( error ) {
            return NaN
        }
    }

    function showValidName() {
        nameField.valid = calculation.validInputName(
                                          control.name,
                                          control.edit
                                      )
    }

    width: 840
    height: container.childrenRect.height +
            titleBar.height +
            container.anchors.margins * 2
    windowTitle: ( control.edit ? "Edit" : "Add new" ) + " input parameter"
    settingsKey: "inputParamWindow"
    settingsObject: Settings {}
    onVisibleChanged: {
        // In addition to the handler of BaseWindow (frameless window and
        // position)
        if ( control.visible ) {
            control.getParam()
            // The data of the calculation is only kept while this window is
            // open: it belongs to one input parameter
            inputCalculator.reset()
            if ( !control.edit ) {
                control.name = calculation.getNewInputParameterName()
            }
            control.setActiveFocus()
            control.showValidName()
        }
    }

    // Working copy of the input parameter to be defined or edited
    InputParameter {
        id: param
    }

    // Window to calculate the values of the fields
    InputCalculatorWindow {
        id: inputCalculator
        objectName: "inputCalculator"

        unit: control.unit
        currentDistribution: control.distribution
        onApplied: { control.applyCalculation() }
    }

    Item {
        id: container

        // The width of each column, on both sides of the separator
        readonly property real columnWidth: (
                                                width -
                                                Properties.spacingM * 2 -
                                                Properties.borderWidth
                                            ) / 2

        anchors {
            left: parent.left
            right: parent.right
            top: titleBar.bottom
            bottom: parent.bottom
            margins: Properties.spacingM
        }

        focus: true
        Keys.onEscapePressed: { control.close() }

        // Left column: the name and unit of the input parameter, and the graph
        // of its distribution
        Item {
            id: leftColumn
            objectName: "leftColumn"

            anchors {
                top: parent.top
                left: parent.left
            }
            width: container.columnWidth
            height: rightColumn.height

            FormSubHeading {
                id: nameLabel

                anchors {
                    topMargin: 0
                }

                text: "Input name"
                subText: "A unique name that starts with a letter"
            }

            SymbolTextField {
                id: nameField
                objectName: "nameField"

                anchors {
                    top: nameLabel.bottom
                    topMargin: control.bottomLabelSpacing
                    left: parent.left
                }
                width: Properties.fieldWidth

                maximumLength: 50
                unacceptableInputMessage: "Enter a valid input name"

                textField.onTextEdited: { control.showValidName() }
                textField.onAccepted: { control.saveAndReturn( 0 ) }

                KeyNavigation.backtab: cancelButton
                KeyNavigation.tab: unitCombo
                KeyNavigation.up: KeyNavigation.backtab
                KeyNavigation.down: KeyNavigation.tab
            }

            FormSubHeading {
                id: unitLabel

                anchors {
                    top: nameField.bottom
                }

                text: "Unit"
                subText: "Unit of the input estimate and standard uncertainty"
            }

            SymbolComboBox {
                id: unitCombo
                objectName: "unitCombo"

                anchors {
                    top: unitLabel.bottom
                    topMargin: control.bottomLabelSpacing
                    left: parent.left
                }
                width: Properties.fieldWidth

                model: calculation.unitsModel()
                editable: true
                maximumLength: 20
                maximumHeightPopup: horizontalRule.y - y - height
                comboBox.onAccepted: { control.saveAndReturn( 1 ) }

                KeyNavigation.backtab: nameField
                KeyNavigation.tab: nominalField
            }

            FormSubHeading {
                id: graphLabel

                anchors {
                    top: unitCombo.bottom
                }

                text: "Probability density function"
                subText: "Based on the currently entered values"
            }

            // Follows the input fields while typing. The name isn't needed:
            // an invalid name doesn't hide the graph.
            DensityGraph {
                id: densityGraph
                objectName: "densityGraph"

                anchors {
                    top: graphLabel.bottom
                    topMargin: Properties.spacingM
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }

                valid: nominalField.acceptableInput &&
                       (
                           control.noneDistribution ||
                           stdUncertaintyField.acceptableInput
                       ) &&
                       ( control.dofInfinite || dofStepper.acceptableInput )
                title: control.name + " [" + control.unit + "]"
                distribution: control.distribution
                mean: control.toNumber( control.nominal )
                stdDev: control.noneDistribution ?
                            0 :
                            control.toNumber( control.stdUncertainty )
                dofInfinite: control.dofInfinite
                // The typed text, before the stepper takes it as its value
                dof: dofStepper.acceptableInput ?
                         dofStepper.valueFromText(
                             dofStepper.text,
                             dofStepper.locale
                         ) :
                         dofStepper.value
            }
        }

        // Vertical separator between the columns
        Rectangle {
            id: columnSeparator
            objectName: "columnSeparator"

            anchors {
                top: parent.top
                bottom: rightColumn.bottom
                left: leftColumn.right
                leftMargin: Properties.spacingM
            }
            width: Properties.borderWidth

            color: Properties.colorStrokeWeak
        }

        // Right column: the values of the input parameter and the button to
        // calculate them
        Item {
            id: rightColumn
            objectName: "rightColumn"

            anchors {
                top: parent.top
                left: columnSeparator.right
                leftMargin: Properties.spacingM
            }
            width: container.columnWidth
            height: childrenRect.height

            FormSubHeading {
                id: nominalLabel

                anchors {
                    topMargin: 0
                }

                text: "Input estimate [" + control.unit + "]"
                subText: "Nominal value of the input parameter"
            }

            SigmaTextField {
                id: nominalField
                objectName: "nominalField"

                anchors {
                    top: nominalLabel.bottom
                    topMargin: control.bottomLabelSpacing
                    left: parent.left
                }
                width: Properties.fieldWidth

                validator: DoubleValidator {
                    notation: DoubleValidator.ScientificNotation
                }

                onAccepted: { control.saveAndReturn( 2 ) }

                KeyNavigation.backtab: unitCombo
                KeyNavigation.tab: stdUncertaintyField
                KeyNavigation.up: KeyNavigation.backtab
                KeyNavigation.down: KeyNavigation.tab
            }

            FormSubHeading {
                id: stdUncertaintyLabel
                objectName: "stdUncertaintyLabel"

                anchors {
                    top: nominalField.bottom
                }

                text: "Standard uncertainty [" + control.unit + "]"
                subText:
                    "Estimated standard deviation of the input parameter (≥" +
                    Number( doubleValidator.bottom ).toLocaleString(
                        Qt.locale(),
                        'f',
                        0
                    ) +
                    ")"
            }

            SigmaTextField {
                id: stdUncertaintyField
                objectName: "stdUncertaintyField"

                anchors {
                    top: stdUncertaintyLabel.bottom
                    topMargin: control.bottomLabelSpacing
                    left: parent.left
                }
                width: Properties.fieldWidth

                // Disable the field and its validator when the probability
                // distribution is none. The standard uncertainty is not used in
                // this situation and set to 0 for clarity.
                enabled: !control.noneDistribution
                validator: enabled ? doubleValidator : null

                onAccepted: { control.saveAndReturn( 3 ) }

                KeyNavigation.backtab: nominalField
                KeyNavigation.tab: distributionCombo
                KeyNavigation.up: KeyNavigation.backtab
                KeyNavigation.down: KeyNavigation.tab

                DoubleValidator {
                    id: doubleValidator
                    bottom: param.minStdUncertainty
                    notation: DoubleValidator.ScientificNotation
                }

                SigmaToolTip {
                    objectName: "stdUncertaintyToolTip"
                    visible: stdUncertaintyField.hovered &&
                             !stdUncertaintyField.enabled
                    text: Properties.tipNoDistribution
                }
            }

            FormSubHeading {
                id: distributionLabel

                anchors {
                    top: stdUncertaintyField.bottom
                }

                text: "Probability distribution type"
                subText: "The shape of the probability density function"
            }

            ComboBoxListModel {
                id: distributionCombo
                objectName: "distributionCombo"

                anchors {
                    top: distributionLabel.bottom
                    topMargin: control.bottomLabelSpacing
                    left: parent.left
                }
                width: Properties.fieldWidth

                model: calculation.distributionsModel()
                editable: false
                onAccepted: { control.saveAndReturn( 4 ) }

                KeyNavigation.backtab: stdUncertaintyField
                KeyNavigation.tab: dofCheckBox
            }

            FormSubHeading {
                id: dofLabel
                objectName: "dofLabel"

                anchors {
                    top: distributionCombo.bottom
                }

                text: "Degrees of freedom"
                subText: "Infinite or a specified value (" +
                         dofStepper.from +
                         " to " +
                         Number( dofStepper.to ).toLocaleString(
                             Qt.locale(),
                             'e',
                             0
                         ) +
                         ")"
            }

            SigmaCheckBox {
                id: dofCheckBox
                objectName: "dofCheckBox"

                anchors {
                    top: dofLabel.bottom
                    topMargin: control.bottomLabelSpacing
                    left: parent.left
                }

                text: "Infinite"

                KeyNavigation.backtab: distributionCombo
                KeyNavigation.tab: dofStepper
            }

            Stepper {
                id: dofStepper
                objectName: "dofStepper"

                anchors {
                    top: dofCheckBox.top
                    left: dofCheckBox.right
                    leftMargin: Properties.spacingL
                }
                // Wide enough for the largest value: 1,000,000
                inputFieldWidth: 80

                visible: !control.dofInfinite

                from: param.minDOF
                to: param.maxDOF

                validator: DoubleValidator {
                    bottom: dofStepper.from
                    top: dofStepper.to
                    decimals: 0
                    notation: DoubleValidator.ScientificNotation
                }

                // The validator accepts scientific notation (e.g. "1e3"), the
                // default valueFromText() only integers. Text that isn't a
                // number keeps the current value.
                valueFromText: function( text, locale ) {
                    try {
                        return Math.round(
                            Number.fromLocaleString( locale, text )
                        )
                    }
                    catch ( error ) {
                        return dofStepper.value
                    }
                }
                onAccepted: { control.saveAndReturn( 5 ) }

                KeyNavigation.backtab: dofCheckBox
                KeyNavigation.tab: calculateButton
            }

            SecondaryButton {
                id: calculateButton
                objectName: "calculateButton"

                anchors {
                    top: dofCheckBox.bottom
                    topMargin: control.topLabelSpacing
                    left: parent.left
                }

                text: "Calculate properties…"
                toolTipText: Properties.tipCalculateInputValues

                onClicked: {
                    // Set the active focus to this button to make sure a
                    // pending input field is evaluated.
                    calculateButton.forceActiveFocus()
                    inputCalculator.show()
                }

                KeyNavigation.backtab: dofStepper
                KeyNavigation.tab: saveButton
                KeyNavigation.up: KeyNavigation.backtab
                KeyNavigation.down: KeyNavigation.tab
            }
        }

        FormSubHeading {
            id: horizontalRule
            anchors {
                top: rightColumn.bottom
                topMargin: control.topLabelSpacing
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

            text: "Save input parameter"

            onClicked: {
                // Set the active focus to this button to make sure a pending
                // input field is evaluated.
                saveButton.forceActiveFocus()
                control.saveAndReturn()
            }

            KeyNavigation.backtab: calculateButton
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

            onClicked: { control.close() }

            KeyNavigation.backtab: saveButton
            KeyNavigation.tab: nameField
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }
    }
}
