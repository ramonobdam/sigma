// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "correlation.h"
#include "inputparameter.h"
#include "outputparameter.h"
#include "settings.h"
#include "uncertaintycalculation.h"
#include "undostack.h"
#include <QCoreApplication>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QSignalSpy>
#include <QTemporaryDir>
#include <QTest>
#include <QUrl>
#include <functional>
#include <limits>

// Tests of the project file monitor of UncertaintyCalculation: detecting a
// change or removal of the open project file outside of the application, the
// unsaved state, Auto Save and the output lock. The regression cases check
// that a change is reported exactly when loading the changed file gives
// another project.

using Edit = std::function<void( QJsonObject & )>;
Q_DECLARE_METATYPE( Edit )

class tst_projectfilemonitor : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();
    void cleanup();

    void modified_isEmittedOnceUntilReadOrWritten();
    void removed_isEmittedOnceUntilReadOrWritten();
    void fileSystemNotifications_atomicReplaceAndRemoval();
    void changesOutsideLoadedData_areIgnored();
    void rejectedElements_areIgnored();
    void unparseableFile_isModified();
    void noProjectFile_isNotMonitored();
    void savedNonFiniteValues_areNotModified();

    void unsavedChanges_detectedChange_staysUnsaved();
    void autoSave_isPausedAfterDetectedChange();
    void autoSave_isPausedAfterDetectedRemoval();

    void detection_matchesLoadedData_data();
    void detection_matchesLoadedData();
};


namespace {
    const QString sX1 { "{11111111-1111-1111-1111-111111111111}" };
    const QString sX2 { "{22222222-2222-2222-2222-222222222222}" };
    const QString sY1 { "{33333333-3333-3333-3333-333333333333}" };
    const QString sC1 { "{44444444-4444-4444-4444-444444444444}" };
    const QString sId5 { "{55555555-5555-5555-5555-555555555555}" };
    const QString sId6 { "{66666666-6666-6666-6666-666666666666}" };
    const QString sId8 { "{88888888-8888-8888-8888-888888888888}" };

    QJsonObject input( const QString &id, const QString &name ) {
        QJsonObject json {};
        json[ "Id" ] = id;
        json[ "name" ] = name;
        json[ "unit" ] = "m";
        json[ "nominalValue" ] = 1.;
        json[ "stdUncertainty" ] = 0.5;
        json[ "DOFInfinite" ] = false;
        json[ "DOF" ] = 10;
        json[ "distribution" ] = "normal";
        return json;
    }

    QJsonObject correlation(
        const QString &id,
        const QString &idA,
        const QString &idB,
        double coefficient
    ) {
        QJsonObject json {};
        json[ "Id" ] = id;
        json[ "IdInputParameterA" ] = idA;
        json[ "IdInputParameterB" ] = idB;
        json[ "correlation" ] = coefficient;
        return json;
    }

    QJsonObject output(
        const QString &id,
        const QString &name,
        const QString &formula
    ) {
        QJsonObject json {};
        json[ "Id" ] = id;
        json[ "name" ] = name;
        json[ "formula" ] = formula;
        return json;
    }

    // Project with the inputs X1 and X2, the correlation X1-X2 and the output
    // Y1 = X1 + X2 with Monte Carlo results
    QJsonObject baseProject() {
        QJsonObject monteCarlo {};
        monteCarlo[ "numericalTolerance" ] = 0.01;
        monteCarlo[ "mean" ] = 2.;
        monteCarlo[ "stdDeviation" ] = 0.7;
        monteCarlo[ "lowerBound" ] = 0.6;
        monteCarlo[ "higherBound" ] = 3.4;
        monteCarlo[ "status" ] = "Converged after 30,000 function evaluations";
        monteCarlo[ "valid" ] = true;
        monteCarlo[ "histogramXMin" ] = 0.;
        monteCarlo[ "histogramXMax" ] = 4.;
        monteCarlo[ "histogramYMax" ] = 10.;
        monteCarlo[ "histogramLowerIndex" ] = 1;
        monteCarlo[ "histogramHigherIndex" ] = 3;
        monteCarlo[ "histogramValues" ] = QJsonArray { 1., 5., 10., 5. };
        QJsonObject y1 { output( sY1, "Y1", "X1 + X2" ) };
        y1[ "unit" ] = "m";
        y1[ "confidence" ] = 0.95;
        y1[ "monteCarlo" ] = monteCarlo;

        QJsonObject project {};
        // Any version (not loaded and not compared by the monitor)
        project[ "Sigma version" ] = "1.0.0";
        project[ "inputParameters" ] =
            QJsonArray { input( sX1, "X1" ), input( sX2, "X2" ) };
        project[ "correlations" ] =
            QJsonArray { correlation( sC1, sX1, sX2, 0.5 ) };
        project[ "outputParameters" ] = QJsonArray { y1 };
        return project;
    }

