// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// Fades a color when it changes, e.g. when a control is hovered
Behavior {
    ColorAnimation {
        duration: Properties.animationDuration
        easing.type: Easing.InOutQuad
    }
}
