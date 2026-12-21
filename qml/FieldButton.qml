// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Controls.Material.impl
import Sigma

// Button component used in combination with an input field. It shows the
// button icon, or a cross when it's checked.
Button {
    id: button

    // The icons have their own text: with one text, its icon and font would
    // change one after the other, and Qt would search the fonts of the system
    // for the cross
    component IconText: Text {
        anchors.fill: parent

        color: button.iconColor
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    property string backgroundColor: Properties.colorElevated
    property string buttonIcon: Properties.symbolIcon
    property color iconColor: bg.border.color
    property var control

    height: Properties.buttonHeight
    width: height
    padding: 0
    topInset: 0
    bottomInset: 0
    hoverEnabled: true
    checkable: true
    text: button.buttonIcon
    font.family: Fonts.interSemiBold.font.family
    font.pixelSize: Properties.fontSizeFieldButtonIcon
    font.bold: true

    Behavior on iconColor {
        ColorAnimation {
            duration: Properties.animationDuration
            easing.type: Easing.InOutQuad
        }
    }

    contentItem: Item {
        anchors.fill: parent

        IconText {
            visible: !button.checked
            text: button.text
            font: button.font
        }

        IconText {
            visible: button.checked
            text: Properties.crossIcon
            font.family: Fonts.fontAwesome.font.family
            font.pixelSize: Properties.fontSizeComboBoxIcon
            font.bold: true
        }
    }

    background: RoundedRectangle {
        id: bg
        anchors.fill: parent
        height: Properties.textFieldHeight
        cornerSide: RoundedRectangle.Direction.Left
        radius: Properties.radiusS
        border.width: Properties.borderWidth
        border.color:
            button.enabled ? ( button.pressed ?
                                  Properties.colorDown :
                                  (
                                      button.hovered ? Properties.colorHover :
                                                       Properties.colorBrand
                                  )
                              ) :
                              Properties.colorStrokeWeak

        color:
            button.enabled ? ( button.pressed ?
                                  Properties.colorTextDown :
                                  (
                                      button.hovered ?
                                          Properties.colorTextHover :
                                          button.backgroundColor
                                  )
                             ) :
                             button.backgroundColor

        // Apply dropshadow on background when using lightTheme.
        layer.enabled: button.enabled && Properties.lightTheme
        layer.effect: ButtonElevationEffect {}

        Behavior on color {
            ColorAnimation {
                duration: Properties.animationDuration
                easing.type: Easing.InOutQuad
            }
        }
    }
}
