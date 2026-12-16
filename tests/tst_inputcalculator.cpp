// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "distribution.h"
#include "inputcalculator.h"
#include "settings.h"
#include "stringutils.h"
#include <QSignalSpy>
#include <QTest>
#include <cmath>
#include <limits>

// Unit tests for the InputCalculator class: the values of an input parameter
// from readings, a half-width, limits or an expanded uncertainty, and reading
// the numbers of the readings.
class tst_inputcalculator : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();

    void defaultConstructed_hasNoResult();

    void readings_GUMExample();
    void readings_equalReadingsGiveZeroUncertainty();
    void readings_largeOffsetKeepsAccuracy();
    void readings_fewReadings_data();
    void readings_fewReadings();
    void readings_separators_data();
    void readings_separators();
    void readings_invalidText_data();
    void readings_invalidText();
    void readings_emptyTextHasNoError_data();
    void readings_emptyTextHasNoError();
    void readings_tooLarge();

    void limitDistributionsModel_hasDistributionsWithLimits();

    void halfWidth_distributions_data();
    void halfWidth_distributions();
    void halfWidth_invalid_data();
    void halfWidth_invalid();

    void limits_distributions_data();
    void limits_distributions();
    void limits_invalid_data();
    void limits_invalid();

    void confidence_levels_data();
    void confidence_levels();
    void confidence_maximum();
    void confidence_invalid_data();
    void confidence_invalid();

    void expandedUncertainty_result();
    void expandedUncertainty_invalid_data();
    void expandedUncertainty_invalid();

    void resultAsString();

    void newCalculation_replacesResult();
    void errorAndClear_removeResult();
    void resultChanged_emittedOncePerCalculation();

private:
    // Is the result the same as that of a new object, except the error?
    static void verifyNoResult( const InputCalculator &calculator );

    static constexpr double sNan {
        std::numeric_limits<double>::quiet_NaN()
    };
    static constexpr double sInf { std::numeric_limits<double>::infinity() };
};


void tst_inputcalculator::initTestCase() {
    // The same locale as the application, with a comma as group separator
    StringUtils::setupLocale();
}


void tst_inputcalculator::verifyNoResult( const InputCalculator &calculator ) {
    QVERIFY( !calculator.getValid() );
    QVERIFY( !calculator.getHasEstimate() );
    QVERIFY( !calculator.getHasDistribution() );
    QCOMPARE( calculator.getEstimate(), 0. );
    QCOMPARE( calculator.getStdUncertainty(), 0. );
    QCOMPARE( calculator.getDistribution(), Distribution::defaultType );
    QVERIFY( calculator.getDOFInfinite() );
    QCOMPARE( calculator.getDOF(), 1 );
    QVERIFY( !calculator.getFewReadings() );
}


void tst_inputcalculator::defaultConstructed_hasNoResult() {
    const InputCalculator calculator {};
    verifyNoResult( calculator );
    QCOMPARE( calculator.getError(), QString() );
    QCOMPARE( calculator.getNumberOfReadings(), 0 );
}


void tst_inputcalculator::readings_GUMExample() {
    // The 20 temperature readings of JCGM 100:2008 4.4.3 (table 1), with a mean
    // of 100.145 °C and a standard uncertainty of 0.333 °C
    InputCalculator calculator {};
    calculator.calculateFromReadings(
        "96.90 98.18 98.25 98.61 99.03 99.49 99.56 99.74 99.89 100.07 "
        "100.33 100.42 100.68 100.95 101.11 101.20 101.57 101.84 102.36 102.72"
    );
    QVERIFY( calculator.getValid() );
    QCOMPARE( calculator.getError(), QString() );
    QCOMPARE( calculator.getNumberOfReadings(), 20 );
    QVERIFY( calculator.getHasEstimate() );
    QVERIFY( qAbs( calculator.getEstimate() - 100.145 ) < 1e-12 );
    QVERIFY( qAbs( calculator.getStdUncertainty() - 0.333 ) < 5e-4 );
    QVERIFY( calculator.getHasDistribution() );
    QCOMPARE( calculator.getDistribution(), Distribution::Type::studentst );
    QCOMPARE( calculator.getDistributionAsString(), QString( "student's t" ) );
    QVERIFY( !calculator.getDOFInfinite() );
    QCOMPARE( calculator.getDOF(), 19 );
}


