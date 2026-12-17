// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "densitycurve.h"
#include <algorithm>
#include <cmath>


DensityCurve::DensityCurve( QObject *parent )
    :   QObject( parent ),
        mDistribution { Distribution::distributionToString(
            Distribution::defaultType
        ) }
{
    update();
}


QList<QPointF> DensityCurve::getPoints() const {
    return mCurve.points;
}


QString DensityCurve::getDistribution() const {
    return mDistribution;
}


bool DensityCurve::getConstant() const {
    return mCurve.constant;
}


bool DensityCurve::getDOFInfinite() const {
    return mDOFInfinite;
}


bool DensityCurve::getValid() const {
    return mCurve.valid;
}


double DensityCurve::getEstimateDensity() const {
    return mCurve.estimateDensity;
}


double DensityCurve::getMean() const {
    return mMean;
}


double DensityCurve::getStdDev() const {
    return mStdDev;
}


double DensityCurve::getUncertaintyMax() const {
    return mCurve.uncertaintyMax;
}


double DensityCurve::getUncertaintyMaxDensity() const {
    return mCurve.uncertaintyMaxDensity;
}


double DensityCurve::getUncertaintyMin() const {
    return mCurve.uncertaintyMin;
}


double DensityCurve::getUncertaintyMinDensity() const {
    return mCurve.uncertaintyMinDensity;
}


double DensityCurve::getXMax() const {
    return mCurve.xMax;
}


double DensityCurve::getXMin() const {
    return mCurve.xMin;
}


double DensityCurve::getYMax() const {
    return mCurve.yMax;
}


int DensityCurve::getDOF() const {
    return mDOF;
}


void DensityCurve::setDOF( int dof ) {
    if ( dof != mDOF ) {
        mDOF = dof;
        emit inputChanged();
        update();
    }
}


void DensityCurve::setDOFInfinite( bool dofInfinite ) {
    if ( dofInfinite != mDOFInfinite ) {
        mDOFInfinite = dofInfinite;
        emit inputChanged();
        update();
    }
}


void DensityCurve::setDistribution( const QString &distribution ) {
    if ( distribution != mDistribution ) {
        mDistribution = distribution;
        emit inputChanged();
        update();
    }
}


void DensityCurve::setMean( double mean ) {
    // NaN never equals itself: two NaNs are the same value here
    const bool same {
        mean == mMean || ( std::isnan( mean ) && std::isnan( mMean ) )
    };
    if ( !same ) {
        mMean = mean;
        emit inputChanged();
        update();
    }
}


void DensityCurve::setStdDev( double stdDev ) {
    const bool same {
        stdDev == mStdDev || ( std::isnan( stdDev ) && std::isnan( mStdDev ) )
    };
    if ( !same ) {
        mStdDev = stdDev;
        emit inputChanged();
        update();
    }
}


void DensityCurve::insertPoint( QList<QPointF> &points, const QPointF &point ) {
    const auto position {
        std::lower_bound(
            points.begin(),
            points.end(),
            point.x(),
            []( const QPointF &p, double x ) { return p.x() < x; }
        )
    };
    if ( position == points.end() || position->x() != point.x() ) {
        points.insert( position, point );
    }
}


void DensityCurve::setConstantCurve( Curve &curve ) const {
    const double margin {
        mMean == 0. ? 1. : std::abs( mMean ) * sConstantMargin
    };
    curve.constant = true;
    curve.xMin = mMean - margin;
    curve.xMax = mMean + margin;
    curve.yMax = 1.;
    curve.estimateDensity = curve.yMax;
    curve.uncertaintyMin = mMean;
    curve.uncertaintyMax = mMean;
}


