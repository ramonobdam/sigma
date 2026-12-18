// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// The context menu to edit the text of a text input. 'field' is the TextField
// or TextArea it belongs to.
BaseContextMenu {
    id: control

    required property Item field

    width: Properties.contextMenuWidthTextField

    ContextMenuItem {
        objectName: "undoItem"
        enabled: control.field.canUndo
        text: "Undo"
        onTriggered: control.field.undo()
    }

    ContextMenuItem {
        objectName: "redoItem"
        enabled: control.field.canRedo
        text: "Redo"
        onTriggered: control.field.redo()
    }

    Rectangle {
        height: Properties.borderWidth
        color: Properties.colorStrokeWeak
    }

    ContextMenuItem {
        objectName: "cutItem"
        enabled: control.field.selectedText.length > 0
        text: "Cut"
        onTriggered: control.field.cut()
    }

    ContextMenuItem {
        objectName: "copyItem"
        enabled: control.field.selectedText.length > 0
        text: "Copy"
        onTriggered: control.field.copy()
    }

    ContextMenuItem {
        objectName: "pasteItem"
        enabled: control.field.canPaste
        text: "Paste"
        onTriggered: control.field.paste()
    }

    ContextMenuItem {
        objectName: "deleteItem"
        enabled: control.field.selectedText.length > 0
        text: "Delete"
        onTriggered: {
            // delete the selected characters
            control.field.remove(
                        control.field.selectionStart,
                        control.field.selectionEnd
            )
        }
    }

    Rectangle {
        height: Properties.borderWidth
        color: Properties.colorStrokeWeak
    }

    ContextMenuItem {
        objectName: "selectAllItem"
        enabled: control.field.text.length > 0
        text: "Select All"
        onTriggered: control.field.selectAll()
    }
}
