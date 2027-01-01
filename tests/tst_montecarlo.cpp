// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "correlation.h"
#include "inputparameter.h"
#include "montecarlo.h"
#include "outputparameter.h"
#include "settings.h"
#include "stringutils.h"
#include <QFile>
#include <QJsonObject>
#include <QList>
#include <QRegularExpression>
#include <QScopeGuard>
#include <QStringList>
#include <QTemporaryDir>
#include <QTest>
#include <QThreadPool>
#include <QUrl>
#include <tuple>
#include <QtNumeric>
#include <cmath>
#include <memory>

// Unit tests for MonteCarlo: performs the Monte Carlo simulation (GUM
// JCGM 101:2008) for an OutputParameter and stores its results (mean,
// standard deviation, coverage interval, histogram). run() is called
// directly (instead of via start()/QThread) so the algorithm runs
// synchronously and deterministically on the test thread.
class tst_montecarlo : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();
    void cleanup();

    void defaultConstructed_hasEmptyResults();
    void resetResults_restoresDefaults();
    void setStatus_statusCanBeReadBySlot();

    void run_additiveNormalModel_convergesToAnalyticStatistics();
    void run_requestStop_stopsWithoutConverging();
    void run_withoutOutputParameter_doesNothing();
    void run_resultsDoNotDependOnThreadCount();
    void run_convergesAfterMinimumNumberOfBatches();
    void run_numericalTolerance_followsSignificantDigits_data();
    void run_numericalTolerance_followsSignificantDigits();
    void run_perfectCorrelation_matchesGumFramework();
    void run_inconsistentCorrelations_isNotPossible();
    void run_notConverged_reportsConvergenceFactor();
    void run_inThread_stateCanBeRead();
    void destructor_stopsRunningSimulation();

    void run_exportSamples_writesAllSamplesToCsv();
    void run_exportSamples_stopped_writesNoFile();
    void run_exportSamples_invalidFile_reportsError();

    void jsonRoundTrip();
    void fromJson_withoutStatus_hasDefaultStatus();
    void fromJson_withoutConvergenceFactor_followsValid();
    void copyConstructor_copiesAllFields();
};


void tst_montecarlo::initTestCase() {
    // The numbers in the status have the same format on each computer
    StringUtils::setupLocale();
    OutputParameter::setCollectVariables( true );

    // Use small settings so the simulation converges quickly in a unit test
    QVERIFY( Settings::setMonteCarloBatchSize( 3000 ) );
    QVERIFY( Settings::setMonteCarloDigits( 1 ) );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 300 ) );
}


void tst_montecarlo::cleanup() {
    OutputParameter::clearModel();
    Correlation::clearModel();
    InputParameter::clearModel();
}


void tst_montecarlo::defaultConstructed_hasEmptyResults() {
    MonteCarlo mc {};
    QCOMPARE( mc.getMean(), 0. );
    QCOMPARE( mc.getStdDeviation(), 0. );
    QVERIFY( !mc.getValid() );
    QCOMPARE( mc.getOutputParameter(), nullptr );
    QCOMPARE(
        mc.getStatus(),
        QString( "Click 'Start' to run Monte Carlo simulation" )
    );
}


void tst_montecarlo::resetResults_restoresDefaults() {
    MonteCarlo mc {};
    mc.setMean( 5. );
    mc.setStdDeviation( 2. );
    mc.setValid( true );

    mc.resetResults();
    QCOMPARE( mc.getMean(), 0. );
    QCOMPARE( mc.getStdDeviation(), 0. );
    QVERIFY( !mc.getValid() );
    QCOMPARE(
        mc.getStatus(),
        QString( "Click 'Start' to run Monte Carlo simulation" )
    );
}


void tst_montecarlo::setStatus_statusCanBeReadBySlot() {
    // The status mutex must be released before the signal is emitted,
    // otherwise reading the status in a directly connected slot is a deadlock
    MonteCarlo mc {};
    QString status {};
    connect(
        &mc,
        &MonteCarlo::monteCarloStatusChanged,
        &mc,
        [ & ]() { status = mc.getStatus(); },
        Qt::DirectConnection
    );

    mc.setStatus( "New status" );
    QCOMPARE( status, "New status" );
    QCOMPARE( mc.getStatus( true ), "\"New status\"" );
}


