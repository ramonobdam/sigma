// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include <QByteArray>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QJsonParseError>
#include <QJsonValue>
#include <QObject>
#include <QProcess>
#include <QRegularExpression>
#include <QString>
#include <QStringList>
#include <QTemporaryDir>
#include <QTest>

// Tests of the command-line interface (CommandLineInterface). Sigma is run in
// headless mode as a separate process, as a user or script would run it: the
// tests check the exit code, the output on stdout and stderr, and the files
// that are written. The project data is passed via stdin (--from-json).

// The following environment variable can be used to override the default that
// is set by CMake:
//   SIGMA_EXECUTABLE  path of the Sigma executable
class tst_commandlineinterface : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();

    void version_printsTheVersion();
    void help_printsTheOptions();
    void usageError_data();
    void usageError();
    void open_missingFile_isLoadError();
    void save_missingDirectory_isSaveError();
    void export_missingDirectory_isExportError();
    void run_fails_isSimulationError_data();
    void run_fails_isSimulationError();

    void fromJson_toJson_givesTheSameProject();
    void save_open_givesTheSameProject();
    void export_writesTheCSVFile();
    void run_addsTheMonteCarloResults();
    void runAll_exportsTheSamplesOfAllOutputParameters();
    void options_areProcessedInAFixedOrder();
    void toJson_hasNoGUMResults();
    void resultsJson_containsTheGUMResults();
    void resultsJson_undefinedSensitivity_isNull();
    void failedSimulation_continues_data();
    void failedSimulation_continues();
    void sampleExportError_stops();

private:
    struct RunResult {
        int exitCode { -1 };
        QByteArray out;
        QString err;
    };

    // Runs Sigma headless in the working directory with the arguments and
    // input on stdin. Returns false (with the reason in error) when it
    // couldn't be started or didn't finish.
    bool runSigma(
        const QStringList &arguments,
        RunResult &result,
        QString &error,
        const QByteArray &input = {}
    ) const;
    QString workPath( const QString &fileName ) const;

    static QByteArray projectJson(
        const QJsonArray &inputs,
        const QJsonArray &outputs
    );
    static QByteArray failingProject();
    static QByteArray sumProject();
    // The component of the input parameter with the name, found by its Id in
    // the project
    static QJsonObject component(
        const QJsonObject &project,
        const QJsonArray &components,
        const QString &name
    );
    static QJsonObject input(
        const QString &name,
        double nominalValue,
        double stdUncertainty
    );
    static QJsonObject output( const QString &name, const QString &formula );
    static QJsonObject parseJson( const QByteArray &json, QString &error );
    static QString environmentPath(
        const char *variable,
        const QString &fallback
    );

    // Small Monte Carlo simulations that converge quickly
    inline static const QStringList sFastMonteCarlo {
        "--mcdigits", "1",
        "--mcbatchsize", "1e3"
    };
    static constexpr int sTimeoutMilliseconds { 120000 };

    // The exit codes as documented in the README (Exit codes). They are part
    // of the interface, so they are not taken from ExitCode: a test fails when
    // they change.
    static constexpr int sSuccess { 0 };
    static constexpr int sUsageError { 1 };
    static constexpr int sLoadError { 2 };
    static constexpr int sSaveError { 3 };
    static constexpr int sSimulationError { 4 };
    static constexpr int sExportError { 5 };

    QString mSigmaExecutable;
    QTemporaryDir mWorkDirectory;
};


void tst_commandlineinterface::initTestCase() {
    mSigmaExecutable = environmentPath(
        "SIGMA_EXECUTABLE",
        QString( SIGMA_EXECUTABLE )
    );
    QVERIFY2(
        QFileInfo { mSigmaExecutable }.isExecutable(),
        qPrintable( "Sigma executable not found: " + mSigmaExecutable )
    );
    QVERIFY2(
        mWorkDirectory.isValid(),
        qPrintable( mWorkDirectory.errorString() )
    );
}


