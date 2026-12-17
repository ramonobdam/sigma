// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "applicationsettings.h"
#include "correlation.h"
#include "inputparameter.h"
#include "outputparameter.h"
#include "settings.h"
#include "uncertaintycalculation.h"
#include "undostack.h"
#include <QAbstractItemModel>
#include <QByteArray>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonObject>
#include <QList>
#include <QRegularExpression>
#include <QScopeGuard>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QString>
#include <QStringList>
#include <QTemporaryDir>
#include <QTest>
#include <QUuid>
#include <QUrl>
#include <QVariant>
#include <QVariantMap>
#include <QtNumeric>
#include <cmath>

// Integration-style unit tests for UncertaintyCalculation: the Orchestration
// layer class that ties the Core layer (InputParameter, OutputParameter,
// Correlation) together with project save/restore ('.sig' JSON files), CSV
// export and the undo/redo workflow.
class tst_uncertaintycalculation : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();
    void cleanup();

    void addInputAndOutputParameter_compilesAndIsSelected();
    void addInputParameter_undoRedoRestoresModel();
    void duplicateParameter_nothingSelected_changesNothing();
    void duplicateInputParameter_addsCopyWithNewName();
    void duplicateOutputParameter_addsCopyWithoutMonteCarloResults();
    void duplicateParameter_locked_isAllowed();

    void addCorrelation_cascadesToOutputsAndIsUndoable();
    void addInputParameter_cascadesToOutputsAndIsUndoable();
    void removeCorrelation_cascadesToOutputsAndIsUndoable();
    void removeInputParameter_cascadesToCorrelationsAndOutputsAndIsUndoable();
    void updateCorrelation_cascadesToOutputsAndIsUndoable();
    void updateInputParameter_cascadesToOutputsAndIsUndoable();
    void updateCorrelation_failure_changesNothing();
    void updateInputParameter_failure_changesNothing();
    void updateOutputParameter_failure_changesNothing();

    void projectJson_roundTripInMemory();
    void projectToJson_withResults_addsTheResults();
    void saveAndLoadProject_roundTripThroughFile();
    void loadProject_invalidUrl_fails();
    void parseProjectJson_checksTheStructure_data();
    void parseProjectJson_checksTheStructure();
    void loadProject_invalidProject_keepsOpenProject();
    void loadProject_missingFile_keepsProjectFilePath();
    void loadProject_emptyObject_loadsEmptyProject();
    void saveProject_failure_keepsProjectFilePath();

    void saveCSV_writesExpectedSections();

    void runMonteCarlo_updatesSelectedOutputAndIsUndoable();
    void runMonteCarlo_notifiesTheResultsWhenFinished();
    void runMonteCarlo_invalidOutput_isRefused();
    void runMonteCarlo_alreadyRunning_isRefused();
    void runMonteCarlo_concurrent_haveTheirOwnTransactions();
    void runMonteCarlo_exportFileInUse_isRefused();
    void histogram_lockedOutput_returnsDefaults();
    void undoRedoRestoreState_whileMonteCarloRuns_areIgnored();
    void loadSaveNewProject_whileMonteCarloRuns_areIgnored();

    void locks_followTheRunningSimulations();
    void changesOfLockedObjects_areRefused();
    void changesOfOtherObjects_whileMonteCarloRuns_areAllowed();
    void projectActions_otherOutputSelected_areRefused();
    void startAllMonteCarlo_startsValidOutputsThatAreNotRunning();
    void canStartAllMonteCarlo_followsTheOutputParameters();
    void stopAllMonteCarlo_stopsAllSimulations();
    void monteCarloQueue_startsInOrder();
    void monteCarloQueue_followsTheMaximum();
    void stopMonteCarlo_queuedSimulation_isNotStarted();
    void monteCarloQueue_exportsTheSamples();

    void newProject_clearsEverything();
    void newProject_autoSave_keepsOpenProjectFile();
    void autoSave_savesChangesOrKeepsThemUnsaved();
    void autoSave_undoRedo_savesRestoredState();
    void autoSave_isPostponedUntilAllSimulationsFinished();
    void autoSave_unchangedMonteCarloResults_savesOtherChanges();

    void unsavedChanges_initiallyFalse();
    void unsavedChanges_noOpEdits_keepProjectSaved();
    void unsavedChanges_undoRedoBackToSavedState_isSaved();
    void unsavedChanges_savedStateInTruncatedRedoHistory_isUnreachable();
    void unsavedChanges_newProject_isSaved();
    void unsavedChanges_loadProject_isSaved();
    void unsavedChanges_projectFileEditedOutsideApp_isUnsaved();
    void unsavedChanges_monteCarlo_followsUndoSystem();

    void userClearProject_clearsEverythingAndIsUndoable();

    void projectFromJson_addsNewUnit();
    void addUnit_trimsAndAddsOnce();
    void addAndUpdateParameters_addUnits();

    void getSelectedInputParameterReferences_returnsCorrectOutputs();
    void getSelectedCorrelationReferences_returnsCorrectOutputs();
};

namespace {
    // Adds the input parameters X1, X2 and X3, the correlations X1-X2 and
    // X1-X3, and the output parameters Y1 = X1 + X2 + X3 and Y2 = X1, and runs
    // the Monte Carlo simulation of Y1. Returns false when the Monte Carlo
    // simulation didn't give valid results.
    bool addProjectWithMonteCarloResults( UncertaintyCalculation &calc ) {
        for ( const QString &name : { "X1", "X2", "X3" } ) {
            InputParameter parameter {};
            parameter.setName( name );
            parameter.setStdUncertainty( 1. );
            calc.addInputParameter( &parameter );
        }
        const InputParameter *x1 { InputParameter::getByName( "X1" ) };
        const InputParameter *x2 { InputParameter::getByName( "X2" ) };
        const InputParameter *x3 { InputParameter::getByName( "X3" ) };
        if ( !x1 || !x2 || !x3 ) return false;

        Correlation correlation12 { nullptr, x1->getId(), x2->getId(), 0.5 };
        calc.addCorrelation( &correlation12 );
        Correlation correlation13 { nullptr, x1->getId(), x3->getId(), 0.3 };
        calc.addCorrelation( &correlation13 );

        OutputParameter y1 {};
        y1.setName( "Y1" );
        y1.setFormula( "X1 + X2 + X3" );
        calc.addOutputParameter( &y1 );
        OutputParameter y2 {};
        y2.setName( "Y2" );
        y2.setFormula( "X1" );
        calc.addOutputParameter( &y2 );

        OutputParameter *addedY1 { OutputParameter::getByName( "Y1" ) };
        if ( !addedY1 ) return false;
        OutputParameter::getOutputModel()->selectRow(
            OutputParameter::getRowIndex( addedY1->getId() )
            );
        QSignalSpy finishedSpy {
            &calc,
            &UncertaintyCalculation::monteCarloFinished
        };
        calc.runMonteCarlo();
        return finishedSpy.wait( 30000 ) && addedY1->getMonteCarloValid();
    }


    // Adds the input parameters X1 and X2, the correlation X1-X2 and the
    // output parameter Y1 = X1 + X2
    void addSimpleProject( UncertaintyCalculation &calc ) {
        for ( const QString &name : { "X1", "X2" } ) {
            InputParameter parameter {};
            parameter.setName( name );
            parameter.setNominalValue( 1. );
            parameter.setStdUncertainty( 1. );
            calc.addInputParameter( &parameter );
        }
        Correlation correlation {
            nullptr,
            InputParameter::getByName( "X1" )->getId(),
            InputParameter::getByName( "X2" )->getId(),
            0.5
        };
        calc.addCorrelation( &correlation );

        OutputParameter y1 {};
        y1.setName( "Y1" );
        y1.setFormula( "X1 + X2" );
        calc.addOutputParameter( &y1 );
    }


    // Adds the output parameter Y2 = X1 to the simple project. Returns false
    // when Y1 and Y2 aren't valid.
    bool addSimpleProjectWithTwoOutputs( UncertaintyCalculation &calc ) {
        addSimpleProject( calc );
        OutputParameter y2 {};
        y2.setName( "Y2" );
        y2.setFormula( "X1" );
        calc.addOutputParameter( &y2 );
        const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
        const OutputParameter *addedY2 { OutputParameter::getByName( "Y2" ) };
        return y1 && y1->getValid() && addedY2 && addedY2->getValid();
    }


    // Selects an output parameter, also while a simulation runs
    bool selectOutput( const QString &name ) {
        OutputParameter::selectRowByName( name );
        const OutputParameter *selected { OutputParameter::getSelected() };
        return selected && selected->getName() == name;
    }


    // Adds the input parameters X1, X2 and X3, the correlations X1-X2 and
    // X2-X3, and the output parameters Y1 = X1 + X2 and Y2 = X2 + X3. Returns
    // false when Y1 and Y2 aren't valid.
    bool addOverlappingProject( UncertaintyCalculation &calc ) {
        addSimpleProject( calc );
        InputParameter x3 {};
        x3.setName( "X3" );
        x3.setStdUncertainty( 1. );
        calc.addInputParameter( &x3 );
        Correlation correlation {
            nullptr,
            InputParameter::getByName( "X2" )->getId(),
            InputParameter::getByName( "X3" )->getId(),
            0.2
        };
        calc.addCorrelation( &correlation );
        OutputParameter y2 {};
        y2.setName( "Y2" );
        y2.setFormula( "X2 + X3" );
        calc.addOutputParameter( &y2 );
        const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
        const OutputParameter *addedY2 { OutputParameter::getByName( "Y2" ) };
        return y1 && y1->getValid() && addedY2 && addedY2->getValid();
    }


    // Selects a row of the input parameters, correlations or output
    // parameters, also while a simulation runs
    template <typename T>
    bool selectRow( ModelControl<T> *control, int row ) {
        control->selectRow( row );
        return control->selectedRow() == row;
    }


    // Adds the input parameters and output parameters of
    // addSimpleProjectWithTwoOutputs(), and Y3 = X2. Returns false when the
    // output parameters aren't valid.
    bool addThreeOutputs( UncertaintyCalculation &calc ) {
        if ( !addSimpleProjectWithTwoOutputs( calc ) ) return false;
        OutputParameter y3 {};
        y3.setName( "Y3" );
        y3.setFormula( "X2" );
        calc.addOutputParameter( &y3 );
        const OutputParameter *addedY3 { OutputParameter::getByName( "Y3" ) };
        return addedY3 && addedY3->getValid();
    }


    // A role of all rows
    QList<bool> roleOfRows( const QAbstractItemModel *model, int role ) {
        QList<bool> values {};
        for ( int row { 0 }; row < model->rowCount(); ++row ) {
            values.append( model->index( row, 0 ).data( role ).toBool() );
        }
        return values;
    }


    // The 'locked' role of all rows
    QList<bool> lockedRows( const QAbstractItemModel *model ) {
        return roleOfRows( model, Model<InputParameter>::lockedRole );
    }


    // The 'queued' role of all rows
    QList<bool> queuedRows( const QAbstractItemModel *model ) {
        return roleOfRows( model, Model<InputParameter>::queuedRole );
    }


    // Settings for simulations that take long enough to test the behaviour
    // while they run. The original settings are restored by the destructor.
    class LongSimulations {
    public:
        LongSimulations() {
            Settings::setMonteCarloDigits( 3 );
            Settings::setMonteCarloBatchSize( 100000 );
            Settings::setMonteCarloMaxNumOfBatches( 1000 );
        }

        ~LongSimulations() {
            Settings::setMonteCarloDigits( mDigits );
            Settings::setMonteCarloBatchSize( mBatchSize );
            Settings::setMonteCarloMaxNumOfBatches( mMaxBatches );
            Settings::setMonteCarloMaxSimulations( mMaxSimulations );
        }

    private:
        const int mDigits { Settings::getMonteCarloDigits() };
        const int mBatchSize { Settings::getMonteCarloBatchSize() };
        const int mMaxBatches { Settings::getMonteCarloMaxNumOfBatches() };
        const int mMaxSimulations { Settings::getMonteCarloMaxSimulations() };
    };


    QByteArray readFile( const QString &path ) {
        QFile file { path };
        return file.open( QIODevice::ReadOnly ) ? file.readAll() : QByteArray();
    }


    bool unsaved( const UncertaintyCalculation &calc ) {
        // 'unsavedChanges' is a Q_PROPERTY with a private getter
        return calc.property( "unsavedChanges" ).toBool();
    }
}


void tst_uncertaintycalculation::initTestCase() {
    // Give QSettings (used by the default ApplicationSettings passed to
    // UncertaintyCalculation) a dedicated organization/application name so it
    // does not warn about missing ones. None of these tests call
    // ApplicationSettings::load()/save(), so no real user configuration is
    // ever touched.
    QCoreApplication::setOrganizationName( "SigmaTests" );
    QCoreApplication::setApplicationName( "SigmaTests" );

    OutputParameter::setCollectVariables( true );

    // Keep Monte Carlo simulations fast in tests
    QVERIFY( Settings::setMonteCarloBatchSize( 3000 ) );
    QVERIFY( Settings::setMonteCarloDigits( 1 ) );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 300 ) );
}


void tst_uncertaintycalculation::cleanup() {
    UndoStack::instance().clear();
    OutputParameter::clearModel();
    Correlation::clearModel();
    InputParameter::clearModel();
}