void tst_inputcalculator::readings_equalReadingsGiveZeroUncertainty() {
    // The sum of the readings can't be represented exactly. This must not
    // result in a tiny standard uncertainty.
    InputCalculator calculator {};
    calculator.calculateFromReadings( "0.1 0.1 0.1" );
    QVERIFY( calculator.getValid() );
    QVERIFY( calculator.getEstimate() == 0.1 );
    QVERIFY( calculator.getStdUncertainty() == 0. );
}


void tst_inputcalculator::readings_largeOffsetKeepsAccuracy() {
    // The same spread as the readings 1, 2 and 3
    InputCalculator calculator {};
    calculator.calculateFromReadings(
        "1000000000000001 1000000000000002 1000000000000003"
    );
    QVERIFY( calculator.getValid() );
    QVERIFY( calculator.getEstimate() == 1000000000000002. );
    QVERIFY(
        qAbs( calculator.getStdUncertainty() - 1. / std::sqrt( 3. ) ) < 1e-15
    );
}


void tst_inputcalculator::readings_fewReadings_data() {
    QTest::addColumn<QString>( "text" );
    QTest::addColumn<int>( "number" );
    QTest::addColumn<bool>( "valid" );
    QTest::addColumn<bool>( "fewReadings" );
    QTest::addColumn<QString>( "error" );

    QTest::newRow( "1 reading" )
        << "1" << 1 << false << false << "At least 2 readings are needed";
    QTest::newRow( "2 readings" ) << "1 2" << 2 << true << true << "";
    QTest::newRow( "3 readings" ) << "1 2 3" << 3 << true << true << "";
    QTest::newRow( "4 readings" ) << "1 2 3 4" << 4 << true << false << "";
}


void tst_inputcalculator::readings_fewReadings() {
    QFETCH( QString, text );
    QFETCH( int, number );
    QFETCH( bool, valid );
    QFETCH( bool, fewReadings );
    QFETCH( QString, error );

    InputCalculator calculator {};
    calculator.calculateFromReadings( text );
    QCOMPARE( calculator.getNumberOfReadings(), number );
    QCOMPARE( calculator.getValid(), valid );
    QCOMPARE( calculator.getFewReadings(), fewReadings );
    QCOMPARE( calculator.getError(), error );
    if ( valid ) {
        QCOMPARE( calculator.getDOF(), number - 1 );
    }
    else {
        verifyNoResult( calculator );
    }
}


void tst_inputcalculator::readings_separators_data() {
    QTest::addColumn<QString>( "text" );

    // All texts contain the readings 10.5, -2 and 3000
    QTest::newRow( "spaces" ) << "10.5 -2 3000";
    QTest::newRow( "new lines" ) << "10.5\n-2\n3000";
    QTest::newRow( "Windows new lines" ) << "10.5\r\n-2\r\n3000\r\n";
    QTest::newRow( "tabs" ) << "10.5\t-2\t3000";
    QTest::newRow( "non-breaking spaces" )
        << QString( "10.5%1-2%1 3000" ).arg( QChar( QChar::Nbsp ) );
    QTest::newRow( "semicolons" ) << "10.5;-2; 3000;";
    QTest::newRow( "commas followed by a space" ) << "10.5, -2, 3000";
    QTest::newRow( "commas followed by a new line" ) << "10.5,\n-2,\n3000,";
    QTest::newRow( "commas between spaces" ) << "10.5 , -2 , 3000";
    QTest::newRow( "surrounding whitespace" ) << "  \n10.5  -2\n\n3000 \n";
    QTest::newRow( "scientific notation" ) << "1.05e1 -0.2E+1 3e3";
}


