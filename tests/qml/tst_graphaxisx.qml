// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtTest
import QtGraphs
import Sigma

// Qt Quick tests of GraphAxisX. The tests aim for masking MC/DC coverage of
// the decisions of the component: the comment of a test names the decision and
// the conditions it covers.
TestCase {
    id: testCase

    name: "GraphAxisX"
    when: windowShown

    ParentWindow {
        id: parentWindow

        visible: true

        GraphsView {
            id: graph

            width: 360
            height: 160
            marginLeft: Properties.graphLabelMargin
            marginRight: Properties.graphLabelMargin
            marginTop: 0
            marginBottom: 0

            axisX: GraphAxisX {
                id: axis

                graph: graph
                min: 0
                max: 1
            }

            axisY: ValueAxis {
                min: 0
                max: 1
                visible: false
            }

            LineSeries {
                XYPoint { x: 0; y: 0 }
                XYPoint { x: 1; y: 1 }
            }
        }
    }

    // ---------------------------------------------------------------- helpers

    function init() {
        graph.width = 360
        setRange( 0, 1 )
    }

    function setRange( min, max ) {
        axis.min = min
        axis.max = max
        tryVerify( () => axis.plotWidth > 0 )
    }

    function labelWidth( value ) {
        return axis.labelMetrics.advanceWidth(
                   axis.formatLabel( value, axis.digits ) )
    }

    // ------------------------------------------------------------------ tests

    // Like printf( "%.<digits>g" ): the exponent for an exponent below -4 or
    // from the digits on (exponent < -4 || exponent >= digits), without
    // trailing zeros
    function test_formatLabel_data() {
        return [
            { tag: "zero", value: 0, digits: 3, expected: "0" },
            { tag: "integer", value: 1021.3, digits: 4, expected: "1021" },
            { tag: "decimals", value: 0.0299, digits: 3,
              expected: "0.0299" },
            { tag: "trailingZeros", value: 19.5, digits: 4,
              expected: "19.5" },
            { tag: "negative", value: -0.5, digits: 3, expected: "-0.5" },
            // exponent >= digits
            { tag: "largeExponent", value: 1234567, digits: 3,
              expected: "1.23e+06" },
            { tag: "fixedLarge", value: 50000548.2, digits: 8,
              expected: "50000548" },
            // exponent < -4
            { tag: "smallExponent", value: 0.00001234, digits: 3,
              expected: "1.23e-05" },
            { tag: "fixedSmall", value: 0.0001234, digits: 3,
              expected: "0.000123" },
            { tag: "roundExponent", value: 1e-9, digits: 3,
              expected: "1e-09" },
            { tag: "longExponent", value: 1.5e100, digits: 3,
              expected: "1.5e+100" }
        ]
    }

    function test_formatLabel( data ) {
        compare( axis.formatLabel( data.value, data.digits ), data.expected )
    }

    // The digits from the largest label down to the first digit of the
    // interval, from minDigits to maxDigits. Masking MC/DC of
    // !( interval > 0 ) || !isFinite( largest ) and largest > 0.
    function test_significantDigits_data() {
        return [
            { tag: "interval", min: 1021, max: 1027, interval: 1,
              expected: 4 },
            { tag: "largeValues", min: 50000533, max: 50000713,
              interval: 45, expected: 7 },
            { tag: "minDigits", min: -0.09, max: 0.09, interval: 0.03,
              expected: 3 },
            { tag: "maxDigits", min: 1e20, max: 1e20 + 1e6, interval: 1e-5,
              expected: 15 },
            // largest > 0 false
            { tag: "zeroRange", min: 0, max: 0, interval: 1, expected: 3 },
            // !( interval > 0 ) true
            { tag: "noInterval", min: 1, max: 1, interval: 0, expected: 3 },
            // !isFinite( largest ) true
            { tag: "infinite", min: 0, max: Infinity, interval: 1,
              expected: 3 }
        ]
    }

    function test_significantDigits( data ) {
        compare( axis.significantDigits( data.min, data.max, data.interval ),
                 data.expected )
    }

    // The digits of the integer part of the largest label, at most
    // maxDigits. Masking MC/DC of !( largest >= 1 ) || !isFinite( largest ).
    function test_fixedDigits_data() {
        return [
            { tag: "integerPart", min: 50000533, max: 50000713,
              expected: 8 },
            { tag: "negative", min: -1234.5, max: -1000, expected: 4 },
            { tag: "maxDigits", min: 0, max: 1e20, expected: 15 },
            // !( largest >= 1 ) true
            { tag: "belowOne", min: -0.5, max: 0.5, expected: 0 },
            // !isFinite( largest ) true
            { tag: "infinite", min: 0, max: Infinity, expected: 0 }
        ]
    }

    function test_fixedDigits( data ) {
        compare( axis.fixedDigits( data.min, data.max ), data.expected )
    }

    // The layout of the labels in the graph: all intervals when the labels
    // fit, otherwise fewer (6, 4, 2), the fixed notation when it's narrower
    // (fixedDigits > digits && narrower) and the shifts of the labels at
    // the ends that don't fit next to the plot area
    function test_layout_data() {
        return [
            // All intervals, the digits of the interval
            { tag: "allIntervals", min: 1021, max: 1027, width: 360,
              intervals: 6, digits: 4 },
            // fixedDigits > digits and narrower: 8 digits instead of 7, and
            // fewer intervals
            { tag: "fixedNotation", min: 50000533, max: 50000713,
              width: 360, intervals: 4, digits: 8 },
            // fixedDigits > digits, not narrower: '1.2e+08' (4 intervals)
            { tag: "exponent", min: 1e8, max: 1.6e8, width: 360,
              intervals: 4, digits: 3 },
            // fixedDigits > digits false (below 1)
            { tag: "belowOne", min: -0.09, max: 0.09, width: 360,
              intervals: 6, digits: 3 },
            // Even 2 intervals don't fit: 2
            { tag: "noFit", min: 50000533, max: 50000713, width: 120,
              intervals: 2, digits: 8 }
        ]
    }

    function test_layout( data ) {
        graph.width = data.width
        setRange( data.min, data.max )
        compare( axis.intervals, data.intervals )
        compare( axis.digits, data.digits )
        compare( axis.labelFormat, "%." + data.digits + "g" )
        compare( axis.layout.fits, data.tag !== "noFit" )

        // A tick in the middle and at the ends
        compare( axis.tickAnchor, ( data.min + data.max ) / 2 )
        const interval = axis.tickInterval
        fuzzyCompare( interval, ( data.max - data.min ) / data.intervals,
                      1e-9 * interval )
        const half = data.intervals / 2
        verify( axis.tickAnchor - half * interval >= axis.min )
        verify( axis.tickAnchor + half * interval <= axis.max )

        // A label at an end moves inward as far as it doesn't fit next to
        // the plot area
        compare( axis.leftRoom, Properties.graphLabelMargin )
        compare( axis.rightRoom, Properties.graphLabelMargin )
        fuzzyCompare( axis.leftShift,
                      Math.max( 0, labelWidth( data.min ) / 2 -
                                   axis.leftRoom ), 1e-9 )
        fuzzyCompare( axis.rightShift,
                      Math.max( 0, labelWidth( data.max ) / 2 -
                                   axis.rightRoom ), 1e-9 )
    }

    // The labels at the ends of the large values move inward, the short
    // labels don't (Math.max( 0, ... ))
    function test_shifts() {
        setRange( 50000533, 50000713 )
        verify( axis.leftShift > 0 )
        verify( axis.rightShift > 0 )
        setRange( 1021, 1027 )
        compare( axis.leftShift, 0 )
        compare( axis.rightShift, 0 )
    }
}