void tst_uncertaintycalculation::addInputAndOutputParameter_compilesAndIsSelected(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setNominalValue( 10. );
    x1.setStdUncertainty( 1. );
    calc.addInputParameter( &x1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    x2.setNominalValue( 20. );
    x2.setStdUncertainty( 2. );
    calc.addInputParameter( &x2 );

    QCOMPARE( InputParameter::getAll().size(), 2 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    y1.setConfidence( 0.95 );
    calc.addOutputParameter( &y1 );

    QCOMPARE( OutputParameter::getAll().size(), 1 );
    OutputParameter *added { OutputParameter::getByName( "Y1" ) };
    QVERIFY( added );
    QVERIFY( added->getValid() );
    QVERIFY( qAbs( added->getNominalValue() - 30. ) < 1e-9 );

    // appendToModel() (used internally) automatically selects the new row
    QCOMPARE( OutputParameter::getSelected(), added );
    // 'unsavedChanges' is exposed as a Q_PROPERTY with a private getter
    QVERIFY( unsaved( calc ) );
}


void tst_uncertaintycalculation::addInputParameter_undoRedoRestoresModel() {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    QCOMPARE( InputParameter::getAll().size(), 1 );
    QVERIFY( UndoStack::instance().canUndo() );
    QVERIFY( !UndoStack::instance().canRedo() );

    calc.undo();
    QCOMPARE( InputParameter::getAll().size(), 0 );
    QVERIFY( !UndoStack::instance().canUndo() );
    QVERIFY( UndoStack::instance().canRedo() );

    calc.redo();
    QCOMPARE( InputParameter::getAll().size(), 1 );
    QCOMPARE( InputParameter::getAll().first()->getName(), QString( "X1" ) );
}


void tst_uncertaintycalculation::
duplicateParameter_nothingSelected_changesNothing() {
    UncertaintyCalculation calc {};
    calc.duplicateInputParameter();
    calc.duplicateOutputParameter();
    QCOMPARE( InputParameter::getAll().size(), 0 );
    QCOMPARE( OutputParameter::getAll().size(), 0 );
    QVERIFY( !UndoStack::instance().canUndo() );
}


void tst_uncertaintycalculation::duplicateInputParameter_addsCopyWithNewName() {
    UncertaintyCalculation calc {};
    addSimpleProject( calc );

    // X3 is the first free name after X1 and X2
    InputParameter mass {};
    mass.setName( "Mass" );
    mass.setUnit( "kg" );
    mass.setNominalValue( 2.5 );
    mass.setStdUncertainty( 0.1 );
    mass.setDistribution( Distribution::Type::uniform );
    mass.setDOFInfinite( false );
    mass.setDOF( 7 );
    calc.addInputParameter( &mass );
    const InputParameter *original { InputParameter::getByName( "Mass" ) };
    QVERIFY( original );

    calc.duplicateInputParameter();
    QCOMPARE( InputParameter::getAll().size(), 4 );
    const InputParameter *copy { InputParameter::getAll().last() };
    QCOMPARE( copy->getName(), QString( "X3" ) );
    QCOMPARE( InputParameter::getSelected(), copy );
    QVERIFY( copy->getId() != original->getId() );
    QCOMPARE( copy->getUnit(), original->getUnit() );
    QCOMPARE( copy->getNominalValue(), original->getNominalValue() );
    QCOMPARE( copy->getStdUncertainty(), original->getStdUncertainty() );
    QCOMPARE( copy->getDistribution(), original->getDistribution() );
    QCOMPARE( copy->getDOFInfinite(), original->getDOFInfinite() );
    QCOMPARE( copy->getDOF(), original->getDOF() );
    QCOMPARE( original->getName(), QString( "Mass" ) );

    // One step to undo
    calc.undo();
    QCOMPARE( InputParameter::getAll().size(), 3 );
    QVERIFY( !InputParameter::getByName( "X3" ) );
    calc.redo();
    QVERIFY( InputParameter::getByName( "X3" ) );

    // The correlation of X1 isn't copied
    QVERIFY( selectRow( InputParameter::getInputModel(), 0 ) );
    calc.duplicateInputParameter();
    QVERIFY( InputParameter::getByName( "X4" ) );
    QCOMPARE( Correlation::getAll().size(), 1 );
}


void tst_uncertaintycalculation::
duplicateOutputParameter_addsCopyWithoutMonteCarloResults() {
    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    OutputParameter area {};
    area.setName( "Area" );
    area.setUnit( "m2" );
    area.setFormula( "X1 * X2" );
    area.setConfidence( 0.9 );
    calc.addOutputParameter( &area );
    const OutputParameter *original { OutputParameter::getByName( "Area" ) };
    QVERIFY( original );
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( original->getMonteCarloValid() );

    // Y2 is the first free name after Y1
    calc.duplicateOutputParameter();
    QCOMPARE( OutputParameter::getAll().size(), 3 );
    const OutputParameter *copy { OutputParameter::getAll().last() };
    QCOMPARE( copy->getName(), QString( "Y2" ) );
    QCOMPARE( OutputParameter::getSelected(), copy );
    QVERIFY( copy->getId() != original->getId() );
    QCOMPARE( copy->getUnit(), original->getUnit() );
    QCOMPARE( copy->getFormula(), original->getFormula() );
    QCOMPARE( copy->getConfidence(), original->getConfidence() );
    QVERIFY( copy->getValid() );
    QCOMPARE(
        copy->getCombinedStdUncertainty(),
        original->getCombinedStdUncertainty()
    );
    QVERIFY( !copy->getMonteCarloValid() );
    QVERIFY( original->getMonteCarloValid() );

    // One step to undo, and the simulation of the copy can be started
    calc.undo();
    QVERIFY( !OutputParameter::getByName( "Y2" ) );
    calc.redo();
    copy = OutputParameter::getByName( "Y2" );
    QVERIFY( copy );
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( copy->getMonteCarloValid() );
}


void tst_uncertaintycalculation::duplicateParameter_locked_isAllowed() {
    // The parameters of a running simulation: the copies aren't locked
    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    const LongSimulations longSimulations {};
    QVERIFY( selectRow( InputParameter::getInputModel(), 0 ) );
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    QVERIFY( y1->getRunning() );
    QVERIFY( InputParameter::getByName( "X1" )->getLocked() );

    calc.duplicateInputParameter();
    const InputParameter *x3 { InputParameter::getByName( "X3" ) };
    QVERIFY( x3 );
    QVERIFY( !x3->getLocked() );

    calc.duplicateOutputParameter();
    const OutputParameter *y2 { OutputParameter::getByName( "Y2" ) };
    QVERIFY( y2 );
    QVERIFY( y2->getValid() );
    QVERIFY( !y2->getLocked() );
    QVERIFY( y1->getRunning() );

    calc.stopAllMonteCarlo();
    QTRY_VERIFY_WITH_TIMEOUT( !y1->getLocked(), 30000 );
}


void tst_uncertaintycalculation::addCorrelation_cascadesToOutputsAndIsUndoable(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    InputParameter *paramX1 { InputParameter::getByName( "X1" ) };
    QVERIFY( paramX1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    InputParameter *paramX2 { InputParameter::getByName( "X2" ) };
    QVERIFY( paramX2 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );
    OutputParameter *addedOutputParam { OutputParameter::getByName( "Y1" ) };
    QVERIFY( addedOutputParam );
    QVERIFY( addedOutputParam->getValid() );
    double originalCombinedStdUncertainty {
        addedOutputParam->getCombinedStdUncertainty()
    };

    Correlation correlation { nullptr, paramX1->getId(), paramX2->getId(), 0.5};
    calc.addCorrelation( &correlation );
    QCOMPARE( Correlation::getAll().size(), 1 );

    // The OutputParameter should be recompiled and the combined uncertainty
    // changed due to the new Correlation
    QVERIFY( addedOutputParam->getValid() );
    double newCombinedStdUncertainty {
        addedOutputParam->getCombinedStdUncertainty()
    };
    QVERIFY( std::abs(
                    newCombinedStdUncertainty -
                    originalCombinedStdUncertainty
             ) > 1e-9
    );

    // Undo must delete the Correlation, and — via
    // UncertaintyCalculation::onTransactionApplied() recompiling all
    // OutputParameters after every undo/redo — Y1 becomes valid again too
    calc.undo();
    QCOMPARE( Correlation::getAll().size(), 0 );
    QVERIFY( addedOutputParam->getValid() );
    QCOMPARE(
        originalCombinedStdUncertainty,
        addedOutputParam->getCombinedStdUncertainty()
    );

    // Redo must restore the removed correlation state
    calc.redo();
    QCOMPARE( Correlation::getAll().size(), 1 );
    QVERIFY( addedOutputParam->getValid() );
    QCOMPARE(
        newCombinedStdUncertainty,
        addedOutputParam->getCombinedStdUncertainty()
    );
}


void tst_uncertaintycalculation::addInputParameter_cascadesToOutputsAndIsUndoable(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );

    // Add OutputParameter with invalid formula due to the missing
    // InputParameter X2
    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );
    OutputParameter *addedOutputParam { OutputParameter::getByName( "Y1" ) };
    QVERIFY( addedOutputParam );
    // The OutputParameter should be invalid due to missing X2
    QVERIFY( !addedOutputParam->getValid() );

    // Add missing InputParameter X2
    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    QCOMPARE( InputParameter::getAll().size(), 2 );
    QVERIFY( InputParameter::getByName( "X2" ) );

    // The OutputParameter should be recompiled and valid now
    QVERIFY( addedOutputParam->getValid() );

    // Undo should remove X2 again and make Y1 invalid
    calc.undo();
    QCOMPARE( InputParameter::getAll().size(), 1 );
    QVERIFY( !InputParameter::getByName( "X2" ) );
    QVERIFY( !addedOutputParam->getValid() );

    // Redo should add X2 again and make Y1 valid
    calc.redo();
    QCOMPARE( InputParameter::getAll().size(), 2 );
    QVERIFY( InputParameter::getByName( "X2" ) );
    QVERIFY( addedOutputParam->getValid() );
}


void tst_uncertaintycalculation::removeCorrelation_cascadesToOutputsAndIsUndoable(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    InputParameter *paramX1 { InputParameter::getByName( "X1" ) };
    QVERIFY( paramX1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    InputParameter *paramX2 { InputParameter::getByName( "X2" ) };
    QVERIFY( paramX2 );

    Correlation correlation { nullptr, paramX1->getId(), paramX2->getId(), 0.5};
    calc.addCorrelation( &correlation );
    QCOMPARE( Correlation::getAll().size(), 1 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );
    OutputParameter *addedOutputParam { OutputParameter::getByName( "Y1" ) };
    QVERIFY( addedOutputParam );
    QVERIFY( addedOutputParam->getValid() );
    double originalCombinedStdUncertainty {
        addedOutputParam->getCombinedStdUncertainty()
    };

    // Select correlation between X1 and X2 and remove it
    Correlation *addedCorr {
        Correlation::getCorrelation( paramX1->getId(), paramX2->getId() )
    };
    QVERIFY( addedCorr );
    Correlation::getCorrelationModel()->selectRow(
        Correlation::getRowIndex( addedCorr->getId() )
    );
    calc.removeCorrelation();
    QCOMPARE( Correlation::getAll().size(), 0 );

    // The OutputParameter should be recompiled and the combined uncertainty
    // changed because of the removal of the Correlation
    QVERIFY( addedOutputParam->getValid() );
    double newCombinedStdUncertainty {
        addedOutputParam->getCombinedStdUncertainty()
    };
    QVERIFY( std::abs(
                newCombinedStdUncertainty -
                originalCombinedStdUncertainty
             ) > 1e-9
    );

    // Undo must restore the Correlation, and — via
    // UncertaintyCalculation::onTransactionApplied() recompiling all
    // OutputParameters after every undo/redo — Y1 becomes valid again too
    calc.undo();
    QCOMPARE( Correlation::getAll().size(), 1 );
    QVERIFY( addedOutputParam->getValid() );
    QCOMPARE(
        originalCombinedStdUncertainty,
        addedOutputParam->getCombinedStdUncertainty()
    );

    // Redo must restore the removed correlation state
    calc.redo();
    QCOMPARE( Correlation::getAll().size(), 0 );
    QVERIFY( addedOutputParam->getValid() );
    QCOMPARE(
        newCombinedStdUncertainty,
        addedOutputParam->getCombinedStdUncertainty()
    );
}


void tst_uncertaintycalculation::removeInputParameter_cascadesToCorrelationsAndOutputsAndIsUndoable(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    InputParameter *paramX1 { InputParameter::getByName( "X1" ) };
    QVERIFY( paramX1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    InputParameter *paramX2 { InputParameter::getByName( "X2" ) };
    QVERIFY( paramX2 );

    Correlation correlation { nullptr, paramX1->getId(), paramX2->getId(), 0.5};
    calc.addCorrelation( &correlation );
    QCOMPARE( Correlation::getAll().size(), 1 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );
    QVERIFY( OutputParameter::getByName( "Y1" )->getValid() );

    // Select X1 and remove it
    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex( paramX1->getId() )
    );
    calc.removeInputParameter();

    QCOMPARE( InputParameter::getAll().size(), 1 );
    QCOMPARE( InputParameter::getAll().first()->getName(), QString( "X2" ) );
    // The correlation referencing the deleted InputParameter must be gone
    QCOMPARE( Correlation::getAll().size(), 0 );
    // The formula referencing the deleted InputParameter can no longer
    // compile
    QVERIFY( !OutputParameter::getByName( "Y1" )->getValid() );

    // Undo must restore the deleted InputParameter, and — via
    // UncertaintyCalculation::onTransactionApplied() recompiling all
    // OutputParameters after every undo/redo — Y1 becomes valid again too
    calc.undo();
    QCOMPARE( InputParameter::getAll().size(), 2 );
    QVERIFY( OutputParameter::getByName( "Y1" )->getValid() );
    QCOMPARE( Correlation::getAll().size(), 1 );
}

void tst_uncertaintycalculation::updateCorrelation_cascadesToOutputsAndIsUndoable(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    InputParameter *paramX1 { InputParameter::getByName( "X1" ) };
    QVERIFY( paramX1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    InputParameter *paramX2 { InputParameter::getByName( "X2" ) };
    QVERIFY( paramX2 );

    Correlation correlation { nullptr, paramX1->getId(), paramX2->getId(), 0.5};
    calc.addCorrelation( &correlation );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );
    OutputParameter *addedOutputParam { OutputParameter::getByName( "Y1" ) };
    QVERIFY( addedOutputParam );
    QVERIFY( addedOutputParam->getValid() );
    double originalCombinedStdUncertainty {
        addedOutputParam->getCombinedStdUncertainty()
    };

    // Select correlation between X1 and X2 and update it
    Correlation *addedCorr {
        Correlation::getCorrelation( paramX1->getId(), paramX2->getId() )
    };
    QVERIFY( addedCorr );
    Correlation::getCorrelationModel()->selectRow(
        Correlation::getRowIndex( addedCorr->getId() )
    );
    Correlation updatedCorr { correlation };
    updatedCorr.setCorrelation( -0.5 );
    calc.updateCorrelation( &updatedCorr );

    // The OutputParameter should be recompiled and the combined uncertainty
    // changed because of the updated correlation
    QVERIFY( addedOutputParam->getValid() );
    double newCombinedStdUncertainty {
        addedOutputParam->getCombinedStdUncertainty()
    };
    QVERIFY( std::abs(
                newCombinedStdUncertainty -
                originalCombinedStdUncertainty
             ) > 1e-9
    );

    // Undo must restore the original correlation, and — via
    // UncertaintyCalculation::onTransactionApplied() recompiling all
    // OutputParameters after every undo/redo — Y1's combined standard
    // uncertainty is back to its original value
    calc.undo();
    QVERIFY( addedOutputParam->getValid() );
    QCOMPARE(
        originalCombinedStdUncertainty,
        addedOutputParam->getCombinedStdUncertainty()
    );

    // Redo must restore the updated correlation and the new combined standard
    // uncertainty
    calc.redo();
    QVERIFY( addedOutputParam->getValid() );
    QCOMPARE(
        newCombinedStdUncertainty,
        addedOutputParam->getCombinedStdUncertainty()
    );
}

void tst_uncertaintycalculation::updateInputParameter_cascadesToOutputsAndIsUndoable(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    InputParameter *paramX1 { InputParameter::getByName( "X1" ) };

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1" );
    calc.addOutputParameter( &y1 );
    OutputParameter *addedOutputParam { OutputParameter::getByName( "Y1" ) };
    QVERIFY( addedOutputParam->getValid() );

    // Select X1 and update its name
    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex( paramX1->getId() )
    );
    InputParameter updatedX1 { x1 };
    updatedX1.setName( "X2" );
    QSignalSpy inputSpy {
        &calc,
        &UncertaintyCalculation::inputParameterChanged
    };
    QVERIFY( calc.updateInputParameter( &updatedX1 ) );

    // The name of the selected InputParameter changed ('inputName' is a
    // Q_PROPERTY with a private getter)
    QVERIFY( inputSpy.count() > 0 );
    QCOMPARE( calc.property( "inputName" ).toString(), QString( "X2" ) );

    // The OutputParameter Y1 must now be invalid because X1 is missing
    QVERIFY( !addedOutputParam->getValid() );

    // Undo must restore the InputParameter, and — via
    // UncertaintyCalculation::onTransactionApplied() recompiling all
    // OutputParameters after every undo/redo — Y1 becomes valid again too
    calc.undo();
    QVERIFY( addedOutputParam->getValid() );

    // Redo must make Y1 invalid again
    calc.redo();
    QVERIFY( !addedOutputParam->getValid() );
}

void tst_uncertaintycalculation::updateCorrelation_failure_changesNothing() {
    UncertaintyCalculation calc {};
    QVERIFY( addProjectWithMonteCarloResults( calc ) );
    const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    const InputParameter *x1 { InputParameter::getByName( "X1" ) };
    const InputParameter *x2 { InputParameter::getByName( "X2" ) };
    const InputParameter *x3 { InputParameter::getByName( "X3" ) };
    const Correlation *correlation12 {
        Correlation::getCorrelation( x1->getId(), x2->getId() )
    };
    QVERIFY( correlation12 );
    const int stackSize { UndoStack::instance().getStackSize() };
    const bool wasUnsaved { unsaved( calc ) };

    // Changing X1-X2 into X1-X3, which already exists, must fail
    Correlation::getCorrelationModel()->selectRow(
        Correlation::getRowIndex( correlation12->getId() )
    );
    Correlation conflict { nullptr, x1->getId(), x3->getId(), 0.9 };
    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Non-unique correlation could not be updated in the model"
        )
    );
    QVERIFY( !calc.updateCorrelation( &conflict ) );

    QCOMPARE( Correlation::getAll().size(), 2 );
    QCOMPARE(
        Correlation::getCorrelation( x1->getId(), x2->getId() )
            ->getCorrelation(),
        0.5
    );
    QVERIFY( y1->getMonteCarloValid() );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize );
    QCOMPARE( unsaved( calc ), wasUnsaved );
}


