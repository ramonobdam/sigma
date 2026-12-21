// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl
import QtQuick.Controls.Material
import QtQuick.Controls.Material.impl
import QtQuick.Effects
import Sigma

ComboBox {
    id: control

    property bool dropShadow: true
    property bool valid: true
    property bool showUnacceptableInputMessage: true
    property bool useFieldButton: false
    property string backgroundColor: Properties.colorElevated
    // The edit text while the text field has the focus
    property string focusEditText: ""
    property string unacceptableInputMessage:
        Properties.unacceptableInputValueText
    property int maximumLength: 20
    property int indicatorWidth: height
    property int maximumHeightPopup: 200
    property int animationDuration: Properties.animationDuration
    property alias selectedText: textField.selectedText
    property alias cursorPosition: textField.cursorPosition

    function insert( position, text ) {
        textField.insert( position, text )
    }

    function keepFocusEditText() {
        // On focus out, ComboBox selects the first item that matches the edit
        // text case-insensitively (e.g. 'nm' for 'Nm') and replaces the text
        // with it, just before the text field loses the focus. Keep the text
        // of the field, with the item that matches it exactly (if any).
        const text = control.focusEditText
        if ( control.editText !== text &&
             control.editText.toLowerCase() === text.toLowerCase() ) {
            control.currentIndex = control.find( text, Qt.MatchExactly )
            control.editText = text
        }
    }

    height: Properties.textFieldHeight
    leftPadding: Properties.spacingS
    rightPadding: Properties.spacingS
    topPadding: Properties.spacingXS
    bottomPadding: Properties.spacingXS
    focus: true
    selectTextByMouse: editable
    textRole: "display"
    valueRole: "display"

    // Typing and choosing an item (in the popup or with the keyboard) while
    // the text field has the focus
    onEditTextChanged: {
        if ( textField.activeFocus ) {
            control.focusEditText = control.editText
        }
    }

    // Set active focus to this control when it is opened
    onDownChanged: {
        if ( control.down && !control.activeFocus ) {
            control.forceActiveFocus()
        }
    }

    // A return press on an active and closed combobox acts as accepted()
    Keys.onReturnPressed: {
        if ( !control.down ) {
            control.accepted()
        }
    }

    // Left/right keys only open/close the combobox when it is not editable
    Keys.onRightPressed: {
        if ( !control.editable ) {
            popup.open()
        }
    }
    Keys.onLeftPressed: {
        if (!control.editable ) {
            popup.close()
        }
    }
    Keys.priority: control.editable ? Keys.AfterItem : Keys.BeforeItem

    delegate: ItemDelegate {
        required property var model
        required property int index
        property bool current: control.currentIndex === index

        width: ListView.view.width
        height: control.height
        padding: 0
        leftPadding: control.leftPadding
        rightPadding: leftPadding
        highlighted: control.highlightedIndex === index

        contentItem: SigmaText {
            width: parent.width
            text: model[ control.textRole ]
            color: current ? Properties.colorRaised : Properties.colorTextStrong
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }

        background: Rectangle {
            anchors.fill: parent
            color: current ? Properties.colorBrand :
                             (
                                 highlighted ? Properties.colorTextHover :
                                               control.backgroundColor
                              )

            Behavior on color {
                ColorAnimation {
                    duration: control.animationDuration
                    easing.type: Easing.InOutQuad
                }
            }
        }
    }

    indicator: Item {
        anchors {
            right: parent.right
            top: parent.top
            bottom: parent.bottom
        }
        width: control.indicatorWidth

        Text {
            id: icon

            anchors.fill: parent

            text: ( control.down && control.editable ) ?
                      Properties.crossIcon :
                      Properties.chevronDownIcon
            font.family: Fonts.fontAwesome.font.family
            font.pixelSize: Properties.fontSizeComboBoxIcon

            // When the ComboBox is not editable, the complete control is a
            // button.
            property bool indicatorHovered:
                control.editable ? hoverHandler.hovered : control.hovered

            color: enabled ? (
                                 indicatorHovered ? Properties.colorHover :
                                                    Properties.colorBrand
                             ) :
                             Properties.colorStrokeWeak

            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter

            Behavior on color {
                ColorAnimation {
                    duration: control.animationDuration
                    easing.type: Easing.InOutQuad
                }
            }
        }

        HoverHandler {
            id: hoverHandler
        }
    }

    contentItem: SigmaTextField {
        id: textField

        anchors {
            fill: parent
            leftMargin: control.leftPadding
            rightMargin: indicator.width
            topMargin: control.topPadding
            bottomMargin: control.bottomPadding
        }
        leftPadding: 0
        rightPadding: 0
        topPadding: 0
        bottomPadding: 0

        focus: control.editable
        text: control.editable ? control.editText : control.displayText
        verticalAlignment: Qt.AlignVCenter
        maximumLength: control.maximumLength
        readOnly: !control.editable
        validator: control.validator
        autoScroll: control.editable
        showUnacceptableInputMessage: false
        showContextMenu: control.editable

        border.width: 0
        dropShadow: false
        animateBackground: false
        backgroundItem.color: bg.color

        // When the ComboBox is not editable, open the popup when the TextField
        // is clicked.
        MouseArea {
            anchors.fill: parent
            enabled: !control.editable
            onClicked: { popup.open() }
            cursorShape: control.editable ? Qt.IBeamCursor : Qt.ArrowCursor
        }

        onActiveFocusChanged: {
            if ( textField.activeFocus ) {
                control.focusEditText = control.editText
            }
            else {
                control.keepFocusEditText()
            }
        }

        Keys.onReturnPressed: { control.accepted() }
        KeyNavigation.backtab: control.KeyNavigation.backtab
        KeyNavigation.tab: control.KeyNavigation.tab
    }

    background: RoundedRectangle {
        // Extra background that is used to 'visually connect' to the popup.
        id: bgFill

        anchors.fill: parent
        radius: bg.radius
        color: backgroundColor

        // Create 'visual connection' to the popup by removing the radius at the
        // bottom of the background and adding borders at the left and right
        // side (see the rectangles below).
        cornerSide: ( control.down && control.editable ) ? RoundedRectangle.Up :
                                                           RoundedRectangle.All

        // Apply dropshadow on background when using lightTheme.
        layer.enabled: control.dropShadow &&
                       control.enabled &&
                       Properties.lightTheme
        layer.effect: ButtonElevationEffect {}

        Rectangle {
            anchors {
                left: parent.left
                top: parent.top
                topMargin: bgFill.radius
                bottom: parent.bottom
            }
            width: popupBg.border.width

            visible: control.down && control.editable
            color: popupBg.border.color
        }

        Rectangle {
            anchors {
                right: parent.right
                top: parent.top
                topMargin: bgFill.radius
                bottom: parent.bottom
            }
            width: popupBg.border.width

            visible: control.down && control.editable
            color: popupBg.border.color
        }

        RoundedRectangle {
            // Actual control background
            id: bg

            anchors.fill: parent

            radius: Properties.radiusS
            color: (
                       control.activeFocus ||
                       ( control.hovered && control.enabled )
                   ) ? Properties.colorTextHover :  control.backgroundColor

            border.width:
                ( !control.editable && control.down ) ? 0 :
                                                        Properties.borderWidth
            border.color:
                control.enabled ?
                    (
                        ( !control.acceptableInput || !control.valid ) ?
                            Properties.colorError500 :
                            (
                                control.activeFocus ?
                                    Properties.colorBrand :
                                    Properties.colorStrokeStrong
                            )
                    ) :
                    Properties.colorStrokeWeak

            Behavior on color {
                ColorAnimation {
                    duration: control.animationDuration
                    easing.type: Easing.InOutQuad
                }
            }

            // Left side is square when a FieldButton is used and the left border is
            // hidden when the input is valid/acceptable.
            cornerSide: control.useFieldButton ?
                            RoundedRectangle.Direction.Right :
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
                visible: control.useFieldButton &&
                         control.valid &&
                         control.acceptableInput
            }
        }
    }

    popup: Popup {
        id: popup

        property alias radius: popupBg.radius
        property alias border: popupBg.border

        y: control.editable ? control.height : 0
        width: control.width
        height: Math.min(
                    contentItem.implicitHeight + padding + topPadding,
                    control.maximumHeightPopup
                )

        padding: popupBg.border.width
        topPadding: control.editable ? Properties.borderWidth :
                                       popupBg.border.width

        // Default transitions are disabled
        enter: Transition {
            // Override grow_fade_in
            NumberAnimation { property: "scale"; duration: 0 }
            NumberAnimation { property: "opacity"; duration: 0 }
        }
        exit: Transition {
            // Override shrink_fade_out
            NumberAnimation { property: "scale"; duration: 0 }
            NumberAnimation { property: "opacity"; duration: 0 }
        }

        contentItem: ListView {
            id: listView
            clip: true
            implicitHeight: contentHeight
            model: control.delegateModel
            currentIndex: control.highlightedIndex
            boundsMovement: Flickable.StopAtBounds
            ScrollIndicator.vertical: SigmaScrollIndicator {}

            // Clip the rounded corners of the background by using a MultiEffect
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: mask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }

            RoundedRectangle {
                id: mask
                width: listView.width
                height: listView.height
                cornerSide: popupBg.cornerSide
                radius: popupBg.radius - popupBg.border.width
                visible: false
                layer.enabled: true
                layer.smooth: true
            }
        }

        background: RoundedRectangle {
            id: popupBg

            cornerSide: control.editable ? RoundedRectangle.Down :
                                           RoundedRectangle.All
            radius: Properties.radiusS
            color: Properties.colorElevated
            border.width: Properties.lightTheme ? 0 : Properties.borderWidth
            border.color: Properties.colorStrokeWeak
            layer.enabled: control.dropShadow &&
                           control.enabled &&
                           Properties.lightTheme
            layer.effect: ButtonElevationEffect {}

            // 'Hide' top border when editable
            Rectangle {
                anchors {
                    left: parent.left
                    leftMargin: parent.border.width
                    right: parent.right
                    rightMargin: parent.border.width
                    top: parent.top
                }
                height: parent.border.width

                visible: control.editable

                color: parent.color
            }
        }
    }

    Item {
        // Unacceptable input message
        anchors {
            top: control.top
            topMargin: ( control.height - icon2.height ) / 2
            left: control.right
            leftMargin: Properties.spacingM
        }
        visible: control.showUnacceptableInputMessage &&
                 ( !control.acceptableInput || !control.valid )

        Rectangle {
            id: icon2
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
                color: icon2.border.color
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }
        }

        SigmaText {
            id: errorText
            anchors {
                top: icon2.top
                left: icon2.right
                leftMargin: Properties.spacingXS
            }
            text: control.unacceptableInputMessage
            color: icon2.border.color
        }
    }
}