    void editElement(
        QJsonObject &project,
        const QString &array,
        int index,
        const QString &field,
        const QJsonValue &value
    ) {
        QJsonArray elements( project[ array ].toArray() );
        QJsonObject element { elements[ index ].toObject() };
        if ( value.isUndefined() ) {
            element.remove( field );
        }
        else {
            element[ field ] = value;
        }
        elements[ index ] = element;
        project[ array ] = elements;
    }

    void editMonteCarlo(
        QJsonObject &project,
        const QString &field,
        const QJsonValue &value
    ) {
        QJsonArray outputs( project[ "outputParameters" ].toArray() );
        QJsonObject y1 { outputs[ 0 ].toObject() };
        QJsonObject monteCarlo { y1[ "monteCarlo" ].toObject() };
        if ( value.isUndefined() ) {
            monteCarlo.remove( field );
        }
        else {
            monteCarlo[ field ] = value;
        }
        y1[ "monteCarlo" ] = monteCarlo;
        outputs[ 0 ] = y1;
        project[ "outputParameters" ] = outputs;
    }

    void append(
        QJsonObject &project,
        const QString &array,
        const QJsonValue &value
    ) {
        QJsonArray elements( project[ array ].toArray() );
        elements.append( value );
        project[ array ] = elements;
    }

    bool writeFile( const QString &path, const QByteArray &data ) {
        QFile file( path );
        if ( !file.open( QIODevice::WriteOnly | QIODevice::Truncate ) ) {
            return false;
        }
        return file.write( data ) == data.size();
    }

    bool writeProject(
        const QString &path,
        const QJsonObject &project,
        QJsonDocument::JsonFormat format = QJsonDocument::Indented
    ) {
        return writeFile( path, QJsonDocument( project ).toJson( format ) );
    }

    QByteArray readFile( const QString &path ) {
        QFile file( path );
        if ( !file.open( QIODevice::ReadOnly ) ) {
            return {};
        }
        return file.readAll();
    }

    bool unsaved( const UncertaintyCalculation &calc ) {
        // 'unsavedChanges' is a Q_PROPERTY with a private getter
        return calc.property( "unsavedChanges" ).toBool();
    }

    bool outOfSync( const UncertaintyCalculation &calc ) {
        return calc.property( "projectFileOutOfSync" ).toBool();
    }

    void addInput( UncertaintyCalculation &calc, const QString &name ) {
        InputParameter parameter {};
        parameter.setName( name );
        parameter.setStdUncertainty( 1. );
        calc.addInputParameter( &parameter );
    }
}


void tst_projectfilemonitor::initTestCase() {
    // Dedicated organization/application name for QSettings (none of these
    // tests touch the real user configuration)
    QCoreApplication::setOrganizationName( "SigmaTests" );
    QCoreApplication::setApplicationName( "SigmaTests" );
    OutputParameter::setCollectVariables( true );
}


void tst_projectfilemonitor::cleanup() {
    QVERIFY( Settings::setAutoSaveProject( false ) );
    UndoStack::instance().clear();
    OutputParameter::clearModel();
    Correlation::clearModel();
    InputParameter::clearModel();
}


