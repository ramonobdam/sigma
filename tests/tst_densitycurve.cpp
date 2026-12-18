// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "densitycurve.h"
#include "distribution.h"
#include "mathconstants.h"
#include <QSignalSpy>
#include <QTest>
#include <algorithm>
#include <cmath>
#include <limits>

// Unit tests for the DensityCurve class: the validity of the values, the
// range, points and height of the curve and the mark of a constant.
class tst_densitycurve : public QObject {
    Q_OBJECT

private slots:
    void defaultConstructed_isStandardNormal();

    void valid_data();
    void valid();

    void constant_data();
    void constant();

    void range_data();
    void range();

    void points_normal();
    void points_limits_data();
    void points_limits();
    void points_arcsineCutOff();

    void uncertainty_data();
    void uncertainty();

    void signals_onlyOnChange();
};

namespace {
    constexpr double notANumber { std::numeric_limits<double>::quiet_NaN() };
    constexpr double infinity { std::numeric_limits<double>::infinity() };

    void setValues(
        DensityCurve &curve,
        const QString &distribution,
        double mean,
        double stdDev,
        int dof = 1,
        bool dofInfinite = true
    ) {
        curve.setDistribution( distribution );
        curve.setMean( mean );
        curve.setStdDev( stdDev );
        curve.setDOF( dof );
        curve.setDOFInfinite( dofInfinite );
    }

    bool relativeClose( double actual, double expected, double tolerance ) {
        return std::abs( actual - expected ) <=
               tolerance * std::abs( expected );
    }
}


// The default values are the standard normal distribution
void tst_densitycurve::defaultConstructed_isStandardNormal() {
    DensityCurve curve {};
    QCOMPARE( curve.getDistribution(), QString( "normal" ) );
    QVERIFY( curve.getValid() );
    QVERIFY( !curve.getConstant() );
    const double quantile { Distribution::invCDFStandardNormal( 0.001 ) };
    QVERIFY( relativeClose( curve.getXMin(), quantile, 1e-12 ) );
    QVERIFY( relativeClose( curve.getXMax(), -quantile, 1e-12 ) );
    // 201 points and the 2 at the estimate ± the standard uncertainty
    QCOMPARE( curve.getPoints().size(), 203 );
}


// Masking MC/DC of the decision of update(): known && std::isfinite( mean ) &&
// ( none || ( stdDevValid && dofValid ) ), and of the finite range and height
void tst_densitycurve::valid_data() {
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<double>( "mean" );
    QTest::addColumn<double>( "stdDev" );
    QTest::addColumn<int>( "dof" );
    QTest::addColumn<bool>( "dofInfinite" );
    QTest::addColumn<bool>( "expected" );

    // All conditions true
    QTest::newRow( "valid" )
        << "student's t" << 1. << 2. << 3 << false << true;
    QTest::newRow( "unknownDistribution" )
        << "gamma" << 1. << 2. << 3 << false << false;
    QTest::newRow( "meanNaN" )
        << "normal" << notANumber << 2. << 1 << true << false;
    QTest::newRow( "meanInfinite" )
        << "normal" << infinity << 2. << 1 << true << false;
    // none true: the standard deviation and DOF aren't used
    QTest::newRow( "noneStdDevNaN" )
        << "none" << 1. << notANumber << 0 << false << true;
    QTest::newRow( "stdDevNaN" )
        << "normal" << 1. << notANumber << 1 << true << false;
    QTest::newRow( "stdDevNegative" )
        << "uniform" << 1. << -1. << 1 << true << false;
    QTest::newRow( "stdDevInfinite" )
        << "normal" << 1. << infinity << 1 << true << false;
    QTest::newRow( "dofZero" )
        << "student's t" << 1. << 2. << 0 << false << false;
    QTest::newRow( "dofZeroInfinite" )
        << "student's t" << 1. << 2. << 0 << true << true;
    // The upper quantile overflows
    QTest::newRow( "rangeNotFinite" )
        << "normal" << 1.7e308 << 1e307 << 1 << true << false;
}