void tst_montecarlo::run_additiveNormalModel_convergesToAnalyticStatistics() {
    QStringList names { "X1", "X2", "X3", "X4" };
    for ( const QString &name : names ) {
        InputParameter parameter {};
        parameter.setName( name );
        parameter.setNominalValue( 0. );
        parameter.setStdUncertainty( 1. );
        parameter.setDistribution( Distribution::Type::normal );
        parameter.appendToModel();
    }

    OutputParameter output {};
    output.setFormula( names.join( " + ") );
    output.setConfidence( 0.95 );
    output.compile();
    QVERIFY( output.getValid() );

    // Analytic combined standard uncertainty: sqrt(4 * 1^2) = 2
    double expected { std::sqrt( names.size() * std::pow( 1., 2. ) ) };
    QVERIFY( qAbs( output.getCombinedStdUncertainty() - expected ) < 1e-9 );

    MonteCarlo mc { &output };
    mc.run();

    QVERIFY( mc.getValid() );
    QVERIFY( mc.getStatus().contains( "Converged" ) );
    QVERIFY( qAbs( mc.getMean() ) < 0.1 );
    QVERIFY( qAbs( mc.getStdDeviation() - 2. ) < 0.1 );
    QVERIFY( mc.getLowerBound() < mc.getMean() );
    QVERIFY( mc.getHigherBound() > mc.getMean() );
    QCOMPARE( mc.getHistogramValues().size(), 71 );

    // The OutputParameter must be unlocked again once the simulation
    // finished
    QVERIFY( !output.getLocked() );
}


void tst_montecarlo::run_requestStop_stopsWithoutConverging() {
    InputParameter parameter {};
    parameter.setName( "X1" );
    parameter.setStdUncertainty( 1. );
    parameter.appendToModel();

    OutputParameter output {};
    output.setFormula( "X1" );
    output.compile();
    QVERIFY( output.getValid() );

    MonteCarlo mc { &output };
    mc.setRequestStop( true );
    mc.run();

    QVERIFY( !mc.getValid() );
    QVERIFY( mc.getStatus().contains( "Stopped" ) );
    // The stop request is cleared again once handled
    QVERIFY( !mc.getRequestStop() );
}


void tst_montecarlo::run_withoutOutputParameter_doesNothing() {
    MonteCarlo mc { nullptr };
    mc.run();  // must not crash
    QVERIFY( !mc.getValid() );
}


void tst_montecarlo::run_resultsDoNotDependOnThreadCount() {
    QStringList names { "X1", "X2" };
    for ( const QString &name : names ) {
        InputParameter parameter {};
        parameter.setName( name );
        parameter.setStdUncertainty( 1. );
        parameter.appendToModel();
    }

    OutputParameter output {};
    output.setFormula( "X1 * X2" );
    output.compile();
    QVERIFY( output.getValid() );

    // A batch size of several chunks, so the chunks are actually distributed
    // over the threads
    const int batchSize { Settings::getMonteCarloBatchSize() };
    QVERIFY( Settings::setMonteCarloBatchSize( 25000 ) );

    QThreadPool *pool { QThreadPool::globalInstance() };
    const int maxThreadCount { pool->maxThreadCount() };

    pool->setMaxThreadCount( 1 );
    MonteCarlo singleThread { &output };
    singleThread.run();

    pool->setMaxThreadCount( 4 );
    MonteCarlo multipleThreads { &output };
    multipleThreads.run();

    pool->setMaxThreadCount( maxThreadCount );
    QVERIFY( Settings::setMonteCarloBatchSize( batchSize ) );

    QVERIFY( singleThread.getValid() );
    QCOMPARE( multipleThreads.toJson(), singleThread.toJson() );
}