void tst_inputcalculator::readings_separators() {
    QFETCH( QString, text );

    InputCalculator calculator {};
    calculator.calculateFromReadings( text );
    QCOMPARE( calculator.getError(), QString() );
    QVERIFY( calculator.getValid() );
    QCOMPARE( calculator.getNumberOfReadings(), 3 );
    QVERIFY( qAbs( calculator.getEstimate() - 3008.5 / 3. ) < 1e-9 );
}


void tst_inputcalculator::readings_invalidText_data() {
    QTest::addColumn<QString>( "text" );
    QTest::addColumn<QString>( "error" );

    const QString comma {
        "'%1' contains a comma: use a point as decimal separator and a space "
        "between readings"
    };
    const QString invalid { "'%1' is not a valid number" };

    // The comma is the group separator of the application: '10,1' must not be
    // read as 101
    QTest::newRow( "decimal comma" ) << "10,1 9,9" << comma.arg( "10,1" );
    QTest::newRow( "decimal comma before a separating comma" )
        << "10,1, 9,9" << comma.arg( "10,1" );
    QTest::newRow( "decimal comma in the last reading" )
        << "10.1 9,9" << comma.arg( "9,9" );
    QTest::newRow( "comma without a space" )
        << "10.1,9.9" << comma.arg( "10.1,9.9" );
    QTest::newRow( "group separator" )
        << "1,000.5 1,001.5" << comma.arg( "1,000.5" );
    QTest::newRow( "double comma" ) << "1,, 2" << comma.arg( "1," );
    QTest::newRow( "text" ) << "10.1 abc" << invalid.arg( "abc" );
    QTest::newRow( "number with a unit" ) << "10.1m 9.9m"
                                          << invalid.arg( "10.1m" );
    QTest::newRow( "two points" ) << "1.2.3 4" << invalid.arg( "1.2.3" );
    QTest::newRow( "nan" ) << "1 nan 2" << invalid.arg( "nan" );
    QTest::newRow( "inf" ) << "1 2 -inf" << invalid.arg( "-inf" );
    QTest::newRow( "out of range" ) << "1 2 1e999" << invalid.arg( "1e999" );
}


void tst_inputcalculator::readings_invalidText() {
    QFETCH( QString, text );
    QFETCH( QString, error );

    InputCalculator calculator {};
    calculator.calculateFromReadings( text );
    QCOMPARE( calculator.getError(), error );
    QCOMPARE( calculator.getNumberOfReadings(), 0 );
    verifyNoResult( calculator );
}


void tst_inputcalculator::readings_emptyTextHasNoError_data() {
    QTest::addColumn<QString>( "text" );

    QTest::newRow( "empty" ) << "";
    QTest::newRow( "whitespace" ) << " \n\t ";
    QTest::newRow( "only separators" ) << " , ; ";
}


void tst_inputcalculator::readings_emptyTextHasNoError() {
    QFETCH( QString, text );

    InputCalculator calculator {};
    calculator.calculateFromReadings( text );
    QCOMPARE( calculator.getError(), QString() );
    QCOMPARE( calculator.getNumberOfReadings(), 0 );
    verifyNoResult( calculator );
}


void tst_inputcalculator::readings_tooLarge() {
    // The readings are valid numbers, but their difference isn't
    InputCalculator calculator {};
    calculator.calculateFromReadings( "1e308 -1e308" );
    QCOMPARE( calculator.getError(), QString( "The result is too large" ) );
    verifyNoResult( calculator );

    // The estimate is valid, but the standard uncertainty isn't
    calculator.calculateFromReadings( "1e200 2e200" );
    QCOMPARE( calculator.getError(), QString( "The result is too large" ) );
    verifyNoResult( calculator );
}


