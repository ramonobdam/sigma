// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of SigmaTabBar and SigmaTabButton. The internal items are
// found by their objectName. The tests aim for masking MC/DC coverage of the
// decisions of the tabs: the comment of a test names the decision and the
// conditions it covers.
TestCase {
    id: testCase

    name: "SigmaTabBar"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        SigmaTabBar {
            id: tabBar

            x: 10
            y: 10
            width: 400

            SigmaTabButton { text: "First" }
            SigmaTabButton { text: "The second tab" }
            SigmaTabButton { text: "Third" }
            SigmaTabButton { text: "Fourth" }
        }

        Item {
            id: otherItem

            y: 100
            width: 100
            height: 100
        }
    }

    // A tab bar of which the tabs haven't been the current tab yet
    Component {
        id: tabBarComponent

        SigmaTabBar {
            parent: parentWindow.contentItem
            x: 10
            y: 300
            width: 400

            SigmaTabButton { text: "A" }
            SigmaTabButton { text: "B" }
            SigmaTabButton { text: "C" }
            SigmaTabButton { text: "D" }
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.requestActivate()
        tryVerify( () => parentWindow.active )
        mouseMove( otherItem )
        tabBar.currentIndex = 0
        otherItem.forceActiveFocus()
        tryVerify( () => otherItem.activeFocus )
    }

    function part( index, objectName ) {
        const item = findChild( tabBar.itemAt( index ), objectName )
        verify( item, objectName )
        return item
    }

    // ------------------------------------------------------------------ tests

    // A click chooses the tab and gives the tab bar the focus
    function test_click() {
        mouseClick( tabBar.itemAt( 2 ) )
        compare( tabBar.currentIndex, 2 )
        verify( tabBar.itemAt( 2 ).checked )
        verify( !tabBar.itemAt( 0 ).checked )
        verify( tabBar.activeFocus )
    }

    // The left and right arrow keys choose the previous or next tab. They go
    // on after the last and the first tab.
    function test_arrowKeys() {
        tabBar.forceActiveFocus()
        for ( let index of [ 1, 2, 3, 0 ] ) {
            keyClick( Qt.Key_Right )
            compare( tabBar.currentIndex, index )
        }
        for ( let index of [ 3, 2, 1, 0 ] ) {
            keyClick( Qt.Key_Left )
            compare( tabBar.currentIndex, index )
        }
        verify( tabBar.activeFocus )
    }

    // The tabs fill the tab bar: each tab has the width of its text and an
    // equal part of the rest (in whole pixels)
    function test_width() {
        let right = 0
        for ( let i = 0; i < tabBar.count; ++i ) {
            const tab = tabBar.itemAt( i )
            compare( tab.x, right )
            fuzzyCompare( tab.width - tab.implicitWidth,
                          tabBar.itemAt( 0 ).width -
                              tabBar.itemAt( 0 ).implicitWidth, 1 )
            right += tab.width
        }
        compare( right, tabBar.width )
        verify( tabBar.itemAt( 1 ).width > tabBar.itemAt( 0 ).width )
    }

    // Background: checked ? colorBrand : ( hovered ? colorTextHover :
    // backgroundColor ). The colors fade.
    function test_colors() {
        mouseMove( tabBar.itemAt( 1 ) )
        tryVerify( () => tabBar.itemAt( 1 ).hovered )
        const colors = [ Properties.colorBrand, Properties.colorTextHover,
                         Properties.colorElevated ]
        for ( let i = 0; i < colors.length; ++i ) {
            tryVerify( () => Qt.colorEqual( part( i, "tabBackground" ).color,
                                            colors[ i ] ), 5000, "tab " + i )
        }
        // The current tab doesn't change color when it's hovered
        mouseMove( tabBar.itemAt( 0 ) )
        tryVerify( () => tabBar.itemAt( 0 ).hovered )
        verify( Qt.colorEqual( part( 0, "tabBackground" ).color,
                               Properties.colorBrand ) )
    }

    // Regression test: the current tab is above the other tabs (z: checked ? 3
    // : ( hovered ? 2 : 1 )), so the background of the next tab doesn't cover
    // its right edge. In a new tab bar, because the z of its tabs hasn't
    // changed yet.
    function test_currentTabOnTop() {
        const bar = createTemporaryObject( tabBarComponent, testCase )
        verify( bar )
        for ( let current of [ 0, 2, 1, 3 ] ) {
            bar.currentIndex = current
            for ( let i = 0; i < bar.count; ++i ) {
                compare( bar.itemAt( i ).z, i === current ? 3 : 1, i )
            }
        }
    }

    // A hovered tab is above the next tab, but below the current tab
    function test_hoveredTabOnTop() {
        mouseMove( tabBar.itemAt( 1 ) )
        tryVerify( () => tabBar.itemAt( 1 ).hovered )
        compare( tabBar.itemAt( 0 ).z, 3 )
        compare( tabBar.itemAt( 1 ).z, 2 )
        compare( tabBar.itemAt( 2 ).z, 1 )
        // Hovering the current tab doesn't change it
        mouseMove( tabBar.itemAt( 0 ) )
        tryVerify( () => tabBar.itemAt( 0 ).hovered )
        compare( tabBar.itemAt( 0 ).z, 3 )
        tryCompare( tabBar.itemAt( 1 ), "z", 1 )
    }

    // Ctrl+Tab and Ctrl+Shift+Tab choose the next or previous tab and give
    // the tab bar the focus, also from another item. They go on after the last
    // and the first tab.
    function test_ctrlTab() {
        const ctrl = Properties.macOS ? Qt.MetaModifier : Qt.ControlModifier
        for ( let index of [ 1, 2, 3, 0 ] ) {
            otherItem.forceActiveFocus()
            keyClick( Qt.Key_Tab, ctrl )
            compare( tabBar.currentIndex, index )
            verify( tabBar.activeFocus )
        }
        for ( let index of [ 3, 2, 1, 0 ] ) {
            otherItem.forceActiveFocus()
            keyClick( Qt.Key_Backtab, ctrl | Qt.ShiftModifier )
            compare( tabBar.currentIndex, index )
            verify( tabBar.activeFocus )
        }
        compare( tabBar.count, 4 )
    }

    // hasFocus: checked && showFocus (both true, and each false), showFocus:
    // activeFocus && not by a click (both true, and each false). A click also
    // hides the border when the tab bar already had the focus, and an arrow
    // key shows it again.
    function test_focusBorder() {
        verify( !part( 0, "tabFocusBorder" ).visible )
        tabBar.forceActiveFocus( Qt.TabFocusReason )
        verify( part( 0, "tabFocusBorder" ).visible )
        verify( !part( 1, "tabFocusBorder" ).visible )
        mouseClick( tabBar.itemAt( 1 ) )
        verify( tabBar.activeFocus )
        verify( !part( 1, "tabFocusBorder" ).visible )
        keyClick( Qt.Key_Right )
        verify( part( 2, "tabFocusBorder" ).visible )
        otherItem.forceActiveFocus()
        mouseClick( tabBar.itemAt( 0 ) )
        verify( tabBar.activeFocus )
        verify( !part( 0, "tabFocusBorder" ).visible )
    }

    // The separators: on the left of each tab and on the right of the last
    // tab, unless one of the tabs next to it is the current or the hovered
    // tab. The background of a tab covers the separators on both sides.
    function test_separators_data() {
        return [
            { tag: "first", current: 0, hovered: -1,
              visible: [ false, false, true, true, true ] },
            { tag: "second", current: 1, hovered: -1,
              visible: [ true, false, false, true, true ] },
            { tag: "last", current: 3, hovered: -1,
              visible: [ true, true, true, false, false ] },
            { tag: "first_hoverThird", current: 0, hovered: 2,
              visible: [ false, false, false, false, true ] },
            { tag: "second_hoverFirst", current: 1, hovered: 0,
              visible: [ false, false, false, true, true ] },
            { tag: "first_hoverLast", current: 0, hovered: 3,
              visible: [ false, false, true, false, false ] }
        ]
    }

    function test_separators( data ) {
        tabBar.currentIndex = data.current
        if ( data.hovered !== -1 ) {
            mouseMove( tabBar.itemAt( data.hovered ) )
        }
        tryCompare( tabBar, "hoveredIndex", data.hovered )
        const last = tabBar.count - 1
        for ( let i = 0; i <= last; ++i ) {
            compare( part( i, "tabSeparatorLeft" ).visible,
                     data.visible[ i ], i )
            compare( part( i, "tabSeparatorRight" ).visible,
                     i === last && data.visible[ last + 1 ], i )
            compare( part( i, "tabBackground" ).width,
                     tabBar.itemAt( i ).width +
                         ( i === last ? 0 : Properties.borderWidth ) )
        }
        mouseMove( otherItem )
        tryCompare( tabBar, "hoveredIndex", -1 )
    }
}