void tst_montecarlo::run_convergesAfterMinimumNumberOfBatches() {
    // With a constant input all batches give the same results, so the
    // numerical tolerance criterion is met immediately and only the minimum
    // number of batches (10) determines the convergence. This is also the
    // lowest maximum number of batches.
    const int maxBatches { Settings::getMonteCarloMaxNumOfBatches() };
    const auto restoreSettings = qScopeGuard( [ = ]() {
        Settings::setMonteCarloMaxNumOfBatches( maxBatches );
    } );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 10 ) );

    InputParameter parameter {};
    parameter.setName( "X1" );
    parameter.setNominalValue( 5. );
    parameter.setDistribution( Distribution::Type::none );
    parameter.appendToModel();

    OutputParameter output {};
    output.setFormula( "X1" );
    output.compile();
    QVERIFY( output.getValid() );

    MonteCarlo mc { &output };
    mc.run();
    QVERIFY( mc.getValid() );

    // Number of function evaluations from the status (without the group
    // separators)
    QString evaluations { mc.getStatus() };
    evaluations.truncate( evaluations.indexOf( "function evaluations" ) );
    evaluations.remove( QRegularExpression( "\\D" ) );

    // Converged after exactly 10 batches (initTestCase() sets a batch size of
    // 3000)
    QCOMPARE( evaluations.toLongLong(), 10 * 3000 );
    QCOMPARE( mc.getConvergenceFactor(), 1. );
    QCOMPARE( mc.getMean(), 5. );
    QCOMPARE( mc.getStdDeviation(), 0. );
}


void tst_montecarlo::run_numericalTolerance_followsSignificantDigits_data() {
    // Half a unit of the last significant digit of the standard uncertainty
    // (JCGM 101 section 7.9.2)
    QTest::addColumn<double>( "stdUncertainty" );
    QTest::addColumn<int>( "digits" );
    QTest::addColumn<double>( "tolerance" );

    QTest::newRow( "0.00035, 1 digit" ) << 0.00035 << 1 << 0.00005;
    QTest::newRow( "0.128, 1 digit" ) << 0.128 << 1 << 0.05;
    QTest::newRow( "0.128, 2 digits" ) << 0.128 << 2 << 0.005;
    QTest::newRow( "1.28, 1 digit" ) << 1.28 << 1 << 0.5;
    QTest::newRow( "1.28, 2 digits" ) << 1.28 << 2 << 0.05;
    QTest::newRow( "12.8, 2 digits" ) << 12.8 << 2 << 0.5;
}


void tst_montecarlo::run_numericalTolerance_followsSignificantDigits() {
    // Regression test: the tolerance was 10 times too large for a standard
    // uncertainty below 1, so the simulation could stop too early
    QFETCH( double, stdUncertainty );
    QFETCH( int, digits );
    QFETCH( double, tolerance );

    const int initialDigits { Settings::getMonteCarloDigits() };
    const auto restoreSettings = qScopeGuard( [ = ]() {
        Settings::setMonteCarloDigits( initialDigits );
    } );
    QVERIFY( Settings::setMonteCarloDigits( digits ) );

    InputParameter parameter {};
    parameter.setName( "X1" );
    parameter.setStdUncertainty( stdUncertainty );
    parameter.appendToModel();

    OutputParameter output {};
    output.setFormula( "X1" );
    output.compile();
    QVERIFY( output.getValid() );

    MonteCarlo mc { &output };
    mc.run();
    QVERIFY2( mc.getValid(), qPrintable( mc.getStatus() ) );
    QCOMPARE( mc.getNumericalTolerance(), tolerance );
}


void tst_montecarlo::run_perfectCorrelation_matchesGumFramework() {
    // Y = X1 + X2 with u(X1) = u(X2) = 1: u(Y) = 2 for r = 1 and 0 for r = -1
    for ( double r : { 1., -1. } ) {
        InputParameter *x1 {};
        InputParameter *x2 {};
        for ( const QString &name : { "X1", "X2" } ) {
            InputParameter parameter {};
            parameter.setName( name );
            parameter.setStdUncertainty( 1. );
            ( name == "X1" ? x1 : x2 ) = parameter.appendToModel();
        }
        QVERIFY( x1 && x2 );
        Correlation correlation { nullptr, x1->getId(), x2->getId(), r };
        QVERIFY( correlation.appendToModel() );

        OutputParameter output {};
        output.setFormula( "X1 + X2" );
        output.compile();
        QVERIFY( output.getValid() );

        const double expected { r > 0. ? 2. : 0. };
        QVERIFY( qAbs( output.getCombinedStdUncertainty() - expected ) < 1e-9 );

        MonteCarlo mc { &output };
        mc.run();
        QVERIFY2( mc.getValid(), qPrintable( mc.getStatus() ) );
        QVERIFY( qAbs( mc.getStdDeviation() - expected ) < 0.05 );

        cleanup();
    }
}