void tst_commandlineinterface::version_printsTheVersion() {
    RunResult result {};
    QString error {};
    QVERIFY2( runSigma( { "--version" }, result, error ), qPrintable( error ) );

    QCOMPARE( result.exitCode, sSuccess );
    static const QRegularExpression re { "^\\S+ \\d+\\.\\d+" };
    QVERIFY2(
        re.match( QString::fromUtf8( result.out ) ).hasMatch(),
        result.out.constData()
    );
}


void tst_commandlineinterface::help_printsTheOptions() {
    RunResult result {};
    QString error {};
    QVERIFY2( runSigma( { "--help" }, result, error ), qPrintable( error ) );

    QCOMPARE( result.exitCode, sSuccess );
    const QString help { QString::fromUtf8( result.out ) };
    for ( const QString &option : {
            "--headless",
            "--open",
            "--run",
            "--run-all",
            "--save",
            "--export",
            "--export-samples",
            "--export-samples-dir",
            "--to-json",
            "--results-json",
            "--from-json",
            "--csvdigits",
            "--truncatedof",
            "--mcdigits",
            "--mcbatchsize",
            "--mcmaxbatches"
        } ) {
        QVERIFY2( help.contains( option ), qPrintable( option ) );
    }
}


void tst_commandlineinterface::usageError_data() {
    QTest::addColumn<QStringList>( "arguments" );
    QTest::addColumn<QByteArray>( "input" );
    QTest::addColumn<QString>( "message" );

    QTest::newRow( "unknownOption" )
        << QStringList { "--unknown" } << QByteArray {}
        << "Unknown option";
    QTest::newRow( "invalidSetting" )
        << QStringList { "--csvdigits", "0" } << QByteArray {}
        << "could not be set: 0";
    QTest::newRow( "invalidJson" )
        << QStringList { "--from-json" } << QByteArray { "{" }
        << "Project JSON could not be loaded: invalid JSON";
    QTest::newRow( "exportSamplesWithoutRun" )
        << QStringList { "--from-json", "--export-samples", "samples.csv" }
        << sumProject()
        << "--export-samples requires --run";
    QTest::newRow( "exportSamplesDirWithoutRunAll" )
        << QStringList { "--from-json", "--export-samples-dir", "samples" }
        << sumProject()
        << "--export-samples-dir requires --run-all";
    QTest::newRow( "bothJsonOptions" )
        << QStringList { "--from-json", "--to-json", "--results-json" }
        << sumProject()
        << "--to-json and --results-json can't be combined";
    QTest::newRow( "unknownOutputParameter" )
        << QStringList { "--from-json", "--run", "Q", "--to-json" }
        << sumProject()
        << "Output parameter 'Q' not available";
}


void tst_commandlineinterface::usageError() {
    QFETCH( QStringList, arguments );
    QFETCH( QByteArray, input );
    QFETCH( QString, message );

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma( arguments, result, error, input ),
        qPrintable( error )
    );

    QCOMPARE( result.exitCode, sUsageError );
    QVERIFY2( result.err.contains( message ), qPrintable( result.err ) );
    // Nothing is printed on stdout, e.g. no JSON
    QVERIFY( result.out.isEmpty() );
}


void tst_commandlineinterface::open_missingFile_isLoadError() {
    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            { "--open", workPath( "missing.sig" ), "--to-json" },
            result,
            error
        ),
        qPrintable( error )
    );

    QCOMPARE( result.exitCode, sLoadError );
    QVERIFY( result.out.isEmpty() );
}


void tst_commandlineinterface::save_missingDirectory_isSaveError() {
    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            { "--from-json", "--save", workPath( "missing/project.sig" ) },
            result,
            error,
            sumProject()
        ),
        qPrintable( error )
    );

    QCOMPARE( result.exitCode, sSaveError );
}


void tst_commandlineinterface::export_missingDirectory_isExportError() {
    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            { "--from-json", "--export", workPath( "missing/results.csv" ) },
            result,
            error,
            sumProject()
        ),
        qPrintable( error )
    );

    QCOMPARE( result.exitCode, sExportError );
}


