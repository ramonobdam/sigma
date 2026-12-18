// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "commandlineinterface.h"
#include "exitcodes.h"
#include "samplewriter.h"
#include <QDir>
#include <QEventLoop>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QStringList>
#include <QTextStream>
#include <QUrl>
#include <QtLogging>
#include <csignal>
#include <cstdio>
#include <cstdlib>


CommandLineInterface::CommandLineInterface(
    QCoreApplication *app,
    UncertaintyCalculation *calculation
)   :   mApp { app },
        mCalculation { calculation },
        mParser {},
        // Overwritten with actual names in initializeParser():
        mVersionOption { "version" },
        mProjectLoaded { false }
{
    initializeParser();
    setupSignalHandling();
}


QCoreApplication * CommandLineInterface::getCoreApplication() const {
    return mApp;
}


UncertaintyCalculation * CommandLineInterface::getUncertaintyCalculation()
const {
    return mCalculation;
}


int CommandLineInterface::process() {
    // Use parse() instead of process() to avoid exit()
    if ( !mParser.parse( mApp->arguments() ) ) {
        qCritical().noquote() << mParser.errorText();
        return static_cast<int>( ExitCode::UsageError );
    }

    // Handle help and version manually since parse() doesn't handle them
    if ( mParser.isSet( sHelpOption ) ) {
        QTextStream out { stdout };
        out << mParser.helpText();
        return static_cast<int>( ExitCode::Success );
    }

    if ( mParser.isSet( mVersionOption ) ) {
        QTextStream out { stdout };
        out << mApp->applicationName() << " "
            << mApp->applicationVersion() << "\n";
        return static_cast<int>( ExitCode::Success );
    }

    // Process setting options
    for ( const CLISettingOption &setting : sSettingOptions ) {
        if ( mParser.isSet( setting.option ) ) {
            const QString value { mParser.value( setting.option ) };
            if ( !setting.setter( value ) ) {
                QString msg { setting.option.description() };
                // Remove the pre/post fix from the description:
                msg = msg.mid(
                    sPreFix.size(),
                    msg.size() - sPreFix.size() - sPostFix.size()
                );
                msg += " could not be set: " + value;
                qCritical().noquote() << msg;
                return static_cast<int>( ExitCode::UsageError );
            }
        }
    }

    if ( mParser.isSet( sOpenOption ) ) {
        // Open a project from file
        QUrl url { QUrl::fromLocalFile( mParser.value( sOpenOption ) ) };
        if ( !mCalculation->loadProject( url ) ) {
            return static_cast<int>( ExitCode::LoadError );
        }
        mProjectLoaded = true;
    }

    if ( mParser.isSet( sFromJsonOption ) ) {
        // Load project data in JSON format from stdin
        QTextStream in { stdin };
        QString jsonString { in.readAll() };
        QJsonObject project {};
        QString error {};
        if (
            !UncertaintyCalculation::parseProjectJson(
                jsonString.toUtf8(),
                project,
                error
            )
        ) {
            qCritical().noquote() <<
                "Project JSON could not be loaded:" << error;
            return static_cast<int>( ExitCode::UsageError );
        }

        mCalculation->projectFromJson( project );
        mProjectLoaded = true;
    }

    // The sample export options require the corresponding run option
    if (
        mParser.isSet( sExportSamplesOption ) && !mParser.isSet( sRunOption )
    ) {
        qCritical().noquote() << "--export-samples requires --run";
        return static_cast<int>( ExitCode::UsageError );
    }
    if (
        mParser.isSet( sExportSamplesDirOption ) &&
        !mParser.isSet( sRunAllOption )
    ) {
        qCritical().noquote() << "--export-samples-dir requires --run-all";
        return static_cast<int>( ExitCode::UsageError );
    }
    // Only one JSON output can be printed
    if (
        mParser.isSet( sToJsonOption ) && mParser.isSet( sResultsJsonOption )
    ) {
        qCritical().noquote() <<
            "--to-json and --results-json can't be combined";
        return static_cast<int>( ExitCode::UsageError );
    }
    // The output parameter of --run must exist (with the same case-insensitive
    // lookup as runMonteCarlo(), which selects it again)
    const QString runName { mParser.value( sRunOption ) };
    if (
        mParser.isSet( sRunOption ) &&
        !mCalculation->selectOutputParameterByName( runName )
    ) {
        qCritical().noquote() <<
            "Output parameter '" + runName + "' not available";
        return static_cast<int>( ExitCode::UsageError );
    }

    // A failed simulation doesn't stop the processing: the other simulations
    // and options are processed, so that all results are available. Sigma then
    // exits with the exit code of the failed simulation. An error in the
    // options or files stops the processing.
    int simulationExitCode { static_cast<int>( ExitCode::Success ) };

    if ( mParser.isSet( sRunOption ) ) {
        // Run Monte Carlo simulation for the specified output parameter
        QUrl sampleExportUrl {};
        if ( mParser.isSet( sExportSamplesOption ) ) {
            sampleExportUrl = QUrl::fromLocalFile(
                mParser.value( sExportSamplesOption )
            );
        }
        const int exitCode {
            runMonteCarlo( mParser.value( sRunOption ), sampleExportUrl )
        };
        if ( stopAfterSimulation( exitCode, simulationExitCode ) ) {
            return exitCode;
        }
    }

    if ( mParser.isSet( sRunAllOption ) ) {
        // Run Monte Carlo simulation for all output parameters
        QDir sampleExportDir {};
        const bool exportSamples { mParser.isSet( sExportSamplesDirOption ) };
        if ( exportSamples ) {
            sampleExportDir.setPath( mParser.value( sExportSamplesDirOption ) );
            if ( !sampleExportDir.mkpath( "." ) ) {
                qCritical().noquote() <<
                    "Directory '" + sampleExportDir.path() +
                    "' could not be created";
                return static_cast<int>( ExitCode::ExportError );
            }
        }

        const QStringList names { mCalculation->getOutputParameterNames() };
        const QStringList fileNames { SampleWriter::uniqueFileNames( names ) };
        for ( int i { 0 }; i < names.size(); ++i ) {
            const QString &name { names.at( i ) };
            QUrl sampleExportUrl {};
            if ( exportSamples ) {
                const QString &fileName { fileNames.at( i ) };
                if ( fileName != name + ".csv" ) {
                    // Report the changed file name (on stderr, so stdout
                    // remains available for --to-json and --results-json)
                    qInfo().noquote() << QString(
                        "Samples of output parameter '%1' are exported to "
                        "'%2'"
                    ).arg( name, fileName );
                }
                sampleExportUrl = QUrl::fromLocalFile(
                    sampleExportDir.filePath( fileName )
                );
            }
            const int exitCode { runMonteCarlo( name, sampleExportUrl ) };
            if ( stopAfterSimulation( exitCode, simulationExitCode ) ) {
                return exitCode;
            }
        }
    }

    if ( mParser.isSet( sSaveOption ) ) {
        // Save the project to file
        QUrl url { QUrl::fromLocalFile( mParser.value( sSaveOption ) ) };
        if ( !mCalculation->saveProject( url ) ) {
            return static_cast<int>( ExitCode::SaveError );
        }
    }

    if ( mParser.isSet( sExportOption ) ) {
        // Export the project to CSV file
        QUrl url { QUrl::fromLocalFile( mParser.value( sExportOption ) ) };
        if ( !mCalculation->saveCSV( url ) ) {
            return static_cast<int>( ExitCode::ExportError );
        }
    }

    const bool withResults { mParser.isSet( sResultsJsonOption ) };
    if ( mParser.isSet( sToJsonOption ) || withResults ) {
        // Print the project data to stdout in JSON format, with the GUM
        // results for --results-json
        QJsonDocument doc { mCalculation->projectToJson( withResults ) };
        QTextStream out { stdout };
        out << doc.toJson( QJsonDocument::Indented );
    }

    return simulationExitCode;
}