void tst_montecarlo::run_inconsistentCorrelations_isNotPossible() {
    // r12 = r13 = 0.9 and r23 = -0.9 can't occur together
    QList<InputParameter *> inputs {};
    for ( const QString &name : { "X1", "X2", "X3" } ) {
        InputParameter parameter {};
        parameter.setName( name );
        parameter.setStdUncertainty( 1. );
        inputs.append( parameter.appendToModel() );
        QVERIFY( inputs.last() );
    }
    const QList<std::tuple<int, int, double>> pairs {
        { 0, 1, 0.9 }, { 0, 2, 0.9 }, { 1, 2, -0.9 }
    };
    for ( const auto &[ a, b, r ] : pairs ) {
        Correlation correlation {
            nullptr, inputs[ a ]->getId(), inputs[ b ]->getId(), r
        };
        QVERIFY( correlation.appendToModel() );
    }

    // An output parameter that only uses X1 and X2 is not affected
    OutputParameter partial {};
    partial.setFormula( "X1 + X2" );
    partial.compile();
    MonteCarlo partialMc { &partial };
    partialMc.run();
    QVERIFY2( partialMc.getValid(), qPrintable( partialMc.getStatus() ) );

    // An output parameter that uses all 3 can't be simulated
    OutputParameter output {};
    output.setFormula( "X1 + X2 + X3" );
    output.compile();
    QVERIFY( output.getValid() );

    MonteCarlo mc { &output };
    mc.run();
    QVERIFY( !mc.getValid() );
    QVERIFY(
        mc.getStatus().startsWith( "Monte Carlo simulation not possible" )
    );
    QVERIFY( !output.getLocked() );
}


namespace {
    // Start of the message when the samples could not be exported
    const QString sNotExported {
        "The Monte Carlo samples could not be exported"
    };

    // Adds the input parameters X1 and X2 to the model and returns an
    // OutputParameter Y = X1 + X2
    void createSumModel( OutputParameter &output ) {
        for ( const QString &name : { "X1", "X2" } ) {
            InputParameter parameter {};
            parameter.setName( name );
            parameter.setStdUncertainty( 1. );
            parameter.appendToModel();
        }
        output.setName( "Y" );
        output.setFormula( "X1 + X2" );
        output.setConfidence( 0.95 );
        output.compile();
    }
}


void tst_montecarlo::run_notConverged_reportsConvergenceFactor() {
    // Not enough batches for 3 significant digits
    const int digits { Settings::getMonteCarloDigits() };
    const int maxBatches { Settings::getMonteCarloMaxNumOfBatches() };
    const auto restoreSettings = qScopeGuard( [ = ]() {
        Settings::setMonteCarloDigits( digits );
        Settings::setMonteCarloMaxNumOfBatches( maxBatches );
    } );
    QVERIFY( Settings::setMonteCarloDigits( 3 ) );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 10 ) );

    OutputParameter output {};
    createSumModel( output );
    QVERIFY( output.getValid() );

    MonteCarlo mc { &output };
    mc.run();
    QVERIFY( !mc.getValid() );

    // The factor is in the status and in the JSON data. The simulation stops
    // after exactly 10 batches (initTestCase() sets a batch size of 3000).
    const double factor { mc.getConvergenceFactor() };
    QVERIFY( factor > 0. && factor < 1. );
    const QString factorString {
        StringUtils::convergenceFactorToString( factor )
    };
    QCOMPARE(
        mc.getStatus(),
        "Not converged after 30,000 function evaluations "
        "(convergence factor: " + factorString + ")"
    );
    QCOMPARE( mc.toJson()[ "convergenceFactor" ].toDouble(), factor );
}