void DensityCurve::setDensityCurve(
    Curve &curve,
    Distribution::Type distribution
) const {
    const Distribution::PDF pdf {
        Distribution::getPDF( distribution, mMean, mStdDev, mDOF, mDOFInfinite )
    };

    // The points run between the limits or the quantiles
    const double halfWidthFactor {
        Distribution::halfWidthFactor( distribution )
    };
    const bool limits { std::isfinite( halfWidthFactor ) };
    double lower {};
    double upper {};
    if ( limits ) {
        const double halfWidth { mStdDev * halfWidthFactor };
        lower = mMean - halfWidth;
        upper = mMean + halfWidth;
        curve.xMin = lower - halfWidth * sLimitMargin;
        curve.xMax = upper + halfWidth * sLimitMargin;
    }
    else {
        const Distribution::InvCDF invCDF {
            Distribution::getInvCDF(
                distribution,
                mMean,
                mStdDev,
                mDOF,
                mDOFInfinite
            )
        };
        lower = invCDF( sLowerProbability );
        upper = invCDF( sUpperProbability );
        curve.xMin = lower;
        curve.xMax = upper;
    }

    QList<QPointF> points {};
    points.reserve( sIntervals + 5 );
    for ( int i { 0 }; i <= sIntervals; ++i ) {
        double x { lower + ( upper - lower ) * i / sIntervals };
        double xDensity { x };
        if ( i == 0 || i == sIntervals ) {
            x = i == 0 ? lower : upper;
            // The density just inside the limit (or the quantile)
            xDensity = x + ( mMean - x ) * sLimitInside;
        }
        points.append( QPointF( x, pdf( xDensity ) ) );
    }

    // The highest density gives the height of the graph. The arcsine
    // distribution is infinite at its limits: it's cut off.
    const double estimateDensity { pdf( mMean ) };
    if ( distribution == Distribution::Type::arcsine ) {
        curve.yMax = estimateDensity * sArcsineCutOff;
    }
    else {
        double maxDensity { 0. };
        for ( const QPointF &point : points ) {
            maxDensity = std::max( maxDensity, point.y() );
        }
        curve.yMax = maxDensity * ( 1. + sHeadroom );
    }
    for ( QPointF &point : points ) {
        point.setY( std::min( point.y(), curve.yMax ) );
    }

    // The estimate ± the standard uncertainty, within the points
    curve.uncertaintyMin = std::max( mMean - mStdDev, lower );
    curve.uncertaintyMax = std::min( mMean + mStdDev, upper );
    curve.uncertaintyMinDensity =
        std::min( pdf( curve.uncertaintyMin ), curve.yMax );
    curve.uncertaintyMaxDensity =
        std::min( pdf( curve.uncertaintyMax ), curve.yMax );
    insertPoint(
        points,
        QPointF( curve.uncertaintyMin, curve.uncertaintyMinDensity )
    );
    insertPoint(
        points,
        QPointF( curve.uncertaintyMax, curve.uncertaintyMaxDensity )
    );

    // Vertical sides at the limits, down to the x-axis (of no height for the
    // triangular distribution)
    if ( limits ) {
        points.prepend( QPointF( lower, 0. ) );
        points.append( QPointF( upper, 0. ) );
    }

    curve.points = points;
    curve.estimateDensity = std::min( estimateDensity, curve.yMax );
}


void DensityCurve::update() {
    Curve curve {};
    Distribution::Type distribution { Distribution::defaultType };
    const bool known {
        Distribution::stringToDistribution( mDistribution, distribution )
    };
    const bool none { distribution == Distribution::Type::none };
    const bool stdDevValid { std::isfinite( mStdDev ) && mStdDev >= 0. };
    const bool dofValid { mDOFInfinite || mDOF >= 1 };
    curve.valid = known &&
                  std::isfinite( mMean ) &&
                  ( none || ( stdDevValid && dofValid ) );
    if ( curve.valid ) {
        if ( none || mStdDev == 0. ) {
            setConstantCurve( curve );
        }
        else {
            setDensityCurve( curve, distribution );
        }
        // Extreme values can give a range or density that isn't finite
        curve.valid = std::isfinite( curve.xMin ) &&
                      std::isfinite( curve.xMax ) &&
                      curve.xMax > curve.xMin &&
                      std::isfinite( curve.yMax ) &&
                      curve.yMax > 0.;
    }
    if ( !curve.valid ) {
        curve = Curve {};
    }
    mCurve = curve;
    emit curveChanged();
}