bool CommandLineInterface::getProjectLoaded() const {
    return mProjectLoaded;
}


void CommandLineInterface::setCoreApplication( QCoreApplication *app ) {
    mApp = app;
}


void CommandLineInterface::setUncertaintyCalculation(
    UncertaintyCalculation *calculation
){
    mCalculation = calculation;
}


bool CommandLineInterface::headless( int argc, char *argv[] ) {
    // Add dashes to option names
    QStringList optionNames { sHeadlessOption.names() };
    for ( int i { 0 }; i < optionNames.size(); ++i ) {
        QString name { optionNames[ i ] };
        name = ( name.size() == 1 ? "-" : "--" ) + name;
        optionNames[ i ] = name;
    }

    // Check if the headless flag is set
    const QStringList &names { optionNames };
    for ( int i { 1 }; i < argc; ++i ) {
        for ( const QString &name : names ) {
            if ( QString( argv[ i ] ) == name ) {
                return true;
            }
        }
    }

    return false;
}


int CommandLineInterface::runMonteCarlo(
    const QString &name,
    const QUrl &sampleExportUrl
) const {
    // Select the output parameter
    if ( mCalculation->selectOutputParameterByName( name ) ) {
        QEventLoop loop {};
        // Connect monteCarloFinished signal to quit signal of eventloop
        QObject::connect(
            mCalculation,
            &UncertaintyCalculation::monteCarloFinished,
            &loop,
            &QEventLoop::quit
        );
        if ( !mCalculation->runMonteCarlo( sampleExportUrl ) ) {
            // The output parameter is invalid, which is logged by
            // runMonteCarlo(). Don't start the event loop:
            // monteCarloFinished() is not emitted.
            return static_cast<int>( ExitCode::SimulationError );
        }
        loop.exec();  // wait for Monte Carlo to finish

        // A sample file that can't be written is an error in the files, which
        // stops the processing. It also makes the simulation fail, so it's
        // checked first.
        const bool exportSamples { !sampleExportUrl.isEmpty() };
        if ( exportSamples && mCalculation->getSampleExportError() ) {
            return sampleExportError( name );
        }
        if ( !mCalculation->getHistogramValid() ) {
            qCritical().noquote() << QString(
                "Monte Carlo simulation failed for output parameter '" +
                name +
                "': " +
                mCalculation->getMonteCarloStatus()
            );
            return static_cast<int>( ExitCode::SimulationError );
        }
        if ( exportSamples && !mCalculation->getSamplesExported() ) {
            return sampleExportError( name );
        }
        return static_cast<int>( ExitCode::Success );
    }
    else {
        qCritical().noquote() <<
            "Output parameter '" + name + "' not available";
        return static_cast<int>( ExitCode::SimulationError );
    }
}