void tst_montecarlo::run_inThread_stateCanBeRead() {
    // Read the state that the GUI shows while the simulation runs in its own
    // thread. Run with ThreadSanitizer, this also detects data races.
    OutputParameter output {};
    createSumModel( output );
    QVERIFY( output.getValid() );

    const QStringList expectedStatuses {
        "Click 'Start' to run Monte Carlo simulation",
        "Monte Carlo Simulation running",
        "Converged after"
    };
    MonteCarlo mc { &output };
    mc.resetResults();
    mc.start();

    double factor { 0. };
    while ( !mc.isFinished() ) {
        // The status is always one of the complete texts
        const QString status { mc.getStatus() };
        bool expected { false };
        for ( const QString &expectedStatus : expectedStatuses ) {
            expected = expected || status.startsWith( expectedStatus );
        }
        QVERIFY2( expected, qPrintable( status ) );

        // The convergence factor (progress) doesn't decrease
        const double newFactor { mc.getConvergenceFactor() };
        QVERIFY( newFactor >= factor && newFactor <= 1. );
        factor = newFactor;

        // A converged simulation has valid results once it releases the lock
        if ( factor >= 1. && !output.getLocked() ) {
            QVERIFY( mc.getValid() );
        }
    }
    QVERIFY( mc.wait( 30000 ) );

    QVERIFY( mc.getValid() );
    QVERIFY( !output.getLocked() );
    QCOMPARE( mc.getConvergenceFactor(), 1. );
    QVERIFY( mc.getStatus().startsWith( "Converged after" ) );
}


void tst_montecarlo::destructor_stopsRunningSimulation() {
    // The destructor must stop the simulation, instead of waiting until it
    // converges. Use a simulation that takes long enough to destroy the object
    // while it runs.
    const int digits { Settings::getMonteCarloDigits() };
    const int batchSize { Settings::getMonteCarloBatchSize() };
    const int maxBatches { Settings::getMonteCarloMaxNumOfBatches() };
    const auto restoreSettings = qScopeGuard( [ = ]() {
        Settings::setMonteCarloDigits( digits );
        Settings::setMonteCarloBatchSize( batchSize );
        Settings::setMonteCarloMaxNumOfBatches( maxBatches );
    } );
    QVERIFY( Settings::setMonteCarloDigits( 3 ) );
    QVERIFY( Settings::setMonteCarloBatchSize( 100000 ) );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 1000 ) );

    OutputParameter output {};
    createSumModel( output );
    QVERIFY( output.getValid() );
    auto mc = std::make_unique<MonteCarlo>( &output );

    // The simulation thread releases the lock as its last step. Without a
    // context object the lambda is called in that thread, while the destructor
    // waits for it.
    QString finalStatus {};
    const MonteCarlo *pointer { mc.get() };
    connect(
        &output,
        &OutputParameter::lockedChanged,
        [ &finalStatus, &output, pointer ]() {
            if ( !output.getLocked() ) {
                finalStatus = pointer->getStatus();
            }
        }
    );

    mc->start();
    QTRY_VERIFY_WITH_TIMEOUT( output.getLocked(), 10000 );
    mc.reset();

    QVERIFY2(
        finalStatus.startsWith( "Stopped after" ),
        qPrintable( finalStatus )
    );
}


void tst_montecarlo::run_exportSamples_writesAllSamplesToCsv() {
    OutputParameter output {};
    createSumModel( output );
    QVERIFY( output.getValid() );

    QTemporaryDir dir {};
    QVERIFY( dir.isValid() );
    const QString path { dir.filePath( "samples.csv" ) };

    MonteCarlo mc { &output };
    QVERIFY( mc.setSampleExportUrl( QUrl::fromLocalFile( path ) ) );
    mc.run();

    QVERIFY( mc.getValid() );
    QVERIFY( mc.getSamplesExported() );
    QVERIFY( !mc.getSampleExportError() );
    QCOMPARE(
        mc.getSampleExportMessage(),
        QString( "The Monte Carlo samples have been exported to 'samples.csv'" )
    );
    // The export isn't part of the (saved) results, so the status is the same
    // as for a run without export
    QVERIFY( mc.getStatus().startsWith( "Converged after" ) );
    QVERIFY( mc.getStatus().endsWith( "function evaluations" ) );
    const QJsonObject jsonWithExport { mc.toJson() };

    QFile file { path };
    QVERIFY( file.open( QIODevice::ReadOnly | QIODevice::Text ) );
    QStringList header { QString( file.readLine() ).trimmed().split( ',' ) };
    QCOMPARE( header.size(), 3 );
    QCOMPARE( header.last(), QString( "\"Y\"" ) );
    QVERIFY( header.contains( "\"X1\"" ) );
    QVERIFY( header.contains( "\"X2\"" ) );

    // Each row: X1 + X2 = Y
    qint64 nRows { 0 };
    double sum { 0. };
    while ( !file.atEnd() ) {
        const QStringList values {
            QString( file.readLine() ).trimmed().split( ',' )
        };
        QCOMPARE( values.size(), 3 );
        const double y { values[ 2 ].toDouble() };
        QVERIFY(
            qAbs( values[ 0 ].toDouble() + values[ 1 ].toDouble() - y ) < 1e-12
        );
        sum += y;
        ++nRows;
    }

    // All samples used for the results are exported (the number of function
    // evaluations in the status), and nothing else
    QString evaluations { mc.getStatus() };
    evaluations.truncate( evaluations.indexOf( "function evaluations" ) );
    evaluations.remove( QRegularExpression( "\\D" ) );  // Group separators
    QCOMPARE( nRows, evaluations.toLongLong() );
    QVERIFY( qAbs( sum / nRows - mc.getMean() ) < 1e-9 );

    // The export url applies to a single run only, and a rerun without export
    // gives the same results (so no undo transaction is created)
    mc.run();
    QVERIFY( mc.getValid() );
    QVERIFY( !mc.getSamplesExported() );
    QVERIFY( mc.getSampleExportMessage().isEmpty() );
    QCOMPARE( mc.toJson(), jsonWithExport );
}


