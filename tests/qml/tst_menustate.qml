// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of the MenuState singleton: the enabled state of the menu
// items, which aren't available while another window or dialog is open. The
// tests aim for masking MC/DC coverage of its decisions: the comment of a
// test names the decision and the conditions it covers. The functions only
// use their arguments.
TestCase {
    id: testCase

    name: "MenuState"

    // canOpen(): !monteCarloRunning && !windowOpen (masking MC/DC: all
    // true, each condition false)
    function test_canOpen_data() {
        return [
            { tag: "available", monteCarloRunning: false, windowOpen: false,
              enabled: true },
            { tag: "monteCarloRunning", monteCarloRunning: true,
              windowOpen: false, enabled: false },
            { tag: "windowOpen", monteCarloRunning: false, windowOpen: true,
              enabled: false }
        ]
    }

    function test_canOpen( data ) {
        compare( MenuState.canOpen( data.monteCarloRunning, data.windowOpen ),
                 data.enabled )
    }

    // canSave(): !monteCarloRunning && unsavedChanges && !windowOpen (masking
    // MC/DC: all true, each condition false)
    function test_canSave_data() {
        return [
            { tag: "available", monteCarloRunning: false, unsavedChanges: true,
              windowOpen: false, enabled: true },
            { tag: "monteCarloRunning", monteCarloRunning: true,
              unsavedChanges: true, windowOpen: false, enabled: false },
            { tag: "noUnsavedChanges", monteCarloRunning: false,
              unsavedChanges: false, windowOpen: false, enabled: false },
            { tag: "windowOpen", monteCarloRunning: false, unsavedChanges: true,
              windowOpen: true, enabled: false }
        ]
    }

    function test_canSave( data ) {
        compare( MenuState.canSave( data.monteCarloRunning, data.unsavedChanges,
                                    data.windowOpen ),
                 data.enabled )
    }

    // canEditParameter(): !locked && parameterAvailable && !windowOpen
    // (masking MC/DC: all true, each condition false)
    function test_canEditParameter_data() {
        return [
            { tag: "available", locked: false, parameterAvailable: true,
              windowOpen: false, enabled: true },
            { tag: "locked", locked: true,
              parameterAvailable: true, windowOpen: false, enabled: false },
            { tag: "noParameter", locked: false,
              parameterAvailable: false, windowOpen: false, enabled: false },
            { tag: "windowOpen", locked: false, parameterAvailable: true,
              windowOpen: true, enabled: false }
        ]
    }

    function test_canEditParameter( data ) {
        compare( MenuState.canEditParameter( data.locked,
                                             data.parameterAvailable,
                                             data.windowOpen ),
                 data.enabled )
    }

    // canStartMonteCarlo(): outputValid && !outputLocked && !windowOpen
    // (masking MC/DC: all true, each condition false)
    function test_canStartMonteCarlo_data() {
        return [
            { tag: "available", outputValid: true, outputLocked: false,
              windowOpen: false, enabled: true },
            { tag: "outputInvalid", outputValid: false, outputLocked: false,
              windowOpen: false, enabled: false },
            { tag: "outputLocked", outputValid: true, outputLocked: true,
              windowOpen: false, enabled: false },
            { tag: "windowOpen", outputValid: true, outputLocked: false,
              windowOpen: true, enabled: false }
        ]
    }

    function test_canStartMonteCarlo( data ) {
        compare( MenuState.canStartMonteCarlo( data.outputValid,
                                               data.outputLocked,
                                               data.windowOpen ),
                 data.enabled )
    }

    // canStopMonteCarlo(): outputValid && outputLocked && !windowOpen
    // (masking MC/DC: all true, each condition false)
    function test_canStopMonteCarlo_data() {
        return [
            { tag: "available", outputValid: true, outputLocked: true,
              windowOpen: false, enabled: true },
            { tag: "outputInvalid", outputValid: false, outputLocked: true,
              windowOpen: false, enabled: false },
            { tag: "notRunning", outputValid: true, outputLocked: false,
              windowOpen: false, enabled: false },
            { tag: "windowOpen", outputValid: true, outputLocked: true,
              windowOpen: true, enabled: false }
        ]
    }

    function test_canStopMonteCarlo( data ) {
        compare( MenuState.canStopMonteCarlo( data.outputValid,
                                              data.outputLocked,
                                              data.windowOpen ),
                 data.enabled )
    }

    // canStartAllMonteCarlo(): canStartAll && !windowOpen and
    // canStopAllMonteCarlo(): monteCarloRunning && !windowOpen (masking
    // MC/DC: both true, each condition false)
    function test_canStartStopAllMonteCarlo_data() {
        return [
            { tag: "available", available: true, windowOpen: false,
              enabled: true },
            { tag: "notAvailable", available: false, windowOpen: false,
              enabled: false },
            { tag: "windowOpen", available: true, windowOpen: true,
              enabled: false }
        ]
    }

    function test_canStartStopAllMonteCarlo( data ) {
        compare( MenuState.canStartAllMonteCarlo( data.available,
                                                  data.windowOpen ),
                 data.enabled )
        compare( MenuState.canStopAllMonteCarlo( data.available,
                                                 data.windowOpen ),
                 data.enabled )
    }
}
