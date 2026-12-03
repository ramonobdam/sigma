// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

pragma Singleton

import QtQuick

// The enabled state of menu items and buttons that depends on more than one
// condition. The functions only use their arguments, so the conditions can be
// tested independently. Used in bindings, e.g.:
//   enabled: MenuState.canSave( Properties.outputLocked,
//                               Properties.unsavedChanges )
QtObject {

    // 'Project > Save': only with unsaved changes
    function canSave( outputLocked, unsavedChanges ) {
        return !outputLocked && unsavedChanges
    }

    // Edit or delete the selected input or output parameter
    function canEditParameter( outputLocked, parameterAvailable ) {
        return !outputLocked && parameterAvailable
    }

    // Start a Monte Carlo simulation of the selected output parameter
    function canStartMonteCarlo( outputValid, outputLocked ) {
        return outputValid && !outputLocked
    }

    // Stop the running Monte Carlo simulation
    function canStopMonteCarlo( outputValid, outputLocked ) {
        return outputValid && outputLocked
    }
}