void tst_montecarlo::run_exportSamples_stopped_writesNoFile() {
    OutputParameter output {};
    createSumModel( output );

    QTemporaryDir dir {};
    const QString path { dir.filePath( "samples.csv" ) };

    MonteCarlo mc { &output };
    QVERIFY( mc.setSampleExportUrl( QUrl::fromLocalFile( path ) ) );
    mc.setRequestStop( true );
    mc.run();

    QVERIFY( !mc.getValid() );
    QVERIFY( !mc.getSamplesExported() );
    // The file could have been written: the simulation was stopped
    QVERIFY( !mc.getSampleExportError() );
    QVERIFY( mc.getSampleExportMessage().startsWith( sNotExported ) );
    QVERIFY( !QFile::exists( path ) );
}


void tst_montecarlo::run_exportSamples_invalidFile_reportsError() {
    OutputParameter output {};
    createSumModel( output );

    QTemporaryDir dir {};
    const QString path { dir.filePath( "missing/samples.csv" ) };

    MonteCarlo mc { &output };
    QVERIFY( mc.setSampleExportUrl( QUrl::fromLocalFile( path ) ) );
    mc.run();

    QVERIFY( !mc.getValid() );
    QVERIFY( !mc.getSamplesExported() );
    QVERIFY( mc.getSampleExportError() );
    QVERIFY( mc.getStatus().startsWith( sNotExported ) );
    QVERIFY( mc.getSampleExportMessage().startsWith( sNotExported ) );
    QVERIFY( !output.getLocked() );

    // The error applies to a single run only
    mc.run();
    QVERIFY( mc.getValid() );
    QVERIFY( !mc.getSampleExportError() );
}


void tst_montecarlo::jsonRoundTrip() {
    MonteCarlo mc {};
    mc.setNumericalTolerance( 0.05 );
    mc.setMean( 12.3 );
    mc.setStdDeviation( 1.1 );
    mc.setLowerBound( 10. );
    mc.setHigherBound( 14. );
    mc.setStatus( "Converged after 100 function evaluations" );
    mc.setValid( true );
    mc.setConvergenceFactor( 0.25 );
    mc.setHistogramXMin( -5. );
    mc.setHistogramXMax( 5. );
    mc.setHistogramYMax( 0.4 );
    mc.setHistogramLowerIndex( 3 );
    mc.setHistogramHigherIndex( 60 );
    mc.setHistogramValues( { 0.1, 0.2, 0.3, 0.4 } );

    QJsonObject json { mc.toJson() };
    MonteCarlo restored { MonteCarlo::fromJson( json ) };

    QCOMPARE( restored.getNumericalTolerance(), 0.05 );
    QCOMPARE( restored.getMean(), 12.3 );
    QCOMPARE( restored.getStdDeviation(), 1.1 );
    QCOMPARE( restored.getLowerBound(), 10. );
    QCOMPARE( restored.getHigherBound(), 14. );
    QCOMPARE(
        restored.getStatus(),
        QString( "Converged after 100 function evaluations" )
    );
    QVERIFY( restored.getValid() );
    QCOMPARE( restored.getConvergenceFactor(), 0.25 );
    QCOMPARE( restored.getHistogramXMin(), -5. );
    QCOMPARE( restored.getHistogramXMax(), 5. );
    QCOMPARE( restored.getHistogramYMax(), 0.4 );
    QCOMPARE( restored.getHistogramLowerIndex(), 3 );
    QCOMPARE( restored.getHistogramHigherIndex(), 60 );
    QCOMPARE(
        restored.getHistogramValues(),
        QList<double>( { 0.1, 0.2, 0.3, 0.4 } )
    );
}


