// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import Sigma
import QtQuick
import QtQuick.Dialogs

// FileDialog to select the CSV file for the Monte Carlo samples. When accepted,
// the Monte Carlo simulation is started and the samples are exported to the
// selected file once the simulation has converged. A dialog shows the result
// of the export when the simulation has finished. Simultaneous simulations can
// each give a result: they're shown one after the other. A result is postponed
// while another window or dialog is open (e.g. to edit a parameter).
FileDialog {
    id: control

    // Any window or dialog other than the main window and the dialogs of this
    // component is open
    property bool otherWindowOpen: false
    // The export results that still have to be shown
    property var pendingResults: []
    // The file dialog or the dialog with the export result is open, or about
    // to be opened for the next result. Not for a postponed result.
    readonly property bool windowOpen: control.visible ||
                                       resultDialog.visible ||
                                       (
                                           pendingResults.length > 0 &&
                                           !otherWindowOpen
                                       )

    function showNextResult() {
        // Show the first pending result, unless another one is still shown or
        // it has to be postponed
        if ( control.parentWindow && !control.parentWindow.visible ) {
            // The main window has been closed: the application quits
            control.pendingResults = []
        }
        if (
            control.pendingResults.length === 0 ||
            control.visible ||
            control.otherWindowOpen ||
            resultDialog.visible
        ) {
            return
        }
        const result = control.pendingResults[ 0 ]
        resultDialog.exported = result.exported
        resultDialog.subText = result.message
        resultDialog.show()
        control.pendingResults = control.pendingResults.slice( 1 )
    }

    fileMode: FileDialog.SaveFile
    title: "Run Monte Carlo simulation and export samples"
    acceptLabel: "Run and export"
    rejectLabel: "Cancel"
    defaultSuffix: "csv"
    nameFilters: [ defaultSuffix + " (*." + defaultSuffix + ")" ]
    onAccepted: { calculation.runMonteCarlo( selectedFile ) }
    // A postponed result is shown as soon as possible. Later: another window
    // can be opened directly after one is closed.
    onVisibleChanged: { Qt.callLater( control.showNextResult ) }
    onOtherWindowOpenChanged: { Qt.callLater( control.showNextResult ) }

    Connections {
        target: calculation

        function onSampleExportFinished( exported, message ) {
            control.pendingResults = control.pendingResults.concat(
                [ { exported: exported, message: message } ]
            )
            control.showNextResult()
        }
    }

    BaseDialog {
        id: resultDialog
        objectName: "samplesResultDialog"

        property bool exported: false

        transientParent: control.parentWindow
        onVisibleChanged: {
            // In addition to the handler of BaseDialog (centering and focus).
            // Later: the click that hid the dialog must not act on the next
            // result.
            if ( !visible ) {
                Qt.callLater( control.showNextResult )
            }
        }

        errorIcon: !exported
        iconText: exported ? Properties.circleCheckIcon :
                             Properties.circleXmarkIcon
        iconColor: exported ? Properties.colorSuccess500 :
                              Properties.colorError500
        title: exported ? "Samples exported" : "Samples could not be exported"
        headerText: exported ?
                        "Monte Carlo samples exported" :
                        "Monte Carlo samples could not be exported"

        primaryButton.text: Properties.buttonTextOK
        primaryButton.onClicked: hide()

        secondaryButton.visible: false
        tertiaryButton.visible: false
    }
}