// The model contains the distributions that are accepted, and no others
void tst_inputcalculator::limitDistributionsModel_hasDistributionsWithLimits()
{
    InputCalculator calculator {};
    const QStringList distributions {
        calculator.getLimitDistributionsModel()->stringList()
    };
    const QStringList expected { "uniform", "triangular", "arcsine" };
    QCOMPARE( distributions, expected );
    for ( Distribution::Type type : Distribution::getDistributions() ) {
        const QString name { Distribution::distributionToString( type ) };
        calculator.calculateFromHalfWidth( 1., name );
        QCOMPARE( calculator.getValid(), distributions.contains( name ) );
    }
}


void tst_inputcalculator::halfWidth_distributions_data() {
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<Distribution::Type>( "type" );
    QTest::addColumn<double>( "halfWidth" );
    QTest::addColumn<double>( "stdUncertainty" );

    QTest::newRow( "uniform" )
        << "uniform" << Distribution::Type::uniform
        << 0.5 << 0.5 / std::sqrt( 3. );
    QTest::newRow( "triangular" )
        << "triangular" << Distribution::Type::triangular
        << 0.5 << 0.5 / std::sqrt( 6. );
    QTest::newRow( "arcsine" )
        << "arcsine" << Distribution::Type::arcsine
        << 0.5 << 0.5 / std::sqrt( 2. );
    QTest::newRow( "zero" )
        << "uniform" << Distribution::Type::uniform << 0. << 0.;
}


void tst_inputcalculator::halfWidth_distributions() {
    QFETCH( QString, distribution );
    QFETCH( Distribution::Type, type );
    QFETCH( double, halfWidth );
    QFETCH( double, stdUncertainty );

    InputCalculator calculator {};
    calculator.calculateFromHalfWidth( halfWidth, distribution );
    QVERIFY( calculator.getValid() );
    QCOMPARE( calculator.getError(), QString() );
    QVERIFY( !calculator.getHasEstimate() );
    QVERIFY(
        qAbs( calculator.getStdUncertainty() - stdUncertainty ) < 1e-15
    );
    QVERIFY( calculator.getHasDistribution() );
    QCOMPARE( calculator.getDistribution(), type );
    QCOMPARE( calculator.getDistributionAsString(), distribution );
    QVERIFY( calculator.getDOFInfinite() );
    QVERIFY( !calculator.getFewReadings() );
}


void tst_inputcalculator::halfWidth_invalid_data() {
    QTest::addColumn<double>( "halfWidth" );
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<QString>( "error" );

    const QString noLimits { "The distribution '%1' has no limits" };
    const QString invalid { "The half-width must be 0 or higher" };
    QTest::newRow( "normal" ) << 1. << "normal" << noLimits.arg( "normal" );
    QTest::newRow( "student's t" )
        << 1. << "student's t" << noLimits.arg( "student's t" );
    QTest::newRow( "none" ) << 1. << "none" << noLimits.arg( "none" );
    QTest::newRow( "unknown distribution" )
        << 1. << "unknown" << noLimits.arg( "unknown" );
    QTest::newRow( "negative" ) << -1. << "uniform" << invalid;
    QTest::newRow( "nan" ) << sNan << "uniform" << invalid;
    QTest::newRow( "infinite" )
        << sInf << "uniform" << "The result is too large";
}


void tst_inputcalculator::halfWidth_invalid() {
    QFETCH( double, halfWidth );
    QFETCH( QString, distribution );
    QFETCH( QString, error );

    InputCalculator calculator {};
    calculator.calculateFromHalfWidth( halfWidth, distribution );
    QCOMPARE( calculator.getError(), error );
    verifyNoResult( calculator );
}


