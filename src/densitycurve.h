// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#ifndef DENSITYCURVE_H
#define DENSITYCURVE_H

#include "distribution.h"
#include <QList>
#include <QObject>
#include <QPointF>
#include <QString>
#include <QtQmlIntegration/qqmlintegration.h>

// The curve of the probability density function of an input parameter, for a
// graph: its points and the range of the axes. The curve follows the values
// of the input parameter (the properties distribution, mean, stdDev, dof and
// dofInfinite). A constant (the distribution none or a standard uncertainty
// of 0) has no density: the curve has no points and only marks the estimate.
// The curve also marks the estimate ± the standard uncertainty.
class DensityCurve : public QObject {
    Q_OBJECT
    QML_ELEMENT

public:
    explicit DensityCurve( QObject *parent = nullptr );

    QList<QPointF> getPoints() const;
    QString getDistribution() const;
    bool getConstant() const;
    bool getDOFInfinite() const;
    bool getValid() const;
    double getEstimateDensity() const;
    double getMean() const;
    double getStdDev() const;
    double getUncertaintyMax() const;
    double getUncertaintyMaxDensity() const;
    double getUncertaintyMin() const;
    double getUncertaintyMinDensity() const;
    double getXMax() const;
    double getXMin() const;
    double getYMax() const;
    int getDOF() const;
    void setDOF( int dof );
    void setDOFInfinite( bool dofInfinite );
    void setDistribution( const QString &distribution );
    void setMean( double mean );
    void setStdDev( double stdDev );

    // The points of the curve, from the lower to the upper end of the range
    // (normal and Student's t-distribution) or between the limits, with
    // vertical sides at the limits (distributions with limits), with points
    // at uncertaintyMin and uncertaintyMax. The density is limited to yMax
    // (the arcsine distribution is cut off at the top).
    Q_PROPERTY(
        QList<QPointF> points
        READ getPoints
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        QString distribution
        READ getDistribution
        WRITE setDistribution
        NOTIFY inputChanged
    )
    // The input parameter is a constant: the curve only marks the estimate
    Q_PROPERTY(
        bool constant
        READ getConstant
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        bool dofInfinite
        READ getDOFInfinite
        WRITE setDOFInfinite
        NOTIFY inputChanged
    )
    // The values of the input parameter give a curve: they are valid and the
    // range and density are finite
    Q_PROPERTY(
        bool valid
        READ getValid
        NOTIFY curveChanged
    )
    // The height of the mark at the estimate: the density at the estimate, or
    // yMax for a constant
    Q_PROPERTY(
        double estimateDensity
        READ getEstimateDensity
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        double mean
        READ getMean
        WRITE setMean
        NOTIFY inputChanged
    )
    Q_PROPERTY(
        double stdDev
        READ getStdDev
        WRITE setStdDev
        NOTIFY inputChanged
    )
    // The estimate + the standard uncertainty (at most the end of the
    // points) and the density there, or the estimate and 0 for a constant
    Q_PROPERTY(
        double uncertaintyMax
        READ getUncertaintyMax
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        double uncertaintyMaxDensity
        READ getUncertaintyMaxDensity
        NOTIFY curveChanged
    )
    // The estimate - the standard uncertainty (at least the start of the
    // points) and the density there, or the estimate and 0 for a constant
    Q_PROPERTY(
        double uncertaintyMin
        READ getUncertaintyMin
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        double uncertaintyMinDensity
        READ getUncertaintyMinDensity
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        double xMax
        READ getXMax
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        double xMin
        READ getXMin
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        double yMax
        READ getYMax
        NOTIFY curveChanged
    )
    Q_PROPERTY(
        int dof
        READ getDOF
        WRITE setDOF
        NOTIFY inputChanged
    )

signals:
    void curveChanged();
    void inputChanged();

private:
    struct Curve {
        QList<QPointF> points {};
        bool constant { false };
        bool valid { false };
        double estimateDensity { 0. };
        double uncertaintyMax { 0. };
        double uncertaintyMaxDensity { 0. };
        double uncertaintyMin { 0. };
        double uncertaintyMinDensity { 0. };
        double xMax { 1. };
        double xMin { 0. };
        double yMax { 1. };
    };

    // Inserts the point in the points (sorted by x), unless a point has its x
    static void insertPoint( QList<QPointF> &points, const QPointF &point );

    // Sets the range and the mark of a constant
    void setConstantCurve( Curve &curve ) const;
    // Sets the points, range and mark of a distribution with a density
    void setDensityCurve( Curve &curve, Distribution::Type distribution ) const;
    // Calculates the curve for the current values and emits curveChanged()
    void update();

    Curve mCurve;
    QString mDistribution;
    bool mDOFInfinite { true };
    double mMean { 0. };
    double mStdDev { 1. };
    int mDOF { 1 };

    // The range of the distributions without limits: the 0.1% and 99.9%
    // quantiles
    static constexpr double sLowerProbability { 0.001 };
    static constexpr double sUpperProbability { 0.999 };
    // The range of the distributions with limits: the margin beyond the
    // limits as a fraction of the half-width
    static constexpr double sLimitMargin { 0.2 };
    // The range of a constant: the margin on both sides of the estimate as a
    // fraction of the estimate, or 1 for an estimate of 0
    static constexpr double sConstantMargin { 0.1 };
    // The space above the highest density, as a fraction of it
    static constexpr double sHeadroom { 0.05 };
    // The arcsine distribution is cut off at this multiple of its lowest
    // density (at the estimate)
    static constexpr double sArcsineCutOff { 4. };
    // The density at a limit is taken this fraction of the half-width inside
    // it (the limit itself may be just outside due to rounding)
    static constexpr double sLimitInside { 1e-9 };
    // Number of intervals between the points (even: a point at the estimate)
    static constexpr int sIntervals { 200 };
};

#endif // DENSITYCURVE_H
