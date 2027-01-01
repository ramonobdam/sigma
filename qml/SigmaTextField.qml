// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import Sigma

// Styled TextField component
TextField {
    id: control

    property int radius: Properties.radiusS
    property bool dropShadow: true
    property string backgroundColor: Properties.colorElevated
    property bool valid: true
    property bool showUnacceptableInputMessage: true
    // Is an empty field marked as invalid when its text isn't acceptable?
    property bool errorWhenEmpty: true
    readonly property bool showError: ( !acceptableInput || !valid ) &&
                                      ( errorWhenEmpty || text.length > 0 )
    property bool useFieldButton: false
    // Fade the background color. Not when it follows an animated color.
    property bool animateBackground: true
    property bool textSelected: selectedText.length > 0
    property bool showContextMenu: true
    property string unacceptableInputMessage:
        Properties.unacceptableInputValueText
    property alias border: bg.border
    property alias backgroundItem: bg

    height: Properties.textFieldHeight
    leftPadding: Properties.spacingS
    rightPadding: Properties.spacingS
    topPadding: Properties.spacingXS
    bottomPadding: Properties.spacingXS

    font.family: Fonts.inter.font.family
    font.pixelSize: Properties.fontSizeBody
    focus: true
    color: enabled ? Properties.colorTextStrong : Properties.colorStrokeWeak
    selectionColor: Properties.colorBrand
    selectByMouse: !readOnly
    autoScroll: false
    selectedTextColor: backgroundColor
    placeholderTextColor: enabled ? Properties.colorStrokeStrong :
                                    Properties.colorStrokeWeak

    onActiveFocusChanged: {
        // Only scroll to the cursor with the focus. Without the focus, the
        // start of a text that is longer than the field is shown. Changing
        // autoScroll doesn't redraw the text, ensureVisible() does.
        if ( activeFocus ) {
            autoScroll = true
            ensureVisible( cursorPosition )
        }
        else {
            ensureVisible( 0 )
            autoScroll = false
        }
    }

    ContextMenu.onRequested: position => {
        if ( showContextMenu ) {
            const menu = contextMenu.createObject( control )
            menu.popup( position )
        }
    }

    background: RoundedRectangle {
        id: bg

        anchors.fill: parent

        color: ( control.activeFocus || control.hovered && control.enabled ) ?
                   Properties.colorTextHover :
                   backgroundColor
        border.color:
            control.enabled ?
                ( control.showError ?
                        Properties.colorError500 :
                        (
                            control.activeFocus ?
                                Properties.colorBrand :
                                Properties.colorStrokeStrong
                        )
                ) :
                Properties.colorStrokeWeak
        border.width: Properties.borderWidth
        radius: control.radius

        // Apply dropshadow on background when using lightTheme.
        layer.enabled: control.dropShadow &&
                       control.enabled &&
                       Properties.lightTheme
        layer.effect: ButtonElevationEffect {}

        ColorBehavior on color { enabled: control.animateBackground }

        // Left side is square when a FieldButton is used and the left border is
        // hidden when the input is valid/acceptable.
        cornerSide: control.useFieldButton ? RoundedRectangle.Direction.Right :
                                             RoundedRectangle.Direction.All
        Rectangle {
            anchors {
                left: parent.left
                top: parent.top
                topMargin: bg.border.width
                bottom: parent.bottom
                bottomMargin: bg.border.width
            }
            width: Properties.borderWidth

            color: bg.color
            visible: control.useFieldButton && !control.showError
        }
    }

    cursorDelegate: TextCursor {
        field: control
    }

    HoverHandler {
        enabled: control.readOnly
        cursorShape: Qt.ArrowCursor
    }

    Item {
        // Unacceptable input message
        objectName: "unacceptableInputMessage"
        anchors {
            top: control.top
            topMargin: ( control.height - icon.height ) / 2
            left: control.right
            leftMargin: Properties.spacingM
        }

        width: childrenRect.width
        visible: control.showUnacceptableInputMessage && control.showError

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

    Component {
        id: contextMenu

        TextContextMenu {
            field: control
        }
    }
}