void tst_projectfilemonitor::modified_isEmittedOnceUntilReadOrWritten() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };
    QSignalSpy removed { &calc, &UncertaintyCalculation::projectFileRemoved };

    // Unchanged file
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 0 );

    // Changed file: emitted once, also after further changes
    QJsonObject changed { baseProject() };
    editElement( changed, "inputParameters", 0, "nominalValue", 2. );
    QVERIFY( writeProject( path, changed ) );
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 1 );
    QVERIFY( outOfSync( calc ) );
    editElement( changed, "inputParameters", 0, "nominalValue", 3. );
    QVERIFY( writeProject( path, changed ) );
    calc.checkProjectFile();
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 1 );

    // Writing the file (save) resets it
    QVERIFY( calc.saveProject() );
    QVERIFY( !outOfSync( calc ) );
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 1 );
    QVERIFY( writeProject( path, changed ) );
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 2 );

    // Reading the file (load) resets it
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QVERIFY( !outOfSync( calc ) );
    QVERIFY( writeProject( path, baseProject() ) );
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 3 );
    QCOMPARE( removed.count(), 0 );

    calc.newProject();
}


void tst_projectfilemonitor::removed_isEmittedOnceUntilReadOrWritten() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };
    QSignalSpy removed { &calc, &UncertaintyCalculation::projectFileRemoved };

    QVERIFY( QFile::remove( path ) );
    calc.checkProjectFile();
    calc.checkProjectFile();
    QCOMPARE( removed.count(), 1 );
    QCOMPARE( modified.count(), 0 );
    QVERIFY( outOfSync( calc ) );

    // The project file path is kept: saving recreates the file and resets it
    QCOMPARE( calc.property( "projectFilePath" ).toUrl(),
              QUrl::fromLocalFile( path ) );
    QVERIFY( calc.saveProject() );
    QVERIFY( QFile::exists( path ) );
    QVERIFY( !outOfSync( calc ) );
    QVERIFY( QFile::remove( path ) );
    calc.checkProjectFile();
    QCOMPARE( removed.count(), 2 );

    // A file that reappears with the same project data isn't reported
    QVERIFY( calc.saveProject() );
    const QByteArray saved { readFile( path ) };
    QVERIFY( QFile::remove( path ) );
    calc.checkProjectFile();
    QCOMPARE( removed.count(), 3 );
    QVERIFY( writeFile( path, saved ) );
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 0 );

    calc.newProject();
}


void tst_projectfilemonitor::fileSystemNotifications_atomicReplaceAndRemoval(
) {
    // The file system notifications (debounced) start the check: after an
    // atomic replace (temporary file + rename) the file is still monitored
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    const QString temporaryPath { tempDir.filePath( "project.sig.tmp" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };
    QSignalSpy removed { &calc, &UncertaintyCalculation::projectFileRemoved };

    // Atomic replace with other project data
    QJsonObject changed { baseProject() };
    editElement( changed, "inputParameters", 0, "nominalValue", 2. );
    QVERIFY( writeProject( temporaryPath, changed ) );
    QVERIFY( QFile::remove( path ) );
    QVERIFY( QFile::rename( temporaryPath, path ) );
    QTRY_COMPARE_WITH_TIMEOUT( modified.count(), 1, 10000 );
    QCOMPARE( removed.count(), 0 );

    // After saving (the loaded base project), the replaced file is monitored
    // again: an in-place write is detected
    QVERIFY( calc.saveProject() );
    QTest::qWait( 500 );
    QCOMPARE( modified.count(), 1 );
    QVERIFY( writeProject( path, changed ) );
    QTRY_COMPARE_WITH_TIMEOUT( modified.count(), 2, 10000 );

    // Removal
    QVERIFY( calc.saveProject() );
    QVERIFY( QFile::remove( path ) );
    QTRY_COMPARE_WITH_TIMEOUT( removed.count(), 1, 10000 );
    QCOMPARE( modified.count(), 2 );

    calc.newProject();
}


void tst_projectfilemonitor::changesOutsideLoadedData_areIgnored() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };

    // Sigma version, formatting and an unknown field
    QJsonObject project { baseProject() };
    project[ "Sigma version" ] = "9.9.9";
    project[ "comment" ] = "Not loaded by Sigma";
    editElement( project, "inputParameters", 1, "remark", "Not loaded" );
    QVERIFY( writeProject( path, project, QJsonDocument::Compact ) );
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 0 );
    QVERIFY( !unsaved( calc ) );
    QVERIFY( !outOfSync( calc ) );

    calc.newProject();
}


