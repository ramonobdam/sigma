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
//   enabled: MenuState.canSave( Properties.monteCarloRunning,
//                               Properties.unsavedChanges,
//                               Properties.windowOpen )
QtObject {

    // Project actions and the undo history (e.g. 'Project > New…'): not
    // while any simulation runs
    function canOpen( monteCarloRunning, windowOpen ) {
        return !monteCarloRunning && !windowOpen
    }

    // 'Project > Save': only with unsaved changes
    function canSave( monteCarloRunning, unsavedChanges, windowOpen ) {
        return !monteCarloRunning && unsavedChanges && !windowOpen
    }

    // Edit or delete the selected input or output parameter: not while it's
    // locked by a simulation
    function canEditParameter( locked, parameterAvailable, windowOpen ) {
        return !locked && parameterAvailable && !windowOpen
    }

    // Start a Monte Carlo simulation of the selected output parameter
    function canStartMonteCarlo( outputValid, outputLocked, windowOpen ) {
        return outputValid && !outputLocked && !windowOpen
    }

    // Stop the Monte Carlo simulation of the selected output parameter
    function canStopMonteCarlo( outputValid, outputLocked, windowOpen ) {
        return outputValid && outputLocked && !windowOpen
    }

    // Start the Monte Carlo simulations of all valid output parameters that
    // aren't running or queued (canStartAll: there is at least one)
    function canStartAllMonteCarlo( canStartAll, windowOpen ) {
        return canStartAll && !windowOpen
    }

    // Stop all running and queued Monte Carlo simulations
    function canStopAllMonteCarlo( monteCarloRunning, windowOpen ) {
        return monteCarloRunning && !windowOpen
    }
}