void tst_uncertaintycalculation::updateInputParameter_failure_changesNothing() {
    UncertaintyCalculation calc {};
    QVERIFY( addProjectWithMonteCarloResults( calc ) );
    const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    InputParameter *x1 { InputParameter::getByName( "X1" ) };
    const int stackSize { UndoStack::instance().getStackSize() };
    const bool wasUnsaved { unsaved( calc ) };

    // Renaming X1 to X2, which already exists, must fail
    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex( x1->getId() )
    );
    InputParameter renamed { *x1 };
    renamed.setName( "X2" );
    renamed.setStdUncertainty( 2. );
    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Invalid input parameter 'X2' could not be updated in the model"
        )
    );
    QVERIFY( !calc.updateInputParameter( &renamed ) );

    QCOMPARE( InputParameter::getAll().size(), 3 );
    QCOMPARE( InputParameter::getByName( "X1" ), x1 );
    QCOMPARE( x1->getStdUncertainty(), 1. );
    QVERIFY( y1->getMonteCarloValid() );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize );
    QCOMPARE( unsaved( calc ), wasUnsaved );
}


void tst_uncertaintycalculation::updateOutputParameter_failure_changesNothing(
) {
    UncertaintyCalculation calc {};
    QVERIFY( addProjectWithMonteCarloResults( calc ) );
    OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    const int stackSize { UndoStack::instance().getStackSize() };
    const bool wasUnsaved { unsaved( calc ) };

    // Renaming Y1 to Y2, which already exists, must fail
    OutputParameter renamed { *y1 };
    renamed.setName( "Y2" );
    renamed.setFormula( "X1 - X2" );
    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Invalid output parameter 'Y2' could not be updated in the model"
        )
    );
    QVERIFY( !calc.updateOutputParameter( &renamed ) );

    QCOMPARE( OutputParameter::getAll().size(), 2 );
    QCOMPARE( OutputParameter::getByName( "Y1" ), y1 );
    QCOMPARE( y1->getFormula(), QString( "X1 + X2 + X3" ) );
    QVERIFY( y1->getMonteCarloValid() );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize );
    QCOMPARE( unsaved( calc ), wasUnsaved );
}


void tst_uncertaintycalculation::projectJson_roundTripInMemory() {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setNominalValue( 1. );
    x1.setStdUncertainty( 0.1 );
    calc.addInputParameter( &x1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    x2.setNominalValue( 2. );
    x2.setStdUncertainty( 0.2 );
    calc.addInputParameter( &x2 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );

    QJsonObject json { calc.projectToJson() };
    QVERIFY( json[ "inputParameters" ].toArray().size() == 2 );
    QVERIFY( json[ "outputParameters" ].toArray().size() == 1 );

    double expectedCombinedUncertainty {
        OutputParameter::getByName( "Y1" )->getCombinedStdUncertainty()
    };

    calc.newProject();
    QCOMPARE( InputParameter::getAll().size(), 0 );
    QCOMPARE( OutputParameter::getAll().size(), 0 );

    calc.projectFromJson( json );

    QCOMPARE( InputParameter::getAll().size(), 2 );
    QCOMPARE( OutputParameter::getAll().size(), 1 );
    OutputParameter *restored { OutputParameter::getByName( "Y1" ) };
    QVERIFY( restored );
    QVERIFY( restored->getValid() );
    QVERIFY(
        qAbs(
            restored->getCombinedStdUncertainty() - expectedCombinedUncertainty
        ) < 1e-9
    );

    // projectFromJson() parents the newly created objects to 'calc' (so that
    // a long-lived UncertaintyCalculation instance, as used by the real
    // application, owns them for its entire lifetime). Since 'calc' here is
    // a local test variable, explicitly clear the models — and thereby
    // properly delete those objects — while 'calc' is still alive, instead
    // of leaving that to 'calc's destructor (whose child cleanup would race
    // with cleanup()'s own InputParameter::clearModel() etc. calls).
    calc.newProject();
}


void tst_uncertaintycalculation::projectToJson_withResults_addsTheResults() {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setNominalValue( 1. );
    x1.setStdUncertainty( 0.1 );
    calc.addInputParameter( &x1 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "2 * X1" );
    calc.addOutputParameter( &y1 );

    const QJsonObject json { calc.projectToJson() };
    QJsonObject withResults { calc.projectToJson( true ) };

    // Only the output parameters differ: they contain the results
    const QJsonArray outputs { withResults[ "outputParameters" ].toArray() };
    QCOMPARE( outputs.size(), 1 );
    QJsonObject output { outputs.at( 0 ).toObject() };
    QVERIFY( !json[ "outputParameters" ].toArray().at( 0 ).toObject().contains(
        "results" ) );
    QCOMPARE( output[ "results" ].toObject(),
              OutputParameter::getByName( "Y1" )->resultsToJson() );
    output.remove( "results" );
    withResults[ "outputParameters" ] = QJsonArray( { output } );
    QCOMPARE( withResults, json );

    // The results are not loaded: they are calculated again
    calc.projectFromJson( calc.projectToJson( true ) );
    QCOMPARE( calc.projectToJson(), json );

    // See projectJson_roundTripInMemory()
    calc.newProject();
}


void tst_uncertaintycalculation::saveAndLoadProject_roundTripThroughFile() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    QString path { tempDir.filePath( "project.sig" ) };
    QUrl url { QUrl::fromLocalFile( path ) };

    {
        UncertaintyCalculation calc {};

        InputParameter x1 {};
        x1.setName( "X1" );
        x1.setNominalValue( 5. );
        x1.setStdUncertainty( 0.5 );
        calc.addInputParameter( &x1 );

        OutputParameter y1 {};
        y1.setName( "Y1" );
        y1.setUnit( "mm" );
        y1.setFormula( "2 * X1" );
        y1.setConfidence( 0.93 );
        calc.addOutputParameter( &y1 );

        QVERIFY( calc.saveProject( url ) );
        QVERIFY( QFile::exists( path ) );
        QCOMPARE( calc.getProjectFileName(), QString( "project.sig" ) );
    }

    // Reset the (static) Core layer state to simulate a fresh application
    // instance before loading
    OutputParameter::clearModel();
    Correlation::clearModel();
    InputParameter::clearModel();
    UndoStack::instance().clear();

    UncertaintyCalculation calc {};
    QVERIFY( calc.loadProject( url ) );

    QCOMPARE( InputParameter::getAll().size(), 1 );
    InputParameter *x1 { InputParameter::getByName( "X1" ) };
    QVERIFY( x1 );
    QCOMPARE( x1->getNominalValue(), 5. );
    QCOMPARE( x1->getStdUncertainty(), 0.5 );

    OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    QVERIFY( y1 );
    QCOMPARE( y1->getUnit(), QString( "mm" ) );
    QCOMPARE( y1->getFormula(), QString( "2 * X1" ) );
    QCOMPARE( y1->getConfidence(), 0.93 );
    QVERIFY( y1->getValid() );
    QVERIFY( qAbs( y1->getNominalValue() - 10. ) < 1e-9 );

    // Loading a project clears the undo history
    QVERIFY( !UndoStack::instance().canUndo() );

    // loadProject() (via projectFromJson()) parents the newly created
    // objects to 'calc'. Clear the models explicitly while 'calc' is still
    // alive, rather than relying on its destructor to cascade-delete them
    // (see the comment in projectJson_roundTripInMemory() for details).
    calc.newProject();
}


void tst_uncertaintycalculation::loadProject_invalidUrl_fails() {
    UncertaintyCalculation calc {};
    QTest::ignoreMessage(
        QtCriticalMsg,
        // A URL that isn't a local file is shown as it is
        QRegularExpression(
            "Project file 'not-a-local-file' could not be loaded"
        )
    );
    QVERIFY( !calc.loadProject( QUrl( "not-a-local-file" ) ) );
}


void tst_uncertaintycalculation::parseProjectJson_checksTheStructure_data() {
    QTest::addColumn<QByteArray>( "data" );
    QTest::addColumn<bool>( "valid" );

    // All fields are optional. The value of 'Sigma version' isn't checked
    // (any version can be used).
    QTest::newRow( "empty object" ) << QByteArray( "{}" ) << true;
    QTest::newRow( "version only" )
        << QByteArray( R"({ "Sigma version": "1.0.0" })" ) << true;
    QTest::newRow( "all fields" )
        << QByteArray(
               R"({ "Sigma version": "1.0.0", "inputParameters": [ {} ], )"
               R"("correlations": [], "outputParameters": [ {} ] })"
           )
        << true;
    QTest::newRow( "unknown field next to a project field" )
        << QByteArray( R"({ "inputParameters": [], "comment": "test" })" )
        << true;

    QTest::newRow( "invalid JSON" )
        << QByteArray( R"({ "inputParameters": [ )" ) << false;
    QTest::newRow( "no JSON" ) << QByteArray( "Sigma project" ) << false;
    QTest::newRow( "empty data" ) << QByteArray() << false;
    QTest::newRow( "array" ) << QByteArray( "[ {} ]" ) << false;
    QTest::newRow( "field not an array" )
        << QByteArray( R"({ "inputParameters": { "name": "X1" } })" )
        << false;
    QTest::newRow( "element not an object" )
        << QByteArray( R"({ "outputParameters": [ {}, 1 ] })" ) << false;
    QTest::newRow( "no project fields" )
        << QByteArray( R"({ "name": "package", "version": "1.0.0" })" )
        << false;
}


void tst_uncertaintycalculation::parseProjectJson_checksTheStructure() {
    QFETCH( QByteArray, data );
    QFETCH( bool, valid );

    QJsonObject project {};
    QString error {};
    QCOMPARE(
        UncertaintyCalculation::parseProjectJson( data, project, error ),
        valid
    );
    QCOMPARE( error.isEmpty(), valid );
}


void tst_uncertaintycalculation::loadProject_invalidProject_keepsOpenProject() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl projectUrl {
        QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) )
    };
    const QString invalidPath { tempDir.filePath( "invalid.sig" ) };

    UncertaintyCalculation calc {};
    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    QVERIFY( calc.saveProject( projectUrl ) );
    QVERIFY( UndoStack::instance().canUndo() );

    QFile invalidFile { invalidPath };
    QVERIFY( invalidFile.open( QIODevice::WriteOnly ) );
    invalidFile.write( R"({ "inputParameters": [ )" );
    invalidFile.close();

    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Project file '.*invalid\\.sig' could not be loaded: "
            "invalid JSON at offset \\d+: .*[^.]$"
        )
    );
    QVERIFY( !calc.loadProject( QUrl::fromLocalFile( invalidPath ) ) );

    // The open project is left untouched ('projectFilePath' and
    // 'unsavedChanges' are Q_PROPERTYs with a private getter)
    QCOMPARE( InputParameter::getAll().size(), 1 );
    QVERIFY( InputParameter::getByName( "X1" ) );
    QCOMPARE( calc.property( "projectFilePath" ).toUrl(), projectUrl );
    QVERIFY( !unsaved( calc ) );
    QVERIFY( UndoStack::instance().canUndo() );
}


