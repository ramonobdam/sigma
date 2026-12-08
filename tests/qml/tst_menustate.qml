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

    // canOpen(): !outputLocked && !windowOpen (masking MC/DC: all true, each
    // condition false)
    function test_canOpen_data() {
        return [
            { tag: "available", outputLocked: false, windowOpen: false,
              enabled: true },
            { tag: "outputLocked", outputLocked: true, windowOpen: false,
              enabled: false },
            { tag: "windowOpen", outputLocked: false, windowOpen: true,
              enabled: false }
        ]
    }

    function test_canOpen( data ) {
        compare( MenuState.canOpen( data.outputLocked, data.windowOpen ),
                 data.enabled )
    }

    // canSave(): !outputLocked && unsavedChanges && !windowOpen (masking
    // MC/DC: all true, each condition false)
    function test_canSave_data() {
        return [
            { tag: "available", outputLocked: false, unsavedChanges: true,
              windowOpen: false, enabled: true },
            { tag: "outputLocked", outputLocked: true, unsavedChanges: true,
              windowOpen: false, enabled: false },
            { tag: "noUnsavedChanges", outputLocked: false,
              unsavedChanges: false, windowOpen: false, enabled: false },
            { tag: "windowOpen", outputLocked: false, unsavedChanges: true,
              windowOpen: true, enabled: false }
        ]
    }

    function test_canSave( data ) {
        compare( MenuState.canSave( data.outputLocked, data.unsavedChanges,
                                    data.windowOpen ),
                 data.enabled )
    }

    // canEditParameter(): !outputLocked && parameterAvailable && !windowOpen
    // (masking MC/DC: all true, each condition false)
    function test_canEditParameter_data() {
        return [
            { tag: "available", outputLocked: false, parameterAvailable: true,
              windowOpen: false, enabled: true },
            { tag: "outputLocked", outputLocked: true,
              parameterAvailable: true, windowOpen: false, enabled: false },
            { tag: "noParameter", outputLocked: false,
              parameterAvailable: false, windowOpen: false, enabled: false },
            { tag: "windowOpen", outputLocked: false, parameterAvailable: true,
              windowOpen: true, enabled: false }
        ]
    }

    function test_canEditParameter( data ) {
        compare( MenuState.canEditParameter( data.outputLocked,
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
}
