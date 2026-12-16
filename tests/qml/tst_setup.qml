// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Checks the Qt Quick test setup: the QML module 'Sigma', its singletons and
// the context properties of tst_qml.cpp are available, and a dialog can be
// created, shown and closed with ParentWindow as its transient parent
TestCase {
    id: testCase

    name: "Setup"

    // The transient parent of the dialogs (like the main window in the
    // application)
    ParentWindow {
        id: parentWindow
    }

    Component {
        id: dialogComponent

        ProjectFileChanged {
            transientParent: parentWindow
        }
    }

    function test_contextProperties() {
        verify( calculation )
        verify( appSettings )
        verify( captionHelper )
        verify( testLog )
        verify( testInput )
        verify( !calculation.outputLocked )
    }

    function test_singletons() {
        compare( Properties.outputLocked, false )
        compare( Properties.monteCarloRunning, false )
        verify( Fonts )
        verify( MenuState.canSave( false, true, false ) )
    }

    function test_dialog_showAndClose() {
        const dialog = createTemporaryObject( dialogComponent, testCase )
        verify( dialog )
        compare( dialog.transientParent, parentWindow )

        dialog.show()
        verify( dialog.visible )
        dialog.hide()
        verify( !dialog.visible )
        tryVerify( () => !dialog.closing )
    }

    Component {
        id: windowComponent

        AboutWindow {
            transientParent: parentWindow
            persistentPosition: false   // don't use the real settings
        }
    }

    // The geometry of a window (and bindings to it, like 'position' of
    // BaseWindow) only follows changes once the window is shown: on some
    // platforms a hidden window doesn't notify geometry changes. Show the
    // window first, then change its geometry and wait until the bindings have
    // followed.
    function test_window_position() {
        const w = createTemporaryObject( windowComponent, testCase )
        w.show()
        tryVerify( () => w.visible )

        const s = Qt.application.screens[ 0 ]
        w.x = s.virtualX + 20
        w.y = s.virtualY + 30
        tryVerify( () => w.position[ 0 ] === s.virtualX + 20 &&
                         w.position[ 1 ] === s.virtualY + 30 )

        w.close()
        tryVerify( () => !w.visible )
    }
}
