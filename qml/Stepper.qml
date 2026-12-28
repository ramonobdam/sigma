// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Universal
import Sigma

// Stepper component with custom styling
SpinBox {
    id: control

    // Two digits fit in the default width
    property int inputFieldWidth: 34
    property string unacceptableInputMessage:
        Properties.unacceptableInputValueText
    property bool showUnacceptableInputMessage: true   
    property string backgroundColor: Properties.colorElevated
    property alias acceptableInput: textField.acceptableInput
    property alias text: textField.text

    // Return or Enter is pressed and the text is acceptable, like the signal of
    // a TextField. The value is updated before it's emitted.
    signal accepted()

    function valueText() {
        // The text of the current value
        return control.textFromValue( control.value, control.locale )
    }

    function step( up ) {
        // Step like the indicators: increase() and decrease() don't emit
        // valueModified() (only the SpinBox itself does for user interaction)
        const previous = control.value
        if ( up ) {
            control.increase()
        }
        else {
            control.decrease()
        }
        if ( control.value !== previous ) {
            control.valueModified()
        }
    }

    function commitText() {
        // Set the value to the typed text, like the SpinBox does itself when
        // the key is released. It's set with one step: assigning the value
        // would remove a binding to it, e.g. to the stored setting.
        const typed = control.valueFromText( textField.text, control.locale )
        if ( typed !== control.value ) {
            const previousStepSize = control.stepSize
            control.stepSize = Math.abs( typed - control.value )
            control.step( typed > control.value )
            control.stepSize = previousStepSize
        }
    }

    function resetText() {
        // Show the current value again: discards text that was typed but not
        // committed. The text only follows the value when the value changes.
        textField.text = Qt.binding( control.valueText )
    }

    editable: true
    stepSize: 1
    leftPadding: down.indicator.width -
                 ( acceptableInput ? Properties.borderWidth : 0 )
    rightPadding: up.indicator.width -
                  ( acceptableInput ? Properties.borderWidth : 0 )
    topPadding: 0
    bottomPadding: 0
    focus: true

    Connections {
        // Text that was typed but not committed is discarded when the window
        // is hidden (e.g. by Escape or Cancel). Otherwise it's kept, or
        // committed (on Windows) while the window is hidden, and shown when
        // the window is shown again. Save commits it before the window is
        // hidden.
        target: control.Window.window

        function onVisibleChanged() {
            if ( !control.Window.window.visible ) {
                control.resetText()
            }
        }
    }

    contentItem: SigmaTextField {
        id: textField

        implicitWidth: control.inputFieldWidth
        text: control.valueText()
        radius: 0
        dropShadow: false
        // Centered text that is longer than the field is cut off on both sides
        horizontalAlignment: contentWidth > width - leftPadding - rightPadding ?
                                 Qt.AlignLeft :
                                 Qt.AlignHCenter
        verticalAlignment: Qt.AlignVCenter
        readOnly: !control.editable
        validator: control.validator
        showUnacceptableInputMessage: false
        KeyNavigation.backtab: control.KeyNavigation.backtab
        KeyNavigation.tab: control.KeyNavigation.tab
        KeyNavigation.left: KeyNavigation.backtab
        KeyNavigation.right: KeyNavigation.tab
        Keys.onDownPressed: control.step( false )
        Keys.onUpPressed: control.step( true )
        onAccepted: {
            if ( control.editable ) {
                control.commitText()
            }
            control.accepted()
        }
    }

    up.indicator: RoundedRectangle {
        x: parent.width - width
        width: Properties.textFieldHeight
        height: Properties.textFieldHeight
        cornerSide: RoundedRectangle.Direction.Right
        radius: bg.radius
        border.width: bg.border.width
        border.color:
            control.enabled ?
                (
                    control.up.pressed ?
                            Properties.colorDown :
                            (
                                control.up.hovered ?
                                    Properties.colorHover :
                                    Properties.colorBrand
                            )
                ) :
                Properties.colorStrokeWeak

        color:
            control.enabled ?
                (
                    control.up.pressed ?
                        Properties.colorTextDown :
                        (
                            control.up.hovered ?
                                Properties.colorTextHover :
                                control.backgroundColor
                        )
                ) :
                control.backgroundColor

        ColorBehavior on color {}
        ColorBehavior on border.color {}

        Text {
            anchors.fill: parent
            text: Properties.plusIcon
            font.family: Fonts.fontAwesome.font.family
            font.pixelSize: Properties.fontSizeStepperIcon
            color: enabled ? parent.border.color : Properties.colorStrokeWeak
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    down.indicator: RoundedRectangle {
        width: Properties.textFieldHeight
        height: Properties.textFieldHeight
        cornerSide: RoundedRectangle.Direction.Left
        radius: bg.radius
        border.width: bg.border.width
        border.color:
            control.enabled ?
                (
                    control.down.pressed ?
                        Properties.colorDown :
                            (
                                control.down.hovered ? Properties.colorHover :
                                                       Properties.colorBrand
                            )
                ) :
                Properties.colorStrokeWeak

        color:
            control.enabled ?
                (
                    control.down.pressed ?
                        Properties.colorTextDown :
                        (
                            control.down.hovered ? Properties.colorTextHover :
                                                   control.backgroundColor
                        )
                ) :
                control.backgroundColor

        ColorBehavior on color {}
        ColorBehavior on border.color {}

        Text {
            anchors.fill: parent
            text: Properties.minusIcon
            font.family: Fonts.fontAwesome.font.family
            font.pixelSize: Properties.fontSizeStepperIcon
            color: enabled ? parent.border.color : Properties.colorStrokeWeak
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    background: Rectangle {
        id: bg
        implicitWidth: Properties.textFieldHeight * 2 + control.inputFieldWidth
        border.width: Properties.borderWidth
        border.color: control.enabled ? Properties.colorBrand :
                                        Properties.colorStrokeWeak
        color: control.backgroundColor
        radius: Properties.radiusS

        // Apply dropshadow on stepper background when using lightTheme.
        layer.enabled: control.enabled && Properties.lightTheme
        layer.effect: ButtonElevationEffect {}
    }

    Item {
        // Unacceptable input message
        objectName: "stepperMessage"
        anchors {
            top: control.top
            topMargin: ( control.height - icon.height ) / 2
            left: control.right
            leftMargin: Properties.spacingM
        }

        width: childrenRect.width
        visible: control.showUnacceptableInputMessage &&
                 !control.acceptableInput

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
            border.color: Properties.colorError500

            Text {
                anchors.fill: parent

                text: Properties.invalidIcon
                font.family: Fonts.fontAwesome.font.family
                font.pixelSize: Properties.fontSizeUnacceptableInputIcon
                color: icon.border.color
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        SigmaText {
            id: errorText

            anchors {
                top: icon.top
                left: icon.right
                leftMargin: Properties.spacingXS
            }

            text: control.unacceptableInputMessage
            color: icon.border.color
        }
    }
}