void tst_densitycurve::valid() {
    QFETCH( QString, distribution );
    QFETCH( double, mean );
    QFETCH( double, stdDev );
    QFETCH( int, dof );
    QFETCH( bool, dofInfinite );
    QFETCH( bool, expected );

    DensityCurve curve {};
    setValues( curve, distribution, mean, stdDev, dof, dofInfinite );
    QCOMPARE( curve.getValid(), expected );
    if ( !expected ) {
        QVERIFY( curve.getPoints().isEmpty() );
        QVERIFY( !curve.getConstant() );
    }
}


// A constant (none or a standard deviation of 0) has no points, the mark at
// the estimate has the height of the graph. The range is 10% of the estimate
// on both sides, or 1 for an estimate of 0.
void tst_densitycurve::constant_data() {
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<double>( "mean" );
    QTest::addColumn<double>( "stdDev" );
    QTest::addColumn<double>( "xMin" );
    QTest::addColumn<double>( "xMax" );

    QTest::newRow( "none" ) << "none" << 20. << 0. << 18. << 22.;
    QTest::newRow( "noneNegative" ) << "none" << -20. << 0. << -22. << -18.;
    QTest::newRow( "stdDevZero" ) << "uniform" << 20. << 0. << 18. << 22.;
    QTest::newRow( "meanZero" ) << "normal" << 0. << 0. << -1. << 1.;
}


void tst_densitycurve::constant() {
    QFETCH( QString, distribution );
    QFETCH( double, mean );
    QFETCH( double, stdDev );
    QFETCH( double, xMin );
    QFETCH( double, xMax );

    DensityCurve curve {};
    setValues( curve, distribution, mean, stdDev );
    QVERIFY( curve.getValid() );
    QVERIFY( curve.getConstant() );
    QVERIFY( curve.getPoints().isEmpty() );
    QCOMPARE( curve.getXMin(), xMin );
    QCOMPARE( curve.getXMax(), xMax );
    QCOMPARE( curve.getYMax(), 1. );
    QCOMPARE( curve.getEstimateDensity(), 1. );
    // No marks at the estimate ± the standard uncertainty
    QCOMPARE( curve.getUncertaintyMin(), mean );
    QCOMPARE( curve.getUncertaintyMax(), mean );
    QCOMPARE( curve.getUncertaintyMinDensity(), 0. );
    QCOMPARE( curve.getUncertaintyMaxDensity(), 0. );
}


// The range of the distributions without limits are the 0.1% and 99.9%
// quantiles, of the distributions with limits the limits with a margin of 20%
// of the half-width
void tst_densitycurve::range_data() {
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<int>( "dof" );
    QTest::addColumn<bool>( "dofInfinite" );
    QTest::addColumn<double>( "xMin" );
    QTest::addColumn<double>( "xMax" );

    // Mean 10 and standard deviation 2
    const double z { 2. * Distribution::invCDFStandardNormal( 0.999 ) };
    const Distribution::InvCDF studentsT {
        Distribution::invCDFStudentsT( 10., 2., 5. )
    };
    const double uniform { 2. * std::sqrt( 3. ) * 1.2 };
    const double triangular { 2. * std::sqrt( 6. ) * 1.2 };
    const double arcsine { 2. * std::sqrt( 2. ) * 1.2 };
    QTest::newRow( "normal" ) << "normal" << 1 << true << 10. - z << 10. + z;
    QTest::newRow( "studentst" )
        << "student's t" << 5 << false
        << studentsT( 0.001 ) << studentsT( 0.999 );
    QTest::newRow( "studentstInfinite" )
        << "student's t" << 5 << true << 10. - z << 10. + z;
    QTest::newRow( "uniform" )
        << "uniform" << 1 << true << 10. - uniform << 10. + uniform;
    QTest::newRow( "triangular" )
        << "triangular" << 1 << true << 10. - triangular << 10. + triangular;
    QTest::newRow( "arcsine" )
        << "arcsine" << 1 << true << 10. - arcsine << 10. + arcsine;
}