void tst_projectfilemonitor::rejectedElements_areIgnored() {
    // Elements that the loader rejects or values it corrects to the same
    // value don't change the loaded project
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };

    QJsonObject project { baseProject() };
    append( project, "inputParameters", input( sId5, "pi" ) );
    append( project, "correlations", correlation( sId6, sX2, sX1, 0.3 ) );
    append( project, "outputParameters", output( sId8, "", "X1" ) );
    editElement( project, "inputParameters", 0, "name", " X1 " );
    QVERIFY( writeProject( path, project ) );
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 0 );

    calc.newProject();
}


void tst_projectfilemonitor::unparseableFile_isModified() {
    // A project file that can no longer be loaded is reported as modified
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };

    QVERIFY( writeFile( path, "{ \"inputParameters\": [" ) );
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 1 );

    calc.newProject();
}


void tst_projectfilemonitor::noProjectFile_isNotMonitored() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };
    QSignalSpy removed { &calc, &UncertaintyCalculation::projectFileRemoved };

    // No project file yet
    calc.checkProjectFile();

    // A new project stops monitoring the previous project file
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    calc.newProject();
    QVERIFY( QFile::remove( path ) );
    calc.checkProjectFile();
    QTest::qWait( 500 );

    QCOMPARE( modified.count(), 0 );
    QCOMPARE( removed.count(), 0 );
    QVERIFY( !unsaved( calc ) );
}


void tst_projectfilemonitor::savedNonFiniteValues_areNotModified() {
    // Infinite and NaN values are written as null: the project data that was
    // written (and is read back) is the baseline, not the data in memory
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };

    UncertaintyCalculation calc {};
    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setNominalValue( std::numeric_limits<double>::infinity() );
    calc.addInputParameter( &x1 );
    InputParameter x2 {};
    x2.setName( "X2" );
    x2.setNominalValue( std::numeric_limits<double>::quiet_NaN() );
    calc.addInputParameter( &x2 );
    QVERIFY( calc.saveProject( QUrl::fromLocalFile( path ) ) );
    QVERIFY( readFile( path ).contains( "null" ) );

    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };
    calc.checkProjectFile();
    QCOMPARE( modified.count(), 0 );
    QVERIFY( !unsaved( calc ) );

    calc.newProject();
}


void tst_projectfilemonitor::unsavedChanges_detectedChange_staysUnsaved() {
    // After a detected change, the project no longer equals the stored
    // project: also after an edit and its undo, and when the file is changed
    // back to the original data. Saving makes it saved again.
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QVERIFY( !unsaved( calc ) );

    QJsonObject changed { baseProject() };
    editElement( changed, "inputParameters", 0, "nominalValue", 2. );
    QVERIFY( writeProject( path, changed ) );
    calc.checkProjectFile();
    QVERIFY( unsaved( calc ) );

    addInput( calc, "X3" );
    calc.undo();
    QVERIFY( unsaved( calc ) );

    const QByteArray original { QJsonDocument( baseProject() ).toJson() };
    QVERIFY( writeFile( path, original ) );
    calc.checkProjectFile();
    QVERIFY( unsaved( calc ) );

    // The detection doesn't write the file
    QCOMPARE( readFile( path ), original );

    QVERIFY( calc.saveProject() );
    QVERIFY( !unsaved( calc ) );

    calc.newProject();
}