void tst_uncertaintycalculation::loadProject_missingFile_keepsProjectFilePath(
) {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl projectUrl {
        QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) )
    };

    UncertaintyCalculation calc {};
    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    QVERIFY( calc.saveProject( projectUrl ) );

    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression( "Project file '.*missing\\.sig' could not be loaded" )
    );
    QVERIFY(
        !calc.loadProject(
            QUrl::fromLocalFile( tempDir.filePath( "missing.sig" ) )
        )
    );

    QCOMPARE( InputParameter::getAll().size(), 1 );
    QCOMPARE( calc.property( "projectFilePath" ).toUrl(), projectUrl );
}


void tst_uncertaintycalculation::loadProject_emptyObject_loadsEmptyProject() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "empty.sig" ) };
    QFile file { path };
    QVERIFY( file.open( QIODevice::WriteOnly ) );
    file.write( "{}" );
    file.close();

    UncertaintyCalculation calc {};
    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );

    const QUrl url { QUrl::fromLocalFile( path ) };
    QVERIFY( calc.loadProject( url ) );
    QCOMPARE( InputParameter::getAll().size(), 0 );
    QCOMPARE( calc.property( "projectFilePath" ).toUrl(), url );
}


void tst_uncertaintycalculation::saveProject_failure_keepsProjectFilePath() {
    // When saving fails (e.g. a locked project file or a file that can't be
    // created), the project file path is left untouched, so the project can
    // still be saved to another file
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl projectUrl {
        QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) )
    };

    UncertaintyCalculation calc {};
    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    QVERIFY( calc.saveProject( projectUrl ) );

    // A file in a folder that doesn't exist can't be created on any platform
    // (unlike a read-only file, which can be written by root)
    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Project file '.*project2\\.sig' could not be saved"
        )
    );
    QVERIFY(
        !calc.saveProject(
            QUrl::fromLocalFile( tempDir.filePath( "missing/project2.sig" ) )
        )
    );

    QCOMPARE( calc.property( "projectFilePath" ).toUrl(), projectUrl );
    QCOMPARE( Settings::getLastProjectFilePath(), projectUrl );
    // The changes are still unsaved
    QVERIFY( unsaved( calc ) );
}


void tst_uncertaintycalculation::saveCSV_writesExpectedSections() {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setNominalValue( 1. );
    x1.setStdUncertainty( 0.1 );
    calc.addInputParameter( &x1 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1" );
    calc.addOutputParameter( &y1 );

    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    QString path { tempDir.filePath( "export.csv" ) };
    QVERIFY( calc.saveCSV( QUrl::fromLocalFile( path ) ) );

    QFile csvFile { path };
    QVERIFY( csvFile.open( QIODevice::ReadOnly | QIODevice::Text ) );
    QString content { QString::fromUtf8( csvFile.readAll() ) };

    QVERIFY( content.contains( "Sigma version:" ) );
    QVERIFY( content.contains( "Input parameters:" ) );
    QVERIFY( content.contains( "Output parameters:" ) );
    QVERIFY( content.contains( "Combined uncertainty:" ) );
    QVERIFY( content.contains( "\"X1\"" ) );
    QVERIFY( content.contains( "\"Y1\"" ) );
}


void tst_uncertaintycalculation::runMonteCarlo_updatesSelectedOutputAndIsUndoable(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setNominalValue( 0. );
    x1.setStdUncertainty( 1. );
    calc.addInputParameter( &x1 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1" );
    y1.setConfidence( 0.95 );
    calc.addOutputParameter( &y1 );

    // addOutputParameter() auto-selects the new row
    OutputParameter *selected { OutputParameter::getSelected() };
    QVERIFY( selected );
    QVERIFY( !selected->getMonteCarloValid() );

    QSignalSpy finishedSpy { &calc, &UncertaintyCalculation::monteCarloFinished };
    calc.runMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );

    QVERIFY( selected->getMonteCarloValid() );
    QVERIFY( qAbs( selected->getMonteCarlo().getMean() ) < 0.2 );
    QVERIFY( qAbs( selected->getMonteCarlo().getStdDeviation() - 1. ) < 0.2 );

    // The Monte Carlo simulation result must be undoable
    QVERIFY( UndoStack::instance().canUndo() );
    calc.undo();
    QVERIFY( !selected->getMonteCarloValid() );
}


void tst_uncertaintycalculation::runMonteCarlo_notifiesTheResultsWhenFinished(
) {
    // The GUI reads the results when monteCarloResultsListChanged() is emitted.
    // They're omitted while the output parameter is locked, so the signal must
    // be emitted after the lock is released.
    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    const OutputParameter *selected { OutputParameter::getSelected() };
    QVERIFY( selected && selected->getValid() );
    const auto results = [ & ]() {
        return calc.property( "monteCarloResultsList" ).toStringList();
    };
    QStringList shownResults {};
    QObject context {};
    connect(
        &calc,
        &UncertaintyCalculation::monteCarloResultsListChanged,
        &context,
        [ & ]() { shownResults = results(); }
    );
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( selected->getMonteCarloValid() );
    QCOMPARE( shownResults, results() );
    QCOMPARE( shownResults.size(), 8 );
    for ( int i { 3 }; i < shownResults.size(); ++i ) {
        // Numerical tolerance up to and including level of confidence
        QVERIFY( !shownResults.at( i ).isEmpty() );
    }
}


void tst_uncertaintycalculation::runMonteCarlo_invalidOutput_isRefused() {
    // Regression test: the simulation of an invalid output parameter generated
    // no samples, but reported that it had converged
    UncertaintyCalculation calc {};
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    // Nothing selected: no simulation and no message
    QVERIFY( !calc.runMonteCarlo() );

    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setStdUncertainty( 1. );
    calc.addInputParameter( &x1 );
    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );     // X2 doesn't exist
    calc.addOutputParameter( &y1 );
    OutputParameter *selected { OutputParameter::getSelected() };
    QVERIFY( selected );
    QVERIFY( !selected->getValid() );
    const int stackSize { UndoStack::instance().getStackSize() };
    const QString status { selected->getMonteCarloStatus() };

    // The message contains the reason
    QVERIFY( selected->getError().contains( "X2" ) );
    const QString message {
        "Monte Carlo simulation of invalid output parameter 'Y1' could not be "
        "started: " + selected->getError()
    };
    QTest::ignoreMessage( QtCriticalMsg, qPrintable( message ) );
    QVERIFY( !calc.runMonteCarlo() );
    QVERIFY( !finishedSpy.wait( 200 ) );
    QVERIFY( !selected->getLocked() );
    QCOMPARE( selected->getMonteCarloStatus(), status );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize );

    // The simulation runs once the output parameter is valid
    InputParameter x2 {};
    x2.setName( "X2" );
    x2.setStdUncertainty( 1. );
    calc.addInputParameter( &x2 );
    QVERIFY( selected->getValid() );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( selected->getMonteCarloValid() );
}


void tst_uncertaintycalculation::runMonteCarlo_alreadyRunning_isRefused() {
    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    OutputParameter *selected { OutputParameter::getSelected() };
    QVERIFY( selected );
    const int stackSize { UndoStack::instance().getStackSize() };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    // A simulation that takes long enough to start it again while it runs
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

    // Refused directly after the start, also when the thread isn't running yet
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( calc.property( "outputLocked" ).toBool() );
    const bool startedAgain { calc.runMonteCarlo() };
    calc.stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );

    // The running simulation isn't affected: it's one transaction
    QVERIFY( !startedAgain );
    QVERIFY( selected->getMonteCarloStatus().startsWith( "Stopped after" ) );
    QCOMPARE( finishedSpy.count(), 1 );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize + 1 );
}


void tst_uncertaintycalculation::runMonteCarlo_concurrent_haveTheirOwnTransactions(
) {
    UncertaintyCalculation calc {};
    QVERIFY( addSimpleProjectWithTwoOutputs( calc ) );
    OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    OutputParameter *y2 { OutputParameter::getByName( "Y2" ) };
    const QString statusBefore { y1->getMonteCarloStatus() };
    UndoStack &undoStack { UndoStack::instance() };
    const int stackSize { undoStack.getStackSize() };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    const LongSimulations longSimulations {};
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );

    // Y2 finishes first, while Y1 is selected and still runs
    y2->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( !y2->getLocked() );
    QVERIFY( y1->getLocked() );
    QCOMPARE( undoStack.getStackSize(), stackSize + 1 );
    QCOMPARE(
        undoStack.getLabelAt( stackSize ),
        "Run Monte Carlo simulation Y2"
    );

    y1->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QCOMPARE( undoStack.getStackSize(), stackSize + 2 );
    QCOMPARE(
        undoStack.getLabelAt( stackSize + 1 ),
        "Run Monte Carlo simulation Y1"
    );
    QVERIFY( y1->getMonteCarloStatus().startsWith( "Stopped after" ) );

    // Undo only affects the output parameter of the transaction
    calc.undo();
    QCOMPARE( y1->getMonteCarloStatus(), statusBefore );
    QVERIFY( y2->getMonteCarloStatus().startsWith( "Stopped after" ) );
    calc.undo();
    QCOMPARE( y2->getMonteCarloStatus(), statusBefore );
}


void tst_uncertaintycalculation::runMonteCarlo_exportFileInUse_isRefused() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "samples.csv" ) ) };
    // The same file, written differently
    const QUrl sameUrl {
        QUrl::fromLocalFile( tempDir.filePath( "folder/../SAMPLES.csv" ) )
    };
    const QUrl otherUrl {
        QUrl::fromLocalFile( tempDir.filePath( "other.csv" ) )
    };

    UncertaintyCalculation calc {};
    QVERIFY( addSimpleProjectWithTwoOutputs( calc ) );
    OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    OutputParameter *y2 { OutputParameter::getByName( "Y2" ) };
    const int stackSize { UndoStack::instance().getStackSize() };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    QSignalSpy exportSpy {
        &calc,
        &UncertaintyCalculation::sampleExportFinished
    };

    const LongSimulations longSimulations {};
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo( url ) );

    // The refusal is logged and reported
    QVERIFY( selectOutput( "Y2" ) );
    const QString message {
        "Samples could not be exported: file '" +
        QDir::toNativeSeparators( sameUrl.toLocalFile() ) +
        "' is used by the simulation of output parameter 'Y1'"
    };
    QTest::ignoreMessage( QtCriticalMsg, qPrintable( message ) );
    QVERIFY( !calc.runMonteCarlo( sameUrl ) );
    QVERIFY( !y2->getLocked() );
    QCOMPARE( exportSpy.count(), 1 );
    QVERIFY( !exportSpy.at( 0 ).at( 0 ).toBool() );
    QCOMPARE( exportSpy.at( 0 ).at( 1 ).toString(), message );

    // Another file can be used
    QVERIFY( calc.runMonteCarlo( otherUrl ) );

    // The result of the export of Y1 is reported, although Y2 is selected
    y1->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( y2->getLocked() );
    QCOMPARE( exportSpy.count(), 2 );
    QVERIFY( !exportSpy.at( 1 ).at( 0 ).toBool() );
    QCOMPARE(
        exportSpy.at( 1 ).at( 1 ).toString(),
        y1->getMonteCarloSampleExportMessage()
    );

    // The first file is available again
    y2->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QCOMPARE( exportSpy.count(), 3 );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize + 2 );
    QVERIFY( calc.runMonteCarlo( url ) );
    y2->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QCOMPARE( exportSpy.count(), 4 );
}


void tst_uncertaintycalculation::histogram_lockedOutput_returnsDefaults() {
    // The simulation thread writes the histogram while the output parameter is
    // locked, so the results must not be read then
    UncertaintyCalculation calc {};
    QVERIFY( addProjectWithMonteCarloResults( calc ) );
    OutputParameter *selected { OutputParameter::getSelected() };
    QVERIFY( selected );

    const QVariantMap defaults {
        { "histogramValues", QVariant::fromValue( QList<double> {} ) },
        { "histogramXMin", -1. },
        { "histogramXMax", 1. },
        { "histogramYMax", 1. },
        { "histogramLowerIndex", -1 },
        { "histogramHigherIndex", -1 }
    };
    const auto histogram = [ & ]() {
        QVariantMap values {};
        for ( const QString &name : defaults.keys() ) {
            values[ name ] = calc.property( qPrintable( name ) );
        }
        return values;
    };

    const QVariantMap before { histogram() };
    selected->setLocked( true );
    const QVariantMap locked { histogram() };
    const bool validWhileLocked { calc.property( "histogramValid" ).toBool() };
    selected->setLocked( false );

    for ( const QString &name : defaults.keys() ) {
        QVERIFY2( before[ name ] != defaults[ name ], qPrintable( name ) );
        QVERIFY2( locked[ name ] == defaults[ name ], qPrintable( name ) );
    }
    QVERIFY( !validWhileLocked );
    QCOMPARE( histogram(), before );
}


void tst_uncertaintycalculation::undoRedoRestoreState_whileMonteCarloRuns_areIgnored(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setStdUncertainty( 1. );
    calc.addInputParameter( &x1 );
    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1" );
    calc.addOutputParameter( &y1 );
    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );

    // Undo adding X2, so that both undo and redo are possible
    calc.undo();
    QVERIFY( UndoStack::instance().canUndo() );
    QVERIFY( UndoStack::instance().canRedo() );
    const int lockedCursor { UndoStack::instance().getCursor() };

    // Run a simulation of Y1 that takes long enough to call the functions
    // while it runs (the simulation thread locks the OutputParameter)
    OutputParameter *addedY1 { OutputParameter::getByName( "Y1" ) };
    QVERIFY( addedY1 );
    OutputParameter::getOutputModel()->selectRow(
        OutputParameter::getRowIndex( addedY1->getId() )
    );
    QVERIFY( Settings::setMonteCarloDigits( 3 ) );
    QVERIFY( Settings::setMonteCarloBatchSize( 100000 ) );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 1000 ) );
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    calc.runMonteCarlo();
    QTRY_VERIFY_WITH_TIMEOUT(
        calc.property( "outputLocked" ).toBool(),
        10000
    );

    calc.undo();
    const int cursorAfterUndo { UndoStack::instance().getCursor() };
    calc.redo();
    const int cursorAfterRedo { UndoStack::instance().getCursor() };
    calc.restoreState( 0 );
    const int cursorAfterRestore { UndoStack::instance().getCursor() };
    const qsizetype numberOfInputs { InputParameter::getAll().size() };
    const qsizetype numberOfOutputs { OutputParameter::getAll().size() };

    calc.stopMonteCarlo();
    const bool finished { finishedSpy.wait( 30000 ) };
    QVERIFY( Settings::setMonteCarloDigits( 1 ) );
    QVERIFY( Settings::setMonteCarloBatchSize( 3000 ) );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 300 ) );

    QCOMPARE( cursorAfterUndo, lockedCursor );
    QCOMPARE( cursorAfterRedo, lockedCursor );
    QCOMPARE( cursorAfterRestore, lockedCursor );
    QCOMPARE( numberOfInputs, 1 );
    QCOMPARE( numberOfOutputs, 1 );
    QVERIFY( finished );

    // Once the simulation has finished, restoreState() works again (state 0
    // is the empty project)
    QVERIFY( !calc.property( "outputLocked" ).toBool() );
    calc.restoreState( 0 );
    QCOMPARE( UndoStack::instance().getCursor(), 0 );
    QCOMPARE( InputParameter::getAll().size(), 0 );
    QCOMPARE( OutputParameter::getAll().size(), 0 );
}


