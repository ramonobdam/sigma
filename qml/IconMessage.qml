// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// A warning or an error with its icon, hidden when the text is empty. Long
// texts are wrapped.
Item {
    id: control

    property bool warning: false
    property alias text: messageText.text
    readonly property alias lineCount: messageText.lineCount
    readonly property alias icon: messageIcon.text
    readonly property int lineHeight: Math.ceil( fontMetrics.height )
    readonly property color color: warning ? Properties.colorWarning500 :
                                             Properties.colorError500

    height: messageText.height
    visible: text.length > 0

    FontMetrics {
        id: fontMetrics

        font: messageText.font
    }

    Rectangle {
        id: messageCircle

        anchors {
            top: parent.top
            left: parent.left
        }
        height: control.lineHeight
        width: height
        radius: height / 2

        color: Properties.colorTransparent
        border.width: Properties.borderWidth
        border.color: control.color

        Text {
            id: messageIcon

            anchors.fill: parent

            text: control.warning ? Properties.warningIcon :
                                    Properties.invalidIcon
            font.family: Fonts.fontAwesome.font.family
            font.pixelSize: Properties.fontSizeUnacceptableInputIcon
            color: control.color
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    SigmaText {
        id: messageText

        anchors {
            top: parent.top
            left: messageCircle.right
            leftMargin: Properties.spacingXS
            right: parent.right
        }

        color: control.color
        wrapMode: Text.Wrap
    }
}