void tst_commandlineinterface::run_fails_isSimulationError_data() {
    QTest::addColumn<QStringList>( "arguments" );
    QTest::addColumn<QByteArray>( "input" );
    QTest::addColumn<QString>( "message" );

    QTest::newRow( "invalidFormula" )
        << QStringList { "--from-json", "--run", "Y" }
        << projectJson(
               { input( "X1", 1., 0.1 ) },
               { output( "Y", "X1 +" ) }
           )
        << "Monte Carlo simulation of invalid output parameter 'Y'";
    // Negative samples of Z give no real value
    QTest::newRow( "invalidOutputValue" )
        << QStringList { "--from-json", "--run", "Y" }
        << projectJson(
               { input( "Z", 0., 0.1 ) },
               { output( "Y", "sqrt(Z)" ) }
           )
        << "Monte Carlo simulation failed for output parameter 'Y'";
}


void tst_commandlineinterface::run_fails_isSimulationError() {
    QFETCH( QStringList, arguments );
    QFETCH( QByteArray, input );
    QFETCH( QString, message );

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma( arguments + sFastMonteCarlo, result, error, input ),
        qPrintable( error )
    );

    QCOMPARE( result.exitCode, sSimulationError );
    QVERIFY2( result.err.contains( message ), qPrintable( result.err ) );
}


void tst_commandlineinterface::fromJson_toJson_givesTheSameProject() {
    RunResult first {};
    QString error {};
    QVERIFY2(
        runSigma( { "--from-json", "--to-json" }, first, error, sumProject() ),
        qPrintable( error )
    );
    QCOMPARE( first.exitCode, sSuccess );

    const QJsonObject project { parseJson( first.out, error ) };
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
    const QJsonArray inputs { project[ "inputParameters" ].toArray() };
    QCOMPARE( inputs.size(), 2 );
    QCOMPARE( inputs.at( 0 ).toObject()[ "name" ].toString(), "X1" );
    QCOMPARE( inputs.at( 1 ).toObject()[ "name" ].toString(), "X2" );
    const QJsonArray outputs { project[ "outputParameters" ].toArray() };
    QCOMPARE( outputs.size(), 1 );
    QCOMPARE( outputs.at( 0 ).toObject()[ "formula" ].toString(), "X1 + X2" );

    // The printed project can be loaded again: it doesn't change, as it
    // contains all Ids
    RunResult second {};
    QVERIFY2(
        runSigma( { "--from-json", "--to-json" }, second, error, first.out ),
        qPrintable( error )
    );
    QCOMPARE( second.exitCode, sSuccess );
    QCOMPARE( parseJson( second.out, error ), project );
}


void tst_commandlineinterface::save_open_givesTheSameProject() {
    const QString projectFile { workPath( "saveOpen.sig" ) };

    RunResult saved {};
    QString error {};
    QVERIFY2(
        runSigma(
            { "--from-json", "--save", projectFile, "--to-json" },
            saved,
            error,
            sumProject()
        ),
        qPrintable( error )
    );
    QCOMPARE( saved.exitCode, sSuccess );
    QVERIFY( QFileInfo::exists( projectFile ) );

    RunResult opened {};
    QVERIFY2(
        runSigma( { "--open", projectFile, "--to-json" }, opened, error ),
        qPrintable( error )
    );
    QCOMPARE( opened.exitCode, sSuccess );
    QCOMPARE( parseJson( opened.out, error ), parseJson( saved.out, error ) );
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
}


void tst_commandlineinterface::export_writesTheCSVFile() {
    const QString csvFile { workPath( "export.csv" ) };

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            { "--from-json", "--export", csvFile },
            result,
            error,
            sumProject()
        ),
        qPrintable( error )
    );
    QCOMPARE( result.exitCode, sSuccess );

    QFile file { csvFile };
    QVERIFY( file.open( QIODevice::ReadOnly | QIODevice::Text ) );
    const QString csv { QString::fromUtf8( file.readAll() ) };
    QVERIFY( csv.contains( "Combined uncertainty:" ) );
    QVERIFY( csv.contains( "X1 + X2" ) );
}