void tst_projectfilemonitor::autoSave_isPausedAfterDetectedChange() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QVERIFY( Settings::setAutoSaveProject( true ) );

    // External change: detecting it doesn't save
    QJsonObject changed { baseProject() };
    editElement( changed, "inputParameters", 0, "nominalValue", 2. );
    const QByteArray external { QJsonDocument( changed ).toJson() };
    QVERIFY( writeFile( path, external ) );
    calc.checkProjectFile();
    QCOMPARE( readFile( path ), external );

    // The next edit isn't Auto Saved and stays unsaved
    addInput( calc, "X3" );
    QCOMPARE( readFile( path ), external );
    QVERIFY( unsaved( calc ) );

    // An explicit save resumes Auto Save
    QVERIFY( calc.saveProject() );
    QVERIFY( !unsaved( calc ) );
    addInput( calc, "X4" );
    QVERIFY( !unsaved( calc ) );
    QVERIFY( readFile( path ).contains( "\"X4\"" ) );

    calc.newProject();
}


void tst_projectfilemonitor::autoSave_isPausedAfterDetectedRemoval() {
    // A removed project file isn't recreated by Auto Save
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QVERIFY( writeProject( path, baseProject() ) );

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    QVERIFY( Settings::setAutoSaveProject( true ) );

    QVERIFY( QFile::remove( path ) );
    calc.checkProjectFile();
    addInput( calc, "X3" );
    QVERIFY( !QFile::exists( path ) );
    QVERIFY( unsaved( calc ) );

    // Reloading another file (or loading) resumes Auto Save
    QVERIFY( writeProject( path, baseProject() ) );
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( path ) ) );
    addInput( calc, "X3" );
    QVERIFY( !unsaved( calc ) );
    QVERIFY( readFile( path ).contains( "\"X3\"" ) );

    calc.newProject();
}