void tst_densitycurve::range() {
    QFETCH( QString, distribution );
    QFETCH( int, dof );
    QFETCH( bool, dofInfinite );
    QFETCH( double, xMin );
    QFETCH( double, xMax );

    DensityCurve curve {};
    setValues( curve, distribution, 10., 2., dof, dofInfinite );
    QVERIFY( curve.getValid() );
    QVERIFY( !curve.getConstant() );
    QVERIFY2(
        relativeClose( curve.getXMin(), xMin, 1e-12 ),
        qPrintable( QString::number( curve.getXMin(), 'g', 17 ) )
    );
    QVERIFY2(
        relativeClose( curve.getXMax(), xMax, 1e-12 ),
        qPrintable( QString::number( curve.getXMax(), 'g', 17 ) )
    );
}


// The points run over the range with increasing x, with a point at the
// estimate. The graph is 25% higher than the highest density, the mark at the
// estimate has the density at the estimate.
void tst_densitycurve::points_normal() {
    DensityCurve curve {};
    setValues( curve, "normal", 10., 2. );
    const QList<QPointF> points { curve.getPoints() };
    QCOMPARE( points.size(), 203 );
    QCOMPARE( points.first().x(), curve.getXMin() );
    QCOMPARE( points.last().x(), curve.getXMax() );
    for ( qsizetype i { 1 }; i < points.size(); ++i ) {
        QVERIFY( points.at( i ).x() > points.at( i - 1 ).x() );
    }
    const double peak { 1. / ( 2. * std::sqrt( 2. * MathConstants::pi ) ) };
    // The point in the middle of the 201 (after the point at 8)
    QVERIFY( relativeClose( points.at( 101 ).x(), 10., 1e-12 ) );
    QVERIFY( relativeClose( points.at( 101 ).y(), peak, 1e-12 ) );
    // The headroom of 5% above the peak
    QVERIFY( relativeClose( curve.getYMax(), peak * 1.05, 1e-12 ) );
    QVERIFY( relativeClose( curve.getEstimateDensity(), peak, 1e-12 ) );
}


// The distributions with limits: the points run between the limits, with
// vertical sides down to the x-axis
void tst_densitycurve::points_limits_data() {
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<double>( "halfWidth" );
    QTest::addColumn<double>( "limitDensity" );

    const double uniform { 2. * std::sqrt( 3. ) };
    const double triangular { 2. * std::sqrt( 6. ) };
    QTest::newRow( "uniform" ) << "uniform" << uniform << 0.5 / uniform;
    // The density at the limits is (almost) 0: the sides have no height
    QTest::newRow( "triangular" ) << "triangular" << triangular << 0.;
}


void tst_densitycurve::points_limits() {
    QFETCH( QString, distribution );
    QFETCH( double, halfWidth );
    QFETCH( double, limitDensity );

    DensityCurve curve {};
    setValues( curve, distribution, 10., 2. );
    const QList<QPointF> points { curve.getPoints() };
    QCOMPARE( points.size(), 205 );
    const double lower { 10. - halfWidth };
    const double upper { 10. + halfWidth };
    QVERIFY( relativeClose( points.first().x(), lower, 1e-12 ) );
    QCOMPARE( points.first().y(), 0. );
    QVERIFY( relativeClose( points.last().x(), upper, 1e-12 ) );
    QCOMPARE( points.last().y(), 0. );
    const QPointF second { points.at( 1 ) };
    const QPointF secondToLast { points.at( points.size() - 2 ) };
    QCOMPARE( second.x(), points.first().x() );
    QCOMPARE( secondToLast.x(), points.last().x() );
    QVERIFY( std::abs( second.y() - limitDensity ) <= 1e-6 * curve.getYMax() );
    QVERIFY(
        std::abs( secondToLast.y() - limitDensity ) <= 1e-6 * curve.getYMax()
    );
    for ( const QPointF &point : points ) {
        QVERIFY( point.x() >= lower - 1e-12 && point.x() <= upper + 1e-12 );
        QVERIFY( point.y() <= curve.getYMax() );
    }
}


