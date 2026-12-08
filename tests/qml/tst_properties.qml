// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of the Properties singleton: the availability of undo/redo.
// The tests aim for masking MC/DC coverage of its decisions: the comment of a
// test names the decision and the conditions it covers.
//
// Not covered: outputLocked true (only while a Monte Carlo simulation runs).
// Properties.undoRedoLocked is set by the main window, which isn't tested.
TestCase {
    id: testCase

    name: "Properties"

    // Used to make a change that can be undone
    InputParameter {
        id: fixture
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        calculation.newProject()
        Properties.undoRedoLocked = false
        verify( !calculation.canUndo )
        verify( !calculation.canRedo )
    }

    function cleanup() {
        // Properties is shared by all test files
        Properties.undoRedoLocked = false
        calculation.newProject()
    }

    function addParameter() {
        fixture.setName( "X1" )
        fixture.setUnit( "m" )
        fixture.setNominalValue( 2 )
        fixture.setStdUncertainty( 0.5 )
        fixture.setDistribution( "normal" )
        calculation.addInputParameter( fixture )
        verify( calculation.canUndo )
    }

    // ------------------------------------------------------------- undo/redo

    // canUndo: calculation.canUndo && !outputLocked && !undoRedoLocked
    // (masking MC/DC: all true, calculation.canUndo false, undoRedoLocked
    // true)
    function test_canUndo_data() {
        return [
            { tag: "available", change: true, undoRedoLocked: false,
              canUndo: true },
            { tag: "nothingToUndo", change: false, undoRedoLocked: false,
              canUndo: false },
            { tag: "locked", change: true, undoRedoLocked: true,
              canUndo: false }
        ]
    }

    function test_canUndo( data ) {
        if ( data.change ) {
            addParameter()
        }
        Properties.undoRedoLocked = data.undoRedoLocked
        compare( Properties.canUndo, data.canUndo )
    }

    // canRedo: calculation.canRedo && !outputLocked && !undoRedoLocked
    // (masking MC/DC: all true, calculation.canRedo false, undoRedoLocked
    // true)
    function test_canRedo_data() {
        return [
            { tag: "available", undone: true, undoRedoLocked: false,
              canRedo: true },
            { tag: "nothingToRedo", undone: false, undoRedoLocked: false,
              canRedo: false },
            { tag: "locked", undone: true, undoRedoLocked: true,
              canRedo: false }
        ]
    }

    function test_canRedo( data ) {
        addParameter()
        if ( data.undone ) {
            calculation.undo()
            verify( calculation.canRedo )
        }
        Properties.undoRedoLocked = data.undoRedoLocked
        compare( Properties.canRedo, data.canRedo )
    }

    // Undo becomes available again when the window is closed (unlocked)
    function test_canUndo_unlocked() {
        addParameter()
        Properties.undoRedoLocked = true
        verify( !Properties.canUndo )
        Properties.undoRedoLocked = false
        verify( Properties.canUndo )
    }
}
