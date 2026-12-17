// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

import QtQuick
import QtGraphs
import Sigma

// The x-axis of a graph, with ticks in the middle and at the ends of the
// range. The labels have the digits that tell the ticks apart. When the labels
// don't fit, the axis has fewer intervals (an even number, so the tick in the
// middle stays). A label at an end that doesn't fit in the room next to the
// plot area moves inward (GraphTickLabel).
ValueAxis {
    id: control

    // The graph of the axis: its plot area gives the room for the labels
    property GraphsView graph: null
    // The width of the plot area and the room next to it, left and right
    readonly property real plotWidth:
        control.graph ? control.graph.plotArea.width : 0
    readonly property real leftRoom:
        control.graph ? control.graph.plotArea.x : 0
    readonly property real rightRoom:
        control.graph ?
            control.graph.width - control.graph.plotArea.x -
            control.graph.plotArea.width :
            0
    // The number of intervals, the significant digits of the labels and the
    // shifts of the labels at the ends
    readonly property var layout:
        control.calculateLayout( control.min, control.max, control.plotWidth,
                                 control.leftRoom, control.rightRoom )
    readonly property int intervals: control.layout.intervals
    readonly property int digits: control.layout.digits
    readonly property real leftShift: control.layout.leftShift
    readonly property real rightShift: control.layout.rightShift

    // The least and the most significant digits of a label
    readonly property int minDigits: 3
    readonly property int maxDigits: 15
    // The least space between two labels
    readonly property int labelSpacing: Properties.spacingXS
    // The font of the labels (of GraphTickLabel)
    readonly property FontMetrics labelMetrics: FontMetrics {
        font.family: Fonts.inter.font.family
        font.pixelSize: Properties.fontSizeHistogram
    }

    function calculateLayout( min, max, plotWidth, leftRoom, rightRoom ) {
        // The most intervals (from graphTickIntervals down to 2) for which
        // the labels fit, else 2
        let layout = null
        for ( let intervals = Properties.graphTickIntervals;
              intervals >= 2;
              intervals -= 2 ) {
            layout = control.layoutFor( min, max, intervals, plotWidth,
                                        leftRoom, rightRoom )
            if ( layout.fits ) {
                break
            }
        }
        return layout
    }

    function fixedDigits( min, max ) {
        // The digits of the integer part of the largest label: %g doesn't
        // use an exponent for it (at most maxDigits)
        const largest = Math.max( Math.abs( min ), Math.abs( max ) )
        if ( !( largest >= 1 ) || !isFinite( largest ) ) {
            return 0
        }
        return Math.min( Math.floor( Math.log10( largest ) ) + 1,
                         control.maxDigits )
    }

    function formatLabel( value, digits ) {
        // Like printf( "%.<digits>g" ), without the trailing zeros
        if ( value === 0 ) {
            return "0"
        }
        const exponential = value.toExponential( digits - 1 )
        const e = exponential.indexOf( "e" )
        const exponent = parseInt( exponential.slice( e + 1 ) )
        if ( exponent < -4 || exponent >= digits ) {
            const exponentDigits = Math.abs( exponent ).toString()
            return control.stripZeros( exponential.slice( 0, e ) ) + "e" +
                   ( exponent < 0 ? "-" : "+" ) +
                   ( exponentDigits.length < 2 ? "0" : "" ) + exponentDigits
        }
        return control.stripZeros( value.toFixed( digits - 1 - exponent ) )
    }

    function labelWidths( min, max, intervals, digits ) {
        // The widths of the labels of the ticks
        const interval = ( max - min ) / intervals
        const middle = ( min + max ) / 2
        const widths = []
        for ( let i = 0; i <= intervals; ++i ) {
            let value = middle + ( i - intervals / 2 ) * interval
            // A tick at 0 (GraphTickLabel)
            if ( Math.abs( value ) < interval * 1e-9 ) {
                value = 0
            }
            widths.push( control.labelMetrics.advanceWidth(
                             control.formatLabel( value, digits ) ) )
        }
        return widths
    }

    function layoutFor( min, max, intervals, plotWidth, leftRoom, rightRoom ) {
        // The digits, the widths of the labels and the shifts of the labels
        // at the ends, and whether the labels fit between the ticks. With
        // the digits of the interval %g may use an exponent ('5.000053e+07'):
        // the digits of the largest label avoid it ('50000548'), when that
        // makes the labels narrower.
        const interval = ( max - min ) / intervals
        let digits = control.significantDigits( min, max, interval )
        let widths = control.labelWidths( min, max, intervals, digits )
        const fixedDigits = control.fixedDigits( min, max )
        if ( fixedDigits > digits ) {
            const fixedWidths =
                control.labelWidths( min, max, intervals, fixedDigits )
            if ( Math.max( ...fixedWidths ) < Math.max( ...widths ) ) {
                digits = fixedDigits
                widths = fixedWidths
            }
        }
        const leftShift = Math.max( 0, widths[ 0 ] / 2 - leftRoom )
        const rightShift =
            Math.max( 0, widths[ intervals ] / 2 - rightRoom )

        // Each label ends at least labelSpacing before the next one starts
        // (a label at an end moved inward)
        const spacing = plotWidth / intervals
        let fits = plotWidth > 0
        for ( let i = 0; i < intervals && fits; ++i ) {
            const used = widths[ i ] / 2 + widths[ i + 1 ] / 2 +
                         ( i === 0 ? leftShift : 0 ) +
                         ( i + 1 === intervals ? rightShift : 0 )
            fits = used + control.labelSpacing <= spacing
        }
        return {
            intervals: intervals,
            digits: digits,
            leftShift: leftShift,
            rightShift: rightShift,
            fits: fits
        }
    }

    function significantDigits( min, max, interval ) {
        // The digits from the largest label down to the first digit of the
        // interval: the labels of neighbouring ticks differ. At least
        // minDigits, at most maxDigits.
        const largest = Math.max( Math.abs( min ), Math.abs( max ) )
        if ( !( interval > 0 ) || !isFinite( largest ) ) {
            return control.minDigits
        }
        const intervalExponent = Math.floor( Math.log10( interval ) )
        const largestExponent =
            largest > 0 ?
                Math.floor( Math.log10( largest ) ) :
                intervalExponent
        return Math.min(
            Math.max( largestExponent - intervalExponent + 1,
                      control.minDigits ),
            control.maxDigits
        )
    }

    function stripZeros( text ) {
        // Without the trailing zeros of the decimals (and the point)
        return text.indexOf( "." ) < 0 ? text : text.replace( /\.?0+$/, "" )
    }

    // A tick in the middle and at the ends. Slightly shorter, so rounding
    // doesn't put the outer ticks past the ends.
    tickInterval: ( max - min ) / control.intervals * ( 1 - 1e-12 )
    tickAnchor: ( min + max ) / 2
    labelFormat: "%." + control.digits + "g"
    gridVisible: false
    subGridVisible: false
    labelDelegate: GraphTickLabel {
        tickInterval: control.tickInterval
        min: control.min
        max: control.max
        leftShift: control.leftShift
        rightShift: control.rightShift
    }
}