void tst_inputcalculator::limits_distributions_data() {
    QTest::addColumn<double>( "lowerLimit" );
    QTest::addColumn<double>( "upperLimit" );
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<double>( "estimate" );
    QTest::addColumn<double>( "stdUncertainty" );

    QTest::newRow( "uniform" )
        << 18. << 22. << "uniform" << 20. << 2. / std::sqrt( 3. );
    QTest::newRow( "triangular" )
        << 18. << 22. << "triangular" << 20. << 2. / std::sqrt( 6. );
    QTest::newRow( "arcsine" )
        << -3. << 1. << "arcsine" << -1. << 2. / std::sqrt( 2. );
    QTest::newRow( "equal limits" ) << 5. << 5. << "uniform" << 5. << 0.;
}


void tst_inputcalculator::limits_distributions() {
    QFETCH( double, lowerLimit );
    QFETCH( double, upperLimit );
    QFETCH( QString, distribution );
    QFETCH( double, estimate );
    QFETCH( double, stdUncertainty );

    InputCalculator calculator {};
    calculator.calculateFromLimits( lowerLimit, upperLimit, distribution );
    QVERIFY( calculator.getValid() );
    QCOMPARE( calculator.getError(), QString() );
    QVERIFY( calculator.getHasEstimate() );
    QCOMPARE( calculator.getEstimate(), estimate );
    QVERIFY(
        qAbs( calculator.getStdUncertainty() - stdUncertainty ) < 1e-15
    );
    QVERIFY( calculator.getHasDistribution() );
    QCOMPARE( calculator.getDistributionAsString(), distribution );
    QVERIFY( calculator.getDOFInfinite() );
    QVERIFY( !calculator.getFewReadings() );
}


void tst_inputcalculator::limits_invalid_data() {
    QTest::addColumn<double>( "lowerLimit" );
    QTest::addColumn<double>( "upperLimit" );
    QTest::addColumn<QString>( "distribution" );
    QTest::addColumn<QString>( "error" );

    const QString invalid {
        "The upper limit must not be lower than the lower limit"
    };
    QTest::newRow( "upper below lower" ) << 2. << 1. << "uniform" << invalid;
    QTest::newRow( "nan lower limit" ) << sNan << 1. << "uniform" << invalid;
    QTest::newRow( "nan upper limit" ) << 1. << sNan << "uniform" << invalid;
    QTest::newRow( "distribution without limits" )
        << 1. << 2. << "normal" << "The distribution 'normal' has no limits";
    QTest::newRow( "out of range" )
        << -1.5e308 << 1.5e308 << "uniform" << "The result is too large";
}


void tst_inputcalculator::limits_invalid() {
    QFETCH( double, lowerLimit );
    QFETCH( double, upperLimit );
    QFETCH( QString, distribution );
    QFETCH( QString, error );

    InputCalculator calculator {};
    calculator.calculateFromLimits( lowerLimit, upperLimit, distribution );
    QCOMPARE( calculator.getError(), error );
    verifyNoResult( calculator );
}


void tst_inputcalculator::confidence_levels_data() {
    QTest::addColumn<double>( "confidence" );
    QTest::addColumn<double>( "coverageFactor" );

    // Quantiles of the normal distribution
    QTest::newRow( "50%" ) << 0.5 << 0.6744897501960817;
    QTest::newRow( "90%" ) << 0.9 << 1.6448536269514722;
    QTest::newRow( "95%" ) << 0.95 << 1.959963984540054;
    QTest::newRow( "99%" ) << 0.99 << 2.5758293035489004;
    QTest::newRow( "maximum" ) << 0.999 << 3.2905267314918945;
}


void tst_inputcalculator::confidence_levels() {
    QFETCH( double, confidence );
    QFETCH( double, coverageFactor );

    InputCalculator calculator {};
    calculator.calculateFromConfidence( 3., confidence );
    QVERIFY( calculator.getValid() );
    QCOMPARE( calculator.getError(), QString() );
    QVERIFY( !calculator.getHasEstimate() );
    QVERIFY(
        qAbs( calculator.getStdUncertainty() - 3. / coverageFactor ) < 1e-12
    );
    QVERIFY( calculator.getHasDistribution() );
    QCOMPARE( calculator.getDistribution(), Distribution::Type::normal );
    QVERIFY( calculator.getDOFInfinite() );
    QVERIFY( !calculator.getFewReadings() );
}


