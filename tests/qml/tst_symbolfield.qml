// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of SymbolField: the default symbols of its popup. The symbols
// for units are tested in tst_symbolcombobox.qml.
TestCase {
    id: testCase

    name: "SymbolField"

    SymbolField {
        id: symbolField
    }

    // ---------------------------------------------------------------- tests

    // The Greek letters in the order of the alphabet, each once. Omicron,
    // final sigma and the capitals that look like Latin letters are left out.
    function test_symbols() {
        compare( symbolField.symbols,
                 "αβγδεζηθικλμνξπρστυφχψω" + "ΓΔΘΛΞΠΣΦΨΩ" )
    }

    // The popup has a button for each symbol, in full rows
    function test_buttons() {
        const symbols = symbolField.symbols
        compare( symbolField.buttonList.count, symbols.length )
        for ( let i = 0; i < symbols.length; ++i ) {
            compare( symbolField.buttonList.get( i ).buttonText, symbols[ i ] )
            compare( symbolField.buttonList.get( i ).symbol, symbols[ i ] )
        }
        compare( symbols.length % symbolField.columns, 0 )
    }
}