void tst_uncertaintycalculation::loadSaveNewProject_whileMonteCarloRuns_areIgnored(
) {
    // Loading, saving and a new project would clear the output parameter of
    // the running simulation or save incomplete results: they do nothing
    // while it runs
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) ) };
    const QUrl otherUrl {
        QUrl::fromLocalFile( tempDir.filePath( "other.sig" ) )
    };

    UncertaintyCalculation calc {};
    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setStdUncertainty( 1. );
    calc.addInputParameter( &x1 );
    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1" );
    calc.addOutputParameter( &y1 );
    QVERIFY( calc.saveProject( url ) );

    // Run a simulation of Y1 that takes long enough to call the functions
    // while it runs
    OutputParameter *addedY1 { OutputParameter::getByName( "Y1" ) };
    QVERIFY( addedY1 );
    OutputParameter::getOutputModel()->selectRow(
        OutputParameter::getRowIndex( addedY1->getId() )
    );
    QVERIFY( Settings::setMonteCarloDigits( 3 ) );
    QVERIFY( Settings::setMonteCarloBatchSize( 100000 ) );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 1000 ) );
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    calc.runMonteCarlo();
    QTRY_VERIFY_WITH_TIMEOUT(
        calc.property( "outputLocked" ).toBool(),
        10000
    );

    const bool loaded { calc.loadProject( url ) };
    const bool saved { calc.saveProject( otherUrl ) };
    const bool newCreated { calc.newProject() };
    const qsizetype numberOfOutputs { OutputParameter::getAll().size() };
    const QUrl projectFilePath { calc.property( "projectFilePath" ).toUrl() };

    calc.stopMonteCarlo();
    const bool finished { finishedSpy.wait( 30000 ) };
    QVERIFY( Settings::setMonteCarloDigits( 1 ) );
    QVERIFY( Settings::setMonteCarloBatchSize( 3000 ) );
    QVERIFY( Settings::setMonteCarloMaxNumOfBatches( 300 ) );

    QVERIFY( !loaded );
    QVERIFY( !saved );
    QVERIFY( !newCreated );
    QVERIFY( !QFile::exists( otherUrl.toLocalFile() ) );
    QCOMPARE( numberOfOutputs, 1 );
    QCOMPARE( projectFilePath, url );
    QVERIFY( finished );

    // Once the simulation has finished, they work again
    QVERIFY( calc.saveProject( otherUrl ) );
    QVERIFY( calc.loadProject( url ) );
    QVERIFY( calc.newProject() );
    QCOMPARE( OutputParameter::getAll().size(), 0 );
}


void tst_uncertaintycalculation::locks_followTheRunningSimulations() {
    UncertaintyCalculation calc {};
    QVERIFY( addOverlappingProject( calc ) );
    OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    OutputParameter *y2 { OutputParameter::getByName( "Y2" ) };
    const QAbstractItemModel *inputs { calc.inputItemModel() };
    const QAbstractItemModel *correlations { calc.correlationItemModel() };
    const QAbstractItemModel *outputs { calc.outputItemModel() };
    const auto property = [ & ]( const char *name ) {
        return calc.property( name ).toBool();
    };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    QSignalSpy runningSpy {
        &calc,
        &UncertaintyCalculation::monteCarloRunningChanged
    };
    QSignalSpy inputLockedSpy {
        &calc,
        &UncertaintyCalculation::inputLockedChanged
    };
    QSignalSpy correlationLockedSpy {
        &calc,
        &UncertaintyCalculation::correlationLockedChanged
    };
    QSignalSpy outputLockedSpy {
        &calc,
        &UncertaintyCalculation::outputLockedChanged
    };
    QSignalSpy inputDataSpy { inputs, &QAbstractItemModel::dataChanged };

    // No simulation runs
    QCOMPARE( lockedRows( inputs ), QList<bool>( { false, false, false } ) );
    QCOMPARE( lockedRows( correlations ), QList<bool>( { false, false } ) );
    QCOMPARE( lockedRows( outputs ), QList<bool>( { false, false } ) );
    QVERIFY( !property( "monteCarloRunning" ) );

    // Y1 runs: X1, X2 and their correlation are locked
    const LongSimulations longSimulations {};
    QVERIFY( selectOutput( "Y1" ) );
    inputLockedSpy.clear();
    correlationLockedSpy.clear();
    outputLockedSpy.clear();
    QVERIFY( calc.runMonteCarlo() );
    QCOMPARE( lockedRows( inputs ), QList<bool>( { true, true, false } ) );
    QCOMPARE( lockedRows( correlations ), QList<bool>( { true, false } ) );
    QCOMPARE( lockedRows( outputs ), QList<bool>( { true, false } ) );
    QVERIFY( property( "monteCarloRunning" ) );
    QCOMPARE( runningSpy.count(), 1 );
    QCOMPARE( inputLockedSpy.count(), 1 );
    QCOMPARE( correlationLockedSpy.count(), 1 );
    QCOMPARE( outputLockedSpy.count(), 1 );
    QCOMPARE( inputDataSpy.count(), 1 );
    QCOMPARE(
        inputDataSpy.at( 0 ).at( 2 ).value<QList<int>>(),
        QList<int>( {
            Model<InputParameter>::lockedRole,
            Model<InputParameter>::queuedRole
        } )
    );

    // The other properties follow the selection
    QVERIFY( selectRow( InputParameter::getInputModel(), 0 ) );
    QVERIFY( property( "inputLocked" ) );
    inputLockedSpy.clear();
    QVERIFY( selectRow( InputParameter::getInputModel(), 2 ) );
    QVERIFY( !property( "inputLocked" ) );
    QCOMPARE( inputLockedSpy.count(), 1 );
    QVERIFY( selectRow( Correlation::getCorrelationModel(), 0 ) );
    QVERIFY( property( "correlationLocked" ) );
    correlationLockedSpy.clear();
    QVERIFY( selectRow( Correlation::getCorrelationModel(), 1 ) );
    QVERIFY( !property( "correlationLocked" ) );
    QCOMPARE( correlationLockedSpy.count(), 1 );
    QVERIFY( property( "outputLocked" ) );
    outputLockedSpy.clear();
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( !property( "outputLocked" ) );
    QCOMPARE( outputLockedSpy.count(), 1 );

    // Y1 and Y2 run: everything is locked
    QVERIFY( calc.runMonteCarlo() );
    QCOMPARE( lockedRows( inputs ), QList<bool>( { true, true, true } ) );
    QCOMPARE( lockedRows( correlations ), QList<bool>( { true, true } ) );
    QCOMPARE( lockedRows( outputs ), QList<bool>( { true, true } ) );
    QVERIFY( property( "inputLocked" ) );
    QVERIFY( property( "correlationLocked" ) );
    QCOMPARE( runningSpy.count(), 1 );

    // Y1 has finished: X2 is still used by Y2
    y1->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QCOMPARE( lockedRows( inputs ), QList<bool>( { false, true, true } ) );
    QCOMPARE( lockedRows( correlations ), QList<bool>( { false, true } ) );
    QCOMPARE( lockedRows( outputs ), QList<bool>( { false, true } ) );
    QVERIFY( property( "monteCarloRunning" ) );
    QCOMPARE( runningSpy.count(), 1 );

    // Both have finished
    y2->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QCOMPARE( lockedRows( inputs ), QList<bool>( { false, false, false } ) );
    QCOMPARE( lockedRows( correlations ), QList<bool>( { false, false } ) );
    QCOMPARE( lockedRows( outputs ), QList<bool>( { false, false } ) );
    QVERIFY( !property( "monteCarloRunning" ) );
    QVERIFY( !property( "inputLocked" ) );
    QVERIFY( !property( "correlationLocked" ) );
    QVERIFY( !property( "outputLocked" ) );
    QCOMPARE( runningSpy.count(), 2 );
}


void tst_uncertaintycalculation::changesOfLockedObjects_areRefused() {
    UncertaintyCalculation calc {};
    QVERIFY( addOverlappingProject( calc ) );
    const InputParameter *x1 { InputParameter::getByName( "X1" ) };
    const InputParameter *x2 { InputParameter::getByName( "X2" ) };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    const int stackSize { UndoStack::instance().getStackSize() };
    // Not with braces: GCC would create an array that contains the array
    const QJsonArray inputs( InputParameter::parametersToJson() );
    const QJsonArray correlations( Correlation::correlationsToJson() );
    const auto expectMessage = []( const char *message ) {
        QTest::ignoreMessage( QtCriticalMsg, message );
    };

    const LongSimulations longSimulations {};
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );

    // Output parameter: also a change of only the unit is refused
    OutputParameter newY1 {};
    newY1.setName( "Y1" );
    newY1.setFormula( "X1 + X2" );
    newY1.setUnit( "mm" );
    expectMessage(
        "Locked output parameter 'Y1' could not be updated in the model"
    );
    QVERIFY( !calc.updateOutputParameter( &newY1 ) );
    expectMessage(
        "Locked output parameter 'Y1' could not be removed from the model"
    );
    calc.removeOutputParameter();
    QCOMPARE( OutputParameter::getAll().size(), 2 );
    QVERIFY( OutputParameter::getByName( "Y1" )->getUnit() != "mm" );

    // Input parameter
    QVERIFY( selectRow( InputParameter::getInputModel(), 0 ) );
    InputParameter newX1 { *x1 };
    newX1.setUnit( "mm" );
    expectMessage(
        "Locked input parameter 'X1' could not be updated in the model"
    );
    QVERIFY( !calc.updateInputParameter( &newX1 ) );
    expectMessage(
        "Locked input parameter 'X1' could not be removed from the model"
    );
    calc.removeInputParameter();

    // Correlation between X1 and X2
    QVERIFY( selectRow( Correlation::getCorrelationModel(), 0 ) );
    Correlation affecting { nullptr, x1->getId(), x2->getId(), 0. };
    expectMessage( "Locked correlation could not be updated in the model" );
    QVERIFY( !calc.updateCorrelation( &affecting ) );
    expectMessage( "Locked correlation could not be removed from the model" );
    calc.removeCorrelation();

    // A new or changed correlation that would be locked, also when it's 0
    expectMessage(
        "Correlation affecting a running or waiting simulation could not be "
        "inserted into the model"
    );
    calc.addCorrelation( &affecting );
    QVERIFY( selectRow( Correlation::getCorrelationModel(), 1 ) );
    expectMessage(
        "Correlation affecting a running or waiting simulation could not be "
        "updated in the model"
    );
    QVERIFY( !calc.updateCorrelation( &affecting ) );

    // Nothing has changed
    QCOMPARE( InputParameter::parametersToJson(), inputs );
    QCOMPARE( Correlation::correlationsToJson(), correlations );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize );

    // The locks are released when the simulation has finished
    calc.stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( calc.updateInputParameter( &newX1 ) );
    QVERIFY( calc.updateOutputParameter( &newY1 ) );
    QVERIFY( selectRow( Correlation::getCorrelationModel(), 0 ) );
    QVERIFY( calc.updateCorrelation( &affecting ) );
}


void tst_uncertaintycalculation::changesOfOtherObjects_whileMonteCarloRuns_areAllowed(
) {
    UncertaintyCalculation calc {};
    QVERIFY( addOverlappingProject( calc ) );
    const InputParameter *x1 { InputParameter::getByName( "X1" ) };
    const InputParameter *x2 { InputParameter::getByName( "X2" ) };
    const InputParameter *x3 { InputParameter::getByName( "X3" ) };
    const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    UndoStack &undoStack { UndoStack::instance() };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    // The results without changes or other simulations
    const LongSimulations longSimulations {};
    QVERIFY( Settings::setMonteCarloDigits( 2 ) );      // has to converge
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( finishedSpy.wait( 60000 ) );
    QVERIFY( y1->getMonteCarloValid() );
    const QJsonObject results { y1->getMonteCarlo().toJson() };

    QVERIFY( calc.runMonteCarlo() );
    int stackSize { undoStack.getStackSize() };

    // Input parameter
    QVERIFY( selectRow( InputParameter::getInputModel(), 2 ) );
    InputParameter newX3 { *x3 };
    newX3.setNominalValue( 5. );
    QVERIFY( calc.updateInputParameter( &newX3 ) );
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    QCOMPARE( x3->getNominalValue(), 5. );
    InputParameter x4 {};
    x4.setName( "X4" );
    calc.addInputParameter( &x4 );
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    QVERIFY( selectRow( InputParameter::getInputModel(), 3 ) );
    calc.removeInputParameter();
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    QCOMPARE( InputParameter::getAll().size(), 3 );

    // Correlations with one locked input parameter
    QVERIFY( selectRow( Correlation::getCorrelationModel(), 1 ) );
    Correlation correlation23 { nullptr, x2->getId(), x3->getId(), 0.3 };
    QVERIFY( calc.updateCorrelation( &correlation23 ) );
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    Correlation correlation13 { nullptr, x1->getId(), x3->getId(), 0.1 };
    calc.addCorrelation( &correlation13 );
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    QVERIFY( selectRow( Correlation::getCorrelationModel(), 2 ) );
    calc.removeCorrelation();
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    QCOMPARE( Correlation::getAll().size(), 2 );

    // Output parameter
    OutputParameter y3 {};
    y3.setName( "Y3" );
    y3.setFormula( "X1" );
    calc.addOutputParameter( &y3 );
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    QVERIFY( selectOutput( "Y3" ) );
    y3.setFormula( "X1 * X3" );
    QVERIFY( calc.updateOutputParameter( &y3 ) );
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    calc.removeOutputParameter();
    QCOMPARE( undoStack.getStackSize(), ++stackSize );
    QCOMPARE( OutputParameter::getAll().size(), 2 );

    // The results of Y1 aren't affected, also not by the simulation of Y2
    QVERIFY( y1->getLocked() );
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );
    QTRY_COMPARE_WITH_TIMEOUT( finishedSpy.count(), 3, 60000 );
    QCOMPARE( y1->getMonteCarlo().toJson(), results );
}


