// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

pragma Singleton

import QtQuick

// The enabled state of menu items and buttons that depends on more than one
// condition. The functions only use their arguments, so the conditions can be
// tested independently. The menu items aren't available while another window
// or dialog is open (windowOpen): their shortcuts would also work while a
// modal window is open. Used in bindings, e.g.:
//   enabled: MenuState.canSave( Properties.outputLocked,
//                               Properties.unsavedChanges,
//                               Properties.windowOpen )
QtObject {

    // Open a window or change the project (e.g. 'Project > New...', 'Input
    // parameters > Add new...'): not while a simulation runs
    function canOpen( outputLocked, windowOpen ) {
        return !outputLocked && !windowOpen
    }

    // 'Project > Save': only with unsaved changes
    function canSave( outputLocked, unsavedChanges, windowOpen ) {
        return !outputLocked && unsavedChanges && !windowOpen
    }

    // Edit or delete the selected input or output parameter
    function canEditParameter( outputLocked, parameterAvailable, windowOpen ) {
        return !outputLocked && parameterAvailable && !windowOpen
    }

    // Start a Monte Carlo simulation of the selected output parameter
    function canStartMonteCarlo( outputValid, outputLocked, windowOpen ) {
        return outputValid && !outputLocked && !windowOpen
    }

    // Stop the running Monte Carlo simulation
    function canStopMonteCarlo( outputValid, outputLocked, windowOpen ) {
        return outputValid && outputLocked && !windowOpen
    }
}
