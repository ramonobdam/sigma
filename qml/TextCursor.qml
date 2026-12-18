// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick

// The blinking cursor of a text input (cursorDelegate). 'field' is the
// TextField or TextArea it belongs to.
Rectangle {
    id: control

    required property Item field

    objectName: "textCursor"
    color: field.color
    width: 1
    visible: field.activeFocus &&
             !field.readOnly &&
             field.selectionStart === field.selectionEnd

    Connections {
        target: control.field
        function onCursorPositionChanged() {
            // keep a moving cursor visible
            control.opacity = 1
            timer.restart()
        }
    }

    Timer {
        id: timer
        running: control.field.activeFocus &&
                 !control.field.readOnly &&
                 interval !== 0
        repeat: true
        interval: Application.styleHints.cursorFlashTime / 2
        onTriggered: control.opacity = !control.opacity ? 1 : 0
        // force the cursor visible when gaining focus
        onRunningChanged: control.opacity = 1
    }
}