void tst_montecarlo::fromJson_withoutStatus_hasDefaultStatus() {
    // Also with the empty status that older versions saved
    const QString expected { "Click 'Start' to run Monte Carlo simulation" };
    QCOMPARE( MonteCarlo::fromJson( {} ).getStatus(), expected );
    const QJsonObject json { { "status", "" } };
    QCOMPARE( MonteCarlo::fromJson( json ).getStatus(), expected );
}


void tst_montecarlo::fromJson_withoutConvergenceFactor_followsValid() {
    // Projects of older versions: valid results are from a simulation that
    // converged
    const QJsonObject valid { { "valid", true } };
    QCOMPARE( MonteCarlo::fromJson( valid ).getConvergenceFactor(), 1. );
    const QJsonObject invalid { { "valid", false } };
    QCOMPARE( MonteCarlo::fromJson( invalid ).getConvergenceFactor(), 0. );
}


void tst_montecarlo::copyConstructor_copiesAllFields() {
    MonteCarlo original {};
    original.setNumericalTolerance( 0.05 );
    original.setMean( 12.3 );
    original.setStdDeviation( 1.1 );
    original.setLowerBound( 10. );
    original.setHigherBound( 14. );
    original.setStatus( "Converged after 100 function evaluations" );
    original.setValid( true );
    original.setConvergenceFactor( 0.25 );
    original.setHistogramXMin( -5. );
    original.setHistogramXMax( 5. );
    original.setHistogramYMax( 0.4 );
    original.setHistogramLowerIndex( 3 );
    original.setHistogramHigherIndex( 60 );
    original.setHistogramValues( { 0.1, 0.2, 0.3, 0.4 } );

    MonteCarlo copy { original };
    QCOMPARE( copy.getNumericalTolerance(), 0.05 );
    QCOMPARE( copy.getMean(), 12.3 );
    QCOMPARE( copy.getStdDeviation(), 1.1 );
    QCOMPARE( copy.getLowerBound(), 10. );
    QCOMPARE( copy.getHigherBound(), 14. );
    QCOMPARE( copy.getStatus(), "Converged after 100 function evaluations" );
    QVERIFY( copy.getValid() );
    QCOMPARE( copy.getConvergenceFactor(), 0.25 );
    QCOMPARE( copy.getHistogramXMin(), -5. );
    QCOMPARE( copy.getHistogramXMax(), 5. );
    QCOMPARE( copy.getHistogramYMax(), 0.4 );
    QCOMPARE( copy.getHistogramLowerIndex(), 3 );
    QCOMPARE( copy.getHistogramHigherIndex(), 60 );
    QCOMPARE(
        copy.getHistogramValues(),
        QList<double>( { 0.1, 0.2, 0.3, 0.4 } )
    );

    MonteCarlo assigned {};
    assigned = original;
    QCOMPARE( assigned.getNumericalTolerance(), 0.05 );
    QCOMPARE( assigned.getMean(), 12.3 );
    QCOMPARE( assigned.getStdDeviation(), 1.1 );
    QCOMPARE( assigned.getLowerBound(), 10. );
    QCOMPARE( assigned.getHigherBound(), 14. );
    QCOMPARE(
        assigned.getStatus(),
        "Converged after 100 function evaluations"
    );
    QVERIFY( assigned.getValid() );
    QCOMPARE( assigned.getConvergenceFactor(), 0.25 );
    QCOMPARE( assigned.getHistogramXMin(), -5. );
    QCOMPARE( assigned.getHistogramXMax(), 5. );
    QCOMPARE( assigned.getHistogramYMax(), 0.4 );
    QCOMPARE( assigned.getHistogramLowerIndex(), 3 );
    QCOMPARE( assigned.getHistogramHigherIndex(), 60 );
    QCOMPARE(
        assigned.getHistogramValues(),
        QList<double>( { 0.1, 0.2, 0.3, 0.4 } )
    );

}


QTEST_MAIN( tst_montecarlo )
#include "tst_montecarlo.moc"
