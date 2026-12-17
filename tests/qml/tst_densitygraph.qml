// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtQuick.Shapes
import QtTest
import Sigma

// Qt Quick tests of DensityGraph: showing the graph or the message, the series
// and the axes. The internal items are found by their objectName. The tests
// aim for masking MC/DC coverage of the decisions of the component: the
// comment of a test names the decision and the conditions it covers. The
// points and ranges of the curve are tested in tst_densitycurve.cpp.
//
// Not covered: the colours and fonts (the axis isn't drawn offscreen).
TestCase {
    id: testCase

    name: "DensityGraph"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        DensityGraph {
            id: densityGraph

            width: 360
            height: 160
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        densityGraph.valid = true
        densityGraph.title = "X1 [mm]"
        densityGraph.distribution = "normal"
        densityGraph.mean = 20
        densityGraph.stdDev = 0.5
        densityGraph.dof = 1
        densityGraph.dofInfinite = true
        verify( densityGraph.curve.valid )
        // Fully grown
        tryCompare( densityGraph, "growth", 1 )
    }

    function part( objectName ) {
        const item = findChild( densityGraph, objectName )
        verify( item, objectName )
        return item
    }

    // The dashed line at the estimate runs from the density down to the
    // x-axis (a full dash at the top)
    function compareEstimateLine( x, density ) {
        const line = part( "estimateLine" )
        const graph = part( "graph" )
        const area = graph.plotArea
        const axisX = graph.axisX
        const axisY = graph.axisY
        verify( line.visible )
        fuzzyCompare( line.lineX, area.x + ( x - axisX.min ) /
                      ( axisX.max - axisX.min ) * area.width, 1e-9 )
        fuzzyCompare( line.bottomY, area.y + axisY.max /
                      ( axisY.max - axisY.min ) * area.height, 1e-9 )
        fuzzyCompare( line.topY, area.y + ( axisY.max - density ) /
                      ( axisY.max - axisY.min ) * area.height, 1e-9 )
        const path = line.data[ 0 ]
        compare( path.strokeStyle, ShapePath.DashLine )
        compare( path.dashPattern.length, 2 )
        compare( path.dashPattern[ 0 ] * path.strokeWidth,
                 Properties.graphDashLength )
        compare( path.dashPattern[ 1 ] * path.strokeWidth,
                 Properties.graphDashGap )
        compare( path.startX, line.lineX )
        compare( path.startY, line.topY )
        compare( path.pathElements[ 0 ].y, line.bottomY )
    }

    // The series and the estimate line at the growth: the curve at a
    // fraction of the densities
    function compareGrowth() {
        const growth = densityGraph.growth
        const points = densityGraph.curve.points
        const upperSeries = part( "curveArea" ).upperSeries
        const curveLine = part( "curveLine" )
        for ( const i of [ 0, 50, 100 ] ) {
            fuzzyCompare( upperSeries.at( i ).y, points[ i ].y * growth, 1e-12 )
            fuzzyCompare( curveLine.at( i ).y, points[ i ].y * growth, 1e-12 )
        }
        compareEstimateLine( 20,
                             densityGraph.curve.estimateDensity * growth )
    }

    function findText( item, text ) {
        // The (internal) text item of the graph with the text
        for ( let i = 0; i < item.children.length; ++i ) {
            const child = item.children[ i ]
            if ( child instanceof Text && child.text === text ) {
                return child
            }
            const found = findText( child, text )
            if ( found ) {
                return found
            }
        }
        return null
    }

    function comparePoints( series, points ) {
        compare( series.count, points.length )
        for ( let i = 0; i < points.length; ++i ) {
            compare( series.at( i ).x, points[ i ].x )
            compare( series.at( i ).y, points[ i ].y )
        }
    }

    // ---------------------------------------------------------------- tests

    // Masking MC/DC of showGraph: valid && curve.valid. The message replaces
    // the graph.
    function test_showGraph_data() {
        return [
            { tag: "valid", valid: true, mean: 20, expected: true },
            { tag: "fieldsNotValid", valid: false, mean: 20, expected: false },
            { tag: "curveNotValid", valid: true, mean: NaN, expected: false }
        ]
    }

    function test_showGraph( data ) {
        densityGraph.valid = data.valid
        densityGraph.mean = data.mean
        compare( densityGraph.showGraph, data.expected )
        compare( part( "graph" ).visible, data.expected )
        compare( part( "invalidMessage" ).visible, !data.expected )
    }

    // The area and the curve have the points of the curve, the area runs down
    // to 0 over the same range. The mark at the estimate runs from 0 to the
    // density at the estimate, the whole height for a constant (no curve).
    function test_series_data() {
        return [
            { tag: "normal", distribution: "normal", stdDev: 0.5 },
            { tag: "uniform", distribution: "uniform", stdDev: 0.5 },
            { tag: "arcsine", distribution: "arcsine", stdDev: 0.5 },
            { tag: "constant", distribution: "none", stdDev: 0 }
        ]
    }

    function test_series( data ) {
        densityGraph.distribution = data.distribution
        densityGraph.stdDev = data.stdDev
        // Another distribution type grows again (test_regrow)
        tryCompare( densityGraph, "growth", 1 )
        const curve = densityGraph.curve
        const points = curve.points
        compare( curve.constant, data.distribution === "none" )
        const area = part( "curveArea" )
        comparePoints( area.upperSeries, points )
        comparePoints( part( "curveLine" ), points )
        if ( points.length > 0 ) {
            // Down to the x-axis
            const y = part( "graph" ).axisY.min
            verify( y < 0 )
            comparePoints( area.lowerSeries, [
                Qt.point( points[ 0 ].x, y ),
                Qt.point( points[ points.length - 1 ].x, y )
            ] )
        }
        else {
            compare( area.lowerSeries.count, 0 )
        }
        compareEstimateLine( 20, curve.estimateDensity )
        if ( curve.constant ) {
            compare( curve.estimateDensity, curve.yMax )
        }
    }

    // The series follow a changed value
    function test_seriesFollowValues() {
        const curveLine = part( "curveLine" )
        const first = curveLine.at( 0 ).x
        densityGraph.mean = 30
        compare( curveLine.at( 0 ).x, first + 10 )
        compareEstimateLine( 30, densityGraph.curve.estimateDensity )
    }

    // The x-axis has the range of the curve, the tick intervals and label
    // format of the histogram with ticks at the estimate and the ends, and
    // the title, the hidden y-axis starts 1 px below 0 (decision
    // plotHeight > 1), with the area down to it
    function test_axes() {
        const curve = densityGraph.curve
        const axisX = part( "graph" ).axisX
        compare( axisX.titleText, "X1 [mm]" )
        // The title ends at the bottom of the graph
        const title = findText( part( "graph" ), "X1 [mm]" )
        verify( title )
        const titleBottom = title.mapToItem( densityGraph, 0, title.height ).y
        verify( Math.abs( titleBottom - densityGraph.height ) <= 1,
                "title bottom " + titleBottom )
        compare( axisX.min, curve.xMin )
        compare( axisX.max, curve.xMax )
        const interval = axisX.tickInterval
        fuzzyCompare( interval, ( curve.xMax - curve.xMin ) /
                      Properties.graphTickIntervals, 1e-9 )
        // The outer ticks aren't past the ends
        const half = Properties.graphTickIntervals / 2
        verify( axisX.tickAnchor - half * interval >= axisX.min )
        verify( axisX.tickAnchor + half * interval <= axisX.max )
        compare( axisX.tickAnchor, curve.mean )
        compare( axisX.labelFormat, "%.3g" )
        // The labels are GraphTickLabels
        verify( axisX.labelDelegate )

        const graph = part( "graph" )
        // Room for half of the labels at the ends
        compare( graph.marginLeft, Properties.graphLabelMargin )
        compare( graph.marginRight, Properties.graphLabelMargin )
        const axisY = graph.axisY
        verify( !axisY.visible )
        compare( axisY.max, curve.yMax )
        verify( graph.plotHeight > 1 )
        const zero = ( 0 - axisY.min ) / ( axisY.max - axisY.min ) *
                     graph.plotHeight
        fuzzyCompare( zero, 1, 1e-9 )

        // Without a plot area (no height) the y-axis starts at 0. The area
        // follows the start of the y-axis.
        const lowerSeries = part( "curveArea" ).lowerSeries
        densityGraph.height = 0
        tryVerify( () => graph.plotHeight <= 1 )
        compare( axisY.min, 0 )
        compare( lowerSeries.at( 0 ).y, 0 )
        densityGraph.height = 160
        tryVerify( () => graph.plotHeight > 1 )
        compare( lowerSeries.at( 0 ).y, axisY.min )
    }

    // The graph grows from the x-axis when it's shown and shrinks when it's
    // hidden. Masking MC/DC of shown: showGraph &&
    // Window.visibility !== Window.Hidden.
    function test_growth_data() {
        return [
            // showGraph false
            { tag: "invalid", hideWindow: false },
            // Window.visibility !== Window.Hidden false
            { tag: "windowHidden", hideWindow: true }
        ]
    }

    function test_growth( data ) {
        // Both conditions true (init): fully grown
        verify( densityGraph.shown )
        compareGrowth()

        if ( data.hideWindow ) {
            parentWindow.hide()
        }
        else {
            densityGraph.valid = false
        }
        verify( !densityGraph.shown )
        tryCompare( densityGraph, "growth", 0 )

        if ( data.hideWindow ) {
            parentWindow.show()
            parentWindow.requestActivate()
            tryVerify( () => parentWindow.active )
        }
        else {
            densityGraph.valid = true
        }
        verify( densityGraph.shown )
        // Growing: the series follow the growth
        tryVerify( () => densityGraph.growth > 0 && densityGraph.growth < 1 )
        compareGrowth()
        tryCompare( densityGraph, "growth", 1 )
        compareGrowth()
    }

    // Another distribution type grows again from the x-axis, when the graph
    // is shown. The decisions of regrow(): distribution === grownDistribution
    // (true: another value, false: another type) and shown (true and false).
    function test_regrow_data() {
        return [
            { tag: "otherType", hideWindow: false, distribution: "uniform",
              mean: 20, regrows: true },
            { tag: "hidden", hideWindow: true, distribution: "uniform",
              mean: 20, regrows: false },
            { tag: "otherValue", hideWindow: false, distribution: "normal",
              mean: 25, regrows: false }
        ]
    }

    function test_regrow( data ) {
        if ( data.hideWindow ) {
            parentWindow.hide()
            tryCompare( densityGraph, "growth", 0 )
        }
        densityGraph.distribution = data.distribution
        densityGraph.mean = data.mean
        if ( data.regrows ) {
            verify( densityGraph.growth < 1 )
            tryCompare( densityGraph, "growth", 1 )
            compareGrowth()
        }
        else if ( data.hideWindow ) {
            wait( Properties.animationDuration * 2 )
            compare( densityGraph.growth, 0 )
            parentWindow.show()
            parentWindow.requestActivate()
            tryVerify( () => parentWindow.active )
        }
        else {
            compare( densityGraph.growth, 1 )
        }
    }
}