void tst_inputcalculator::confidence_maximum() {
    InputCalculator calculator {};
    const double maxConfidence {
        calculator.property( "maxConfidence" ).toDouble()
    };
    QCOMPARE( maxConfidence, 0.999 );
    calculator.calculateFromConfidence( 1., maxConfidence );
    QVERIFY( calculator.getValid() );
}


void tst_inputcalculator::confidence_invalid_data() {
    QTest::addColumn<double>( "expandedUncertainty" );
    QTest::addColumn<double>( "confidence" );
    QTest::addColumn<QString>( "error" );

    const QString invalidUncertainty {
        "The expanded uncertainty must be 0 or higher"
    };
    const QString invalidConfidence {
        "The level of confidence must be higher than 0% and at most 99.9%"
    };
    QTest::newRow( "negative uncertainty" )
        << -1. << 0.95 << invalidUncertainty;
    QTest::newRow( "nan uncertainty" ) << sNan << 0.95 << invalidUncertainty;
    QTest::newRow( "zero confidence" ) << 1. << 0. << invalidConfidence;
    QTest::newRow( "negative confidence" ) << 1. << -0.5 << invalidConfidence;
    QTest::newRow( "confidence above the maximum" )
        << 1. << 0.9991 << invalidConfidence;
    QTest::newRow( "nan confidence" ) << 1. << sNan << invalidConfidence;
    QTest::newRow( "result out of range" )
        << 1e308 << 1e-3 << "The result is too large";
}


void tst_inputcalculator::confidence_invalid() {
    QFETCH( double, expandedUncertainty );
    QFETCH( double, confidence );
    QFETCH( QString, error );

    InputCalculator calculator {};
    calculator.calculateFromConfidence( expandedUncertainty, confidence );
    QCOMPARE( calculator.getError(), error );
    verifyNoResult( calculator );
}


void tst_inputcalculator::expandedUncertainty_result() {
    // The mass standard of JCGM 100:2008 4.3.3: 240 µg with coverage factor 3
    InputCalculator calculator {};
    calculator.calculateFromExpandedUncertainty( 240., 3. );
    QVERIFY( calculator.getValid() );
    QCOMPARE( calculator.getError(), QString() );
    QCOMPARE( calculator.getStdUncertainty(), 80. );
    QVERIFY( !calculator.getHasEstimate() );
    QVERIFY( !calculator.getHasDistribution() );
    QVERIFY( !calculator.getFewReadings() );

    calculator.calculateFromExpandedUncertainty( 0., 2. );
    QVERIFY( calculator.getValid() );
    QCOMPARE( calculator.getStdUncertainty(), 0. );
}


void tst_inputcalculator::expandedUncertainty_invalid_data() {
    QTest::addColumn<double>( "expandedUncertainty" );
    QTest::addColumn<double>( "coverageFactor" );
    QTest::addColumn<QString>( "error" );

    const QString invalidUncertainty {
        "The expanded uncertainty must be 0 or higher"
    };
    const QString invalidFactor { "The coverage factor must be higher than 0" };
    QTest::newRow( "negative uncertainty" ) << -1. << 2. << invalidUncertainty;
    QTest::newRow( "nan uncertainty" ) << sNan << 2. << invalidUncertainty;
    QTest::newRow( "zero factor" ) << 1. << 0. << invalidFactor;
    QTest::newRow( "negative factor" ) << 1. << -2. << invalidFactor;
    QTest::newRow( "nan factor" ) << 1. << sNan << invalidFactor;
    QTest::newRow( "result out of range" )
        << 1e308 << 1e-10 << "The result is too large";
}


void tst_inputcalculator::expandedUncertainty_invalid() {
    QFETCH( double, expandedUncertainty );
    QFETCH( double, coverageFactor );
    QFETCH( QString, error );

    InputCalculator calculator {};
    calculator.calculateFromExpandedUncertainty(
        expandedUncertainty,
        coverageFactor
    );
    QCOMPARE( calculator.getError(), error );
    verifyNoResult( calculator );
}


