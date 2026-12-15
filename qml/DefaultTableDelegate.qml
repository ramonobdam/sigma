// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// Table delegate with optional icon on the left and color scale on the right.
// The icon shows whether the object is valid (useValid), and a lock symbol when
// it's locked by a Monte Carlo simulation (useValid or useLocked), or a clock
// symbol when its own simulation is queued. With only useLocked, the space of
// the icon is empty when the object isn't locked.
TableDelegate {
    id: control

    property bool useScale: false
    property bool useValid: false
    property bool useLocked: false
    readonly property bool useIcon: useValid || useLocked
    readonly property bool showLock: useIcon && locked
    readonly property bool showIcon: useValid || showLock
    readonly property string lockedIcon: queued ? Properties.clockIcon :
                                                  Properties.lockIcon
    property string icon: showLock ? lockedIcon :
                                     (
                                         decoration ? Properties.validIcon :
                                                      Properties.invalidIcon
                                     )
    property string validColor: showLock ?
                                    Properties.colorWarning500 :
                                    (
                                        decoration ?
                                            Properties.colorSuccess500 :
                                            Properties.colorError500
                                    )
    required property int decoration

    Rectangle {
        id: validRectangle
        objectName: "validRectangle"

        anchors {
            left: parent.left
            top: parent.top
            bottom: line.top
        }
        width: control.useIcon ? Properties.validIconWidth : 0
        visible: control.showIcon
        color: control.validColor

        Text {
            anchors.fill: parent

            text: control.icon
            font.family: Fonts.fontAwesome.font.family
            font.pixelSize: Properties.fontSizeValidIcon
            color: control.backgroundColor
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignHCenter
        }
    }

    Rectangle {
        id: separatorLeft
        objectName: "separatorLeft"

        anchors {
            left: validRectangle.right
            top: parent.top
            bottom: line.top
        }
        width: control.useIcon ? Properties.borderWidth : 0

        visible: control.showIcon
        color: control.backgroundColor
        antialiasing: true
    }

    Rectangle {
        id: textBox
        objectName: "textBox"

        anchors {
            left: separatorLeft.right
            right: separatorRight.left
            top: parent.top
            bottom: line.top
            margins: Properties.spacingXXS
        }

        color: Properties.colorTransparent
        radius: Properties.radiusS
        border.width: control.hasFocus ? Properties.borderWidth : 0
        border.color: control.backgroundColor

        SigmaText {
            objectName: "displayText"
            anchors.fill: parent

            text: control.display
            color: control.currentRow ? control.backgroundColor :
                                        Properties.colorTextWeak
            textFormat: Text.PlainText
            elide: Text.ElideRight
            padding: Properties.spacingS - textBox.anchors.margins
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignLeft
        }
    }

    Rectangle {
        id: separatorRight
        objectName: "separatorRight"

        anchors {
            left: scaleRectangle.left
            top: parent.top
            bottom: line.top
        }
        width: control.useScale ? Properties.borderWidth : 0

        visible: control.useScale
        color: control.backgroundColor
        antialiasing: true
    }

    Rectangle {
        id: scaleRectangle
        objectName: "scaleRectangle"

        anchors {
            right: parent.right
            top: parent.top
            bottom: line.top
        }
        width: control.useScale ? Properties.colorScaleWidth : 0

        visible: control.useScale
        color: (
                    control.useScale &&
                    control.display != "-" &&
                    control.decoration >= 0 &&
                    control.decoration < Properties.colorScale.length
               ) ?
                    Properties.colorScale[ control.decoration ] :
                    Properties.colorTransparent
    }

    Rectangle {
        id: line

        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        height: Properties.borderWidth

        color: Properties.colorStrokeWeak
        antialiasing: true
    }
}