void tst_uncertaintycalculation::projectActions_otherOutputSelected_areRefused(
) {
    // The project actions are refused while any simulation runs, also when the
    // selected output parameter isn't running
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) ) };
    const QString otherPath { tempDir.filePath( "other.sig" ) };
    const QString csvPath { tempDir.filePath( "results.csv" ) };
    const QUrl otherUrl { QUrl::fromLocalFile( otherPath ) };
    const QUrl csvUrl { QUrl::fromLocalFile( csvPath ) };

    UncertaintyCalculation calc {};
    QVERIFY( addOverlappingProject( calc ) );
    QVERIFY( calc.saveProject( url ) );
    UndoStack &undoStack { UndoStack::instance() };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    // Make both undo and redo possible
    InputParameter x4 {};
    x4.setName( "X4" );
    calc.addInputParameter( &x4 );
    calc.undo();
    QVERIFY( undoStack.canUndo() );
    QVERIFY( undoStack.canRedo() );
    const int cursor { undoStack.getCursor() };
    const int stackSize { undoStack.getStackSize() };

    const LongSimulations longSimulations {};
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( !calc.property( "outputLocked" ).toBool() );

    calc.undo();
    QCOMPARE( undoStack.getCursor(), cursor );
    calc.redo();
    QCOMPARE( undoStack.getCursor(), cursor );
    calc.restoreState( 0 );
    QCOMPARE( undoStack.getCursor(), cursor );
    QVERIFY( !calc.loadProject( url ) );
    QVERIFY( !calc.newProject() );
    QVERIFY( !calc.saveProject() );
    QVERIFY( !calc.saveProject( otherUrl ) );
    QVERIFY( !QFile::exists( otherPath ) );
    QVERIFY( !calc.saveCSV( csvUrl ) );
    QVERIFY( !QFile::exists( csvPath ) );
    calc.userClearProject();
    QCOMPARE( undoStack.getStackSize(), stackSize );
    QCOMPARE( InputParameter::getAll().size(), 3 );
    QCOMPARE( Correlation::getAll().size(), 2 );
    QCOMPARE( OutputParameter::getAll().size(), 2 );

    // They work again when the simulation has finished
    calc.stopAllMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( calc.saveCSV( csvUrl ) );
    QVERIFY( calc.saveProject( otherUrl ) );
    calc.userClearProject();
    QCOMPARE( OutputParameter::getAll().size(), 0 );
    calc.undo();
    QCOMPARE( OutputParameter::getAll().size(), 2 );
}


void tst_uncertaintycalculation::startAllMonteCarlo_startsValidOutputsThatAreNotRunning(
) {
    // Y1 has results, Y2 runs, Y3 is invalid and Y4 has no results. Only Y1
    // and Y4 are started.
    UncertaintyCalculation calc {};
    QVERIFY( addSimpleProjectWithTwoOutputs( calc ) );
    OutputParameter newParameter {};
    newParameter.setName( "Y3" );
    newParameter.setFormula( "X9" );
    calc.addOutputParameter( &newParameter );
    newParameter.setName( "Y4" );
    newParameter.setFormula( "X2" );
    calc.addOutputParameter( &newParameter );
    const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    const OutputParameter *y2 { OutputParameter::getByName( "Y2" ) };
    const OutputParameter *y3 { OutputParameter::getByName( "Y3" ) };
    const OutputParameter *y4 { OutputParameter::getByName( "Y4" ) };
    QVERIFY( y3 && !y3->getValid() );
    QVERIFY( y4 && y4->getValid() );
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    QSignalSpy exportSpy {
        &calc,
        &UncertaintyCalculation::sampleExportFinished
    };
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( y1->getMonteCarloValid() );
    finishedSpy.clear();

    const LongSimulations longSimulations {};
    QVERIFY( Settings::setMonteCarloMaxSimulations( 3 ) );
    const UndoStack &undoStack { UndoStack::instance() };
    const int stackSize { undoStack.getStackSize() };
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( !y1->getLocked() );
    calc.startAllMonteCarlo();
    QVERIFY( y1->getLocked() );
    QVERIFY( y2->getLocked() );
    QVERIFY( !y3->getLocked() );
    QVERIFY( y4->getLocked() );
    QVERIFY( OutputParameter::getSelected() == y2 );

    // Nothing left to start
    calc.startAllMonteCarlo();

    // Each simulation has run once and has its own transaction
    calc.stopAllMonteCarlo();
    QTRY_VERIFY_WITH_TIMEOUT(
        !calc.property( "monteCarloRunning" ).toBool(),
        30000
    );
    QCOMPARE( finishedSpy.count(), 3 );
    QCOMPARE( exportSpy.count(), 0 );
    QCOMPARE( undoStack.getStackSize(), stackSize + 3 );
    QStringList labels {};
    for ( int i { stackSize }; i < undoStack.getStackSize(); ++i ) {
        labels.append( undoStack.getLabelAt( i ) );
    }
    labels.sort();
    const QStringList expectedLabels {
        "Run Monte Carlo simulation Y1",
        "Run Monte Carlo simulation Y2",
        "Run Monte Carlo simulation Y4"
    };
    QCOMPARE( labels, expectedLabels );
}


void tst_uncertaintycalculation::canStartAllMonteCarlo_followsTheOutputParameters(
) {
    // At least one output parameter is valid && !locked (masking MC/DC). The
    // GUI reads the property when it's notified: 'shown' is the last value
    // that was read.
    UncertaintyCalculation calc {};
    const auto value = [ & ]() {
        return calc.property( "canStartAllMonteCarlo" ).toBool();
    };
    bool shown { value() };
    QObject context {};
    connect(
        &calc,
        &UncertaintyCalculation::canStartAllMonteCarloChanged,
        &context,
        [ & ]() { shown = value(); }
    );
    const auto isValue = [ & ]( bool expected ) {
        return value() == expected && shown == expected;
    };
    QVERIFY( isValue( false ) );

    // Added: invalid, and valid once the missing input parameter is added
    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1" );
    calc.addOutputParameter( &y1 );
    QVERIFY( isValue( false ) );
    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setStdUncertainty( 1. );
    calc.addInputParameter( &x1 );
    QVERIFY( isValue( true ) );

    // Edited, undo and redo
    QVERIFY( selectOutput( "Y1" ) );
    y1.setFormula( "X9" );
    QVERIFY( calc.updateOutputParameter( &y1 ) );
    QVERIFY( isValue( false ) );
    calc.undo();
    QVERIFY( isValue( true ) );
    calc.redo();
    QVERIFY( isValue( false ) );
    calc.undo();
    QVERIFY( isValue( true ) );

    // Simulations are started and finish
    OutputParameter y2 {};
    y2.setName( "Y2" );
    y2.setFormula( "X1 * 2" );
    calc.addOutputParameter( &y2 );
    const LongSimulations longSimulations {};
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( isValue( true ) );
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( isValue( false ) );
    calc.stopAllMonteCarlo();
    QTRY_VERIFY_WITH_TIMEOUT(
        !calc.property( "monteCarloRunning" ).toBool(),
        30000
    );
    QVERIFY( isValue( true ) );

    // Removed
    QVERIFY( selectOutput( "Y2" ) );
    calc.removeOutputParameter();
    QVERIFY( isValue( true ) );
    QVERIFY( selectOutput( "Y1" ) );
    calc.removeOutputParameter();
    QVERIFY( isValue( false ) );

    // Cleared
    calc.undo();
    QVERIFY( isValue( true ) );
    QVERIFY( calc.newProject() );
    QVERIFY( isValue( false ) );
}


void tst_uncertaintycalculation::stopAllMonteCarlo_stopsAllSimulations() {
    UncertaintyCalculation calc {};
    QVERIFY( addOverlappingProject( calc ) );
    const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    const OutputParameter *y2 { OutputParameter::getByName( "Y2" ) };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    const LongSimulations longSimulations {};
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );
    calc.stopAllMonteCarlo();
    QTRY_COMPARE_WITH_TIMEOUT( finishedSpy.count(), 2, 30000 );
    QVERIFY( y1->getMonteCarloStatus().startsWith( "Stopped after" ) );
    QVERIFY( y2->getMonteCarloStatus().startsWith( "Stopped after" ) );
    QVERIFY( !calc.property( "monteCarloRunning" ).toBool() );
}


void tst_uncertaintycalculation::monteCarloQueue_startsInOrder() {
    // With a maximum of 1 the simulations run one after the other, in the
    // order in which they were started (Y2, Y1 and Y3)
    UncertaintyCalculation calc {};
    QVERIFY( addThreeOutputs( calc ) );
    const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    const OutputParameter *y2 { OutputParameter::getByName( "Y2" ) };
    const OutputParameter *y3 { OutputParameter::getByName( "Y3" ) };
    const UndoStack &undoStack { UndoStack::instance() };
    const int stackSize { undoStack.getStackSize() };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    const LongSimulations longSimulations {};
    QVERIFY( Settings::setMonteCarloMaxSimulations( 1 ) );

    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( !calc.property( "outputQueued" ).toBool() );
    QVERIFY( selectOutput( "Y1" ) );
    QSignalSpy queuedSpy {
        &calc,
        &UncertaintyCalculation::outputQueuedChanged
    };
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( calc.property( "outputQueued" ).toBool() );
    QVERIFY( calc.property( "outputLocked" ).toBool() );
    QCOMPARE( queuedSpy.count(), 1 );
    calc.startAllMonteCarlo();

    // The queued output parameters are locked, also in the model
    const QAbstractItemModel *outputs { calc.outputItemModel() };
    QCOMPARE( lockedRows( outputs ), QList<bool>( { true, true, true } ) );
    QCOMPARE( queuedRows( outputs ), QList<bool>( { true, false, true } ) );
    QVERIFY( !calc.property( "canStartAllMonteCarlo" ).toBool() );

    // A queued simulation can't be started again
    QVERIFY( !calc.runMonteCarlo() );

    // The first one finishes: only the next one starts
    QVERIFY( selectOutput( "Y2" ) );
    calc.stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( !y2->getLocked() );
    QVERIFY( y1->getLocked() );
    QVERIFY( !y1->getQueued() );
    QVERIFY( y3->getQueued() );
    QCOMPARE( queuedRows( outputs ), QList<bool>( { false, false, true } ) );

    // A new simulation is queued behind the others
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( y2->getQueued() );

    // Each simulation is a separate step in the undo history
    for ( const QString &name : { "Y1", "Y3", "Y2" } ) {
        QVERIFY( selectOutput( name ) );
        QVERIFY( !calc.property( "outputQueued" ).toBool() );
        calc.stopMonteCarlo();
        QVERIFY( finishedSpy.wait( 30000 ) );
    }
    QVERIFY( !calc.property( "monteCarloRunning" ).toBool() );
    QStringList labels {};
    for ( int i { stackSize }; i < undoStack.getStackSize(); ++i ) {
        labels.append( undoStack.getLabelAt( i ).last( 2 ) );
    }
    QCOMPARE( labels.first( 3 ), QStringList( { "Y2", "Y1", "Y3" } ) );
}


void tst_uncertaintycalculation::monteCarloQueue_followsTheMaximum() {
    // A higher maximum starts queued simulations at once, a lower one doesn't
    // stop the running simulations
    ApplicationSettings appSettings {};
    UncertaintyCalculation calc { nullptr, &appSettings };
    QVERIFY( addThreeOutputs( calc ) );
    const LongSimulations longSimulations {};
    QVERIFY( Settings::setMonteCarloMaxSimulations( 1 ) );
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    const QAbstractItemModel *outputs { calc.outputItemModel() };

    calc.startAllMonteCarlo();
    QCOMPARE( queuedRows( outputs ), QList<bool>( { false, true, true } ) );
    appSettings.setMonteCarloMaxSimulations( 2 );
    QCOMPARE( queuedRows( outputs ), QList<bool>( { false, false, true } ) );

    // Y2 still runs after Y1 has finished, so Y3 stays queued
    appSettings.setMonteCarloMaxSimulations( 1 );
    QCOMPARE( lockedRows( outputs ), QList<bool>( { true, true, true } ) );
    QVERIFY( selectOutput( "Y1" ) );
    calc.stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QCOMPARE( lockedRows( outputs ), QList<bool>( { false, true, true } ) );
    QCOMPARE( queuedRows( outputs ), QList<bool>( { false, false, true } ) );

    calc.stopAllMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( !calc.property( "monteCarloRunning" ).toBool() );
}


void tst_uncertaintycalculation::stopMonteCarlo_queuedSimulation_isNotStarted(
) {
    // A queued simulation that is stopped keeps its last results, and its
    // sample file can be used again
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "samples.csv" ) ) };
    UncertaintyCalculation calc {};
    QVERIFY( addThreeOutputs( calc ) );
    const OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    const OutputParameter *y3 { OutputParameter::getByName( "Y3" ) };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( y1->getMonteCarloValid() );
    const int stackSize { UndoStack::instance().getStackSize() };

    // The numerical tolerance is shown with the number of digits of the
    // settings
    const LongSimulations longSimulations {};
    const QStringList results { y1->getMonteCarloResults() };
    QVERIFY( Settings::setMonteCarloMaxSimulations( 1 ) );
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( selectOutput( "Y1" ) );
    const QVariant histogram { calc.property( "histogramValues" ) };
    QVERIFY( calc.property( "histogramValid" ).toBool() );
    QVERIFY( calc.runMonteCarlo( url ) );
    QVERIFY( y1->getQueued() );

    // The last results remain available, with another status
    QVERIFY( calc.property( "histogramValid" ).toBool() );
    QCOMPARE( calc.property( "histogramValues" ), histogram );
    const QStringList queuedResults {
        calc.property( "monteCarloResultsList" ).toStringList()
    };
    QVERIFY( queuedResults.at( 2 ).startsWith( "Waiting" ) );
    QCOMPARE( queuedResults.mid( 3 ), results.mid( 3 ) );

    // The file is reserved while Y1 is queued
    QVERIFY( selectOutput( "Y3" ) );
    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression( "is used by the simulation of output .* 'Y1'$" )
    );
    QVERIFY( !calc.runMonteCarlo( url ) );
    QVERIFY( !y3->getLocked() );

    finishedSpy.clear();
    QVERIFY( selectOutput( "Y1" ) );
    calc.stopMonteCarlo();
    QVERIFY( !y1->getLocked() );
    QCOMPARE( y1->getMonteCarloResults(), results );
    QVERIFY( calc.property( "histogramValid" ).toBool() );
    QVERIFY( selectOutput( "Y3" ) );
    QVERIFY( calc.runMonteCarlo( url ) );
    QVERIFY( y3->getQueued() );

    // Stop all: only the running simulation has finished
    calc.stopAllMonteCarlo();
    QVERIFY( !y3->getLocked() );
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( !calc.property( "monteCarloRunning" ).toBool() );
    QCOMPARE( finishedSpy.count(), 1 );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize + 1 );
    QVERIFY( !QFile::exists( url.toLocalFile() ) );
}


