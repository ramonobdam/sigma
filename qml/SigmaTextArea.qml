// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import Sigma

// Styled TextArea component: a text input with several lines in the style of
// SigmaTextField. Long lines are wrapped and a scroll bar is shown when the
// text doesn't fit. Enter starts a new line, Tab moves the focus to the next
// item (KeyNavigation.tab).
FocusScope {
    id: control

    property bool valid: true
    property alias text: textArea.text
    property alias textArea: textArea

    activeFocusOnTab: true

    HoverHandler {
        id: hoverHandler
    }

    RoundedRectangle {
        id: bg
        objectName: "textAreaBackground"

        anchors.fill: parent

        color: ( control.activeFocus ||
                 hoverHandler.hovered && control.enabled ) ?
                   Properties.colorTextHover :
                   Properties.colorElevated
        border.color:
            control.enabled ?
                ( !control.valid ?
                        Properties.colorError500 :
                        (
                            control.activeFocus ?
                                Properties.colorBrand :
                                Properties.colorStrokeStrong
                        )
                ) :
                Properties.colorStrokeWeak
        border.width: Properties.borderWidth
        radius: Properties.radiusS
        cornerSide: RoundedRectangle.Direction.All

        // Apply dropshadow on background when using lightTheme.
        layer.enabled: control.enabled && Properties.lightTheme
        layer.effect: ButtonElevationEffect {}
    }

    Flickable {
        id: flickable
        objectName: "textAreaFlickable"

        anchors {
            // The text doesn't scroll over the border
            fill: parent
            margins: bg.border.width
        }
        clip: true
        boundsMovement: Flickable.StopAtBounds

        ScrollBar.vertical: SigmaScrollBar {
            id: scrollBar
            objectName: "textAreaScrollBar"

            parent: control
            anchors {
                top: parent.top
                right: parent.right
                bottom: parent.bottom
                margins: Properties.spacingXS
            }
        }

        TextArea.flickable: TextArea {
            id: textArea

            leftPadding: Properties.spacingS
            // The space of the scroll bar is always kept free: the lines don't
            // change when it's shown
            rightPadding: scrollBar.indicatorWidth + 2 * Properties.spacingXS
            topPadding: Properties.spacingXS
            bottomPadding: Properties.spacingXS

            font.family: Fonts.inter.font.family
            font.pixelSize: Properties.fontSizeBody
            focus: true
            color: enabled ? Properties.colorTextStrong :
                             Properties.colorStrokeWeak
            selectionColor: Properties.colorBrand
            selectedTextColor: Properties.colorElevated
            selectByMouse: true
            // Otherwise the selection is lost when the context menu is opened
            // again
            persistentSelection: true
            textFormat: TextEdit.PlainText
            wrapMode: TextEdit.Wrap
            background: null

            cursorDelegate: TextCursor {
                field: textArea
            }

            // Before the text area would insert a tab
            KeyNavigation.priority: KeyNavigation.BeforeItem
            KeyNavigation.tab: control.KeyNavigation.tab
            KeyNavigation.backtab: control.KeyNavigation.backtab

            ContextMenu.onRequested: position => {
                const menu = contextMenu.createObject( textArea )
                menu.popup( position )
            }
        }
    }

    Component {
        id: contextMenu

        TextContextMenu {
            field: textArea
        }
    }
}
