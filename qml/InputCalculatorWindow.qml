// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtCore
import QtQuick.Layouts
import Sigma

// Window to calculate the values of an input parameter from readings, a
// half-width, limits or an expanded uncertainty. Each method has its own tab,
// the calculated values are shown below the tabs. Apply closes the window and
// emits applied(): the values are available in 'calculator'. The entered data
// is kept when the window is opened again, until reset() is called. An empty
// field isn't marked as invalid before its text has been removed or Apply is
// used (errorWhenEmpty).
BaseWindow {
    id: control

    // The unit and the distribution of the input parameter
    property string unit: ""
    property string currentDistribution: ""
    // An uncertainty needs a distribution: none is replaced by the default
    // distribution when the calculation doesn't give one
    readonly property bool fillsDistribution:
        calculator.hasDistribution || control.currentDistribution === "none"
    readonly property alias calculator: calculator

    signal applied()

    // Tab with the first and the last field of its page (for the keyboard
    // navigation between the tab bar, the page and the buttons), the fields
    // that start empty and the function that calculates the result
    component CalculatorTab: SigmaTabButton {
        required property Item firstField
        required property Item lastField
        required property list<Item> emptyFields
        required property var calculate
    }

    // Field for a number
    component NumberField: SigmaTextField {
        // The message for a number that isn't valid together with the other
        // fields or for the calculation ('valid' is false)
        property string invalidMessage: ""

        // The number has changed. Also emitted when only acceptableInput has
        // changed: it can be updated after the text.
        signal numberChanged()

        function hasNumber() {
            return acceptableInput && text.length > 0
        }

        function number() {
            // Converted with the locale, like the validator accepts it (e.g.
            // with a group separator)
            return Number.fromLocaleString( Qt.locale(), text )
        }

        width: Properties.fieldWidth
        errorWhenEmpty: false
        unacceptableInputMessage:
            acceptableInput ? invalidMessage :
                              Properties.unacceptableInputValueText

        onTextChanged: {
            errorWhenEmpty = errorWhenEmpty || text.length > 0
            numberChanged()
        }
        onAcceptableInputChanged: { numberChanged() }

        KeyNavigation.up: KeyNavigation.backtab
        KeyNavigation.down: KeyNavigation.tab
    }

    // A calculated value with its label
    component PreviewRow: Item {
        id: row

        property alias label: rowLabel.text
        property alias value: rowValue.text
        property alias labelWidth: rowLabel.width
        readonly property alias fullLabelWidth: rowLabel.implicitWidth
        readonly property bool truncated: rowLabel.truncated ||
                                          rowValue.truncated

        width: parent.width
        height: rowLabel.height

        SigmaText {
            id: rowLabel

            elide: Text.ElideRight
        }

        SigmaText {
            id: rowValue

            anchors {
                left: rowLabel.right
                right: parent.right
            }

            color: Properties.colorTextStrong
            elide: Text.ElideRight
        }
    }

    function labelWithUnit( text ) {
        return text + " [" + control.unit + "]"
    }

    function calculate() {
        // Calculate the result from the fields of the current tab
        tabBar.currentItem?.calculate()
    }

    function calculateReadings() {
        calculator.calculateFromReadings( readingsArea.text )
    }

    function calculateHalfWidth() {
        if ( halfWidthField.hasNumber() ) {
            calculator.calculateFromHalfWidth(
                halfWidthField.number(),
                halfWidthCombo.currentText
            )
        }
        else {
            calculator.clear()
        }
    }

    function calculateLimits() {
        const complete = lowerLimitField.hasNumber() &&
                         upperLimitField.hasNumber()
        upperLimitField.valid = !complete || upperLimitField.number() >=
                                             lowerLimitField.number()
        if ( complete && upperLimitField.valid ) {
            calculator.calculateFromLimits(
                lowerLimitField.number(),
                upperLimitField.number(),
                limitsCombo.currentText
            )
        }
        else {
            calculator.clear()
        }
    }

    function calculateExpanded() {
        const factorField = coverageFactorButton.checked ?
                              coverageFactorField :
                              confidenceField
        coverageFactorField.valid = !coverageFactorField.hasNumber() ||
                                    coverageFactorField.number() > 0
        if (
            !expandedField.hasNumber() ||
            !factorField.hasNumber() ||
            !factorField.valid
        ) {
            calculator.clear()
        }
        else if ( coverageFactorButton.checked ) {
            calculator.calculateFromExpandedUncertainty(
                expandedField.number(),
                coverageFactorField.number()
            )
        }
        else {
            calculator.calculateFromConfidence(
                expandedField.number(),
                confidenceField.fraction()
            )
        }
    }

    function reset() {
        // Empty the fields and set the choices to their defaults. The current
        // tab is kept.
        readingsArea.text = ""
        halfWidthField.text = ""
        halfWidthCombo.currentIndex = 0
        lowerLimitField.text = ""
        upperLimitField.text = ""
        limitsCombo.currentIndex = 0
        expandedField.text = ""
        coverageFactorButton.checked = true
        coverageFactorField.text = "2"
        confidenceField.text = "95"
        for ( const field of [ readingsArea, halfWidthField, lowerLimitField,
                               upperLimitField, expandedField ] ) {
            field.errorWhenEmpty = false
        }
        control.calculate()
    }

    function apply() {
        // Close the window and emit applied() when there is a result.
        // Otherwise, mark the empty fields of the current tab as invalid.
        if ( calculator.valid ) {
            control.close()
            control.applied()
        }
        else {
            for ( const field of tabBar.currentItem.emptyFields ) {
                field.errorWhenEmpty = true
            }
        }
    }

    width: 460
    height: container.childrenRect.height +
            titleBar.height +
            container.anchors.margins * 2
    windowTitle: "Calculate input parameter properties"
    settingsKey: "inputCalculatorWindow"
    settingsObject: Settings {}

    Component.onCompleted: { control.reset() }

    onVisibleChanged: {
        // In addition to the handler of BaseWindow (frameless window and
        // position)
        if ( control.visible ) {
            tabBar.currentItem.firstField.forceActiveFocus(
                Qt.PopupFocusReason
            )
        }
    }

    InputCalculator {
        id: calculator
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

        SigmaTabBar {
            id: tabBar
            objectName: "tabBar"

            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
            }

            onCurrentItemChanged: { control.calculate() }

            KeyNavigation.backtab: cancelButton
            KeyNavigation.tab: currentItem?.firstField ?? null

            CalculatorTab {
                id: readingsTab
                objectName: "readingsTab"

                text: "Readings"
                firstField: readingsArea
                lastField: readingsArea
                emptyFields: [ readingsArea ]
                calculate: control.calculateReadings
            }

            CalculatorTab {
                objectName: "halfWidthTab"

                text: "Half-width"
                firstField: halfWidthField
                lastField: halfWidthCombo
                emptyFields: [ halfWidthField ]
                calculate: control.calculateHalfWidth
            }

            CalculatorTab {
                objectName: "limitsTab"

                text: "Limits"
                firstField: lowerLimitField
                lastField: limitsCombo
                emptyFields: [ lowerLimitField, upperLimitField ]
                calculate: control.calculateLimits
            }

            CalculatorTab {
                objectName: "expandedTab"

                text: "Expanded uncertainty"
                firstField: expandedField
                lastField: confidenceField
                emptyFields: [ expandedField ]
                calculate: control.calculateExpanded
            }
        }

        // The pages of the tabs, in the same order. The height is the height
        // of the highest page, so the window has the same size for all tabs.
        StackLayout {
            id: pages

            anchors {
                left: parent.left
                right: parent.right
                top: tabBar.bottom
                topMargin: Properties.spacingM
            }

            currentIndex: tabBar.currentIndex

            // Readings: the text area uses the available height. The space for
            // its message is always kept free, so the text area doesn't change
            // while typing.
            Item {
                FormSubHeading {
                    id: readingsLabel

                    anchors {
                        top: parent.top
                        topMargin: 0
                    }

                    text: control.labelWithUnit( "Readings" )
                    subText: "Independent and separated by spaces, " +
                             "semicolons or new lines"
                }

                SigmaTextArea {
                    id: readingsArea
                    objectName: "readingsArea"

                    anchors {
                        top: readingsLabel.bottom
                        topMargin: control.bottomLabelSpacing
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                        bottomMargin: messageHeight
                    }

                    property bool errorWhenEmpty: false

                    valid: calculator.error.length === 0 ||
                           ( !errorWhenEmpty && text.length === 0 )
                    unacceptableInputMessage: calculator.error
                    onTextChanged: {
                        errorWhenEmpty = errorWhenEmpty || text.length > 0
                        control.calculate()
                    }

                    KeyNavigation.backtab: tabBar
                    KeyNavigation.tab: applyButton
                }
            }

            // Half-width
            Item {
                implicitHeight: childrenRect.height

                FormSubHeading {
                    id: halfWidthLabel

                    anchors {
                        top: parent.top
                        topMargin: 0
                    }

                    text: control.labelWithUnit( "Half-width" )
                    subText: "Half of the width of the distribution (≥0)"
                }

                NumberField {
                    id: halfWidthField
                    objectName: "halfWidthField"

                    anchors {
                        top: halfWidthLabel.bottom
                        topMargin: control.bottomLabelSpacing
                        left: parent.left
                    }

                    validator: DoubleValidator {
                        bottom: 0
                        notation: DoubleValidator.ScientificNotation
                    }
                    onNumberChanged: { control.calculate() }
                    onAccepted: { control.apply() }

                    KeyNavigation.backtab: tabBar
                    KeyNavigation.tab: halfWidthCombo
                }

                FormSubHeading {
                    id: halfWidthComboLabel

                    anchors {
                        top: halfWidthField.bottom
                    }

                    text: "Probability distribution type"
                    subText: "The shape of the probability density function"
                }

                ComboBoxListModel {
                    id: halfWidthCombo
                    objectName: "halfWidthCombo"

                    anchors {
                        top: halfWidthComboLabel.bottom
                        topMargin: control.bottomLabelSpacing
                        left: parent.left
                    }
                    width: Properties.fieldWidth

                    model: calculator.limitDistributionsModel
                    editable: false

                    onCurrentTextChanged: { control.calculate() }
                    onAccepted: { control.apply() }

                    KeyNavigation.backtab: halfWidthField
                    KeyNavigation.tab: applyButton
                }
            }

            // Limits
            Item {
                implicitHeight: childrenRect.height

                FormSubHeading {
                    id: lowerLimitLabel

                    anchors {
                        top: parent.top
                        topMargin: 0
                    }

                    text: control.labelWithUnit( "Lower limit" )
                    subText: "The lowest value of the distribution"
                }

                NumberField {
                    id: lowerLimitField
                    objectName: "lowerLimitField"

                    anchors {
                        top: lowerLimitLabel.bottom
                        topMargin: control.bottomLabelSpacing
                        left: parent.left
                    }

                    validator: DoubleValidator {
                        notation: DoubleValidator.ScientificNotation
                    }
                    onNumberChanged: { control.calculate() }
                    onAccepted: { control.apply() }

                    KeyNavigation.backtab: tabBar
                    KeyNavigation.tab: upperLimitField
                }

                FormSubHeading {
                    id: upperLimitLabel

                    anchors {
                        top: lowerLimitField.bottom
                    }

                    text: control.labelWithUnit( "Upper limit" )
                    subText: "The highest value of the distribution"
                }

                NumberField {
                    id: upperLimitField
                    objectName: "upperLimitField"

                    anchors {
                        top: upperLimitLabel.bottom
                        topMargin: control.bottomLabelSpacing
                        left: parent.left
                    }

                    validator: DoubleValidator {
                        notation: DoubleValidator.ScientificNotation
                    }
                    onNumberChanged: { control.calculate() }
                    onAccepted: { control.apply() }

                    invalidMessage: "Must not be below the lower limit"

                    KeyNavigation.backtab: lowerLimitField
                    KeyNavigation.tab: limitsCombo
                }

                FormSubHeading {
                    id: limitsComboLabel

                    anchors {
                        top: upperLimitField.bottom
                    }

                    text: "Probability distribution type"
                    subText: "The shape of the probability density function"
                }

                ComboBoxListModel {
                    id: limitsCombo
                    objectName: "limitsCombo"

                    anchors {
                        top: limitsComboLabel.bottom
                        topMargin: control.bottomLabelSpacing
                        left: parent.left
                    }
                    width: Properties.fieldWidth

                    model: calculator.limitDistributionsModel
                    editable: false

                    onCurrentTextChanged: { control.calculate() }
                    onAccepted: { control.apply() }

                    KeyNavigation.backtab: upperLimitField
                    KeyNavigation.tab: applyButton
                }
            }

            // Expanded uncertainty
            Item {
                implicitHeight: childrenRect.height

                FormSubHeading {
                    id: expandedLabel

                    anchors {
                        top: parent.top
                        topMargin: 0
                    }

                    text: control.labelWithUnit( "Expanded uncertainty" )
                    subText: "For example from a calibration certificate (≥0)"
                }

                NumberField {
                    id: expandedField
                    objectName: "expandedField"

                    anchors {
                        top: expandedLabel.bottom
                        topMargin: control.bottomLabelSpacing
                        left: parent.left
                    }

                    validator: DoubleValidator {
                        bottom: 0
                        notation: DoubleValidator.ScientificNotation
                    }
                    onNumberChanged: { control.calculate() }
                    onAccepted: { control.apply() }

                    KeyNavigation.backtab: tabBar
                    KeyNavigation.tab: coverageFactorButton
                }

                FormSubHeading {
                    id: factorLabel

                    anchors {
                        top: expandedField.bottom
                    }

                    text: "Coverage"
                    subText: "Use the coverage factor when it's known"
                }

                SigmaRadioButton {
                    id: coverageFactorButton
                    objectName: "coverageFactorButton"

                    anchors {
                        top: factorLabel.bottom
                        topMargin: control.bottomLabelSpacing
                        left: parent.left
                    }

                    text: "Coverage factor"
                    checked: true
                    onCheckedChanged: { control.calculate() }

                    KeyNavigation.backtab: expandedField
                    KeyNavigation.tab: coverageFactorField
                }

                NumberField {
                    id: coverageFactorField
                    objectName: "coverageFactorField"

                    anchors {
                        top: coverageFactorButton.top
                        // Aligned with the other field
                        left: confidenceField.left
                    }
                    width: 70

                    enabled: coverageFactorButton.checked
                    showUnacceptableInputMessage: enabled
                    validator: DoubleValidator {
                        bottom: 0
                        notation: DoubleValidator.ScientificNotation
                    }
                    onNumberChanged: { control.calculate() }
                    onAccepted: { control.apply() }

                    invalidMessage: "Must be above 0"

                    KeyNavigation.backtab: coverageFactorButton
                    KeyNavigation.tab: confidenceButton
                }

                SigmaRadioButton {
                    id: confidenceButton
                    objectName: "confidenceButton"

                    anchors {
                        top: coverageFactorButton.bottom
                        topMargin: control.interLabelSpacing
                        left: parent.left
                    }

                    text: "Level of confidence [%]"

                    KeyNavigation.backtab: coverageFactorField
                    KeyNavigation.tab: confidenceField
                }

                NumberField {
                    id: confidenceField
                    objectName: "confidenceField"

                    property int decimals: 1

                    function fraction() {
                        // Converted via an integer number of the smallest step
                        // of the field (0.1%), so e.g. 99.9 gives 0.999 exactly
                        // (99.9 / 100 is just above it)
                        const scale = Math.pow( 10, decimals )
                        return Math.round( number() * scale ) / ( 100 * scale )
                    }

                    anchors {
                        top: confidenceButton.top
                        left: confidenceButton.right
                        leftMargin: Properties.spacingM
                    }
                    width: 70

                    enabled: confidenceButton.checked
                    showUnacceptableInputMessage: enabled
                    validator: DoubleValidator {
                        notation: DoubleValidator.StandardNotation
                        decimals: confidenceField.decimals
                        bottom: 0
                        top: calculator.maxConfidence * 100
                    }
                    onNumberChanged: { control.calculate() }
                    onAccepted: { control.apply() }

                    KeyNavigation.backtab: confidenceButton
                    KeyNavigation.tab: applyButton
                }

                SigmaText {
                    anchors {
                        top: confidenceButton.bottom
                        topMargin: control.interLabelSpacing
                        left: parent.left
                        right: parent.right
                    }

                    text: "The level of confidence assumes a normal " +
                          "distribution."
                    wrapMode: Text.Wrap
                }
            }
        }

        FormSubHeading {
            id: previewLabel

            anchors {
                top: pages.bottom
            }

            text: "Values to fill in"
        }

        // The calculated values, with the display precision. The height is
        // fixed (4 values and a warning), so the window has the same size for
        // all results.
        Item {
            id: preview

            anchors {
                top: previewLabel.bottom
                topMargin: control.interLabelSpacing
                left: parent.left
                right: parent.right
            }
            height: 5 * previewMessage.lineHeight + 3 * previewColumn.spacing +
                    control.interFieldSpacing

            Column {
                id: previewColumn

                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                spacing: Properties.spacingXS

                // Half of the width, or more for a long unit. The maximum keeps
                // enough space for the values.
                readonly property real labelWidth: Math.min(
                    Math.max(
                        width / 2,
                        estimateRow.fullLabelWidth + Properties.spacingS,
                        stdUncertaintyRow.fullLabelWidth + Properties.spacingS
                    ),
                    width * 0.7
                )

                PreviewRow {
                    id: estimateRow
                    objectName: "estimateRow"

                    labelWidth: previewColumn.labelWidth
                    visible: calculator.valid && calculator.hasEstimate
                    label: control.labelWithUnit( "Input estimate" )
                    value: calculator.estimateString
                }

                PreviewRow {
                    id: stdUncertaintyRow
                    objectName: "stdUncertaintyRow"

                    labelWidth: previewColumn.labelWidth
                    visible: calculator.valid
                    label: control.labelWithUnit( "Standard uncertainty" )
                    value: calculator.stdUncertaintyString
                }

                PreviewRow {
                    objectName: "distributionRow"

                    labelWidth: previewColumn.labelWidth
                    visible: calculator.valid && control.fillsDistribution
                    label: "Probability distribution type"
                    value: calculator.distribution
                }

                PreviewRow {
                    objectName: "dofRow"

                    labelWidth: previewColumn.labelWidth
                    visible: calculator.valid && calculator.hasDistribution
                    label: "Degrees of freedom"
                    value: calculator.dofString
                }
            }

            // A warning below the values, or an error that isn't caused by a
            // single field, e.g. a result that is too large (the error of the
            // readings is shown below the text area)
            IconMessage {
                id: previewMessage
                objectName: "previewMessage"

                anchors {
                    top: previewColumn.bottom
                    topMargin: warning ? control.interFieldSpacing : 0
                    left: parent.left
                    right: parent.right
                }

                warning: calculator.valid
                text: calculator.fewReadings ?
                          "Too few readings for a reliable Monte Carlo " +
                          "simulation" :
                          (
                              readingsTab.checked ? "" : calculator.error
                          )
            }
        }

        FormSubHeading {
            id: horizontalRule

            anchors {
                top: preview.bottom
                topMargin: control.interFieldSpacing
            }
        }

        PrimaryButton {
            id: applyButton
            objectName: "applyButton"

            anchors {
                top: horizontalRule.bottom
                topMargin: control.interFieldSpacing
                left: parent.left
            }

            text: "Apply"
            onClicked: { control.apply() }

            KeyNavigation.backtab: tabBar.currentItem?.lastField ?? null
            KeyNavigation.tab: cancelButton
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }

        SecondaryButton {
            id: cancelButton
            objectName: "cancelCalculationButton"

            anchors {
                top: applyButton.top
                left: applyButton.right
                leftMargin: Properties.spacingButtons
            }

            text: Properties.buttonTextCancel
            onClicked: { control.close() }

            KeyNavigation.backtab: applyButton
            KeyNavigation.tab: tabBar
            KeyNavigation.up: KeyNavigation.backtab
            KeyNavigation.down: KeyNavigation.tab
        }
    }
}
