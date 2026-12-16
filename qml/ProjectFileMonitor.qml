// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// Decides when the dialog about a change or removal of the project file
// outside of Sigma (ProjectFileChanged) is shown. A requested dialog is
// postponed while the main window isn't active, any Monte Carlo simulation
// runs, or another window or dialog is open, and it's shown as soon as that's
// no longer the case. All inputs are properties (bound in Main.qml), so the
// decisions can be tested without the main window.
Item {
    id: control

    // The dialog that is shown
    required property ProjectFileChanged dialog
    // The main window is active
    property bool windowActive: false
    // Any Monte Carlo simulation runs
    property bool monteCarloRunning: false
    // Any other window or (file) dialog is open
    property bool otherWindowOpen: false
    // The project file was changed or removed outside of Sigma and the
    // project hasn't been saved, loaded or created since then
    property bool outOfSync: false
    // The open project file
    property url projectFilePath

    // The dialog that is waiting to be shown (ProjectFileChanged.Mode, None
    // when none)
    property int pendingDialog: ProjectFileChanged.None

    function request( mode ) {
        // mode: ProjectFileChanged.Changed or ProjectFileChanged.Removed. Not
        // asked again for the same open project file after Cancel.
        if ( control.dialog.isCancelledFor( mode, control.projectFilePath ) ) {
            return
        }
        control.pendingDialog = mode
        control.showPendingDialog()
    }

    function reset() {
        // Another project file, or a project was opened
        control.pendingDialog = ProjectFileChanged.None
        control.dialog.resetCancelled()
    }

    function showPendingDialog() {
        // Shows the pending dialog, unless it has to be postponed. A dialog
        // is no longer needed when the project file is in sync again (saved,
        // loaded or new project).
        if ( !control.outOfSync ) {
            control.pendingDialog = ProjectFileChanged.None
        }
        if (
            control.pendingDialog === ProjectFileChanged.None ||
            control.dialog.visible ||
            control.dialog.closing ||
            !control.windowActive ||
            control.monteCarloRunning ||
            control.otherWindowOpen
        ) {
            return
        }
        control.dialog.mode = control.pendingDialog
        control.pendingDialog = ProjectFileChanged.None
        control.dialog.show()
    }

    // A postponed dialog is shown as soon as possible
    onWindowActiveChanged: { control.showPendingDialog() }
    onMonteCarloRunningChanged: { control.showPendingDialog() }
    onOtherWindowOpenChanged: { control.showPendingDialog() }

    Connections {
        // E.g. a dialog that was requested while the dialog was shown. Only
        // shown once closing has finished: showing it while the click that
        // hid the dialog is handled would make that click act on the new
        // dialog.
        target: control.dialog

        function onClosed() {
            control.showPendingDialog()
        }
    }
}