void tst_commandlineinterface::run_addsTheMonteCarloResults() {
    const QString samplesFile { workPath( "run.csv" ) };

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            QStringList {
                "--from-json",
                "--run", "y1",  // case-insensitive
                "--export-samples", samplesFile,
                "--to-json"
            } + sFastMonteCarlo,
            result,
            error,
            sumProject()
        ),
        qPrintable( error )
    );
    QCOMPARE( result.exitCode, sSuccess );

    const QJsonObject project { parseJson( result.out, error ) };
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
    const QJsonObject monteCarlo {
        project[ "outputParameters" ].toArray().at( 0 ).toObject()
            [ "monteCarlo" ].toObject()
    };
    QVERIFY( monteCarlo[ "valid" ].toBool() );
    // The estimate is 3 and the standard uncertainty 0.5
    QVERIFY( qAbs( monteCarlo[ "mean" ].toDouble() - 3. ) < 0.1 );
    QVERIFY( qAbs( monteCarlo[ "stdDeviation" ].toDouble() - 0.5 ) < 0.1 );
    QVERIFY( QFileInfo::exists( samplesFile ) );
}


void tst_commandlineinterface::runAll_exportsTheSamplesOfAllOutputParameters(
) {
    const QString samplesDirectory { workPath( "samples" ) };
    const QByteArray project {
        projectJson(
            { input( "X1", 1., 0.3 ), input( "X2", 2., 0.4 ) },
            { output( "Y1", "X1 + X2" ), output( "Y2", "X1 * X2" ) }
        )
    };

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            QStringList {
                "--from-json",
                "--run-all",
                "--export-samples-dir", samplesDirectory,
                "--to-json"
            } + sFastMonteCarlo,
            result,
            error,
            project
        ),
        qPrintable( error )
    );
    QCOMPARE( result.exitCode, sSuccess );

    const QJsonObject json { parseJson( result.out, error ) };
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
    for ( const QJsonValue &value : json[ "outputParameters" ].toArray() ) {
        const QJsonObject output { value.toObject() };
        const QString name { output[ "name" ].toString() };
        QVERIFY2(
            output[ "monteCarlo" ].toObject()[ "valid" ].toBool(),
            qPrintable( name )
        );
        QVERIFY2(
            QFileInfo::exists( samplesDirectory + "/" + name + ".csv" ),
            qPrintable( name )
        );
    }
}


// The options are processed in a fixed order, not in the order of the
// arguments: the project is saved after the simulation, and the CSV export
// contains its results
void tst_commandlineinterface::options_areProcessedInAFixedOrder() {
    const QString projectFile { workPath( "order.sig" ) };
    const QString csvFile { workPath( "order.csv" ) };

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            QStringList {
                "--export", csvFile,
                "--save", projectFile,
                "--run", "Y1",
                "--from-json"
            } + sFastMonteCarlo,
            result,
            error,
            sumProject()
        ),
        qPrintable( error )
    );
    QCOMPARE( result.exitCode, sSuccess );

    QFile file { projectFile };
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    const QJsonObject project { parseJson( file.readAll(), error ) };
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
    QVERIFY(
        project[ "outputParameters" ].toArray().at( 0 ).toObject()
            [ "monteCarlo" ].toObject()[ "valid" ].toBool()
    );

    QFile csv { csvFile };
    QVERIFY( csv.open( QIODevice::ReadOnly | QIODevice::Text ) );
    QVERIFY( QString::fromUtf8( csv.readAll() ).contains( "Converged" ) );
}


void tst_commandlineinterface::toJson_hasNoGUMResults() {
    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma( { "--from-json", "--to-json" }, result, error, sumProject() ),
        qPrintable( error )
    );
    QCOMPARE( result.exitCode, sSuccess );

    const QJsonObject project { parseJson( result.out, error ) };
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
    const QJsonObject output {
        project[ "outputParameters" ].toArray().at( 0 ).toObject()
    };
    QVERIFY( output.contains( "monteCarlo" ) );
    QVERIFY( !output.contains( "results" ) );
}


