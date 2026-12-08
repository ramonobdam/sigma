// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of ProjectFileChanged, the dialog about a change or removal
// of the project file, in both modes: the texts, the actions of the buttons
// and Escape (clicked and pressed like a user), Cancel being recorded, and
// the keyboard navigation between the buttons.
TestCase {
    id: testCase

    name: "ProjectFileChanged"
    when: windowShown

    // The transient parent of the dialog (like the main window in the
    // application). It records the actions of the dialog.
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

    // Cancel is recorded for Properties.projectFilePath, which is empty in
    // the tests. Both modes start with this file as cancelled, so recording
    // Cancel (replacing it) can be told apart from not recording it.
    readonly property url marker: "file:///sigma/marker.sigma"

    // ---------------------------------------------------------------- helpers

    function init() {
        parentWindow.clearCalls()
    }

    function createDialog() {
        const dialog = createTemporaryObject( dialogComponent, testCase )
        verify( dialog )
        dialog.changedCancelledFor = testCase.marker
        dialog.removedCancelledFor = testCase.marker
        return dialog
    }

    function showDialog( dialog, mode ) {
        dialog.mode = mode
        dialog.show()
        // The primary button gets the active focus a bit after the dialog
        // becomes active
        tryVerify(
            () => dialog.visible && dialog.active &&
                  dialog.primaryButton.activeFocus
        )
    }

    function waitUntilClosed( dialog ) {
        verify( !dialog.visible )
        tryVerify( () => !dialog.closing )
    }

    function compareCancelled( dialog, changed, removed ) {
        // changed/removed: Cancel is recorded in that mode
        const recorded = Properties.projectFilePath.toString()
        const notRecorded = testCase.marker.toString()
        compare(
            dialog.changedCancelledFor.toString(),
            changed ? recorded : notRecorded,
            "changedCancelledFor"
        )
        compare(
            dialog.removedCancelledFor.toString(),
            removed ? recorded : notRecorded,
            "removedCancelledFor"
        )
    }

    // ----------------------------------------------------------------- texts

    function test_texts_data() {
        return [
            {
                tag: "changed",
                mode: ProjectFileChanged.Changed,
                title: "Project file changed",
                headerEnd: "' changed",
                primaryText: "Reload project",
                secondaryText: Properties.buttonTextCancel,
                tertiaryVisible: false
            },
            {
                tag: "removed",
                mode: ProjectFileChanged.Removed,
                title: "Project file removed",
                headerEnd: "' has been removed",
                primaryText: "Save project",
                secondaryText: "Save project as...",
                tertiaryVisible: true
            }
        ]
    }

    function test_texts( data ) {
        const dialog = createDialog()
        dialog.mode = data.mode
        compare( dialog.title, data.title )
        verify(
            dialog.headerText.endsWith( data.headerEnd ),
            dialog.headerText
        )
        verify(
            dialog.subText.includes(
                data.mode === ProjectFileChanged.Removed ? "save it" : "reload"
            ),
            dialog.subText
        )
        compare( dialog.primaryButton.text, data.primaryText )
        compare( dialog.secondaryButton.text, data.secondaryText )
        compare( dialog.tertiaryButton.visible, data.tertiaryVisible )
    }

    // --------------------------------------------------------------- actions

    // input: the button that is clicked, or "escape". calls: the actions
    // of the main window. changedCancelled/removedCancelled: Cancel is
    // recorded in that mode.
    function test_actions_data() {
        return [
            {
                tag: "changed_reload",
                mode: ProjectFileChanged.Changed,
                input: "primaryButton",
                calls: [ "reloadProject" ],
                changedCancelled: false,
                removedCancelled: false
            },
            {
                tag: "changed_cancel",
                mode: ProjectFileChanged.Changed,
                input: "secondaryButton",
                calls: [],
                changedCancelled: true,
                removedCancelled: false
            },
            {
                tag: "changed_escape",
                mode: ProjectFileChanged.Changed,
                input: "escape",
                calls: [],
                changedCancelled: true,
                removedCancelled: false
            },
            {
                tag: "removed_save",
                mode: ProjectFileChanged.Removed,
                input: "primaryButton",
                calls: [ "saveProject" ],
                changedCancelled: false,
                removedCancelled: false
            },
            {
                tag: "removed_saveAs",
                mode: ProjectFileChanged.Removed,
                input: "secondaryButton",
                calls: [ "saveProjectAs" ],
                changedCancelled: false,
                removedCancelled: false
            },
            {
                tag: "removed_cancel",
                mode: ProjectFileChanged.Removed,
                input: "tertiaryButton",
                calls: [],
                changedCancelled: false,
                removedCancelled: true
            },
            {
                tag: "removed_escape",
                mode: ProjectFileChanged.Removed,
                input: "escape",
                calls: [],
                changedCancelled: false,
                removedCancelled: true
            }
        ]
    }

    function test_actions( data ) {
        const dialog = createDialog()
        showDialog( dialog, data.mode )
        if ( data.input === "escape" ) {
            keyClick( Qt.Key_Escape )
        }
        else {
            mouseClick( dialog[ data.input ] )
        }
        waitUntilClosed( dialog )
        compare( parentWindow.calls, data.calls )
        compareCancelled( dialog, data.changedCancelled, data.removedCancelled )
    }

    function test_actionChosenReset() {
        // An action chosen before doesn't count when the dialog is shown
        // again: Escape is recorded as Cancel
        const dialog = createDialog()
        showDialog( dialog, ProjectFileChanged.Changed )
        mouseClick( dialog.primaryButton )
        waitUntilClosed( dialog )
        compare( parentWindow.calls, [ "reloadProject" ] )
        compareCancelled( dialog, false, false )

        showDialog( dialog, ProjectFileChanged.Changed )
        keyClick( Qt.Key_Escape )
        waitUntilClosed( dialog )
        compare( parentWindow.calls, [ "reloadProject" ] )
        compareCancelled( dialog, true, false )
    }

    // --------------------------------------------------- keyboard navigation

    // The buttons after the secondary button and before the primary button
    // (the tertiary button is only shown in the removed mode)
    function test_keyNavigation_data() {
        return [
            {
                tag: "changed",
                mode: ProjectFileChanged.Changed,
                afterSecondary: "primaryButton",
                beforePrimary: "secondaryButton"
            },
            {
                tag: "removed",
                mode: ProjectFileChanged.Removed,
                afterSecondary: "tertiaryButton",
                beforePrimary: "tertiaryButton"
            }
        ]
    }

    function test_keyNavigation( data ) {
        const dialog = createDialog()
        showDialog( dialog, data.mode )

        keyClick( Qt.Key_Tab )
        verify( dialog.secondaryButton.activeFocus )
        keyClick( Qt.Key_Tab )
        verify( dialog[ data.afterSecondary ].activeFocus, data.afterSecondary )

        dialog.primaryButton.forceActiveFocus()
        keyClick( Qt.Key_Backtab )
        verify( dialog[ data.beforePrimary ].activeFocus, data.beforePrimary )

        dialog.hide()
        tryVerify( () => !dialog.closing )
    }
}
