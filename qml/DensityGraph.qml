// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Shapes
import QtGraphs
import Sigma

// Graph of the probability density function of an input parameter, with
// marks at the estimate and at the estimate ± the standard uncertainty. The
// tails outside the standard uncertainty have the color of the tails of the
// histogram (colorGraphTail). A constant only shows the mark at the
// estimate. Without valid values a message replaces the graph.
Item {
    id: control

    // An area between the curve and the x-axis, without a border (it would
    // cover the x-axis)
    component DensityArea: AreaSeries {
        borderWidth: 0
        borderColor: "transparent"
        upperSeries: LineSeries {}
        lowerSeries: LineSeries {}
    }

    // A mark: a dashed line from the curve down to the x-axis, so it starts
    // with a full dash (a LineSeries can't be dashed). It's above the areas
    // and below the curve.
    component MarkLine: Shape {
        id: markLine

        // The value and the density of the mark
        property real value: 0
        property real density: 0
        // At the same position as a tick of the x-axis at the value
        readonly property real lineX: control.xAt( markLine.value )
        readonly property real bottomY: control.yAt( 0 )
        readonly property real topY:
            control.yAt( markLine.density * control.growth )

        anchors.fill: graph

        visible: graph.visible

        ShapePath {
            strokeColor: Properties.colorStrokeStrong
            strokeWidth: Properties.graphCurveWidth
            strokeStyle: ShapePath.DashLine
            // The dashes end at their ends (not half the stroke width beyond
            // them): the top one doesn't stick out above the curve
            capStyle: ShapePath.FlatCap
            // In units of the stroke width
            dashPattern: [
                Properties.graphDashLength / strokeWidth,
                Properties.graphDashGap / strokeWidth
            ]
            fillColor: "transparent"
            startX: markLine.lineX
            startY: markLine.topY

            PathLine {
                x: markLine.lineX
                y: markLine.bottomY
            }
        }
    }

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
    // The graph is shown in a visible window: it grows from the x-axis (like
    // the histogram of the main window), also for another distribution type
    readonly property bool shown:
        control.showGraph && control.Window.visibility !== Window.Hidden
    // The fraction of the densities that is drawn
    property real growth: 0
    // The distribution type of the last regrow() (the alias distribution
    // notifies a change of any input of the curve)
    property string grownDistribution: ""

    // The position in the graph of a value of the x-axis and of a density
    function xAt( value ) {
        const area = graph.plotArea
        const axisX = graph.axisX
        return area.x + ( value - axisX.min ) / ( axisX.max - axisX.min ) *
               area.width
    }

    function yAt( density ) {
        const area = graph.plotArea
        const axisY = graph.axisY
        return area.y + ( axisY.max - density ) / ( axisY.max - axisY.min ) *
               area.height
    }

    function animateGrowth() {
        // Grow when shown, shrink when hidden (from the current growth)
        growthAnimation.stop()
        growthAnimation.to = control.shown ? 1 : 0
        growthAnimation.start()
    }

    function regrow() {
        // Grow again from the x-axis for another distribution type
        if ( control.distribution === control.grownDistribution ) {
            return
        }
        control.grownDistribution = control.distribution
        if ( control.shown ) {
            growthAnimation.stop()
            control.growth = 0
            control.animateGrowth()
        }
    }

    function updateLowerSeries() {
        // The areas run down to the x-axis (1 px below 0), without a gap
        // above it
        const y = graph.axisY.min
        for ( const area of [ lowerTailArea, uncertaintyArea,
                              upperTailArea ] ) {
            const upperSeries = area.upperSeries
            if ( upperSeries.count > 0 ) {
                area.lowerSeries.replace( [
                    Qt.point( upperSeries.at( 0 ).x, y ),
                    Qt.point( upperSeries.at( upperSeries.count - 1 ).x, y )
                ] )
            }
            else {
                area.lowerSeries.clear()
            }
        }
    }

    function updateSeries() {
        // Set the series to the points of the curve, at the growth: the areas
        // of the tails and of the estimate ± the standard uncertainty (they
        // share the points at their boundaries) and the curve itself
        const points = curve.points
        const lower = curve.uncertaintyMin
        const upper = curve.uncertaintyMax
        const grownPoints = []
        const lowerTail = []
        const uncertainty = []
        const upperTail = []
        for ( let i = 0; i < points.length; ++i ) {
            const x = points[ i ].x
            const point = Qt.point( x, points[ i ].y * control.growth )
            grownPoints.push( point )
            if ( x <= lower ) {
                lowerTail.push( point )
            }
            if ( x >= lower && x <= upper ) {
                uncertainty.push( point )
            }
            if ( x >= upper ) {
                upperTail.push( point )
            }
        }
        lowerTailArea.upperSeries.replace( lowerTail )
        uncertaintyArea.upperSeries.replace( uncertainty )
        upperTailArea.upperSeries.replace( upperTail )
        curveLine.points = grownPoints
        control.updateLowerSeries()
    }

    onDistributionChanged: { control.regrow() }
    onGrowthChanged: { control.updateSeries() }
    onShownChanged: { control.animateGrowth() }
    Component.onCompleted: { control.animateGrowth() }

    NumberAnimation {
        id: growthAnimation

        target: control
        property: "growth"
        duration: Properties.animationDuration
        easing.type: Easing.InOutQuad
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
        // Qt draws the title of the x-axis 6 px below the graph: it ends at
        // the bottom of the graph (e.g. of the column separator)
        marginBottom: 6

        // The x-axis of the graphs (GraphAxisX), with a tick at the estimate
        // (the middle of the range)
        axisX: GraphAxisX {
            objectName: "axisX"

            graph: graph
            titleText: control.title
            titleColor: Properties.colorTextWeak
            min: curve.xMin
            max: curve.xMax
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

        // The areas of the tails and of the estimate ± the standard
        // uncertainty
        DensityArea {
            id: lowerTailArea
            objectName: "lowerTailArea"

            color: Qt.alpha(
                       Properties.colorGraphTail,
                       Properties.graphAreaOpacity
                    )
        }

        DensityArea {
            id: uncertaintyArea
            objectName: "uncertaintyArea"

            color: Qt.alpha(
                       Properties.colorBrand,
                       Properties.graphAreaOpacity
                    )
        }

        DensityArea {
            id: upperTailArea
            objectName: "upperTailArea"

            color: Qt.alpha(
                       Properties.colorGraphTail,
                       Properties.graphAreaOpacity
                    )
        }

        theme: GraphsTheme {
            theme: GraphsTheme.Theme.UserDefined
            // Not Automatic: Qt then resets the colors of the axes
            // when the system switches between light and dark
            colorScheme: GraphsTheme.ColorScheme.Light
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

    // The marks at the estimate and at the estimate ± the standard
    // uncertainty (at the height 0 for a constant)
    MarkLine {
        objectName: "estimateLine"

        value: curve.mean
        density: curve.estimateDensity
    }

    MarkLine {
        objectName: "uncertaintyMinLine"

        value: curve.uncertaintyMin
        density: curve.uncertaintyMinDensity
    }

    MarkLine {
        objectName: "uncertaintyMaxLine"

        value: curve.uncertaintyMax
        density: curve.uncertaintyMaxDensity
    }

    // The curve over the marks (a LineSeries would be drawn below them)
    Shape {
        id: curveLine
        objectName: "curveLine"

        // The points of the curve at the growth, in values of the axes
        property var points: []
        readonly property int count: curveLine.points.length
        // The points in the graph
        readonly property var path: {
            const path = []
            for ( const point of curveLine.points ) {
                path.push( Qt.point( control.xAt( point.x ),
                                     control.yAt( point.y ) ) )
            }
            return path
        }

        function at( index ) {
            return curveLine.points[ index ]
        }

        anchors.fill: graph

        visible: graph.visible
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: Properties.colorBrand
            strokeWidth: Properties.graphCurveWidth
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap

            PathPolyline {
                path: curveLine.path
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
