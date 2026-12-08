// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of BaseWindow, the base type of the windows of Sigma: the
// title and the window position (restored when the window is shown, stored
// when it's hidden). The tests aim for masking MC/DC coverage of the
// decisions of BaseWindow.qml: the comment of a test names the decision and
// the conditions it covers.
TestCase {
    id: testCase

    name: "BaseWindow"
    when: windowShown

    // The helpers shared by the test files
    TestHelpers {
        id: helpers

        test: testCase
    }

    // The transient parent of the window (like the main window in the
    // application)
    ParentWindow {
        id: parentWindow

        visible: true
    }

    // Stand-in for the Settings object of the window position (value() and
    // setValue() like QtCore Settings), so the real settings aren't used
    QtObject {
        id: mockSettings

        property var store: ({})
        property int valueCalls: 0
        property int setValueCalls: 0

        function value( key, defaultValue ) {
            mockSettings.valueCalls++
            return key in mockSettings.store ? mockSettings.store[ key ] :
                                               defaultValue
        }

        function setValue( key, value ) {
            mockSettings.setValueCalls++
            mockSettings.store[ key ] = value
        }

        function reset() {
            mockSettings.store = {}
            mockSettings.valueCalls = 0
            mockSettings.setValueCalls = 0
        }
    }

    Component {
        id: windowComponent

        BaseWindow {
            transientParent: parentWindow
            width: 300
            height: 200
            windowTitle: "Test window"
            settingsKey: testCase.key
            settingsObject: mockSettings
        }
    }

    readonly property string key: "testWindow"

    // ---------------------------------------------------------------- helpers

    function init() {
        mockSettings.reset()
    }

    function createWindow( properties = {} ) {
        const w = createTemporaryObject( windowComponent, testCase,
                                         properties )
        verify( w )
        return w
    }

    function showWindow( w ) {
        // BaseWindow itself has no item that takes the focus, so only wait
        // until it's shown and active (not for an active focus item like
        // helpers.openWindow())
        w.show()
        tryVerify( () => w.visible && w.active )
    }

    function comparePosition( w, x, y ) {
        tryVerify( () => Math.abs( w.position[ 0 ] - x ) <= 1 &&
                         Math.abs( w.position[ 1 ] - y ) <= 1,
                   5000,
                   "position " + w.position + " expected " + [ x, y ] )
    }

    function parentCenteredPosition( w ) {
        // The default position (binding of BaseWindow): centered on the
        // transient parent
        return [ parentWindow.x + ( parentWindow.width - w.width ) / 2,
                 parentWindow.y + ( parentWindow.height - w.height ) / 2 ]
    }

    function primaryCenteredPosition( w ) {
        const s = Qt.application.screens[ 0 ]
        return [ s.virtualX + ( s.desktopAvailableWidth - w.width ) / 2,
                 s.virtualY + ( s.desktopAvailableHeight - w.height ) / 2 ]
    }

    // A position outside all screens, to the left and above
    function offScreenPosition() {
        const screens = Qt.application.screens
        let x = screens[ 0 ].virtualX
        let y = screens[ 0 ].virtualY
        for ( let i = 0; i < screens.length; ++i ) {
            x = Math.min( x, screens[ i ].virtualX )
            y = Math.min( y, screens[ i ].virtualY )
        }
        return [ x - 1000, y - 1000 ]
    }

    // ---------------------------------------------------- defaults and title

    function test_defaults() {
        const w = createWindow()
        verify( w.persistentPosition )
        verify( !w.visible )
        // Component.onCompleted
        compare( captionHelper.captionHeight, w.titleBarHeightWindow )
    }

    // title: Properties.macOS ? "" : windowTitle
    function test_title() {
        const w = createWindow()
        // Only one outcome per platform: "" on macOS (integrated titlebar),
        // the window title on Windows and Linux
        compare( w.title, Properties.macOS ? "" : "Test window" )
        compare( w.titleBar.title, "Test window" )
    }

    // ------------------------------------------------------- window position

    // The 4 conditions of findScreenForPosition() (masking MC/DC) and both
    // outcomes of the loop condition
    function test_findScreenForPosition_data() {
        const screens = Qt.application.screens
        const s = screens[ 0 ]
        let right = s.virtualX + s.width
        let bottom = s.virtualY + s.height
        let left = s.virtualX
        let top = s.virtualY
        for ( let i = 0; i < screens.length; ++i ) {
            right = Math.max( right,
                              screens[ i ].virtualX + screens[ i ].width )
            bottom = Math.max( bottom,
                               screens[ i ].virtualY + screens[ i ].height )
            left = Math.min( left, screens[ i ].virtualX )
            top = Math.min( top, screens[ i ].virtualY )
        }
        const x = s.virtualX + 10
        const y = s.virtualY + 10
        return [
            { tag: "inside", position: [ x, y ], found: true },
            { tag: "topLeftCorner", position: [ s.virtualX, s.virtualY ],
              found: true },
            { tag: "leftOfScreens", position: [ left - 1, y ], found: false },
            { tag: "rightOfScreens", position: [ right, y ], found: false },
            { tag: "aboveScreens", position: [ x, top - 1 ], found: false },
            { tag: "belowScreens", position: [ x, bottom ], found: false }
        ]
    }

    function test_findScreenForPosition( data ) {
        const w = createWindow()
        const screen = w.findScreenForPosition( data.position )
        if ( data.found ) {
            verify( screen )
            compare( screen.virtualX, Qt.application.screens[ 0 ].virtualX )
            compare( screen.virtualY, Qt.application.screens[ 0 ].virtualY )
        }
        else {
            compare( screen, null )
        }
    }

    // restorePosition() (onVisibleChanged, visible true): all early return
    // conditions false, a stored position on a screen is restored
    function test_restorePosition_onScreen() {
        const s = Qt.application.screens[ 0 ]
        mockSettings.store[ key ] = [ s.virtualX + 20, s.virtualY + 30 ]
        const w = createWindow()
        showWindow( w )
        verify( mockSettings.valueCalls > 0 )
        comparePosition( w, s.virtualX + 20, s.virtualY + 30 )
    }

    // restorePosition(): a stored position outside the screens centers the
    // window on the primary screen
    function test_restorePosition_offScreen() {
        mockSettings.store[ key ] = offScreenPosition()
        const w = createWindow()
        showWindow( w )
        verify( mockSettings.valueCalls > 0 )
        const center = primaryCenteredPosition( w )
        comparePosition( w, center[ 0 ], center[ 1 ] )
    }

    // restorePosition() and storePosition(): each early return condition
    // (masking MC/DC of the 3 conditions)
    function test_positionNotPersistent_data() {
        return [
            { tag: "persistentPositionFalse",
              properties: { persistentPosition: false } },
            { tag: "settingsObjectNull", properties: { settingsObject: null } },
            { tag: "settingsKeyEmpty", properties: { settingsKey: "" } }
        ]
    }

    function test_positionNotPersistent( data ) {
        // E.g. a null settingsObject that is used anyway
        failOnWarning( /TypeError/ )
        const s = Qt.application.screens[ 0 ]
        // Would be restored if the position was persistent (and is stored
        // under the empty key for settingsKeyEmpty)
        mockSettings.store[ key ] = [ s.virtualX + 20, s.virtualY + 30 ]
        mockSettings.store[ "" ] = [ s.virtualX + 20, s.virtualY + 30 ]
        const w = createWindow( data.properties )
        showWindow( w )
        // Not moved by restorePosition(): still at the default position of
        // the binding (centered on the transient parent, the y coordinate
        // isn't compared since it depends on the platform's handling of the
        // height of the window while it's created)
        tryVerify( () => Math.abs( w.x - parentCenteredPosition( w )[ 0 ] ) <=
                         1 )
        verify( w.x !== s.virtualX + 20 )
        helpers.closeWindow( w )
        compare( mockSettings.valueCalls, 0 )
        compare( mockSettings.setValueCalls, 0 )
    }

    // storePosition() when the window is hidden (onVisibleChanged, visible
    // false)
    function test_storePosition() {
        const s = Qt.application.screens[ 0 ]
        const w = createWindow()
        showWindow( w )
        compare( mockSettings.setValueCalls, 0 )
        w.x = s.virtualX + 40
        w.y = s.virtualY + 50
        comparePosition( w, s.virtualX + 40, s.virtualY + 50 )
        helpers.closeWindow( w )
        compare( mockSettings.setValueCalls, 1 )
        compare( mockSettings.store[ key ][ 0 ], s.virtualX + 40 )
        compare( mockSettings.store[ key ][ 1 ], s.virtualY + 50 )

        // Restored by the next window
        const w2 = createWindow()
        showWindow( w2 )
        comparePosition( w2, s.virtualX + 40, s.virtualY + 50 )
    }
}