// The numbers have the display precision, the values aren't rounded
void tst_inputcalculator::resultAsString() {
    const int displayPrecision { Settings::getDisplayPrecision() };
    InputCalculator calculator {};
    calculator.calculateFromReadings( "10.1 10.2 10.2" );
    QVERIFY( Settings::setDisplayPrecision( 4 ) );
    const QString estimate { calculator.getEstimateAsString() };
    const QString stdUncertainty { calculator.getStdUncertaintyAsString() };
    Settings::setDisplayPrecision( displayPrecision );
    QCOMPARE( estimate, QString( "10.17" ) );
    QCOMPARE( stdUncertainty, QString( "0.03333" ) );
    QVERIFY( qAbs( calculator.getEstimate() - 30.5 / 3. ) < 1e-12 );
    QVERIFY( qAbs( calculator.getStdUncertainty() - 0.1 / 3. ) < 1e-12 );
    QCOMPARE( calculator.getDOFAsString(), QString( "2" ) );

    calculator.calculateFromHalfWidth( 1., "uniform" );
    QCOMPARE( calculator.getDOFAsString(), QString( "infinite" ) );
}


void tst_inputcalculator::newCalculation_replacesResult() {
    // Nothing remains of the readings
    InputCalculator calculator {};
    calculator.calculateFromReadings( "1 2 3" );
    QVERIFY( calculator.getFewReadings() );
    calculator.calculateFromExpandedUncertainty( 1., 2. );
    QVERIFY( calculator.getValid() );
    QVERIFY( !calculator.getHasEstimate() );
    QVERIFY( !calculator.getHasDistribution() );
    QCOMPARE( calculator.getStdUncertainty(), 0.5 );
    QCOMPARE( calculator.getNumberOfReadings(), 0 );
    QVERIFY( !calculator.getFewReadings() );
}


void tst_inputcalculator::errorAndClear_removeResult() {
    InputCalculator calculator {};
    calculator.calculateFromReadings( "1 2 3" );
    QVERIFY( calculator.getValid() );
    calculator.calculateFromReadings( "1 2 3 a" );
    verifyNoResult( calculator );
    QVERIFY( !calculator.getError().isEmpty() );

    // The next calculation removes the error
    calculator.calculateFromReadings( "1 2 3" );
    QVERIFY( calculator.getValid() );
    QCOMPARE( calculator.getError(), QString() );

    calculator.clear();
    verifyNoResult( calculator );
    QCOMPARE( calculator.getError(), QString() );
    QCOMPARE( calculator.getNumberOfReadings(), 0 );
}


void tst_inputcalculator::resultChanged_emittedOncePerCalculation() {
    InputCalculator calculator {};
    QSignalSpy spy { &calculator, &InputCalculator::resultChanged };
    calculator.calculateFromReadings( "1 2 3" );
    QCOMPARE( spy.count(), 1 );
    calculator.calculateFromReadings( "a" );
    QCOMPARE( spy.count(), 2 );
    calculator.calculateFromHalfWidth( 1., "uniform" );
    QCOMPARE( spy.count(), 3 );
    calculator.calculateFromExpandedUncertainty( 1., 2. );
    QCOMPARE( spy.count(), 4 );
    // The result is not finite
    calculator.calculateFromExpandedUncertainty( 1e308, 1e-10 );
    QCOMPARE( spy.count(), 5 );
    calculator.calculateFromLimits( 1., 2., "uniform" );
    QCOMPARE( spy.count(), 6 );
    calculator.calculateFromConfidence( 1., 0.95 );
    QCOMPARE( spy.count(), 7 );
    calculator.clear();
    QCOMPARE( spy.count(), 8 );
}


QTEST_MAIN( tst_inputcalculator )
#include "tst_inputcalculator.moc"
