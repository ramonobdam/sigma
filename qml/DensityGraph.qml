// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Shapes
import QtGraphs
import Sigma

// Graph of the probability density function of an input parameter, with a
// mark at the estimate. A constant only shows the mark. Without valid values
// a message replaces the graph.
Item {
    id: control

    // The values of the input fields are acceptable
    property bool valid: true
    property alias curve: curve
    property alias distribution: curve.distribution
    property alias dof: curve.dof
    property alias dofInfinite: curve.dofInfinite
    property alias mean: curve.mean
    property alias stdDev: curve.stdDev
    // Title of the x-axis
    property string title: ""
    readonly property bool showGraph: control.valid && curve.valid

    function updateLowerSeries() {
        // The area runs down to the x-axis (1 px below 0), without a gap
        // above it
        const points = curve.points
        if ( points.length > 0 ) {
            const y = graph.axisY.min
            lowerSeries.replace( [
                Qt.point( points[ 0 ].x, y ),
                Qt.point( points[ points.length - 1 ].x, y )
            ] )
        }
        else {
            lowerSeries.clear()
        }
    }

    function updateSeries() {
        // Set the series to the points of the curve: the area between the
        // curve and the x-axis and the curve itself
        const points = curve.points
        upperSeries.replace( points )
        curveLine.replace( points )
        control.updateLowerSeries()
    }

    DensityCurve {
        id: curve

        onCurveChanged: { control.updateSeries() }
        Component.onCompleted: { control.updateSeries() }
    }

    GraphsView {
        id: graph
        objectName: "graph"

        readonly property real plotHeight: graph.plotArea.height

        anchors.fill: parent

        visible: control.showGraph
        // Room for half of the labels at the ends of the x-axis
        marginLeft: Properties.graphLabelMargin
        marginRight: Properties.graphLabelMargin
        marginTop: Properties.spacingXS
        marginBottom: 0

        axisX: ValueAxis {
            id: axisX
            objectName: "axisX"

            titleText: control.title
            titleColor: Properties.colorTextWeak
            min: curve.xMin
            max: curve.xMax
            // The intervals of the histogram, from a tick at the estimate (the
            // middle of the range, e.g. exactly 0) to ticks at the ends (for
            // an even number of intervals). Slightly shorter, so rounding
            // doesn't put the outer ticks past the ends.
            tickInterval: (max - min) / Properties.graphTickIntervals *
                          ( 1 - 1e-12 )
            tickAnchor: curve.mean
            gridVisible: false
            subGridVisible: false
            // The format of the histogram
            labelFormat: "%.3g"
            labelDelegate: GraphTickLabel {
                tickInterval: axisX.tickInterval
            }
            titleFont.family: Fonts.inter.font.family
            titleFont.pixelSize: Properties.fontSizeBody
        }

        axisY: ValueAxis {
            objectName: "axisY"

            // 1 px below 0, so the curve stays above the x-axis (like the bars
            // of the histogram)
            min: graph.plotHeight > 1 ?
                     -curve.yMax / ( graph.plotHeight - 1 ) :
                     0
            max: curve.yMax
            visible: false
            onMinChanged: { control.updateLowerSeries() }
            gridVisible: false
            subGridVisible: false
        }

        // The area without a border (it would cover the x-axis), the curve as
        // a separate line
        AreaSeries {
            objectName: "curveArea"

            color: Qt.alpha(
                       Properties.colorBrand,
                       Properties.graphAreaOpacity
                    )
            borderWidth: 0
            borderColor: "transparent"
            upperSeries: LineSeries {
                id: upperSeries
            }
            lowerSeries: LineSeries {
                id: lowerSeries
            }
        }

        LineSeries {
            id: curveLine
            objectName: "curveLine"

            color: Properties.colorBrand
            width: Properties.graphCurveWidth
        }

        theme: GraphsTheme {
            theme: GraphsTheme.Theme.UserDefined
            colorStyle: GraphsTheme.ColorStyle.Uniform
            backgroundVisible: false
            plotAreaBackgroundVisible: false

            // The same x-axis as the histogram of the main window
            axisX.labelTextColor: Properties.colorTextWeak
            axisX.mainColor: Properties.colorStrokeStrong
            axisX.mainWidth: Properties.borderWidth
            axisX.subColor: Properties.colorStrokeStrong
            axisXLabelFont.family: Fonts.inter.font.family
            axisXLabelFont.pixelSize: Properties.fontSizeHistogram
            axisY.mainColor: "transparent"
        }
    }

    // The mark at the estimate: a dashed line from the curve down to the
    // x-axis, so it starts with a full dash (a LineSeries can't be dashed)
    Shape {
        id: estimateLine
        objectName: "estimateLine"

        readonly property rect plotArea: graph.plotArea
        // At the same position as the tick of the x-axis at the estimate
        readonly property real lineX:
            plotArea.x + ( curve.mean - graph.axisX.min ) /
            ( graph.axisX.max - graph.axisX.min ) * plotArea.width
        readonly property real bottomY: yAt( 0 )
        readonly property real topY: yAt( curve.estimateDensity )

        function yAt( density ) {
            const axisY = graph.axisY
            return plotArea.y + ( axisY.max - density ) /
                   ( axisY.max - axisY.min ) * plotArea.height
        }

        anchors.fill: graph

        visible: graph.visible

        ShapePath {
            strokeColor: Properties.colorStrokeStrong
            strokeWidth: Properties.graphCurveWidth
            strokeStyle: ShapePath.DashLine
            // In units of the stroke width
            dashPattern: [
                Properties.graphDashLength / strokeWidth,
                Properties.graphDashGap / strokeWidth
            ]
            fillColor: "transparent"
            startX: estimateLine.lineX
            startY: estimateLine.topY

            PathLine {
                x: estimateLine.lineX
                y: estimateLine.bottomY
            }
        }
    }

    SigmaText {
        id: invalidMessage
        objectName: "invalidMessage"

        anchors.centerIn: parent
        width: parent.width

        visible: !control.showGraph
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: Properties.colorTextWeak
        text: "Enter valid values to show the distribution"
    }
}
