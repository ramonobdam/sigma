// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// Dialog shown when the project file was changed or removed outside of Sigma.
// Changed: the project can be reloaded. Removed: the project can be saved
// again or saved to another file. Cancel, Escape and closing the dialog count
// as Cancel: the dialog remembers it per mode for the open project file, so
// the user isn't asked again for that file (see isCancelledFor()).
BaseDialog {
    id: control

    enum Mode { None, Changed, Removed }
    // None: no dialog (e.g. no dialog waiting to be shown in Main.qml)
    // Changed: the project file changed
    // Removed: the project file has been removed

    property int mode: ProjectFileChanged.Changed
    readonly property bool removed: control.mode === ProjectFileChanged.Removed
    // Set when one of the actions is chosen, so hiding the dialog otherwise
    // counts as Cancel
    property bool actionChosen: false
    // The dialog has been hidden, but closing hasn't finished yet (the click
    // that hid it is still being handled, Cancel isn't recorded yet). The
    // dialog must not be shown again until closed() is emitted.
    property bool closing: false
    // The project files for which the user chose Cancel in the changed and
    // the removed mode
    property url changedCancelledFor
    property url removedCancelledFor

    // Emitted when closing has finished (after the action or after Cancel
    // has been recorded): the dialog can be shown again
    signal closed()

    function chooseAction( action ) {
        control.actionChosen = true
        control.hide()
        action()
    }

    function isCancelledFor( mode, url ) {
        // Did the user choose Cancel in this mode for the project file url?
        // QML url values are compared as strings.
        const cancelledFor = mode === ProjectFileChanged.Removed ?
                                 control.removedCancelledFor :
                                 control.changedCancelledFor
        return url.toString() !== "" &&
               url.toString() === cancelledFor.toString()
    }

    function resetCancelled() {
        // E.g. for another project file, or when a project is opened
        control.changedCancelledFor = ""
        control.removedCancelledFor = ""
    }

    function finishClosing() {
        // Records Cancel when no action was chosen. The mode can't have
        // changed since the dialog was hidden: it isn't shown again while
        // closing.
        if ( !control.actionChosen ) {
            if ( control.removed ) {
                control.removedCancelledFor = Properties.projectFilePath
            }
            else {
                control.changedCancelledFor = Properties.projectFilePath
            }
        }
        control.closing = false
        control.closed()
    }

    onVisibleChanged: {
        if ( visible ) {
            control.actionChosen = false
        }
        else {
            // Finished later: BaseDialog's secondary button hides the dialog
            // before the action of this dialog is chosen (in the same click)
            control.closing = true
            Qt.callLater( control.finishClosing )
        }
    }

    title: control.removed ? "Project file removed" : "Project file changed"
    headerText: "Project file '" + Properties.projectFileName + "' " +
                ( control.removed ? "has been removed" : "changed" )
    subText: control.removed ?
        "The stored project file has been removed. Do you want to save it " +
        "again?" :
        "The stored project file changed. Do you want to reload the project " +
        "and lose your unsaved changes?"

    primaryButton.text: control.removed ? "Save project" : "Reload project"
    primaryButton.onClicked: {
        if ( control.removed ) {
            control.chooseAction(
                () => { control.transientParent.saveProject() }
            )
        }
        else {
            control.chooseAction(
                () => { control.transientParent.reloadProject() }
            )
        }
    }
    primaryButton.KeyNavigation.tab: secondaryButton
    primaryButton.KeyNavigation.backtab:
        control.removed ? tertiaryButton : secondaryButton

    // Changed: BaseDialog's secondary button ('Cancel') hides the dialog
    secondaryButton.text: control.removed ? "Save project as..." :
                                            Properties.buttonTextCancel
    secondaryButton.onClicked: {
        if ( control.removed ) {
            control.chooseAction(
                () => { control.transientParent.saveProjectAs() }
            )
        }
    }
    secondaryButton.KeyNavigation.tab:
        control.removed ? tertiaryButton : primaryButton
    secondaryButton.KeyNavigation.backtab: primaryButton

    // Removed: Cancel
    tertiaryButton.visible: control.removed
    tertiaryButton.text: Properties.buttonTextCancel
    tertiaryButton.onClicked: { control.hide() }
    tertiaryButton.KeyNavigation.tab: primaryButton
    tertiaryButton.KeyNavigation.backtab: secondaryButton
}
