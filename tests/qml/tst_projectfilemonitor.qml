// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Tests of ProjectFileMonitor: when the dialog about a change or removal of
// the project file (ProjectFileChanged) is shown or postponed. The inputs of
// the monitor are set directly (in the application they're bound in
// Main.qml); the buttons of the dialog are clicked with the mouse.
TestCase {
    id: testCase

    name: "ProjectFileMonitor"
    when: windowShown

    // The transient parent of the dialog (like the main window in the
    // application)
    ParentWindow {
        id: parentWindow

        visible: true
    }

    Component {
        id: dialogComponent

        ProjectFileChanged {
            transientParent: parentWindow
        }
    }

    Component {
        id: monitorComponent

        ProjectFileMonitor {}
    }

    readonly property url fileA: "file:///sigma/a.sigma"
    readonly property url fileB: "file:///sigma/b.sigma"

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.clearCalls()
    }

    function createDialog() {
        const dialog = createTemporaryObject( dialogComponent, testCase )
        verify( dialog )
        return dialog
    }

    function createMonitor( dialog, properties = {} ) {
        // By default nothing postpones the dialog
        const monitor = createTemporaryObject(
            monitorComponent,
            testCase,
            Object.assign(
                { dialog: dialog, windowActive: true, outOfSync: true },
                properties
            )
        )
        verify( monitor )
        return monitor
    }

    function closeDialog( dialog ) {
        dialog.hide()
        tryVerify( () => !dialog.closing )
    }

    // ------------------------------------------------------------ postponing

    // Each input that postpones the dialog on its own (the inputs checked
    // before it don't postpone it). Shown as soon as it no longer postpones.
    function test_postponed_data() {
        return [
            { tag: "windowNotActive", input: "windowActive", postpones: false },
            {
                tag: "monteCarloRunning",
                input: "monteCarloRunning",
                postpones: true
            },
            {
                tag: "otherWindowOpen",
                input: "otherWindowOpen",
                postpones: true
            }
        ]
    }

    function test_postponed( data ) {
        const dialog = createDialog()
        const properties = {}
        properties[ data.input ] = data.postpones
        const monitor = createMonitor( dialog, properties )

        monitor.request( ProjectFileChanged.Removed )
        verify( !dialog.visible )
        compare( monitor.pendingDialog, ProjectFileChanged.Removed )

        monitor[ data.input ] = !data.postpones
        verify( dialog.visible )
        compare( dialog.mode, ProjectFileChanged.Removed )
        compare( monitor.pendingDialog, ProjectFileChanged.None )
        closeDialog( dialog )
    }

    function test_requestWhileClosing() {
        // Requested after the dialog was hidden, but before closing has
        // finished: shown after closed()
        const dialog = createDialog()
        const monitor = createMonitor( dialog )
        monitor.request( ProjectFileChanged.Changed )
        verify( dialog.visible )

        dialog.hide()
        verify( dialog.closing )
        monitor.request( ProjectFileChanged.Removed )
        verify( !dialog.visible )
        compare( monitor.pendingDialog, ProjectFileChanged.Removed )

        tryVerify( () => dialog.visible )
        compare( dialog.mode, ProjectFileChanged.Removed )
        compare( monitor.pendingDialog, ProjectFileChanged.None )
        closeDialog( dialog )
    }

    function test_inSyncAgain() {
        // The project was saved or loaded while the dialog was postponed: the
        // dialog is no longer needed
        const dialog = createDialog()
        const monitor = createMonitor( dialog, { windowActive: false } )
        monitor.request( ProjectFileChanged.Changed )
        compare( monitor.pendingDialog, ProjectFileChanged.Changed )

        monitor.outOfSync = false
        monitor.windowActive = true
        verify( !dialog.visible )
        compare( monitor.pendingDialog, ProjectFileChanged.None )
    }

    // ---------------------------------------------------------------- Cancel

    // Not asked again after Cancel for the same project file, but for another
    // file, or after reset(). Cancel is set directly: through the dialog it's
    // recorded for Properties.projectFilePath, which is empty in the tests.
    function test_cancelledFor_data() {
        return [
            {
                tag: "changed",
                mode: ProjectFileChanged.Changed,
                cancelledFor: "changedCancelledFor"
            },
            {
                tag: "removed",
                mode: ProjectFileChanged.Removed,
                cancelledFor: "removedCancelledFor"
            }
        ]
    }

    function test_cancelledFor( data ) {
        const dialog = createDialog()
        const monitor = createMonitor( dialog, { projectFilePath: fileA } )

        // The same file
        dialog[ data.cancelledFor ] = fileA
        monitor.request( data.mode )
        verify( !dialog.visible )
        compare( monitor.pendingDialog, ProjectFileChanged.None )

        // Another file
        monitor.projectFilePath = fileB
        monitor.request( data.mode )
        verify( dialog.visible )
        compare( dialog.mode, data.mode )
        closeDialog( dialog )

        // The same file after reset()
        dialog[ data.cancelledFor ] = fileA
        monitor.projectFilePath = fileA
        monitor.reset()
        compare( dialog[ data.cancelledFor ].toString(), "" )
        monitor.request( data.mode )
        verify( dialog.visible )
        compare( dialog.mode, data.mode )
        closeDialog( dialog )
    }

    // ------------------------------------------------------------ regression

    function test_cancelShowsPendingDialogAfterClosing() {
        // Regression: Cancel in the changed dialog while the removed dialog is
        // pending. The removed dialog is shown after the click has been
        // handled, so the click doesn't act on it (in the removed mode the
        // same button is 'Save project as...').
        const dialog = createDialog()
        const monitor = createMonitor( dialog )
        monitor.request( ProjectFileChanged.Changed )
        verify( dialog.visible )
        compare( dialog.mode, ProjectFileChanged.Changed )
        tryVerify( () => dialog.active )

        // Requested while the changed dialog is shown: pending
        monitor.request( ProjectFileChanged.Removed )
        compare( monitor.pendingDialog, ProjectFileChanged.Removed )

        // Cancel (the secondary button in the changed mode)
        mouseClick( dialog.secondaryButton )
        compare( parentWindow.calls, [] )
        tryVerify( () => dialog.visible )
        compare( dialog.mode, ProjectFileChanged.Removed )
        compare( parentWindow.calls, [] )
        closeDialog( dialog )
    }
}
