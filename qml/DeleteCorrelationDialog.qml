// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import Sigma

// Dialog component to delete a correlation
BaseDialog {
    id: control

    property string references
    property string paramA
    property string paramB

    function deleteAndHide() {
        // Remove the correlation and hide the window
        calculation.removeCorrelation()
        hide()
    }

    onVisibleChanged: {
        // In addition to the handler of BaseDialog (centering and focus)
        if ( visible ) {
            correlation.setToSelected()
            paramA = correlation.getInputParameterNameA()
            paramB = correlation.getInputParameterNameB()
            references = calculation.getSelectedCorrelationReferences()
        }
    }

    title: "Delete correlation"
    headerText:
        "Do you want to delete the correlation between input parameters " +
        paramA +
        " and " +
        paramB +
        "?"
    subText: references.length > 0 ?
                 "The correlation is detected in " + references :
                 (
                     "The correlation is currently not detected in any (valid) "
                   + "output parameter"
                 )

    primaryButton.text: Properties.buttonTextDelete
    primaryButton.onClicked: { control.deleteAndHide() }
    primaryButton.KeyNavigation.tab: secondaryButton
    primaryButton.KeyNavigation.backtab: secondaryButton

    secondaryButton.KeyNavigation.tab: primaryButton
    secondaryButton.KeyNavigation.backtab: primaryButton

    tertiaryButton.visible: false

    Correlation {
        id: correlation
    }
}