void tst_commandlineinterface::resultsJson_containsTheGUMResults() {
    const QByteArray project {
        projectJson(
            { input( "X1", 1., 0.3 ), input( "X2", 2., 0.4 ) },
            { output( "Y1", "X1 + X2" ), output( "Y2", "X1 +" ) }
        )
    };

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma( { "--from-json", "--results-json" }, result, error, project ),
        qPrintable( error )
    );
    QCOMPARE( result.exitCode, sSuccess );

    const QJsonObject json { parseJson( result.out, error ) };
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
    const QJsonArray outputs { json[ "outputParameters" ].toArray() };
    QCOMPARE( outputs.size(), 2 );

    // The project data is the same as for --to-json
    QVERIFY( outputs.at( 0 ).toObject().contains( "monteCarlo" ) );
    QCOMPARE( json[ "inputParameters" ].toArray().size(), 2 );

    // Y1 = X1 + X2: u = sqrt(0.3^2 + 0.4^2) = 0.5
    const QJsonObject y1 { outputs.at( 0 ).toObject()[ "results" ].toObject() };
    QCOMPARE( y1[ "valid" ].toBool(), true );
    QCOMPARE( y1[ "error" ].toString(),
              QString( "Input parameters detected: X1, X2" ) );
    QCOMPARE( y1[ "estimate" ].toDouble(), 3. );
    QVERIFY( qAbs( y1[ "standardUncertainty" ].toDouble() - 0.5 ) < 1e-6 );
    // Infinite effective DOF
    QVERIFY( y1.contains( "effectiveDOF" ) );
    QVERIFY( y1[ "effectiveDOF" ].isNull() );
    QVERIFY( qAbs( y1[ "coverageFactor" ].toDouble() - 1.959964 ) < 1e-6 );
    QVERIFY(
        qAbs( y1[ "expandedUncertainty" ].toDouble() - 0.979982 ) < 1e-6
    );
    const QJsonArray components { y1[ "components" ].toArray() };
    QCOMPARE( components.size(), 2 );
    // Contributions 0.3^2 / 0.5^2 and 0.4^2 / 0.5^2
    const QJsonObject x1 { component( json, components, "X1" ) };
    const QJsonObject x2 { component( json, components, "X2" ) };
    QVERIFY( qAbs( x1[ "sensitivity" ].toDouble() - 1. ) < 1e-6 );
    QVERIFY( qAbs( x2[ "sensitivity" ].toDouble() - 1. ) < 1e-6 );
    QVERIFY( qAbs( x1[ "totalContribution" ].toDouble() - 0.36 ) < 1e-6 );
    QVERIFY( qAbs( x2[ "totalContribution" ].toDouble() - 0.64 ) < 1e-6 );

    // Y2 has an invalid formula: only the error is given
    const QJsonObject y2 { outputs.at( 1 ).toObject()[ "results" ].toObject() };
    QCOMPARE( y2.keys(), QStringList( { "error", "valid" } ) );
    QCOMPARE( y2[ "valid" ].toBool(), false );
    QVERIFY( !y2[ "error" ].toString().isEmpty() );
}


// The sensitivity of sqrt(Z) is undefined at Z = 0
void tst_commandlineinterface::resultsJson_undefinedSensitivity_isNull() {
    const QByteArray project {
        projectJson(
            { input( "Z", 0., 0.1 ), input( "X1", 1., 1. ) },
            { output( "Y", "sqrt(Z) + X1" ) }
        )
    };

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma( { "--from-json", "--results-json" }, result, error, project ),
        qPrintable( error )
    );
    QCOMPARE( result.exitCode, sSuccess );

    const QJsonObject json { parseJson( result.out, error ) };
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
    const QJsonObject results {
        json[ "outputParameters" ].toArray().at( 0 ).toObject()
            [ "results" ].toObject()
    };
    QCOMPARE( results[ "valid" ].toBool(), true );
    QCOMPARE( results[ "estimate" ].toDouble(), 1. );
    for ( const QString &key : {
            "standardUncertainty",
            "effectiveDOF",
            "coverageFactor",
            "expandedUncertainty"
        } ) {
        QVERIFY2( results.contains( key ), qPrintable( key ) );
        QVERIFY2( results[ key ].isNull(), qPrintable( key ) );
    }
    const QJsonObject z {
        component( json, results[ "components" ].toArray(), "Z" )
    };
    QVERIFY( z.contains( "sensitivity" ) );
    QVERIFY( z[ "sensitivity" ].isNull() );
    QVERIFY( z[ "component" ].isNull() );
}