void tst_projectfilemonitor::detection_matchesLoadedData_data() {
    // Each case changes the base project. The change must be detected
    // exactly when loading the changed file gives another project than
    // loading the base project (or the changed file can't be loaded).
    QTest::addColumn<Edit>( "edit" );
    // The message the loader logs when the changed file is loaded (empty
    // when none)
    QTest::addColumn<QString>( "message" );
    const QJsonValue remove { QJsonValue::Undefined };
    const QString in { "inputParameters" };
    const QString cor { "correlations" };
    const QString out { "outputParameters" };

    QTest::newRow( "nominalValue 1 -> 2" ) << Edit( [ = ]( QJsonObject &p ) {
        editElement( p, in, 0, "nominalValue", 2. );
    } )
        << QString();
    QTest::newRow( "name 'X1' -> ' X1 '" ) << Edit( [ = ]( QJsonObject &p ) {
        editElement( p, in, 0, "name", " X1 " );
    } )
        << QString();
    QTest::newRow( "unit 'm' -> 'm '" ) << Edit( [ = ]( QJsonObject &p ) {
        editElement( p, in, 0, "unit", "m " );
    } )
        << QString();
    QTest::newRow( "stdUncertainty 0.5 -> -0.5" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, in, 0, "stdUncertainty", -0.5 );
        }
    )
        << QString(
            "Negative standard uncertainty value of '-0.5' is set to absolute "
            "value"
        );
    QTest::newRow( "DOF 10 -> 10.5" ) << Edit( [ = ]( QJsonObject &p ) {
        editElement( p, in, 0, "DOF", 10.5 );
    } )
        << QString(
            "Invalid degrees of freedom value of '10.5' is set to '10'"
        );
    QTest::newRow( "DOF 10 -> 0 (corrected to 1)" ) << Edit(
        [ = ]( QJsonObject &p ) { editElement( p, in, 0, "DOF", 0 ); }
    )
        << QString( "Invalid degrees of freedom value of '0' is set to '1'" );
    QTest::newRow( "distribution 'normal' -> 'Normal'" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, in, 0, "distribution", "Normal" );
        }
    )
        << QString( "Distribution type 'Normal' not recognized" );
    QTest::newRow( "distribution 'normal' -> ' normal '" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, in, 0, "distribution", " normal " );
        }
    )
        << QString();
    QTest::newRow( "nominalValue 1 -> \"1\" (string)" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, in, 0, "nominalValue", "1" );
        }
    )
        << QString();
    QTest::newRow( "Id upper case" ) << Edit( [ = ]( QJsonObject &p ) {
        editElement( p, in, 0, "Id", sX1.toUpper() );
    } )
        << QString();
    QTest::newRow( "added input 'x1' (duplicate)" ) << Edit(
        [ = ]( QJsonObject &p ) { append( p, in, input( sId5, "x1" ) ); }
    )
        << QString(
            "Invalid input parameter 'x1' could not be inserted into the model"
        );
    QTest::newRow( "added input 'pi' (reserved)" ) << Edit(
        [ = ]( QJsonObject &p ) { append( p, in, input( sId5, "pi" ) ); }
    )
        << QString(
            "Invalid input parameter 'pi' could not be inserted into the model"
        );
    QTest::newRow( "added input 'sin' (function)" ) << Edit(
        [ = ]( QJsonObject &p ) { append( p, in, input( sId5, "sin" ) ); }
    )
        << QString(
            "Invalid input parameter 'sin' could not be inserted into the "
            "model"
        );
    QTest::newRow( "added input with the id of X1" ) << Edit(
        [ = ]( QJsonObject &p ) { append( p, in, input( sX1, "X3" ) ); }
    )
        << QString(
            "Input parameter 'X3' has the same id as another one and got a "
            "new id"
        );
    QTest::newRow( "added input number element" ) << Edit(
        [ = ]( QJsonObject &p ) { append( p, in, 5 ); }
    )
        << QString(
            "field 'inputParameters' contains an element that is not an object"
        );
    QTest::newRow( "added input X3" ) << Edit( [ = ]( QJsonObject &p ) {
        append( p, in, input( sId5, "X3" ) );
    } )
        << QString();
    QTest::newRow( "correlation 0.5 -> 1.5" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, cor, 0, "correlation", 1.5 );
        }
    )
        << QString(
            "Invalid correlation could not be inserted into the model"
        );
    QTest::newRow( "added correlation to unknown input" ) << Edit(
        [ = ]( QJsonObject &p ) {
            append( p, cor, correlation( sId6, sX1, sId5, 0.3 ) );
        }
    )
        << QString(
            "Invalid correlation could not be inserted into the model"
        );
    QTest::newRow( "added reversed duplicate correlation" ) << Edit(
        [ = ]( QJsonObject &p ) {
            append( p, cor, correlation( sId6, sX2, sX1, 0.3 ) );
        }
    )
        << QString(
            "Non-unique correlation could not be inserted into the model"
        );
    QTest::newRow( "added correlation A == B" ) << Edit(
        [ = ]( QJsonObject &p ) {
            append( p, cor, correlation( sId6, sX1, sX1, 0.3 ) );
        }
    )
        << QString(
            "Invalid correlation could not be inserted into the model"
        );
    QTest::newRow( "added output with empty name" ) << Edit(
        [ = ]( QJsonObject &p ) { append( p, out, output( sId8, "", "X1" ) ); }
    )
        << QString(
            "Invalid output parameter '' could not be inserted into the model"
        );
    QTest::newRow( "added output 'y1' (duplicate)" ) << Edit(
        [ = ]( QJsonObject &p ) {
            append( p, out, output( sId8, "y1", "X1" ) );
        }
    )
        << QString(
            "Invalid output parameter 'y1' could not be inserted into the "
            "model"
        );
    QTest::newRow( "added output 'X1' (input name)" ) << Edit(
        [ = ]( QJsonObject &p ) {
            append( p, out, output( sId8, "X1", "X1" ) );
        }
    )
        << QString();
    QTest::newRow( "added output with invalid formula" ) << Edit(
        [ = ]( QJsonObject &p ) {
            append( p, out, output( sId8, "Y2", "X1 +* (" ) );
        }
    )
        << QString();
    QTest::newRow( "confidence 0.95 -> 1.5" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, out, 0, "confidence", 1.5 );
        }
    )
        << QString(
            "Invalid level of confidence value of '1.5' set to '0.999'"
        );
    QTest::newRow( "formula 'X1 + X2' -> 'X1 + X2 '" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, out, 0, "formula", "X1 + X2 " );
        }
    )
        << QString();
    QTest::newRow( "output name 'Y1' -> ' Y1 '" ) << Edit(
        [ = ]( QJsonObject &p ) { editElement( p, out, 0, "name", " Y1 " ); }
    )
        << QString();
    QTest::newRow( "monteCarlo mean 2 -> 2.5" ) << Edit(
        [ = ]( QJsonObject &p ) { editMonteCarlo( p, "mean", 2.5 ); }
    )
        << QString();
    QTest::newRow( "monteCarlo numericalTolerance removed" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editMonteCarlo( p, "numericalTolerance", remove );
        }
    )
        << QString();
    QTest::newRow( "monteCarlo histogramValues element as string" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editMonteCarlo(
                p,
                "histogramValues",
                QJsonArray { 1., "5", 10., 5. }
            );
        }
    )
        << QString();
    QTest::newRow( "monteCarlo histogramLowerIndex 1 -> 1.5" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editMonteCarlo( p, "histogramLowerIndex", 1.5 );
        }
    )
        << QString();
    QTest::newRow( "monteCarlo removed" ) << Edit( [ = ]( QJsonObject &p ) {
        editElement( p, out, 0, "monteCarlo", remove );
    } )
        << QString();
    QTest::newRow( "monteCarlo valid true -> false" ) << Edit(
        [ = ]( QJsonObject &p ) { editMonteCarlo( p, "valid", false ); }
    )
        << QString();
    QTest::newRow( "input order swapped" ) << Edit( [ = ]( QJsonObject &p ) {
        const QJsonArray inputs( p[ in ].toArray() );
        p[ in ] = QJsonArray { inputs[ 1 ], inputs[ 0 ] };
    } )
        << QString();
    QTest::newRow( "DOFInfinite false -> true" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, in, 0, "DOFInfinite", true );
        }
    )
        << QString();
    QTest::newRow( "stdUncertainty 0.5 -> 0" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, in, 0, "stdUncertainty", 0. );
        }
    )
        << QString();
    QTest::newRow( "nominalValue 1 -> inf" ) << Edit(
        [ = ]( QJsonObject &p ) {
            editElement( p, in, 0, "nominalValue", 1e308 * 10 );
        }
    )
        << QString();
}


