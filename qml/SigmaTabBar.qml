// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Controls
import Sigma

// Tab bar component with custom styling, for tabs of type SigmaTabButton. The
// tabs have the width of their text, and share the rest of the width. A
// click on a tab gives the tab bar the focus, so a field on the previous page
// commits its text before it's hidden. The left and right arrow keys change
// the current tab, and Ctrl+Tab and Ctrl+Shift+Tab do so from anywhere in the
// window.
TabBar {
    id: control

    // The focus is shown, unless the tab bar got it by a click
    readonly property bool showFocus: activeFocus &&
                                      focusReason !== Qt.MouseFocusReason

    // The tab below the mouse (-1: none), set by the tabs
    property int hoveredIndex: -1
    // The width of each tab, and the total width of their texts
    property list<int> tabWidths: []
    property int textWidth: 0
    // The shortcuts of a tab bar in a hidden window are disabled. Otherwise the
    // same shortcut exists more than once, and none of them is activated (on
    // Windows). Not Window.active: it can be true for a hidden window.
    readonly property bool shortcutsEnabled:
        control.Window.visibility !== Window.Hidden

    function highlighted( index ) {
        // Does the tab have a background that hides its separators?
        return index >= 0 && ( index === control.currentIndex ||
                               index === control.hoveredIndex )
    }

    function updateTabWidths() {
        // The widths in whole pixels. Not a binding: that would be a binding
        // loop, as the tabs are part of the layout of the tab bar.
        let widths = []
        let textWidth = 0
        for ( let i = 0; i < control.count; ++i ) {
            widths.push( control.itemAt( i ).implicitWidth )
            textWidth += widths[ i ]
        }
        const rest = Math.max( Math.floor( control.width ) - textWidth, 0 )
        control.tabWidths = widths.map(
            ( width, i ) => width + Math.floor( rest / widths.length ) +
                            ( i < rest % widths.length ? 1 : 0 )
        )
        control.textWidth = textWidth
    }

    function takeFocus( reason ) {
        // The reason is also set when the tab bar already has the focus
        control.forceActiveFocus( reason )
        control.focusReason = reason
    }

    function step( offset ) {
        // Go to the next (1) or previous (-1) tab, from the last tab to the
        // first and the other way around. The focus is set first: a field on
        // the current page commits its text before it's hidden.
        control.takeFocus( Qt.ShortcutFocusReason )
        control.setCurrentIndex(
            ( control.currentIndex + offset + control.count ) % control.count
        )
    }

    implicitWidth: textWidth
    implicitHeight: Properties.rowHeight + Properties.borderWidth
    padding: 0
    bottomPadding: Properties.borderWidth
    spacing: 0
    focusPolicy: Qt.TabFocus

    onWidthChanged: { control.updateTabWidths() }
    onCountChanged: { control.updateTabWidths() }

    KeyNavigation.up: KeyNavigation.backtab
    KeyNavigation.down: KeyNavigation.tab
    Keys.onLeftPressed: { control.step( -1 ) }
    Keys.onRightPressed: { control.step( 1 ) }

    // The Ctrl key is called Meta on macOS (Ctrl is the Command key)
    Shortcut {
        sequence: Properties.macOS ? "Meta+Tab" : "Ctrl+Tab"
        enabled: control.shortcutsEnabled
        onActivated: { control.step( 1 ) }
    }

    Shortcut {
        sequence: Properties.macOS ? "Meta+Shift+Tab" : "Ctrl+Shift+Tab"
        enabled: control.shortcutsEnabled
        onActivated: { control.step( -1 ) }
    }

    contentItem: ListView {
        model: control.contentModel
        currentIndex: control.currentIndex
        orientation: ListView.Horizontal
        interactive: false
        keyNavigationEnabled: false
    }

    background: Item {
        Rectangle {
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
}