void tst_uncertaintycalculation::monteCarloQueue_exportsTheSamples() {
    // The samples of a queued simulation are exported when it has run
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "samples.csv" ) };
    UncertaintyCalculation calc {};
    QVERIFY( addThreeOutputs( calc ) );
    const int maxSimulations { Settings::getMonteCarloMaxSimulations() };
    const auto restoreSettings = qScopeGuard( [ = ]() {
        Settings::setMonteCarloMaxSimulations( maxSimulations );
    } );
    QVERIFY( Settings::setMonteCarloMaxSimulations( 1 ) );
    QSignalSpy exportSpy {
        &calc,
        &UncertaintyCalculation::sampleExportFinished
    };

    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo( QUrl::fromLocalFile( path ) ) );
    QVERIFY( calc.property( "outputQueued" ).toBool() );
    QVERIFY( exportSpy.wait( 30000 ) );
    QVERIFY( exportSpy.at( 0 ).at( 0 ).toBool() );
    QVERIFY( QFile::exists( path ) );
    for ( const QString &name : { "Y1", "Y2" } ) {
        QVERIFY( OutputParameter::getByName( name )->getMonteCarloValid() );
    }
}


void tst_uncertaintycalculation::newProject_clearsEverything() {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    QCOMPARE( InputParameter::getAll().size(), 1 );
    QVERIFY( UndoStack::instance().canUndo() );

    calc.newProject();

    QCOMPARE( InputParameter::getAll().size(), 0 );
    QVERIFY( !UndoStack::instance().canUndo() );
    QVERIFY( !UndoStack::instance().canRedo() );
}


void tst_uncertaintycalculation::newProject_autoSave_keepsOpenProjectFile() {
    // With Auto Save enabled, a new project must not overwrite the file of the
    // project that was open
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };

    UncertaintyCalculation calc {};
    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    QVERIFY( calc.saveProject( QUrl::fromLocalFile( path ) ) );

    QFile file { path };
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    const QByteArray savedProject { file.readAll() };
    file.close();

    QVERIFY( Settings::setAutoSaveProject( true ) );
    calc.newProject();
    QVERIFY( Settings::setAutoSaveProject( false ) );

    QCOMPARE( InputParameter::getAll().size(), 0 );
    // 'projectFilePath' is exposed as a Q_PROPERTY with a private getter
    QVERIFY( calc.property( "projectFilePath" ).toUrl().isEmpty() );
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    QCOMPARE( file.readAll(), savedProject );
}


void tst_uncertaintycalculation::autoSave_savesChangesOrKeepsThemUnsaved() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };

    UncertaintyCalculation calc {};
    QVERIFY( Settings::setAutoSaveProject( true ) );

    // Without a project file the changes can't be Auto Saved and must remain
    // unsaved ('unsavedChanges' is a Q_PROPERTY with a private getter)
    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    const bool unsavedWithoutFile { unsaved( calc ) };

    // With a project file the changes are Auto Saved
    const bool saved { calc.saveProject( QUrl::fromLocalFile( path ) ) };
    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    const bool unsavedWithFile { unsaved( calc ) };

    QVERIFY( Settings::setAutoSaveProject( false ) );

    QVERIFY( unsavedWithoutFile );
    QVERIFY( saved );
    QVERIFY( !unsavedWithFile );
    QFile file { path };
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    QVERIFY( file.readAll().contains( "\"X2\"" ) );
}


void tst_uncertaintycalculation::autoSave_undoRedo_savesRestoredState() {
    // With Auto Save enabled, undo and redo are saved as well, so the project
    // file always reflects the current state
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };
    QFile file { path };

    UncertaintyCalculation calc {};
    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    QVERIFY( calc.saveProject( QUrl::fromLocalFile( path ) ) );

    QVERIFY( Settings::setAutoSaveProject( true ) );
    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    const bool unsavedAfterAdd { unsaved( calc ) };
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    const QByteArray afterAdd { file.readAll() };
    file.close();

    calc.undo();
    const bool unsavedAfterUndo { unsaved( calc ) };
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    const QByteArray afterUndo { file.readAll() };
    file.close();

    calc.redo();
    const bool unsavedAfterRedo { unsaved( calc ) };
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    const QByteArray afterRedo { file.readAll() };
    file.close();

    calc.restoreState( 0 );
    const bool unsavedAfterRestore {
        unsaved( calc )
    };
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    const QByteArray afterRestore { file.readAll() };
    file.close();

    QVERIFY( Settings::setAutoSaveProject( false ) );

    QVERIFY( !unsavedAfterAdd );
    QVERIFY( afterAdd.contains( "\"X2\"" ) );
    QVERIFY( !unsavedAfterUndo );
    QVERIFY( !afterUndo.contains( "\"X2\"" ) );
    QVERIFY( afterUndo.contains( "\"X1\"" ) );
    QVERIFY( !unsavedAfterRedo );
    QVERIFY( afterRedo.contains( "\"X2\"" ) );
    QVERIFY( !unsavedAfterRestore );
    QVERIFY( !afterRestore.contains( "\"X1\"" ) );
}


void tst_uncertaintycalculation::autoSave_isPostponedUntilAllSimulationsFinished(
) {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };

    UncertaintyCalculation calc {};
    QVERIFY( addSimpleProjectWithTwoOutputs( calc ) );
    OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    OutputParameter *y2 { OutputParameter::getByName( "Y2" ) };
    QVERIFY( calc.saveProject( QUrl::fromLocalFile( path ) ) );
    const QByteArray savedProject { readFile( path ) };
    QVERIFY( !savedProject.isEmpty() );
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    const LongSimulations longSimulations {};
    const auto disableAutoSave = qScopeGuard( []() {
        Settings::setAutoSaveProject( false );
    } );
    QVERIFY( Settings::setAutoSaveProject( true ) );
    QVERIFY( selectOutput( "Y1" ) );
    QVERIFY( calc.runMonteCarlo() );
    QVERIFY( selectOutput( "Y2" ) );
    QVERIFY( calc.runMonteCarlo() );

    // A change while both simulations run
    InputParameter x3 {};
    x3.setName( "X3" );
    calc.addInputParameter( &x3 );
    QVERIFY( unsaved( calc ) );
    QCOMPARE( readFile( path ), savedProject );

    // The selected output parameter has finished, the other one still runs
    y2->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( y1->getLocked() );
    QVERIFY( unsaved( calc ) );
    QCOMPARE( readFile( path ), savedProject );

    // All changes are saved after the last simulation
    y1->stopMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( !unsaved( calc ) );
    const QByteArray project { readFile( path ) };
    QVERIFY( project.contains( "\"X3\"" ) );
    QCOMPARE( project.count( "Stopped after" ), 2 );
}


void tst_uncertaintycalculation::autoSave_unchangedMonteCarloResults_savesOtherChanges(
) {
    // A simulation that gives the same results as before has no transaction,
    // but the changes made while it was running must still be Auto Saved
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };

    UncertaintyCalculation calc {};
    QVERIFY( addProjectWithMonteCarloResults( calc ) );
    QVERIFY( calc.saveProject( QUrl::fromLocalFile( path ) ) );
    const int stackSize { UndoStack::instance().getStackSize() };
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };

    const auto disableAutoSave = qScopeGuard( []() {
        Settings::setAutoSaveProject( false );
    } );
    QVERIFY( Settings::setAutoSaveProject( true ) );
    QVERIFY( calc.runMonteCarlo() );
    InputParameter x4 {};
    x4.setName( "X4" );
    calc.addInputParameter( &x4 );
    QVERIFY( unsaved( calc ) );

    QVERIFY( finishedSpy.wait( 30000 ) );
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize + 1 );
    QVERIFY( !unsaved( calc ) );
    QVERIFY( readFile( path ).contains( "\"X4\"" ) );
}


void tst_uncertaintycalculation::unsavedChanges_initiallyFalse() {
    UncertaintyCalculation calc {};
    QVERIFY( !unsaved( calc ) );
}


void tst_uncertaintycalculation::unsavedChanges_noOpEdits_keepProjectSaved() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) ) };

    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    QVERIFY( unsaved( calc ) );
    QVERIFY( calc.saveProject( url ) );
    QVERIFY( !unsaved( calc ) );

    const int stackSize { UndoStack::instance().getStackSize() };
    QSignalSpy unsavedSpy {
        &calc,
        &UncertaintyCalculation::unsavedChangesChanged
    };

    // Update the input parameter with identical values
    InputParameter *x1 { InputParameter::getByName( "X1" ) };
    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex( x1->getId() )
    );
    const InputParameter sameX1 { *x1 };
    QVERIFY( calc.updateInputParameter( &sameX1 ) );

    // Update the output parameter with identical values
    OutputParameter *y1 { OutputParameter::getByName( "Y1" ) };
    OutputParameter::getOutputModel()->selectRow(
        OutputParameter::getRowIndex( y1->getId() )
    );
    const OutputParameter sameY1 { *y1 };
    QVERIFY( calc.updateOutputParameter( &sameY1 ) );

    // Update the correlation with identical values
    Correlation *correlation { Correlation::getAll().first() };
    Correlation::getCorrelationModel()->selectRow(
        Correlation::getRowIndex( correlation->getId() )
    );
    const Correlation sameCorrelation { *correlation };
    QVERIFY( calc.updateCorrelation( &sameCorrelation ) );

    // No transactions, no unsaved changes
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize );
    QVERIFY( !unsaved( calc ) );
    QCOMPARE( unsavedSpy.count(), 0 );

    // Clearing an empty project is a no-op as well
    calc.newProject();
    QVERIFY( !unsaved( calc ) );
    unsavedSpy.clear();
    calc.userClearProject();
    QCOMPARE( UndoStack::instance().getStackSize(), 0 );
    QVERIFY( !unsaved( calc ) );
    QCOMPARE( unsavedSpy.count(), 0 );
}


void tst_uncertaintycalculation::unsavedChanges_undoRedoBackToSavedState_isSaved(
) {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) ) };

    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    QVERIFY( calc.saveProject( url ) );
    const int savedCursor { UndoStack::instance().getCursor() };
    QSignalSpy unsavedSpy {
        &calc,
        &UncertaintyCalculation::unsavedChangesChanged
    };

    // A real change results in unsaved changes
    InputParameter *x1 { InputParameter::getByName( "X1" ) };
    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex( x1->getId() )
    );
    InputParameter changedX1 { *x1 };
    changedX1.setNominalValue( 5. );
    QVERIFY( calc.updateInputParameter( &changedX1 ) );
    QVERIFY( unsaved( calc ) );
    QCOMPARE( unsavedSpy.count(), 1 );

    // Undo back to the saved state
    calc.undo();
    QVERIFY( !unsaved( calc ) );
    QCOMPARE( unsavedSpy.count(), 2 );

    // Redo the change
    calc.redo();
    QVERIFY( unsaved( calc ) );
    QCOMPARE( unsavedSpy.count(), 3 );

    // Undo past the saved state
    calc.undo();
    calc.undo();
    QVERIFY( unsaved( calc ) );

    // Restore the saved state via the undo history
    calc.restoreState( savedCursor );
    QVERIFY( !unsaved( calc ) );

    // Restore the empty project state, and back
    calc.restoreState( 0 );
    QVERIFY( unsaved( calc ) );
    calc.restoreState( savedCursor );
    QVERIFY( !unsaved( calc ) );
}


void tst_uncertaintycalculation::
    unsavedChanges_savedStateInTruncatedRedoHistory_isUnreachable(
) {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) ) };

    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    QVERIFY( calc.saveProject( url ) );

    // Undo below the saved state and make a new change: the saved state is
    // removed from the redo history
    calc.undo();
    InputParameter x3 {};
    x3.setName( "X3" );
    calc.addInputParameter( &x3 );
    QVERIFY( unsaved( calc ) );

    for (
        int index { 0 };
        index <= UndoStack::instance().getStackSize();
        ++index
    ) {
        calc.restoreState( index );
        QVERIFY( unsaved( calc ) );
    }

    // Saving again results in a new saved state
    QVERIFY( calc.saveProject() );
    QVERIFY( !unsaved( calc ) );
}


void tst_uncertaintycalculation::unsavedChanges_newProject_isSaved() {
    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    QVERIFY( unsaved( calc ) );

    // A new project has nothing to save (like the empty project on startup)
    calc.newProject();
    QVERIFY( !unsaved( calc ) );

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    QVERIFY( unsaved( calc ) );

    // Undoing all changes of the new project results in the new project state
    calc.undo();
    QVERIFY( !unsaved( calc ) );
}


void tst_uncertaintycalculation::unsavedChanges_loadProject_isSaved() {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) ) };

    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    QVERIFY( calc.saveProject( url ) );

    // Make an unsaved change and (re)load the project
    calc.userClearProject();
    QVERIFY( unsaved( calc ) );
    QVERIFY( calc.loadProject( url ) );
    QVERIFY( !unsaved( calc ) );
    QCOMPARE( InputParameter::getAll().size(), 2 );

    // A change and its undo after loading
    calc.userClearProject();
    QVERIFY( unsaved( calc ) );
    calc.undo();
    QVERIFY( !unsaved( calc ) );
}