// A failed simulation doesn't stop the processing: the other simulations and
// options are processed and the JSON is printed. The exit code is that of the
// failed simulation.
void tst_commandlineinterface::failedSimulation_continues_data() {
    QTest::addColumn<QStringList>( "arguments" );
    QTest::addColumn<bool>( "runAll" );
    QTest::addColumn<bool>( "withResults" );

    QTest::newRow( "run_toJson" )
        << QStringList { "--run", "Y2", "--to-json" } << false << false;
    QTest::newRow( "run_resultsJson" )
        << QStringList { "--run", "Y2", "--results-json" } << false << true;
    QTest::newRow( "runAll_toJson" )
        << QStringList { "--run-all", "--to-json" } << true << false;
    QTest::newRow( "runAll_resultsJson" )
        << QStringList { "--run-all", "--results-json" } << true << true;
}


void tst_commandlineinterface::failedSimulation_continues() {
    QFETCH( QStringList, arguments );
    QFETCH( bool, runAll );
    QFETCH( bool, withResults );

    const QString projectFile {
        workPath( QString( "failed_%1.sig" ).arg( QTest::currentDataTag() ) )
    };

    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            QStringList { "--from-json", "--save", projectFile } + arguments +
                sFastMonteCarlo,
            result,
            error,
            failingProject()
        ),
        qPrintable( error )
    );

    QCOMPARE( result.exitCode, sSimulationError );
    QVERIFY2(
        result.err.contains(
            "Monte Carlo simulation failed for output parameter 'Y2'"
        ),
        qPrintable( result.err )
    );
    // The options after the simulations are processed
    QVERIFY( QFileInfo::exists( projectFile ) );

    const QJsonObject json { parseJson( result.out, error ) };
    QVERIFY2( error.isEmpty(), qPrintable( error ) );
    const QJsonArray outputs { json[ "outputParameters" ].toArray() };
    QCOMPARE( outputs.size(), 3 );

    // The reason is in the status of the simulation
    const QJsonObject y2 { outputs.at( 1 ).toObject() };
    QCOMPARE( y2[ "name" ].toString(), QString( "Y2" ) );
    const QJsonObject monteCarlo { y2[ "monteCarlo" ].toObject() };
    QVERIFY( !monteCarlo[ "valid" ].toBool() );
    QVERIFY2(
        monteCarlo[ "status" ].toString().contains( "Invalid output value" ),
        qPrintable( monteCarlo[ "status" ].toString() )
    );
    QCOMPARE( y2.contains( "results" ), withResults );

    // With --run-all, the simulations of Y1 and Y3 have run as well
    for ( const int i : { 0, 2 } ) {
        const QJsonObject output { outputs.at( i ).toObject() };
        QCOMPARE(
            output[ "monteCarlo" ].toObject()[ "valid" ].toBool(),
            runAll
        );
    }
}


// Other errors than a failed simulation stop the processing, e.g. samples
// that can't be exported
void tst_commandlineinterface::sampleExportError_stops() {
    RunResult result {};
    QString error {};
    QVERIFY2(
        runSigma(
            QStringList {
                "--from-json",
                "--run", "Y1",
                "--export-samples", workPath( "missing/samples.csv" ),
                "--to-json"
            } + sFastMonteCarlo,
            result,
            error,
            sumProject()
        ),
        qPrintable( error )
    );

    QCOMPARE( result.exitCode, sExportError );
    QVERIFY( result.out.isEmpty() );
}


