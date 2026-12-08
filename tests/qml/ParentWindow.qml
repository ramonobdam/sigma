// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick

// Stand-in for the main window (Main.qml) in the Qt Quick tests: the transient
// parent of the dialogs. Like in the application it's a QML Window (the
// dialogs use e.g. its screen to center on it). The functions of the main
// window that the dialogs call only record the call in 'calls' (function
// names, in order), so tests can check which action a dialog takes.
Window {
    id: control

    property var calls: []

    function record( name ) {
        // Assign a new array, so bindings to 'calls' are updated
        control.calls = control.calls.concat( [ name ] )
    }

    function clearCalls() {
        control.calls = []
    }

    function closeWindow() { control.record( "closeWindow" ) }
    function newProject( checkForUnsavedChanges = true ) {
        control.record( "newProject" )
    }
    function openProject( checkForUnsavedChanges = true ) {
        control.record( "openProject" )
    }
    function reloadProject() { control.record( "reloadProject" ) }
    function saveProject( afterSave = null ) {
        control.record( "saveProject" )
    }
    function saveProjectAs( afterSave = null ) {
        control.record( "saveProjectAs" )
    }

    // Like the main window, no transient parent. Declared in a TestCase, it
    // would get the window of the test as its transient parent and be
    // centered on it, partly outside the screens.
    transientParent: null
    width: 800
    height: 600
}