void tst_uncertaintycalculation::
    unsavedChanges_projectFileEditedOutsideApp_isUnsaved(
) {
    // When the project file is edited outside of the application (detected
    // by the project file monitor), the project has unsaved changes: also
    // after a change and its undo, until the project is saved
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QString path { tempDir.filePath( "project.sig" ) };

    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    QVERIFY( calc.saveProject( QUrl::fromLocalFile( path ) ) );
    QVERIFY( !unsaved( calc ) );

    // Overwrite the project file with an empty project
    QFile file { path };
    QVERIFY( file.open( QIODevice::WriteOnly | QIODevice::Truncate ) );
    file.write( "{}" );
    file.close();

    // Not noticed until the file is checked (normally after a file system
    // notification)
    QVERIFY( !unsaved( calc ) );
    calc.checkProjectFile();
    QVERIFY( unsaved( calc ) );

    // A change and its undo doesn't return to the saved state
    calc.userClearProject();
    QVERIFY( unsaved( calc ) );
    calc.undo();
    QVERIFY( unsaved( calc ) );

    // The externally edited file is left untouched (no Auto Save)
    QVERIFY( file.open( QIODevice::ReadOnly ) );
    QCOMPARE( file.readAll(), QByteArray( "{}" ) );
    file.close();

    QVERIFY( calc.saveProject() );
    QVERIFY( !unsaved( calc ) );
}


void tst_uncertaintycalculation::unsavedChanges_monteCarlo_followsUndoSystem(
) {
    QTemporaryDir tempDir {};
    QVERIFY( tempDir.isValid() );
    const QUrl url { QUrl::fromLocalFile( tempDir.filePath( "project.sig" ) ) };

    UncertaintyCalculation calc {};
    addSimpleProject( calc );
    QVERIFY( calc.saveProject( url ) );
    const int stackSize { UndoStack::instance().getStackSize() };

    // addOutputParameter() auto-selects the new row
    QSignalSpy finishedSpy {
        &calc,
        &UncertaintyCalculation::monteCarloFinished
    };
    calc.runMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( OutputParameter::getByName( "Y1" )->getMonteCarloValid() );

    // The Monte Carlo results are a transaction and an unsaved change
    QCOMPARE( UndoStack::instance().getStackSize(), stackSize + 1 );
    QVERIFY( unsaved( calc ) );

    calc.undo();
    QVERIFY( !unsaved( calc ) );
}

void tst_uncertaintycalculation::userClearProject_clearsEverythingAndIsUndoable(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    InputParameter *paramX1 { InputParameter::getByName( "X1" ) };
    QVERIFY( paramX1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    InputParameter *paramX2 { InputParameter::getByName( "X2" ) };
    QVERIFY( paramX2 );

    QCOMPARE( InputParameter::getAll().size(), 2 );

    Correlation correlation { nullptr, paramX1->getId(), paramX2->getId(), 0.5};
    calc.addCorrelation( &correlation );
    QCOMPARE( Correlation::getAll().size(), 1 );
    Correlation *addedCorr {
        Correlation::getCorrelation( paramX1->getId(), paramX2->getId() )
    };
    QVERIFY( addedCorr );
    QUuid corrId { addedCorr->getId() };

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );
    QCOMPARE( OutputParameter::getAll().size(), 1 );
    OutputParameter *addedY1 { OutputParameter::getByName( "Y1" ) };
    QVERIFY( addedY1 );
    QVERIFY( addedY1->getValid() );
    QVERIFY( addedY1->getCombinedStdUncertainty() - 1.732050808 < 1e-9 );

    // Clear the project
    calc.userClearProject();
    QVERIFY( UndoStack::instance().canUndo() );
    QVERIFY( !UndoStack::instance().canRedo() );
    QCOMPARE( InputParameter::getAll().size(), 0 );
    QCOMPARE( Correlation::getAll().size(), 0 );
    QCOMPARE( OutputParameter::getAll().size(), 0 );

    // Undo clearing the project
    calc.undo();
    QVERIFY( UndoStack::instance().canUndo() );
    QVERIFY( UndoStack::instance().canRedo() );
    QCOMPARE( InputParameter::getAll().size(), 2 );
    QCOMPARE( Correlation::getAll().size(), 1 );
    QCOMPARE( OutputParameter::getAll().size(), 1 );
    QVERIFY( Correlation::getById( corrId ) );
    OutputParameter *restoredY1 { OutputParameter::getByName( "Y1" ) };
    QVERIFY( restoredY1 );
    QVERIFY( restoredY1->getValid() );
    QVERIFY( restoredY1->getCombinedStdUncertainty() - 1.732050808 < 1e-9 );


    // Redo clearing the project
    calc.redo();
    QVERIFY( UndoStack::instance().canUndo() );
    QVERIFY( !UndoStack::instance().canRedo() );
    QCOMPARE( InputParameter::getAll().size(), 0 );
    QCOMPARE( Correlation::getAll().size(), 0 );
    QCOMPARE( OutputParameter::getAll().size(), 0 );
}


void tst_uncertaintycalculation::projectFromJson_addsNewUnit() {
    UncertaintyCalculation calc1 {};
    QStringList defaultUnits { calc1.unitsModel()->stringList() };

    // An existing unit should not be added to the list by projectToJson()
    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setUnit( "m" );  // Included in the default units list
    calc1.addInputParameter( &x1 );
    QCOMPARE( InputParameter::getAll().size(), 1 );

    // An new unit should be added to the list by projectToJson()
    InputParameter x2 {};
    x2.setName( "X2" );
    x2.setUnit( "not-existing-unit" ); // Not included in the default units list
    calc1.addInputParameter( &x2 );
    QCOMPARE( InputParameter::getAll().size(), 2 );

    QJsonObject json { calc1.projectToJson() };

    // Make sure the symbol table is empty so the input parameters can be added
    // again in a fresh UncertaintyCalculation object
    calc1.newProject();

    // Create a fresh UncertaintyCalculation object and make sure its units list
    // is equal to the default
    UncertaintyCalculation calc2 {};
    QCOMPARE( calc2.unitsModel()->stringList(), defaultUnits );

    // Restore the project from json
    calc2.projectFromJson( json );

    // New units list should contain 'not-existing-unit'
    QCOMPARE(
        calc2.unitsModel()->stringList().size(),
        defaultUnits.size() + 1
    );
    QVERIFY( calc2.unitsModel()->stringList().contains( "not-existing-unit" ) );

    // Make sure the unit list is sorted
    QStringList sortedUnits { calc2.unitsModel()->stringList() };
    sortedUnits.sort();
    QCOMPARE( calc2.unitsModel()->stringList(), sortedUnits );

    // projectFromJson() parents the newly created objects to 'calc'. Clear the
    // models explicitly while 'calc' is stil alive, rather than relying on its
    // destructor to cascade-delete them (see the comment in
    // projectJson_roundTripInMemory() for details).
    calc2.newProject();
}


void tst_uncertaintycalculation::addUnit_trimsAndAddsOnce() {
    // A unit is trimmed like the unit of a parameter (Parameter::setUnit()),
    // so the unit of a parameter is found in the units list
    UncertaintyCalculation calc {};
    const QStringList defaultUnits { calc.unitsModel()->stringList() };
    QVERIFY( !defaultUnits.contains( "furlong" ) );

    calc.addUnit( " furlong " );
    QStringList units { calc.unitsModel()->stringList() };
    QCOMPARE( units.size(), defaultUnits.size() + 1 );
    QVERIFY( units.contains( "furlong" ) );
    QVERIFY( !units.contains( " furlong " ) );

    // An existing unit, also with white space, isn't added again
    calc.addUnit( "furlong" );
    calc.addUnit( "\tfurlong\n" );
    QCOMPARE( calc.unitsModel()->stringList(), units );

    // The list stays sorted
    units.sort();
    QCOMPARE( calc.unitsModel()->stringList(), units );
}


void tst_uncertaintycalculation::addAndUpdateParameters_addUnits() {
    // Every unit of a parameter is in the list of units: adding and updating
    // an input or output parameter adds its (trimmed) unit
    UncertaintyCalculation calc {};
    const QStringList defaultUnits { calc.unitsModel()->stringList() };
    const auto units = [ &calc ]() {
        return calc.unitsModel()->stringList();
    };
    for ( const QString &unit : { "furlong", "parsec", "fathom", "league" } ) {
        QVERIFY( !defaultUnits.contains( unit ) );
    }

    InputParameter x1 {};
    x1.setName( "X1" );
    x1.setUnit( " furlong " );
    calc.addInputParameter( &x1 );
    QVERIFY( units().contains( "furlong" ) );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1" );
    y1.setUnit( "parsec" );
    calc.addOutputParameter( &y1 );
    QVERIFY( units().contains( "parsec" ) );

    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex(
            InputParameter::getByName( "X1" )->getId()
        )
    );
    InputParameter updatedX1 { x1 };
    updatedX1.setUnit( "fathom" );
    QVERIFY( calc.updateInputParameter( &updatedX1 ) );
    QVERIFY( units().contains( "fathom" ) );

    OutputParameter::getOutputModel()->selectRow(
        OutputParameter::getRowIndex(
            OutputParameter::getByName( "Y1" )->getId()
        )
    );
    OutputParameter updatedY1 { y1 };
    updatedY1.setUnit( "league" );
    QVERIFY( calc.updateOutputParameter( &updatedY1 ) );
    QVERIFY( units().contains( "league" ) );

    // Each unit once, the default units are kept and the list stays sorted
    QCOMPARE( units().size(), defaultUnits.size() + 4 );
    QStringList sortedUnits { units() };
    sortedUnits.sort();
    QCOMPARE( units(), sortedUnits );

    // Clear the models while 'calc' is still alive
    calc.newProject();
}

void tst_uncertaintycalculation::getSelectedInputParameterReferences_returnsCorrectOutputs(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    InputParameter *paramX1 { InputParameter::getByName( "X1" ) };
    QVERIFY( paramX1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    InputParameter *paramX2 { InputParameter::getByName( "X2" ) };
    QVERIFY( paramX2 );

    InputParameter x3 {};
    x3.setName( "X3" );
    calc.addInputParameter( &x3 );
    InputParameter *paramX3 { InputParameter::getByName( "X3" ) };
    QVERIFY( paramX3 );

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );
    QVERIFY( OutputParameter::getByName( "Y1" )->getValid() );

    OutputParameter y2 {};
    y2.setName( "Y2" );
    y2.setFormula( "X2 * 11 " );
    calc.addOutputParameter( &y2 );

    // Select X1 and check the references
    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex( paramX1->getId() )
    );
    QCOMPARE(
        calc.getSelectedInputParameterReferences(),
        "output parameter Y1"
    );

    // Select X2 and check the references
    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex( paramX2->getId() )
        );
    QCOMPARE(
        calc.getSelectedInputParameterReferences(),
        "output parameters Y1 and Y2"
    );

    // Add Y3 and check X2 references again
    OutputParameter y3 {};
    y3.setName( "Y3" );
    y3.setFormula( "sqrt(X2)" );
    calc.addOutputParameter( &y3 );
    QCOMPARE(
        calc.getSelectedInputParameterReferences(),
        "output parameters Y1, Y2 and Y3"
    );

    // Select X3, not referenced
    InputParameter::getInputModel()->selectRow(
        InputParameter::getRowIndex( paramX3->getId() )
    );
    QCOMPARE( calc.getSelectedInputParameterReferences(), "" );
}


void tst_uncertaintycalculation::getSelectedCorrelationReferences_returnsCorrectOutputs(
) {
    UncertaintyCalculation calc {};

    InputParameter x1 {};
    x1.setName( "X1" );
    calc.addInputParameter( &x1 );
    InputParameter *paramX1 { InputParameter::getByName( "X1" ) };
    QVERIFY( paramX1 );

    InputParameter x2 {};
    x2.setName( "X2" );
    calc.addInputParameter( &x2 );
    InputParameter *paramX2 { InputParameter::getByName( "X2" ) };
    QVERIFY( paramX2 );

    InputParameter x3 {};
    x3.setName( "X3" );
    calc.addInputParameter( &x3 );
    InputParameter *paramX3 { InputParameter::getByName( "X3" ) };
    QVERIFY( paramX3 );

    InputParameter x4 {};
    x4.setName( "X4" );
    calc.addInputParameter( &x4 );
    InputParameter *paramX4 { InputParameter::getByName( "X4" ) };
    QVERIFY( paramX4 );

    Correlation corr1 { nullptr, paramX1->getId(), paramX2->getId(), 0.5 };
    calc.addCorrelation( &corr1 );
    Correlation *addedCorr1 {
        Correlation::getCorrelation( paramX1->getId(), paramX2->getId() )
    };
    QVERIFY( addedCorr1 );
    QUuid corr1Id { addedCorr1->getId() };

    Correlation corr2 { nullptr, paramX1->getId(), paramX3->getId(), -0.5 };
    calc.addCorrelation( &corr2 );
    Correlation *addedCorr2 {
        Correlation::getCorrelation( paramX1->getId(), paramX3->getId() )
    };
    QVERIFY( addedCorr2 );
    QUuid corr2Id { addedCorr2->getId() };

    Correlation corr3 { nullptr, paramX1->getId(), paramX4->getId() };
    calc.addCorrelation( &corr3 );
    Correlation *addedCorr3 {
        Correlation::getCorrelation( paramX1->getId(), paramX4->getId() )
    };
    QVERIFY( addedCorr3 );
    QUuid corr3Id { addedCorr3->getId() };

    OutputParameter y1 {};
    y1.setName( "Y1" );
    y1.setFormula( "X1 + X2" );
    calc.addOutputParameter( &y1 );

    OutputParameter y2 {};
    y2.setName( "Y2" );
    y2.setFormula( "X2 * 11 " );
    calc.addOutputParameter( &y2 );

    OutputParameter y3 {};
    y3.setName( "Y3" );
    y3.setFormula( "X1 * X3 + X2" );
    calc.addOutputParameter( &y3 );

    // Select Correlation X1-X2 and check the references
    Correlation::getCorrelationModel()->selectRow(
        Correlation::getRowIndex( corr1Id  )
    );
    QCOMPARE(
        calc.getSelectedCorrelationReferences(),
        "output parameters Y1 and Y3"
    );

    // Select Correlation X1-X3 and check the references
    Correlation::getCorrelationModel()->selectRow(
        Correlation::getRowIndex( corr2Id  )
    );
    QCOMPARE( calc.getSelectedCorrelationReferences(), "output parameter Y3" );

    // Select Correlation X1-X4, no references
    Correlation::getCorrelationModel()->selectRow(
        Correlation::getRowIndex( corr3Id  )
    );
    QCOMPARE( calc.getSelectedCorrelationReferences(), "" );
}


QTEST_MAIN( tst_uncertaintycalculation )
#include "tst_uncertaintycalculation.moc"