bool tst_commandlineinterface::runSigma(
    const QStringList &arguments,
    RunResult &result,
    QString &error,
    const QByteArray &input
) const {
    const QStringList allArguments { QStringList { "--headless" } + arguments };
    QProcess process {};
    process.setWorkingDirectory( mWorkDirectory.path() );
    process.start( mSigmaExecutable, allArguments );
    if ( !process.waitForStarted( sTimeoutMilliseconds ) ) {
        error = "Could not start " + mSigmaExecutable + ": " +
                process.errorString();
        return false;
    }

    // Always close stdin, so that --from-json doesn't wait for more input
    process.write( input );
    process.closeWriteChannel();

    if ( !process.waitForFinished( sTimeoutMilliseconds ) ) {
        process.kill();
        process.waitForFinished();
        error = "Timeout: " + allArguments.join( " " );
        return false;
    }
    if ( process.exitStatus() != QProcess::NormalExit ) {
        error = "Crashed: " + allArguments.join( " " );
        return false;
    }

    result.exitCode = process.exitCode();
    result.out = process.readAllStandardOutput();
    result.err = QString::fromUtf8( process.readAllStandardError() );
    return true;
}


QString tst_commandlineinterface::workPath( const QString &fileName ) const {
    return mWorkDirectory.filePath( fileName );
}


QByteArray tst_commandlineinterface::projectJson(
    const QJsonArray &inputs,
    const QJsonArray &outputs
) {
    QJsonObject project {};
    project[ "inputParameters" ] = inputs;
    project[ "correlations" ] = QJsonArray {};
    project[ "outputParameters" ] = outputs;
    return QJsonDocument( project ).toJson();
}


// The simulation of Y2 fails: negative samples of Z give no real value
QByteArray tst_commandlineinterface::failingProject() {
    return projectJson(
        {
            input( "X1", 1., 0.3 ),
            input( "X2", 2., 0.4 ),
            input( "Z", 0., 0.1 )
        },
        {
            output( "Y1", "X1 + X2" ),
            output( "Y2", "sqrt(Z)" ),
            output( "Y3", "X1 * X2" )
        }
    );
}


// Y1 = X1 + X2 with an estimate of 3 and a standard uncertainty of 0.5
QByteArray tst_commandlineinterface::sumProject() {
    return projectJson(
        { input( "X1", 1., 0.3 ), input( "X2", 2., 0.4 ) },
        { output( "Y1", "X1 + X2" ) }
    );
}


QJsonObject tst_commandlineinterface::component(
    const QJsonObject &project,
    const QJsonArray &components,
    const QString &name
) {
    QString id {};
    for ( const QJsonValue &value : project[ "inputParameters" ].toArray() ) {
        if ( value.toObject()[ "name" ].toString() == name ) {
            id = value.toObject()[ "Id" ].toString();
        }
    }
    for ( const QJsonValue &value : components ) {
        if ( value.toObject()[ "IdInputParameter" ].toString() == id ) {
            return value.toObject();
        }
    }
    return {};
}


QJsonObject tst_commandlineinterface::input(
    const QString &name,
    double nominalValue,
    double stdUncertainty
) {
    QJsonObject json {};
    json[ "name" ] = name;
    json[ "nominalValue" ] = nominalValue;
    json[ "stdUncertainty" ] = stdUncertainty;
    json[ "distribution" ] = "normal";
    json[ "DOFInfinite" ] = true;
    return json;
}


QJsonObject tst_commandlineinterface::output(
    const QString &name,
    const QString &formula
) {
    QJsonObject json {};
    json[ "name" ] = name;
    json[ "formula" ] = formula;
    return json;
}


QJsonObject tst_commandlineinterface::parseJson(
    const QByteArray &json,
    QString &error
) {
    QJsonParseError parseError {};
    const QJsonDocument document {
        QJsonDocument::fromJson( json, &parseError )
    };
    if ( parseError.error != QJsonParseError::NoError ) {
        error = "Invalid JSON: " + parseError.errorString();
        return {};
    }
    if ( !document.isObject() ) {
        error = "The JSON is not an object";
        return {};
    }
    return document.object();
}


QString tst_commandlineinterface::environmentPath(
    const char *variable,
    const QString &fallback
) {
    const QByteArray value { qgetenv( variable ) };
    return value.isEmpty() ? fallback : QString::fromLocal8Bit( value );
}


QTEST_GUILESS_MAIN( tst_commandlineinterface )

#include "tst_commandlineinterface.moc"
