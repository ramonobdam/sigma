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
        verify( !calculation.outputLocked )
    }

    function test_singletons() {
        compare( Properties.outputLocked, false )
        verify( Fonts )
        verify( MenuState.canSave( false, true ) )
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
}