// The arcsine distribution is infinite at its limits: the graph is 4 times
// the density at the estimate and the curve is cut off at that height
void tst_densitycurve::points_arcsineCutOff() {
    DensityCurve curve {};
    setValues( curve, "arcsine", 10., 2. );
    const double halfWidth { 2. * std::sqrt( 2. ) };
    const double estimateDensity { 1. / ( MathConstants::pi * halfWidth ) };
    QVERIFY(
        relativeClose( curve.getYMax(), 4. * estimateDensity, 1e-12 )
    );
    QVERIFY(
        relativeClose( curve.getEstimateDensity(), estimateDensity, 1e-12 )
    );
    const QList<QPointF> points { curve.getPoints() };
    QCOMPARE( points.size(), 205 );
    QCOMPARE( points.first().y(), 0. );
    QCOMPARE( points.at( 1 ).y(), curve.getYMax() );
    QCOMPARE( points.at( points.size() - 2 ).y(), curve.getYMax() );
    QCOMPARE( points.last().y(), 0. );
    for ( const QPointF &point : points ) {
        QVERIFY( std::isfinite( point.y() ) );
        QVERIFY( point.y() <= curve.getYMax() );
    }
}


// The estimate ± the standard uncertainty and the densities there (limited
// to yMax), with points of the curve at both. The points stay sorted.
void tst_densitycurve::uncertainty_data() {
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<bool>( "dofInfinite" );

    QTest::newRow( "normal" ) << "normal" << true;
    QTest::newRow( "studentsT" ) << "student's t" << false;
    QTest::newRow( "uniform" ) << "uniform" << true;
    QTest::newRow( "triangular" ) << "triangular" << true;
    QTest::newRow( "arcsine" ) << "arcsine" << true;
}


void tst_densitycurve::uncertainty() {
    QFETCH( QString, distribution );
    QFETCH( bool, dofInfinite );

    DensityCurve curve {};
    setValues( curve, distribution, 10., 2., 5, dofInfinite );
    QVERIFY( curve.getValid() );
    QCOMPARE( curve.getUncertaintyMin(), 8. );
    QCOMPARE( curve.getUncertaintyMax(), 12. );

    Distribution::Type type {};
    QVERIFY( Distribution::stringToDistribution( distribution, type ) );
    const Distribution::PDF pdf {
        Distribution::getPDF( type, 10., 2., 5, dofInfinite )
    };
    const double yMax { curve.getYMax() };
    QVERIFY( relativeClose( curve.getUncertaintyMinDensity(),
                            std::min( pdf( 8. ), yMax ), 1e-12 ) );
    QVERIFY( relativeClose( curve.getUncertaintyMaxDensity(),
                            std::min( pdf( 12. ), yMax ), 1e-12 ) );

    const QList<QPointF> points { curve.getPoints() };
    QVERIFY( points.contains(
        QPointF( 8., curve.getUncertaintyMinDensity() ) ) );
    QVERIFY( points.contains(
        QPointF( 12., curve.getUncertaintyMaxDensity() ) ) );
    for ( qsizetype i { 1 }; i < points.size(); ++i ) {
        QVERIFY( points.at( i ).x() >= points.at( i - 1 ).x() );
    }
}


// A changed value emits inputChanged() and curveChanged(), the same value
// (also NaN) emits nothing
void tst_densitycurve::signals_onlyOnChange() {
    DensityCurve curve {};
    QSignalSpy inputSpy( &curve, &DensityCurve::inputChanged );
    QSignalSpy curveSpy( &curve, &DensityCurve::curveChanged );
    setValues( curve, "normal", 0., 1., 1, true );
    QCOMPARE( inputSpy.count(), 0 );
    QCOMPARE( curveSpy.count(), 0 );

    setValues( curve, "uniform", notANumber, 2., 3, false );
    QCOMPARE( inputSpy.count(), 5 );
    QCOMPARE( curveSpy.count(), 5 );
    curve.setMean( notANumber );
    curve.setStdDev( 2. );
    QCOMPARE( inputSpy.count(), 5 );

    curve.setStdDev( notANumber );
    curve.setStdDev( notANumber );
    QCOMPARE( inputSpy.count(), 6 );
    QCOMPARE( curveSpy.count(), 6 );
}


QTEST_GUILESS_MAIN( tst_densitycurve )
#include "tst_densitycurve.moc"