int CommandLineInterface::sampleExportError( const QString &name ) const {
    // The message already says that the samples could not be exported
    qCritical().noquote() << QString(
        "Output parameter '" + name + "': " +
        mCalculation->getSampleExportMessage()
    );
    return static_cast<int>( ExitCode::ExportError );
}


void CommandLineInterface::initializeParser() {
    // Define command-line parser and options
    mParser.setApplicationDescription(
        QString(
            "\n%1 [version %2]\n\n"
            "%3 implements measurement uncertainty calculation in "
            "accordance with the Guide to the expression of Uncertainty "
            "in Measurement (GUM).\n"
            "For more information, see https://github.com/ramonobdam/sigma"
        ).arg(
            APP_DISPLAY_NAME,
            mApp->applicationVersion(),
            mApp->applicationName()
        )
    );

    // Add options
    mParser.addOption( sHelpOption );
    mVersionOption = mParser.addVersionOption();
    mParser.addOption( sHeadlessOption );
    mParser.addOption( sOpenOption );
    mParser.addOption( sRunOption );
    mParser.addOption( sRunAllOption );
    mParser.addOption( sSaveOption );
    mParser.addOption( sExportOption );
    mParser.addOption( sExportSamplesOption );
    mParser.addOption( sExportSamplesDirOption );
    mParser.addOption( sToJsonOption );
    mParser.addOption( sResultsJsonOption );
    mParser.addOption( sFromJsonOption );

    // Add setting options
    for ( const CLISettingOption &setting : sSettingOptions ) {
        mParser.addOption( setting.option );
    }
}


void CommandLineInterface::setupSignalHandling() {
    // Quit when the user presses Ctrl+C
    std::signal(
        SIGINT,
        []( int ) {
            qInfo().noquote() << "Interrupted by user";
            std::exit( static_cast<int> ( ExitCode::Interrupted ) );
        }
    );
}


bool CommandLineInterface::stopAfterSimulation(
    int exitCode,
    int &simulationExitCode
) {
    if ( exitCode == static_cast<int>( ExitCode::SimulationError ) ) {
        simulationExitCode = exitCode;
        return false;
    }
    return exitCode != static_cast<int>( ExitCode::Success );
}
