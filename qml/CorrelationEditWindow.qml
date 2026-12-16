// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtCore
import QtQuick.Controls
import Sigma

// Window component to add a new correlation or to edit an existing one
BaseWindow {
    id: control

    property bool edit: true
    property bool allAcceptableInputs: paramACombo.valid &&
                                       paramBCombo.valid &&
                                       coefField.acceptableInput &&
                                       valid
    property bool valid
    // Consistency with the other correlations is a warning only: correlations
    // are entered one by one, so a temporarily inconsistent set is allowed
    property bool consistent: true
    property string unacceptableInputMessage
    property TableView tableView
    property alias paramA: paramACombo.editText
    property alias paramB: paramBCombo.editText
    property alias coef: coefField.text

    function open( editMode = true ) {
        // A locked correlation can't be edited
        if ( editMode && Properties.correlationLocked ) {
            return
        }
        control.edit = editMode
        control.show()
    }

    function getCorrelation() {
        // Set the input field values to the selected correlation
        correlation.setToSelected()
        control.getCurrentIndexParamA( correlation.getInputParameterNameA() )
        control.getCurrentIndexParamB( correlation.getInputParameterNameB() )
        control.coef = correlation.getCorrelation()
    }

    function setCorrelation() {
        // Set correlation to the current input field values. The coefficient
        // is converted with the locale, like the validator accepts it (e.g.
        // with a group separator). It's only converted when it's acceptable
        // (also called when a parameter is chosen), otherwise the previous
        // value is kept.
        correlation.setInputParameterAByName( control.paramA )
        correlation.setInputParameterBByName( control.paramB )
        if ( coefField.acceptableInput ) {
            correlation.setCorrelation(
                Number.fromLocaleString( Qt.locale(), control.coef )
            )
        }
    }

    function updateCorrelation() {
        // Update the selected correlation in the model to the current input
        // field values
        control.setCorrelation()
        calculation.updateCorrelation( correlation )
    }

    function addCorrelation() {
        // Add a new Correlation
        control.setCorrelation()
        calculation.addCorrelation( correlation )
    }

    function saveAndReturn( currentColumn = 0 ) {
        // Save the correlataion (when it is valid), close the popup and return
        // focus to TableView
        if ( control.allAcceptableInputs ) {
            if ( control.edit ) {
                control.updateCorrelation()
            }
            else {
                control.addCorrelation()
            }
            control.close()
            control.returnFocus( currentColumn )
        }
    }

    function returnFocus( currentColumn = 0 ) {
        // Return the active focus to the TableView and set the current column
        // to the active input field when in edit mode
        if ( control.edit && control.tableView ) {
            let currentRow = control.tableView.currentRow
            let index = control.tableView.index( currentRow, currentColumn )
            control.tableView.selectionModel.setCurrentIndex(
                                                 index,
                                                 ItemSelectionModel.Rows
                                             )
        }
    }

    function setActiveFocus() {
        // Set activeFocus to current column of the TableView when in editing
        // mode or to parameter A field when adding a new correlation (!edit)
        let focusReason = Qt.PopupFocusReason
        if ( control.edit && control.tableView ) {
            switch( control.tableView.currentColumn ) {
                case 1:
                    paramBCombo.forceActiveFocus( focusReason )
                    break
                case 2:
                    coefField.forceActiveFocus( focusReason )
                    break
                default:
                    paramACombo.forceActiveFocus( focusReason )
            }
        }
        else {
            paramACombo.forceActiveFocus( focusReason )
        }
    }

    function showValid() {
        // Check the validity of the proposed correlation
        control.consistent = true

        // The parameters can't be constants
        paramACombo.valid = !calculation.inputParameterIsConstant(
                                             control.paramA
                                         )
        paramBCombo.valid = !calculation.inputParameterIsConstant(
                                             control.paramB
                                         )

        // Both parameters need to be chosen (a ComboBox is empty when its
        // input parameter is removed while the window is open)
        if ( control.paramA.length === 0 || control.paramB.length === 0 ) {
            control.valid = false
            control.unacceptableInputMessage =
                    Properties.errorInputParamMissing
            return
        }

        // Both parameters need to be different
        if ( control.paramA == control.paramB ) {
            control.valid = false
            control.unacceptableInputMessage =
                    Properties.errorIdenticalInputParam
            return
        }

        // The correlation must be unique or equal to the correlation being
        // being edited
        if ( !correlation.isUnique( control.edit ) ) {
            control.valid = false
            control.unacceptableInputMessage =
                    Properties.errorCorrelationNotUnique
            return
        }

        // The correlation can't affect a running or queued simulation
        if ( correlation.getLocked() ) {
            control.valid = false
            control.unacceptableInputMessage =
                    Properties.errorCorrelationLocked
            return
        }

        control.valid = true
        control.unacceptableInputMessage = ""

        // Warn when the correlation doesn't form a valid (positive
        // semi-definite) correlation matrix together with the other
        // correlations (unspecified correlations are 0). The correlation can
        // still be saved, e.g. when the remaining correlations are entered
        // next.
        if ( coefField.acceptableInput &&
             !correlation.isConsistent( control.edit ) ) {
            control.consistent = false
            control.unacceptableInputMessage =
                    Properties.warningCorrelationInconsistent
        }
    }

    function inputParametersChanged() {
        // Check the correlation again when the input parameters change while
        // the window is open: a simulation that finishes unlocks its input
        // parameters. Also a safeguard: undo/redo, which could remove the
        // chosen input parameter, isn't available while the window is open.
        if ( control.visible ) {
            control.setCorrelation()
            control.showValid()
        }
    }

    function getCurrentIndexParamA( value ) {
        // Update the currentIndex of the ComboBox based on value
        let index = paramACombo.indexOfValue( value )
        index = index < 0 ? 0 : index   // select first element when not found
        paramACombo.currentIndex = index
    }

    function getCurrentIndexParamB( value ) {
        // Update the currentIndex of the ComboBox based on value
        let index = paramBCombo.indexOfValue( value )
        index = index < 0 ? 1 : index   // select second element when not found
        paramBCombo.currentIndex = index
    }

    width: 440
    height: container.childrenRect.height +
            titleBar.height +
            container.anchors.margins * 2
    windowTitle: ( control.edit ? "Edit" : "Add new" ) + " correlation"
    settingsKey: "correlationEditWindow"
    settingsObject: Settings {}
    onVisibleChanged: {
        // In addition to the handler of BaseWindow (frameless window and
        // position)
        if ( control.visible ) {
            control.getCorrelation()
            // The fields can differ from the selected correlation (none
            // selected: the first two input parameters)
            control.setCorrelation()
            control.setActiveFocus()
            control.showValid()
        }
    }

    // Working copy of the correlation to be defined or edited
    Correlation {
        id: correlation
    }

    // Check the correlation again when the input parameters change, after the
    // ComboBoxes are updated (Qt.callLater())
    Connections {
        target: calculation.inputItemModel()

        function onRowsInserted() {
            Qt.callLater( control.inputParametersChanged )
        }

        function onRowsRemoved() {
            Qt.callLater( control.inputParametersChanged )
        }

        function onDataChanged() {
            Qt.callLater( control.inputParametersChanged )
        }

        function onModelReset() {
            Qt.callLater( control.inputParametersChanged )
        }
    }

    Item {
        id: container

        anchors {
            left: parent.left
            right: parent.right
            top: titleBar.bottom
            bottom: parent.bottom
            margins: Properties.spacingM
        }

        focus: true
        Keys.onEscapePressed: { control.close() }

        FormSubHeading {
            id: paramALabel

            anchors {
                topMargin: 0
            }

            text: "Input parameter A"
            subText: "Select the first input parameter"
        }

        ComboBoxListModel {
            id: paramACombo
            objectName: "paramACombo"

            anchors {
                top: paramALabel.bottom
                topMargin: control.bottomLabelSpacing
                left: parent.left
            }
            width: Properties.fieldWidth

            model: calculation.inputItemModel()
            enabled: count > 0
            maximumHeightPopup: horizontalRule.y - y
            onAccepted: { saveAndReturn( 0 ) }
            onActivated: { setCorrelation(); showValid() }
            unacceptableInputMessage: Properties.errorConstantParamCor

            KeyNavigation.backtab: cancelButton
            KeyNavigation.tab: paramBCombo
        }


        FormSubHeading {
            id: paramBLabel

            anchors {
                top: paramACombo.bottom
            }

            text: "Input parameter B"
            subText: "Select the second input parameter"
        }

        ComboBoxListModel {
            id: paramBCombo
            objectName: "paramBCombo"

            anchors {
                top: paramBLabel.bottom
                topMargin: control.bottomLabelSpacing
                left: parent.left
            }
            width: Properties.fieldWidth

            model: calculation.inputItemModel()
            enabled: count > 0
            maximumHeightPopup: horizontalRule.y - y
            onAccepted: { saveAndReturn( 1 ) }
            onActivated: { setCorrelation(); showValid() }
            unacceptableInputMessage: Properties.errorConstantParamCor

            KeyNavigation.backtab: paramACombo
            KeyNavigation.tab: coefField
        }

        FormSubHeading {
            id: coefLabel

            anchors {
                top: paramBCombo.bottom
            }

            text: "Correlation [-]"
            subText: "Correlation coefficient (" +
                     coefField.bottomString +
                     " to " +
                     coefField.topString +
                     ")"
        }

        SigmaTextField {
            id: coefField
            objectName: "coefField"

            property real bottomValue: correlation.minCorrelation
            property real topValue: correlation.maxCorrelation
            property string bottomString:
                Number( bottomValue ).toLocaleString( Qt.locale(), "f", 0 )
            property string topString:
                Number( topValue ).toLocaleString( Qt.locale(), "f", 0 )

            anchors {
                top: coefLabel.bottom
                topMargin: control.bottomLabelSpacing
                left: parent.left
            }
            width: Properties.fieldWidth

            validator: DoubleValidator {
                notation: DoubleValidator.ScientificNotation
                bottom: coefField.bottomValue
                top: coefField.topValue
            }
            onAccepted: { saveAndReturn( 2 ) }
            onTextChanged: {
                // Check the consistency with the other correlations for the
                // new value
                if ( acceptableInput ) {
                    control.setCorrelation()
                    control.showValid()
                }
            }

            KeyNavigation.backtab: paramBCombo
            KeyNavigation.tab: saveButton
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }

        Item {
            id: unAcceptableCorrelation
            objectName: "unAcceptableCorrelation"

            anchors {
                top: coefField.bottom
                topMargin: control.interFieldSpacing
                left: parent.left
            }
            height: icon.height
            visible: !control.valid || warning

            // A valid but inconsistent correlation is shown as a warning
            property bool warning: control.valid && !control.consistent
            property color messageColor: warning ? Properties.colorWarning500 :
                                                   Properties.colorError500

            Rectangle {
                id: icon

                anchors {
                    top: parent.top
                    left: parent.left
                }

                height: errorText.height
                width: height
                radius: height / 2
                color: Properties.colorTransparent
                border.width: Properties.borderWidth
                border.color: unAcceptableCorrelation.messageColor

                Text {
                    anchors.fill: parent

                    text: unAcceptableCorrelation.warning ?
                              Properties.warningIcon :
                              Properties.invalidIcon
                    font.family: Fonts.fontAwesome.font.family
                    font.pixelSize: Properties.fontSizeUnacceptableInputIcon
                    color: unAcceptableCorrelation.messageColor
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Text {
                id: errorText

                anchors {
                    top: icon.top
                    left: icon.right
                    leftMargin: Properties.spacingXS
                }

                text: control.unacceptableInputMessage
                color: unAcceptableCorrelation.messageColor
            }
        }


        FormSubHeading {
            id: horizontalRule

            anchors {
                top: unAcceptableCorrelation.bottom
                topMargin: control.interFieldSpacing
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

            text: "Save correlation"
            onClicked: {
                // Set the active focus to this button to make sure a pending
                // input field is evaluated
                saveButton.forceActiveFocus()
                control.saveAndReturn()
            }

            KeyNavigation.backtab: coefField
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
            KeyNavigation.tab: paramACombo
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }
    }
}
