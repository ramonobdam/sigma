// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import Sigma

// Qt Quick tests of IconMessage. The tests aim for masking MC/DC coverage of
// the decisions of the component: the comment of a test names the decision and
// the conditions it covers.
TestCase {
    id: testCase

    name: "IconMessage"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        IconMessage {
            id: message

            width: 200
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        message.warning = false
        message.text = "A message"
    }

    // ------------------------------------------------------------------ tests

    // The icon and the color: warning ? ... : ...
    function test_style_data() {
        return [
            { tag: "warning", warning: true, icon: Properties.warningIcon,
              color: Properties.colorWarning500 },
            { tag: "error", warning: false, icon: Properties.invalidIcon,
              color: Properties.colorError500 }
        ]
    }

    function test_style( data ) {
        message.warning = data.warning
        compare( message.icon, data.icon )
        verify( Qt.colorEqual( message.color, data.color ) )
    }

    // visible: text.length > 0 (true and false)
    function test_visible() {
        verify( message.visible )
        message.text = ""
        verify( !message.visible )
    }

    // A text that is too long is wrapped and makes the message higher
    function test_wrap() {
        compare( message.lineCount, 1 )
        const height = message.height
        message.text = "A long message ".repeat( 5 )
        verify( message.lineCount > 1 )
        verify( message.height > height )
    }
}
