// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// The label of a tick of the x-axis of a graph (the labelDelegate of a
// ValueAxis). Qt calculates the ticks with rounding errors: a tick at 0 can
// get a label like '6.94e-18'. A value that small compared to the tick
// interval is shown as 0. A label without text (the axis may create one
// before it sets the text) stays empty. The label at an end moves inward by
// the shift of its end (GraphAxisX).
Item {
    id: control

    // The formatted value of the tick, set by the axis
    property string text: ""
    // The range, the tick interval and the shifts of the labels at the ends
    // of the axis
    property real max: 1
    property real min: 0
    property real leftShift: 0
    property real rightShift: 0
    property real tickInterval: 1
    // The label is at an end: its value is within half an interval of it
    // (the labels have the digits of the interval)
    readonly property bool atMin:
        control.text.length > 0 &&
        Math.abs( Number( control.text ) - control.min ) <
        control.tickInterval / 2
    readonly property bool atMax:
        control.text.length > 0 &&
        Math.abs( Number( control.text ) - control.max ) <
        control.tickInterval / 2
    // The horizontal shift of the text from the tick
    readonly property real shift:
        control.atMin ?
            control.leftShift :
            control.atMax ? -control.rightShift : 0
    readonly property string labelText:
        control.text.length > 0 &&
        Math.abs( Number( control.text ) ) <
        control.tickInterval * control.zeroTolerance ?
            "0" :
            control.text
    // A value below this fraction of the tick interval is 0
    readonly property real zeroTolerance: 1e-9

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight

    SigmaText {
        id: label
        objectName: "label"

        anchors.centerIn: parent
        anchors.horizontalCenterOffset: control.shift

        font.pixelSize: Properties.fontSizeHistogram
        text: control.labelText
    }
}
