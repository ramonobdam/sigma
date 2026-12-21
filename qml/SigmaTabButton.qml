// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import Sigma

// Tab of a SigmaTabBar; the border of the current tab shows that the tab bar
// has the focus (not after a click).
TabButton {
    id: control

    readonly property var tabBar: TabBar.tabBar
    readonly property int index: TabBar.index
    readonly property bool last: index === ( tabBar?.count ?? 0 ) - 1
    readonly property bool highlighted: tabBar?.highlighted( index ) ?? false
    readonly property bool hasFocus: checked && ( tabBar?.showFocus ?? false )
    property string backgroundColor: Properties.colorElevated

    width: tabBar?.tabWidths[ index ] ?? implicitWidth
    implicitWidth: Math.ceil( label.implicitWidth )
    implicitHeight: Properties.rowHeight
    padding: 0
    // The background covers the separator on the left of the next tab
    rightInset: last ? 0 : -Properties.borderWidth
    // The next tab doesn't cover the right edge of the current tab or of a
    // hovered tab. Not from 0: the ListView of the tab bar changes 0 to 1.
    z: checked ? 3 : ( hovered ? 2 : 1 )
    hoverEnabled: true
    // The tab bar gets the focus instead of the tab
    focusPolicy: Qt.NoFocus
    onImplicitWidthChanged: { tabBar?.updateTabWidths() }
    onPressed: { tabBar.takeFocus( Qt.MouseFocusReason ) }
    onHoveredChanged: {
        if ( hovered ) {
            tabBar.hoveredIndex = index
        }
        else if ( tabBar.hoveredIndex === index ) {
            tabBar.hoveredIndex = -1
        }
    }

    contentItem: SigmaText {
        id: label

        text: control.text
        color: control.checked ? control.backgroundColor :
                                 Properties.colorTextStrong
        leftPadding: Properties.spacingS
        rightPadding: Properties.spacingS
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter

        Behavior on color {
            ColorAnimation {
                duration: Properties.animationDuration
                easing.type: Easing.InOutQuad
            }
        }
    }

    background: Rectangle {
        objectName: "tabBackground"

        color: control.checked ? Properties.colorBrand :
                                 (
                                     control.hovered ?
                                         Properties.colorTextHover :
                                         control.backgroundColor
                                 )

        Behavior on color {
            ColorAnimation {
                duration: Properties.animationDuration
                easing.type: Easing.InOutQuad
            }
        }

        Rectangle {
            objectName: "tabFocusBorder"

            anchors {
                fill: parent
                margins: Properties.spacingXXS
            }

            visible: control.hasFocus
            color: Properties.colorTransparent
            radius: Properties.radiusS
            border.width: Properties.borderWidth
            border.color: control.backgroundColor
        }

        // The separators: on the left, and on the right of the last tab. Not
        // next to a tab with a background.
        Rectangle {
            objectName: "tabSeparatorLeft"

            anchors {
                left: parent.left
                verticalCenter: parent.verticalCenter
            }
            width: Properties.borderWidth
            height: Properties.separatorHeight

            visible: !control.highlighted &&
                     !( control.tabBar?.highlighted( control.index - 1 ) ??
                        false )
            color: Properties.colorStrokeWeak
            antialiasing: true
        }

        Rectangle {
            objectName: "tabSeparatorRight"

            anchors {
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            width: Properties.borderWidth
            height: Properties.separatorHeight

            visible: control.last && !control.highlighted
            color: Properties.colorStrokeWeak
            antialiasing: true
        }
    }
}