void tst_projectfilemonitor::detection_matchesLoadedData() {
    QFETCH( Edit, edit );
    QFETCH( QString, message );
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString basePath { tempDir.filePath( "base.sig" ) };
    const QString variantPath { tempDir.filePath( "variant.sig" ) };
    QJsonObject variant { baseProject() };
    edit( variant );
    QVERIFY( writeProject( basePath, baseProject() ) );
    QVERIFY( writeProject( variantPath, variant ) );

    // Expected: loading the variant gives another project than loading the
    // base project, or the variant can't be loaded. Loading logs the
    // correction or rejection once; the detection below logs nothing (an
    // unexpected message would be shown in the test output).
    UncertaintyCalculation calc {};
    if ( !message.isEmpty() ) {
        QTest::ignoreMessage(
            QtCriticalMsg,
            QRegularExpression( QRegularExpression::escape( message ) )
        );
    }
    const bool variantLoaded {
        calc.loadProject( QUrl::fromLocalFile( variantPath ) )
    };
    const QJsonObject loadedVariant { calc.projectToJson() };
    QVERIFY( calc.loadProject( QUrl::fromLocalFile( basePath ) ) );
    const QJsonObject loadedBase { calc.projectToJson() };
    const bool expected { !variantLoaded || loadedVariant != loadedBase };

    // Detected: the open base project file is overwritten with the variant
    QSignalSpy modified { &calc, &UncertaintyCalculation::projectFileModified };
    QVERIFY( writeProject( basePath, variant ) );
    calc.checkProjectFile();
    const bool detected { modified.count() > 0 };
    calc.newProject();

    QCOMPARE( detected, expected );
}


QTEST_MAIN( tst_projectfilemonitor )
#include "tst_projectfilemonitor.moc"
