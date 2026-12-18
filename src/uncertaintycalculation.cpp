// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "datatype.h"
#include "montecarlo.h"
#include "settings.h"
#include "stringutils.h"
#include "uncertaintycalculation.h"
#include "undostack.h"
#include <QByteArray>
#include <QCoreApplication>
#include <QtLogging>
#include <QFile>
#include <QFileInfo>
#include <QIODeviceBase>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonParseError>
#include <QJsonValue>
#include <QLatin1StringView>
#include <QList>
#include <QRegularExpression>
#include <QSaveFile>
#include <QSet>
#include <QTextStream>


UncertaintyCalculation::UncertaintyCalculation(
    QObject *parent,
    ApplicationSettings *appSettings
)   :   QObject { parent },
        mUnitsModel { QStringListModel( this ) },
        mDistributionModel { QStringListModel( this ) },
        mBudgetModel { BudgetModel( this ) },
        mResultsModel { ResultsModel ( this) },
        mUndoHistoryModel { UndoHistoryModel( this ) },
        mUnits { sDefaultUnits },
        mProjectFilePath {},
        mUnsavedChanges { !UndoStack::instance().isClean() },
        mMonteCarloDiffUtils {},
        mMonteCarloQueue {},
        mSampleExportPaths {},
        mLockedOutputIds {},
        mQueuedOutputIds {},
        mAppSettings { appSettings },
        mProjectFileWatcher {},
        mProjectFileCheckTimer {},
        mProjectFileBaseline {},
        mProjectFileModifiedEmitted { false },
        mProjectFileRemovedEmitted { false },
        mProjectFileOutOfSync { false }
{
    mUnitsModel.setStringList( mUnits );
    mUnitsModel.sort( 0 );

    mDistributionModel.setStringList( getDistributionStrings() );

    InputParameter::addConstantsToSymbolTable();
    OutputParameter::setCollectVariables( true );

    createConnections();

    registerDiffUtilDataTypeMethods();
}


QJsonObject UncertaintyCalculation::projectToJson( bool withResults ) const {
    QJsonObject json {};
    json[ sVersionString ] = QCoreApplication::applicationVersion();
    json[ sInputParametersString ] = InputParameter::parametersToJson();
    json[ sCorrelationsString ] = Correlation::correlationsToJson();
    json[ sOutputParametersString ] =
        OutputParameter::parametersToJson( withResults );
    return json;
}


QList<QObject *> UncertaintyCalculation::getQmlModels() {
    return {
        inputItemModel(),
        outputItemModel(),
        correlationItemModel(),
        resultsItemModel(),
        budgetItemModel(),
        distributionsModel(),
        unitsModel(),
        undoHistoryModel(),
        inputSelectionModel(),
        outputSelectionModel(),
        correlationSelectionModel()
    };
}


QString UncertaintyCalculation::getProjectFileName() const {
    return mProjectFilePath.fileName();
}


QStringList UncertaintyCalculation::getOutputParameterNames() const {
    QStringList names {};
    for ( const OutputParameter *outputParameter : OutputParameter::getAll() ) {
        if ( outputParameter ) {
            names.append( outputParameter->getName() );
        }
    }
    return names;
}


QStringList UncertaintyCalculation::getUnits() const {
    return mUnits;
}


bool UncertaintyCalculation::getHistogramValid() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && parameter->getValid() && !parameter->getRunning() ) {
        return parameter->getMonteCarloValid();
    }
    return false;
}


QString UncertaintyCalculation::getMonteCarloStatus() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter ) {
        return parameter->getMonteCarloStatus();
    }
    return {};
}


QString UncertaintyCalculation::getSampleExportMessage() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && !parameter->getLocked() ) {
        return parameter->getMonteCarloSampleExportMessage();
    }
    return {};
}


bool UncertaintyCalculation::getSampleExportError() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && !parameter->getLocked() ) {
        return parameter->getMonteCarloSampleExportError();
    }
    return false;
}


bool UncertaintyCalculation::getSamplesExported() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && !parameter->getLocked() ) {
        return parameter->getMonteCarloSamplesExported();
    }
    return false;
}


bool UncertaintyCalculation::selectOutputParameterByName(
    const QString &name
) {
    return OutputParameter::selectRowByName( name );
}


bool UncertaintyCalculation::parseProjectJson(
    const QByteArray &data,
    QJsonObject &project,
    QString &error
) {
    // Parse the project data and check its structure (see the JSON format in
    // the README): all fields are optional, but the data must be a JSON object
    // and the documented fields must have the right type. A non-empty object
    // must contain at least one of the documented fields.
    QJsonParseError parseError {};
    const QJsonDocument doc { QJsonDocument::fromJson( data, &parseError ) };
    if ( parseError.error != QJsonParseError::NoError ) {
        error = QString( sInvalidJsonString ).arg(
            QString::number( parseError.offset ),
            parseError.errorString()
        );
        return false;
    }
    if ( !doc.isObject() ) {
        error = sNotAnObjectString;
        return false;
    }

    const QJsonObject json { doc.object() };
    bool containsProjectField { json.contains( sVersionString ) };
    for (
        const QLatin1StringView field : {
            sInputParametersString,
            sCorrelationsString,
            sOutputParametersString
        }
    ) {
        if ( !json.contains( field ) ) continue;

        containsProjectField = true;
        const QJsonValue value { json[ field ] };
        if ( !value.isArray() ) {
            error = QString( sFieldNotAnArrayString ).arg( field );
            return false;
        }
        // Use copy constructor '()' instead of initializer_list constructor
        // '{}' (which would create an array with the array as only element)
        const QJsonArray elements( value.toArray() );
        for ( const QJsonValue &element : elements ) {
            if ( !element.isObject() ) {
                error = QString( sElementNotAnObjectString ).arg( field );
                return false;
            }
        }
    }
    if ( !json.isEmpty() && !containsProjectField ) {
        error = sNoProjectFieldsString;
        return false;
    }

    project = json;
    return true;
}


void UncertaintyCalculation::projectFromJson( const QJsonObject &json ) {
    insertProject( acceptedProjectJson( json, true ) );
}


QJsonObject UncertaintyCalculation::acceptedProjectJson(
    const QJsonObject &json,
    bool logErrors
) {
    // The input parameters are decided first: the correlations can only
    // refer to accepted input parameters. Missing fields give empty arrays.
    QSet<QUuid> inputIds {};
    QJsonObject accepted {};
    accepted[ sInputParametersString ] = InputParameter::acceptedFromJson(
        json[ sInputParametersString ].toArray(),
        logErrors,
        inputIds
    );
    accepted[ sCorrelationsString ] = Correlation::acceptedFromJson(
        json[ sCorrelationsString ].toArray(),
        inputIds,
        logErrors
    );
    accepted[ sOutputParametersString ] = OutputParameter::acceptedFromJson(
        json[ sOutputParametersString ].toArray(),
        logErrors
    );
    return accepted;
}


QList<int> UncertaintyCalculation::getBudgetColumnWidths() const {
    return UncertaintyComponent::columnWidths;
}


QList<int> UncertaintyCalculation::getCorrelationColumnWidths() const {
    return Correlation::columnWidths;
}


QList<int> UncertaintyCalculation::getInputColumnWidths() const {
    return InputParameter::columnWidths;
}


QList<int> UncertaintyCalculation::getOutputColumnWidths() const {
    return OutputParameter::columnWidths;
}


QList<int> UncertaintyCalculation::getResultsColumnWidths() const {
    return OutputParameter::resultColumnWidths;
}


QString UncertaintyCalculation::getMonteCarloHeader( int column ) const {
    if ( column >= 0 && column < MonteCarlo::headerLabels.size() ) {
        return MonteCarlo::headerLabels[ column ];
    }
    return "";
}


QString UncertaintyCalculation::getNewInputParameterName() const {
    QString newName {};
    int num { 0 };
    do {
        num++;
        newName = InputParameter::defaultName + QString::number( num );
    } while ( !validInputName( newName ) && num < sMaxNameAttempts );
    return newName;
}


QString UncertaintyCalculation::getNewOutputParameterName() const {
    QString newName {};
    int num { 0 };
    do {
        num++;
        newName = OutputParameter::defaultName + QString::number( num );
    } while ( !validOutputName( newName ) && num < sMaxNameAttempts );
    return newName;
}


QString UncertaintyCalculation::getSelectedCorrelationReferences() const {
    // Return a string that lists the OutputParameters that are referenced by
    // both InputParameters of the selected correlation
    QString string {};
    const Correlation *correlation { Correlation::getSelected() };
    if ( correlation ) {
        const QUuid idA { correlation->getInputParameterAId() };
        const QUuid idB { correlation->getInputParameterBId() };
        QStringList referencesA { getInputParameterReferences( idA ) };
        QStringList referencesB { getInputParameterReferences( idB ) };
        QStringList referencesBoth {};
        for ( QString &nameA : referencesA ) {
            if ( referencesB.contains( nameA ) ) {
                referencesBoth.append( nameA );
            }
        }
        string = outputParameterReferencesToString( referencesBoth );
    }
    return string;
}


QString UncertaintyCalculation::getSelectedInputParameterReferences(
) const {
    // Return a string that lists the OutputParameters that are referencing the
    // selected InputParameter
    const InputParameter *inputParameter { InputParameter::getSelected() };
    const QUuid id { inputParameter ? inputParameter->getId() : QUuid {} };
    QStringList references { getInputParameterReferences( id ) };
    return outputParameterReferencesToString( references );
}


QString UncertaintyCalculation::urlToFileName( const QUrl &url ) const {
    // For the dialogs in the GUI
    return StringUtils::urlToFileName( url );
}


bool UncertaintyCalculation::inputParameterIsConstant(
    const QString &name
) const {
    return InputParameter::inputParameterIsConstant( name );
}


bool UncertaintyCalculation::loadProject( const QUrl &url ) {
    // Loading would clear the output parameters of the running simulations
    if ( getMonteCarloRunning() ) {
        return false;
    }
    QString path { url.toLocalFile() };
    // Path with native separators for the messages
    const QString displayPath { StringUtils::urlToLocalPath( url ) };
    QFile loadFile( path );
    // When loading fails, the currently open project (incl. its project file
    // path) is left untouched
    if ( !url.isLocalFile() || !loadFile.open( QIODevice::ReadOnly ) ) {
        qCritical().noquote() <<
            QString( sLoadFailedString ).arg( displayPath );
        return false;
    }
    QJsonObject project {};
    QString error {};
    if ( !parseProjectJson( loadFile.readAll(), project, error ) ) {
        qCritical().noquote() <<
            QString( sLoadFailedString ).arg( displayPath ) + ": " + error;
        return false;
    }
    // Clearing and loading don't create transactions, so the currently open
    // project isn't (Auto) Saved
    const QJsonObject acceptedProject { acceptedProjectJson( project, true ) };
    clearProject();
    insertProject( acceptedProject );
    setProjectFilePath( url );
    setProjectFileBaseline( acceptedProject );

    // Remove transactions from the previous project. The loaded project is
    // the clean (saved) state.
    UndoStack::instance().clear();
    updateUnsavedChanges();

    emit projectLoaded();
    return true;
}


bool UncertaintyCalculation::saveCSV( const QUrl &url ) {
    // The Monte Carlo results of the running simulations aren't complete yet
    if ( getMonteCarloRunning() ) {
        return false;
    }
    QString path { url.toLocalFile() };
    // Path with native separators for the messages
    const QString displayPath { StringUtils::urlToLocalPath( url ) };
    QSaveFile csvFile( path );
    if (
        !url.isLocalFile() ||
        !csvFile.open( QIODeviceBase::WriteOnly | QIODeviceBase::Text )
    ) {
        qCritical().noquote() << QString( sCSVFailedString ).arg( displayPath );
        return false;
    }
    QTextStream out( &csvFile );
    out << projectToCSVString();
    out.flush();
    if ( !csvFile.commit() ) {
        // Writing failed (e.g. disk full), the existing file is left untouched
        qCritical().noquote() << QString( sCSVFailedString ).arg( displayPath );
        return false;
    }
    return true;
}


bool UncertaintyCalculation::saveProject() {
    QUrl url { getProjectFilePath() };
    if ( url.isLocalFile() ) {
        return saveProject( url );
    }
    return false;
}


bool UncertaintyCalculation::saveProject( const QUrl &url ) {
    // The Monte Carlo results of the running simulations aren't complete yet
    if ( getMonteCarloRunning() ) {
        return false;
    }
    QString path { url.toLocalFile() };
    // Path with native separators for the messages
    const QString displayPath { StringUtils::urlToLocalPath( url ) };
    QSaveFile saveFile( path );
    if (
        !url.isLocalFile() ||
        !saveFile.open( QIODeviceBase::WriteOnly | QIODeviceBase::Text )
    ) {
        // The project file path is left untouched (e.g. a locked project file
        // remains the project file, the project can be saved to another file)
        qCritical().noquote() <<
            QString( sSaveFailedString ).arg( displayPath );
        return false;
    }
    const QByteArray data { QJsonDocument( projectToJson() ).toJson() };
    saveFile.write( data );
    if ( !saveFile.commit() ) {
        // Writing failed (e.g. disk full), the existing file is left untouched
        qCritical().noquote() <<
            QString( sSaveFailedString ).arg( displayPath );
        return false;
    }
    setProjectFilePath( url );
    // The written project data is compared with the project file from now on.
    // It's parsed from the written data (not taken from projectToJson()), so
    // it's exactly what checkProjectFile() reads back, e.g. infinite and NaN
    // values are written as null.
    QJsonObject written {};
    QString error {};
    parseProjectJson( data, written, error );
    setProjectFileBaseline( acceptedProjectJson( written, false ) );
    // The current state of the undo stack is the saved state
    UndoStack::instance().setClean();
    updateUnsavedChanges();
    return true;
}


bool UncertaintyCalculation::validInputName(
    const QString &name,
    const bool &checkCurrentSelection
) const {
    return InputParameter::validName( name, checkCurrentSelection );
}


bool UncertaintyCalculation::validOutputName(
    const QString &name,
    const bool &checkCurrentSelection
) const {
    return OutputParameter::validName( name, checkCurrentSelection );
}


BudgetModel * UncertaintyCalculation::budgetItemModel() {
    return &mBudgetModel;
}


QItemSelectionModel * UncertaintyCalculation::correlationSelectionModel() {
    return Correlation::getCorrelationModel()->selectionModel();
}


QItemSelectionModel * UncertaintyCalculation::inputSelectionModel() {
    return InputParameter::getInputModel()->selectionModel();
}


QItemSelectionModel * UncertaintyCalculation::outputSelectionModel() {
    return OutputParameter::getOutputModel()->selectionModel();
}


QAbstractTableModel * UncertaintyCalculation::correlationItemModel() {
    return Correlation::getCorrelationModel()->itemModel();
}


QAbstractTableModel * UncertaintyCalculation::inputItemModel() {
    return InputParameter::getInputModel()->itemModel();
}


QAbstractTableModel * UncertaintyCalculation::outputItemModel() {
    return OutputParameter::getOutputModel()->itemModel();
}


QStringListModel * UncertaintyCalculation::distributionsModel() {
    return &mDistributionModel;
}


QStringListModel * UncertaintyCalculation::unitsModel() {
    return &mUnitsModel;
}


ResultsModel * UncertaintyCalculation::resultsItemModel() {
    return &mResultsModel;
}


UndoHistoryModel * UncertaintyCalculation::undoHistoryModel() {
    return &mUndoHistoryModel;
}


void UncertaintyCalculation::addCorrelation( const Correlation *correlation ) {
    if ( correlation ) {
        if ( correlation->getLocked() ) {
            qCritical().noquote() << sAddAffectingCorrelationString;
            return;
        }

        Correlation newCorrelation { *correlation };
        newCorrelation.resetId();   // Fresh Id in the model
        Correlation *addedCorrelation { newCorrelation.appendToModel() };
        if ( addedCorrelation ) {
            DiffUtil diffUtil {};
            diffUtil.takeSnapshotOfNewObject( addedCorrelation );

            // Recompile expressions that use both correlated InputParameters
            // when the new correlation is not zero
            if ( addedCorrelation->getCorrelation() != 0. ) {
                recompileExpressions(
                    diffUtil,
                    false,
                    addedCorrelation->getInputParameterAId(),
                    addedCorrelation->getInputParameterBId()
                );
            }

            diffUtil.commitChanges(
                "Add correlation between " +
                addedCorrelation->getInputParameterNameA() +
                " and " +
                addedCorrelation->getInputParameterNameB()
            );
        }
    }
}


void UncertaintyCalculation::addInputParameter(
    const InputParameter *parameter
) {
    if ( parameter ) {
        InputParameter newParameter { *parameter };
        newParameter.resetId();   // Fresh Id in the model
        InputParameter *addedParameter { newParameter.appendToModel() };
        if ( addedParameter ) {
            DiffUtil diffUtil {};
            diffUtil.takeSnapshotOfNewObject( addedParameter );

            recompileExpressions( diffUtil, true );

            diffUtil.commitChanges(
                "Add input parameter " + addedParameter->getName()
            );

            // Every unit of a parameter is in the list of units
            addUnit( addedParameter->getUnit() );
        }
    }
}


void UncertaintyCalculation::addOutputParameter(
    const OutputParameter *parameter
) {
    if ( parameter ) {
        OutputParameter newParameter { *parameter };
        // Fresh Id in the model, compile expression and unclock
        newParameter.resetId();
        newParameter.compile();
        newParameter.setLocked( false );
        OutputParameter *addedParameter { newParameter.appendToModel() };
        if ( addedParameter ) {
            DiffUtil diffUtil {};
            diffUtil.takeSnapshotOfNewObject( addedParameter );

            diffUtil.commitChanges(
                "Add output parameter " + addedParameter->getName()
            );

            connectToOutputParameter( addedParameter );

            // Every unit of a parameter is in the list of units
            addUnit( addedParameter->getUnit() );
        }
    }
}


void UncertaintyCalculation::addUnit( const QString &name ) {
    // Trimmed like the unit of a parameter (Parameter::setUnit())
    const QString unit { name.trimmed() };
    if ( !mUnits.contains( unit ) ) {
        mUnits.append( unit );
        mUnitsModel.setStringList( mUnits );
        mUnitsModel.sort( 0 );
    }
}


void UncertaintyCalculation::checkProjectFile() {
    if ( !mProjectFilePath.isLocalFile() ) {
        return;
    }
    // After an atomic replace (temporary file + rename) or a removal, the
    // watch on the file is gone (or still refers to the replaced file):
    // renew it
    const QString path { mProjectFilePath.toLocalFile() };
    if ( mProjectFileWatcher.files().contains( path ) ) {
        mProjectFileWatcher.removePath( path );
    }
    watchProjectFile();

    if ( !QFileInfo::exists( path ) ) {
        if ( !mProjectFileRemovedEmitted ) {
            mProjectFileRemovedEmitted = true;
            setProjectFileOutOfSync( true );
            emit projectFileRemoved();
        }
        return;
    }

    QFile file( path );
    if ( !file.open( QIODevice::ReadOnly ) ) {
        // E.g. locked while it's written: checked again on the next
        // notification
        return;
    }
    // Only the project data that Sigma loads is compared (not e.g. the Sigma
    // version, the formatting or unknown fields). A file that can no longer
    // be loaded is reported as modified.
    QJsonObject project {};
    QString error {};
    if (
        parseProjectJson( file.readAll(), project, error ) &&
        acceptedProjectJson( project, false ) == mProjectFileBaseline
    ) {
        return;
    }
    if ( !mProjectFileModifiedEmitted ) {
        mProjectFileModifiedEmitted = true;
        setProjectFileOutOfSync( true );
        emit projectFileModified();
    }
}


bool UncertaintyCalculation::newProject() {
    // Creating a new project would clear the output parameters of the running
    // simulations
    if ( getMonteCarloRunning() ) {
        return false;
    }
    // Reset the project file path first: with Auto Save enabled, clearing the
    // project would otherwise save the empty project to the open project file
    resetProjectFilePath();
    clearProject();

    // Remove transactions from the previous project. The new (empty) project
    // is the clean state: there is nothing to save until it is changed.
    UndoStack::instance().clear();
    updateUnsavedChanges();
    return true;
}


void UncertaintyCalculation::duplicateInputParameter() {
    const InputParameter *parameter { InputParameter::getSelected() };
    if ( parameter ) {
        InputParameter newParameter { *parameter };
        newParameter.setName( getNewInputParameterName() );
        addInputParameter( &newParameter );
    }
}


void UncertaintyCalculation::duplicateOutputParameter() {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter ) {
        // Adding the copy compiles it, which resets the Monte Carlo results
        OutputParameter newParameter { *parameter };
        newParameter.setName( getNewOutputParameterName() );
        addOutputParameter( &newParameter );
    }
}


void UncertaintyCalculation::removeCorrelation() {
    QUuid id { Correlation::getSelectedId() };
    if ( !id.isNull() ) {
        Correlation *correlation { Correlation::getById( id ) };
        if ( correlation ) {
            if ( correlation->getLocked() ) {
                qCritical().noquote() << sRemoveLockedCorrelationString;
                return;
            }
            DiffUtil diffUtil {};
            diffUtil.takeSnapshot( correlation );

            // Store needed data before removal
            QUuid paramAId { correlation->getInputParameterAId() };
            QUuid paramBId { correlation->getInputParameterBId() };
            const double correlationCoeff { correlation->getCorrelation() };
            const QString nameA { correlation->getInputParameterNameA() };
            const QString nameB { correlation->getInputParameterNameB() };

            if ( Correlation::remove( id ) ) {
                // Recompile the expressions that referenced the InputParameters
                // of the deleted correlation when their correlation was not
                // zero
                if ( correlationCoeff != 0. ) {
                    recompileExpressions( diffUtil, false, paramAId, paramBId );
                }

                diffUtil.commitChanges(
                    "Delete correlation between " + nameA + " and " + nameB
                );
            }
        }
    }
}


void UncertaintyCalculation::removeInputParameter() {
    const QUuid id { InputParameter::getSelectedId() };
    if ( id.isNull() ) return;

    InputParameter *parameter { InputParameter::getById( id ) };
    if ( !parameter ) return;

    const QString name { parameter->getName() };
    if ( parameter->getLocked() ) {
        // The simulation threads use the InputParameter
        qCritical().noquote() << sRemoveLockedInputString.arg( name );
        return;
    }

    DiffUtil diffUtil {};

    // Remove correlations that reference the deleted InputParameter first -
    // ensures the InputParameter is restored before correlations on undo. They
    // aren't locked: that requires both InputParameters to be locked.
    const QList<Correlation *> &correlations {
        Correlation::getCorrelationsForInputParameter( id )
    };
    for ( Correlation *correlation: correlations ) {
        diffUtil.takeSnapshot( correlation );
        Correlation::remove( correlation->getId() );
    }

    // Remove the InputParameter
    diffUtil.takeSnapshot( parameter );
    InputParameter::remove( id );

    // Recompile the expressions that reference the deleted InputParameter
    recompileExpressions( diffUtil, false, id );

    diffUtil.commitChanges( "Delete input parameter " + name );
}


void UncertaintyCalculation::removeOutputParameter() {
    QUuid id { OutputParameter::getSelectedId() };
    if ( !id.isNull() ) {
        OutputParameter *parameter { OutputParameter::getById( id ) };
        if ( parameter ) {
            // Store needed data before removal
            const QString name { parameter->getName() };
            if ( parameter->getLocked() ) {
                qCritical().noquote() << sRemoveLockedOutputString.arg( name );
                return;
            }

            DiffUtil diffUtil {};
            diffUtil.takeSnapshot( parameter );

            if ( OutputParameter::remove( id ) ) {
                diffUtil.commitChanges( "Delete output parameter " + name );

                emitAllResultsChanged();
            }
        }
    }
}


void UncertaintyCalculation::restoreState( int index ) {
    if ( !getMonteCarloRunning() ) {
        UndoStack::instance().restoreState( index );
    }
}


bool UncertaintyCalculation::runMonteCarlo( const QUrl &sampleExportUrl ) {
    OutputParameter *parameter { OutputParameter::getSelected() };
    if ( !parameter || parameter->getLocked() ) {
        return false;
    }
    if ( !parameter->getValid() ) {
        // No samples can be generated for an invalid output parameter
        qCritical().noquote() << sInvalidMonteCarloString.arg(
            parameter->getName(),
            parameter->getError()
        );
        return false;
    }
    const QString path {
        StringUtils::urlToAbsolutePath( sampleExportUrl )
    };
    if ( const OutputParameter *user { getSampleExportUser( path ) } ) {
        // The last simulation to finish would overwrite the samples
        const QString message {
            sSampleFileInUseString.arg(
                StringUtils::urlToLocalPath( sampleExportUrl ),
                user->getName()
            )
        };
        qCritical().noquote() << message;
        emit sampleExportFinished( false, message );
        return false;
    }
    startOrQueueMonteCarlo( parameter, sampleExportUrl );
    return true;
}


void UncertaintyCalculation::startAllMonteCarlo() {
    for ( OutputParameter *parameter : OutputParameter::getAll() ) {
        if ( parameter->getValid() && !parameter->getLocked() ) {
            startOrQueueMonteCarlo( parameter );
        }
    }
}


void UncertaintyCalculation::startMonteCarlo(
    OutputParameter *parameter,
    const QUrl &sampleExportUrl
) {
    // Each simulation has its own transaction: the changes are committed in
    // onMonteCarloFinished()
    const QUuid id { parameter->getId() };
    DiffUtil diffUtil {};
    diffUtil.takeSnapshot( parameter );
    mMonteCarloDiffUtils.insert( id, diffUtil );
    parameter->startMonteCarlo( sampleExportUrl );
}


void UncertaintyCalculation::startOrQueueMonteCarlo(
    OutputParameter *parameter,
    const QUrl &sampleExportUrl
) {
    const QUuid id { parameter->getId() };
    mSampleExportPaths.remove( id );
    const QString path {
        StringUtils::urlToAbsolutePath( sampleExportUrl )
    };
    if ( !path.isEmpty() ) {
        mSampleExportPaths.insert( id, path );
    }

    // Simulations that are already queued go first
    if (
        mMonteCarloQueue.isEmpty() &&
        mMonteCarloDiffUtils.size() < Settings::getMonteCarloMaxSimulations()
    ) {
        startMonteCarlo( parameter, sampleExportUrl );
        return;
    }
    mMonteCarloQueue.append( QueuedMonteCarlo { id, sampleExportUrl } );
    parameter->setQueued( true );
}


void UncertaintyCalculation::startQueuedMonteCarlo() {
    while (
        !mMonteCarloQueue.isEmpty() &&
        mMonteCarloDiffUtils.size() < Settings::getMonteCarloMaxSimulations()
    ) {
        const QueuedMonteCarlo next = mMonteCarloQueue.takeFirst();
        OutputParameter *parameter {
            OutputParameter::getById( next.outputId )
        };
        if ( parameter ) {
            startMonteCarlo( parameter, next.sampleExportUrl );
        }
    }
}


void UncertaintyCalculation::removeFromMonteCarloQueue(
    OutputParameter *parameter
) {
    const QUuid id { parameter->getId() };
    mMonteCarloQueue.removeIf( [ &id ]( const QueuedMonteCarlo &queued ) {
        return queued.outputId == id;
    } );
    mSampleExportPaths.remove( id );
    parameter->setQueued( false );
}


void UncertaintyCalculation::stopAllMonteCarlo() {
    // The running simulations finish later (see onMonteCarloFinished()): the
    // queue is empty by then, so no queued simulation is started
    for ( OutputParameter *parameter : OutputParameter::getAll() ) {
        if ( parameter->getQueued() ) {
            removeFromMonteCarloQueue( parameter );
        }
        else if ( parameter->getLocked() ) {
            parameter->stopMonteCarlo();
        }
    }
}


void UncertaintyCalculation::stopMonteCarlo() {
    OutputParameter *parameter { OutputParameter::getSelected() };
    if ( !parameter ) return;

    if ( parameter->getQueued() ) {
        removeFromMonteCarloQueue( parameter );
    }
    else if ( parameter->getLocked() ) {
        parameter->stopMonteCarlo();
        // Note that commitChanges() is called in onMonteCarloFinished()
    }
}


bool UncertaintyCalculation::updateCorrelation(
    const Correlation *correlation
) {
    QUuid id { Correlation::getSelectedId() };
    Correlation *originalCorrelation { Correlation::getById( id ) };
    if ( correlation && originalCorrelation ) {
        if ( originalCorrelation->getLocked() ) {
            qCritical().noquote() << sUpdateLockedCorrelationString;
            return false;
        }
        if ( correlation->getLocked() ) {
            qCritical().noquote() << sUpdateAffectingCorrelationString;
            return false;
        }

        Correlation newCorrelation { *correlation };
        newCorrelation.setId( id );   // Keep the existing id in the model

        bool recompile { true };
        if ( *originalCorrelation == newCorrelation ) {
            // Existing and new Correlation are equal numerically, no need to
            // recompile.
            recompile = false;
        }

        // Store the needed data before updating
        QUuid originalParamAId { originalCorrelation->getInputParameterAId() };
        QUuid originalParamBId { originalCorrelation->getInputParameterBId() };

        DiffUtil diffUtil {};
        diffUtil.takeSnapshot( originalCorrelation );

        if ( !Correlation::update( id, &newCorrelation ) ) {
            // The model is unchanged: no recompilation, transaction or unsaved
            // changes
            return false;
        }

        if ( recompile ) {
            // Recompile to check the original InputParameters
            recompileExpressions(
                diffUtil,
                false,
                originalParamAId,
                originalParamBId
            );
            // Recompile to check the new InputParameters
            recompileExpressions(
                diffUtil,
                false,
                newCorrelation.getInputParameterAId(),
                newCorrelation.getInputParameterBId()
            );
        }

        diffUtil.commitChanges(
            "Update correlation between " +
            newCorrelation.getInputParameterNameA() +
            " and " +
            newCorrelation.getInputParameterNameB()
        );
        return true;
    }
    return false;
}


bool UncertaintyCalculation::updateInputParameter(
    const InputParameter *parameter
) {
    QUuid id { InputParameter::getSelectedId() };
    InputParameter *originalParameter { InputParameter::getById( id ) };
    if ( parameter && originalParameter ) {
        if ( originalParameter->getLocked() ) {
            qCritical().noquote() << sUpdateLockedInputString.arg(
                originalParameter->getName()
            );
            return false;
        }

        InputParameter newParameter { *parameter };
        newParameter.setId( id );   // Keep the existing id in the model

        bool recompile { true };
        if ( *originalParameter == newParameter ) {
            // Existing and new InputParameter are equal numerically, no need to
            // recompile the OutputParameters.
            recompile = false;
        }

        // Store the needed data before updating
        QString originalName { originalParameter->getName() };

        DiffUtil diffUtil {};
        diffUtil.takeSnapshot( originalParameter );

        if ( !InputParameter::update( id, &newParameter ) ) {
            // The model is unchanged: no recompilation, transaction or unsaved
            // changes
            return false;
        }
        // The selected InputParameter changed (e.g. its name, as shown in the
        // menus)
        emit inputParameterChanged();

        if ( recompile ) {
            // All invalid expressions are recompiled plus any that reference
            // the updated InputParameter
            recompileExpressions( diffUtil, true, id );
        }

        diffUtil.commitChanges( "Update input parameter " + originalName );

        // Every unit of a parameter is in the list of units
        addUnit( newParameter.getUnit() );
        return true;
    }
    return false;
}


bool UncertaintyCalculation::updateOutputParameter(
    const OutputParameter *parameter
) {
    QUuid id { OutputParameter::getSelectedId() };
    OutputParameter *originalParameter { OutputParameter::getById( id ) };
    if ( parameter && originalParameter ) {
        if ( originalParameter->getLocked() ) {
            qCritical().noquote() << sUpdateLockedOutputString.arg(
                originalParameter->getName()
            );
            return false;
        }

        OutputParameter newParameter { *parameter };
        newParameter.setId( id );   // Keep the existing id in the model

        if ( *originalParameter != newParameter ) {
            // Existing and new OutputParameter are not equal numerically,
            // use the new one and recompile
            newParameter.compile();
        }
        else {
            // Results are identical, use originalParameter with new name and
            // new unit to keep any available Monte Carlo results
            newParameter = *originalParameter;
            newParameter.setName( parameter->getName() );
            newParameter.setUnit( parameter->getUnit() );
        }

        // Store the needed data before updating
        QString originalName { originalParameter->getName() };

        DiffUtil diffUtil {};
        diffUtil.takeSnapshot( originalParameter );

        if ( !OutputParameter::update( id, &newParameter ) ) {
            // The model is unchanged: no transaction or unsaved changes
            return false;
        }
        emitAllResultsChanged();

        diffUtil.commitChanges( "Update output parameter " + originalName );

        // Every unit of a parameter is in the list of units
        addUnit( newParameter.getUnit() );
        return true;
    }
    return false;
}


void UncertaintyCalculation::userClearProject() {
    // The project is cleared by the user and can be undone
    if ( getMonteCarloRunning() ) {
        return;
    }

    // Take snapshot and remove all objects. The objects are removed in this
    // particular order - output parameters, correlations, input parameters - to
    // make sure undo (in reverse order) can create all objects (correlations
    // need the input parameters to exist).
    // Note that the objects are removed individually in this case to maintain
    // the row order on undo.
    DiffUtil diffUtil {};

    for ( const OutputParameter *outputParameter : OutputParameter::getAll() ) {
        diffUtil.takeSnapshot( outputParameter );
        OutputParameter::remove( outputParameter->getId() );
    }

    for ( const Correlation *correlation : Correlation::getAll() ) {
        diffUtil.takeSnapshot( correlation );
        Correlation::remove( correlation->getId() );
    }

    for ( const InputParameter *inputParameter : InputParameter::getAll() ) {
        diffUtil.takeSnapshot( inputParameter );
        InputParameter::remove( inputParameter->getId() );
    }

    diffUtil.commitChanges( "Clear project" );
}


void UncertaintyCalculation::undo() {
    if ( !getMonteCarloRunning() ) {
        UndoStack::instance().undo();
    }
}


void UncertaintyCalculation::redo() {
    if ( !getMonteCarloRunning() ) {
        UndoStack::instance().redo();
    }
}


void UncertaintyCalculation::onLockedChanged() {
    // The running and queued output parameters determine the locked state of
    // all objects. Only notify when they have changed: lockedChanged() is
    // emitted more than once per simulation.
    QSet<QUuid> lockedOutputIds {};
    QSet<QUuid> queuedOutputIds {};
    for ( const OutputParameter *parameter : OutputParameter::getAll() ) {
        if ( parameter->getLocked() ) {
            lockedOutputIds.insert( parameter->getId() );
        }
        if ( parameter->getQueued() ) {
            queuedOutputIds.insert( parameter->getId() );
        }
    }
    const bool lockedChanged { lockedOutputIds != mLockedOutputIds };
    const bool queuedChanged { queuedOutputIds != mQueuedOutputIds };
    if ( !lockedChanged && !queuedChanged ) return;

    const bool wasRunning { !mLockedOutputIds.isEmpty() };
    const bool running { !lockedOutputIds.isEmpty() };
    mLockedOutputIds = lockedOutputIds;
    mQueuedOutputIds = queuedOutputIds;

    OutputParameter::notifyLockedChanged();
    if ( queuedChanged ) {
        emit outputQueuedChanged();
    }
    // A queued simulation that starts stays locked
    if ( !lockedChanged ) return;

    InputParameter::notifyLockedChanged();
    Correlation::notifyLockedChanged();

    emit inputLockedChanged();
    emit correlationLockedChanged();
    emit outputLockedChanged();
    if ( running != wasRunning ) {
        emit monteCarloRunningChanged();
    }
}


void UncertaintyCalculation::onMonteCarloFinished() {
    // The output parameter of the simulation, which isn't necessarily the
    // selected one
    const OutputParameter *parameter {
        qobject_cast<const OutputParameter *>( sender() )
    };
    if ( !parameter ) return;

    // The result of the sample export (if requested for this run)
    const QString exportMessage {
        parameter->getMonteCarloSampleExportMessage()
    };
    const bool exported { parameter->getMonteCarloSamplesExported() };

    // Committing changes also Auto Saves the project, unless another
    // simulation still runs or is queued
    const QUuid id { parameter->getId() };
    mSampleExportPaths.remove( id );
    DiffUtil diffUtil { mMonteCarloDiffUtils.take( id ) };
    const bool committed {
        diffUtil.commitChanges(
            "Run Monte Carlo simulation " + parameter->getName()
        )
    };
    emit monteCarloFinished();

    if ( !committed ) {
        // The simulation gave the same results as before, so there was nothing
        // to commit: Auto Save the changes made while it was running
        updateUnsavedChanges( true );
    }

    if ( !exportMessage.isEmpty() ) {
        emit sampleExportFinished( exported, exportMessage );
    }

    startQueuedMonteCarlo();
}


void UncertaintyCalculation::onTransactionApplied() {
    // Connect to restored OutputParameters
    const QList<OutputParameter *> &parameters { OutputParameter::getAll() };
    for ( OutputParameter *parameter : parameters ) {
        connectToOutputParameter( parameter );
    }

    // Recompile all OutputParameters without resetting Monte Carlo results
    OutputParameter::recompileAllExpressions( false );

    // Notify the UI that the data of this object has changed
    emitAllResultsChanged();
    emit inputParameterChanged();
}


void UncertaintyCalculation::onUndoCursorChanged() {
    // Every data change (new transaction, undo, redo, restore state) moves the
    // undo cursor: Auto Save when needed
    updateUnsavedChanges( true );
}


void UncertaintyCalculation::onUndoCleanChanged() {
    updateUnsavedChanges();
}


QList<double> UncertaintyCalculation::getHistogramValues() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && parameter->getValid() && !parameter->getRunning() ) {
        return parameter->getHistogramValues();
    }
    return QList<double> {};
}


QString UncertaintyCalculation::getInputName() const
{
    const InputParameter *parameter { InputParameter::getSelected() };
    if ( parameter ) {
        return parameter->getName();
    }
    return "";
}


QString UncertaintyCalculation::getOutputName() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter ) {
        return parameter->getName();
    }
    return "";
}


QString UncertaintyCalculation::getOutputUnit() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter ) {
        return parameter->getUnit();
    }
    return "";
}


QString UncertaintyCalculation::outputParameterReferencesToString(
    const QStringList &references
) const {
    // Convert a QStringList of OutputParameter names to a string
    QString string {};
    if ( references.size() > 0 ) {
        string = "output parameter";
    }
    if ( references.size() > 1 ) {
        string += "s";
    }
    for ( int i { 0 }; i < references.size(); ++ i ) {
        string += " " + references[ i ];
        if ( i < references.size() - 2 ) {
            string += ",";
        }
        else if ( i == references.size() - 2 ) {
            string += " and";
        }
    }
    return string;
}


QString UncertaintyCalculation::projectToCSVString() const {
    QString result {};
    // Add version number
    result += "Sigma version: " +
              QCoreApplication::applicationVersion() +
              StringUtils::endl;

    // Add project title
    QString project { getProjectFileName() };
    if ( project.size() > 0 ) {
        result += StringUtils::addQuotes( "Project: " + project ) +
                  StringUtils::endl;
    }

    // Add input, correlation and output parameter data
    result += StringUtils::endl;
    result += InputParameter::parametersToCSVString() + StringUtils::endl;
    if ( Correlation::getAll().size() > 0 ) {
        result += Correlation::correlationsToCSVString() + StringUtils::endl;
    }
    result += OutputParameter::parametersToCSVString();

    return result;
}


QStringList UncertaintyCalculation::getDistributionStrings() const {
    QStringList distributionList {};
    QList<Distribution::Type> distributions {
        Distribution::getDistributions()
    };
    for ( Distribution::Type &distribution : distributions ) {
        distributionList.append(
            Distribution::distributionToString( distribution )
        );
    }
    return distributionList;
}


QStringList UncertaintyCalculation::getInputParameterReferences(
    const QUuid &parameterId
) const {
    // Return a list of OutputParameter names that reference this
    // InputParameter
    QStringList references {};
    if ( !parameterId.isNull() ) {
        for ( const OutputParameter *outputParam : OutputParameter::getAll() ) {
            if (
                outputParam &&
                outputParam->isInputParameterReferenced( parameterId )
            ) {
                references.append( outputParam->getName() );
            }
        }
    }
    return references;
}


QStringList UncertaintyCalculation::getMonteCarloResults() const {
    QStringList results {};
    results.fill( "", MonteCarlo::headerLabels.size() );
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter ) {
        return parameter->getMonteCarloResults();
    }
    return results;
}


QUrl UncertaintyCalculation::getProjectFilePath() const {
    return mProjectFilePath;
}


bool UncertaintyCalculation::canRedo() const {
    return UndoStack::instance().canRedo();
}


bool UncertaintyCalculation::canStartAllMonteCarlo() const {
    for ( const OutputParameter *parameter : OutputParameter::getAll() ) {
        if ( parameter->getValid() && !parameter->getLocked() ) {
            return true;
        }
    }
    return false;
}


bool UncertaintyCalculation::canUndo() const {
    return UndoStack::instance().canUndo();
}


bool UncertaintyCalculation::getCorrelationLocked() const {
    const Correlation *correlation { Correlation::getSelected() };
    return correlation && correlation->getLocked();
}


bool UncertaintyCalculation::getInputLocked() const {
    const InputParameter *parameter { InputParameter::getSelected() };
    return parameter && parameter->getLocked();
}


bool UncertaintyCalculation::getMonteCarloRunning() const {
    for ( const OutputParameter *parameter : OutputParameter::getAll() ) {
        if ( parameter->getLocked() ) {
            return true;
        }
    }
    return false;
}


bool UncertaintyCalculation::getOutputLocked() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter ) {
        return parameter->getLocked();
    }
    return false;
}


bool UncertaintyCalculation::getOutputQueued() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    return parameter && parameter->getQueued();
}


bool UncertaintyCalculation::getOutputValid() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter ) {
        return parameter->getValid();
    }
    return false;
}


bool UncertaintyCalculation::getProjectFileOutOfSync() const {
    return mProjectFileOutOfSync;
}


bool UncertaintyCalculation::getUnsavedChanges() const {
    return mUnsavedChanges;
}


double UncertaintyCalculation::getHistogramXMax() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && parameter->getValid() && !parameter->getRunning() ) {
        return parameter->getHistogramXMax();
    }
    return 1.;
}


double UncertaintyCalculation::getHistogramXMin() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && parameter->getValid() && !parameter->getRunning() ) {
        return parameter->getHistogramXMin();
    }
    return -1.;
}


double UncertaintyCalculation::getHistogramYMax() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && parameter->getValid() && !parameter->getRunning() ) {
        return parameter->getHistogramYMax();
    }
    return 1.;
}


double UncertaintyCalculation::getMonteCarloConvergenceFactor() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && parameter->getValid() ) {
        return parameter->getMonteCarloConvergenceFactor();
    }
    return 0.;
}


int UncertaintyCalculation::getHistogramHigherIndex() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && parameter->getValid() && !parameter->getRunning() ) {
        return parameter->getHistogramHigherIndex();
    }
    return -1;
}


int UncertaintyCalculation::getHistogramLowerIndex() const {
    const OutputParameter *parameter { OutputParameter::getSelected() };
    if ( parameter && parameter->getValid() && !parameter->getRunning() ) {
        return parameter->getHistogramLowerIndex();
    }
    return -1;
}


int UncertaintyCalculation::getUndoCursor() const {
    return UndoStack::instance().getCursor();
}


void UncertaintyCalculation::clearProject() {
    // Clears the models without creating a transaction. The caller is
    // responsible for resetting the undo stack (and thereby the unsaved
    // changes state).
    OutputParameter::clearModel();
    Correlation::clearModel();
    InputParameter::clearModel();
    emit inputParameterChanged();
}


void UncertaintyCalculation::connectToOutputParameter(
    const OutputParameter *parameter
){
    // Connect the signals of the OutputParameter to this object's signals and
    // slots
    if ( parameter ) {
        connect(
            parameter,
            &OutputParameter::monteCarloStarted,
            this,
            &UncertaintyCalculation::histogramValuesChanged,
            Qt::UniqueConnection
        );
        connect(
            parameter,
            &OutputParameter::monteCarloFinished,
            this,
            &UncertaintyCalculation::histogramValuesChanged,
            Qt::UniqueConnection
        );
        connect(
            parameter,
            &OutputParameter::monteCarloStatusChanged,
            this,
            &UncertaintyCalculation::monteCarloResultsListChanged,
            Qt::UniqueConnection
        );
        // The results are omitted until the lock is released, which is after
        // the last change of the status
        connect(
            parameter,
            &OutputParameter::monteCarloFinished,
            this,
            &UncertaintyCalculation::monteCarloResultsListChanged,
            Qt::UniqueConnection
        );
        connect(
            parameter,
            &OutputParameter::monteCarloConvergenceFactorChanged,
            this,
            &UncertaintyCalculation::monteCarloConvergenceFactorChanged,
            Qt::UniqueConnection
        );
        connect(
            parameter,
            &OutputParameter::lockedChanged,
            this,
            &UncertaintyCalculation::onLockedChanged,
            Qt::UniqueConnection
        );
        connect(
            parameter,
            &OutputParameter::monteCarloFinished,
            this,
            &UncertaintyCalculation::onMonteCarloFinished,
            Qt::UniqueConnection
        );
    }
}


void UncertaintyCalculation::createConnections() {
    // Create connections to the selection models. The locked properties are
    // those of the selected objects.
    connect(
        inputSelectionModel(),
        &QItemSelectionModel::currentRowChanged,
        this,
        &UncertaintyCalculation::inputParameterChanged
    );
    connect(
        outputSelectionModel(),
        &QItemSelectionModel::currentRowChanged,
        this,
        &UncertaintyCalculation::emitAllResultsChanged
    );
    connect(
        inputSelectionModel(),
        &QItemSelectionModel::currentRowChanged,
        this,
        &UncertaintyCalculation::inputLockedChanged
    );
    connect(
        correlationSelectionModel(),
        &QItemSelectionModel::currentRowChanged,
        this,
        &UncertaintyCalculation::correlationLockedChanged
    );
    connect(
        outputSelectionModel(),
        &QItemSelectionModel::currentRowChanged,
        this,
        &UncertaintyCalculation::outputLockedChanged
    );
    connect(
        outputSelectionModel(),
        &QItemSelectionModel::currentRowChanged,
        this,
        &UncertaintyCalculation::outputQueuedChanged
    );

    // canStartAllMonteCarlo depends on the valid and locked state of all
    // output parameters
    connect(
        outputItemModel(),
        &QAbstractItemModel::dataChanged,
        this,
        &UncertaintyCalculation::canStartAllMonteCarloChanged
    );
    connect(
        outputItemModel(),
        &QAbstractItemModel::rowsInserted,
        this,
        &UncertaintyCalculation::canStartAllMonteCarloChanged
    );
    connect(
        outputItemModel(),
        &QAbstractItemModel::rowsRemoved,
        this,
        &UncertaintyCalculation::canStartAllMonteCarloChanged
    );
    connect(
        outputItemModel(),
        &QAbstractItemModel::modelReset,
        this,
        &UncertaintyCalculation::canStartAllMonteCarloChanged
    );

    // Create connections to the undostack
    connect(
        &UndoStack::instance(),
        &UndoStack::transactionApplied,
        this,
        &UncertaintyCalculation::onTransactionApplied
    );
    connect(
        &UndoStack::instance(),
        &UndoStack::canUndoChanged,
        this,
        &UncertaintyCalculation::canUndoChanged
    );
    connect(
        &UndoStack::instance(),
        &UndoStack::canRedoChanged,
        this,
        &UncertaintyCalculation::canRedoChanged
    );
    connect(
        &UndoStack::instance(),
        &UndoStack::cursorChanged,
        this,
        &UncertaintyCalculation::undoCursorChanged
    );
    // The unsaved changes state follows the undo system
    connect(
        &UndoStack::instance(),
        &UndoStack::cursorChanged,
        this,
        &UncertaintyCalculation::onUndoCursorChanged
    );
    connect(
        &UndoStack::instance(),
        &UndoStack::cleanChanged,
        this,
        &UncertaintyCalculation::onUndoCleanChanged
    );

    // Create connection to the application settings
    connect(
        mAppSettings,
        &ApplicationSettings::displayPrecisionChanged,
        this,
        &UncertaintyCalculation::resetDisplay
    );
    // The effective DOF, coverage factor and expanded uncertainty depend on
    // the truncation of the effective DOF
    connect(
        mAppSettings,
        &ApplicationSettings::truncateEffectiveDOFChanged,
        this,
        &UncertaintyCalculation::resetDisplay
    );
    // A higher maximum number of simultaneous simulations applies at once
    connect(
        mAppSettings,
        &ApplicationSettings::monteCarloMaxSimulationsChanged,
        this,
        &UncertaintyCalculation::startQueuedMonteCarlo
    );

    // Project file monitor: the notifications of the project file and its
    // folder are combined (debounced), so a file that is written in several
    // steps is read once
    mProjectFileCheckTimer.setSingleShot( true );
    mProjectFileCheckTimer.setInterval( sProjectFileCheckDelay );
    connect(
        &mProjectFileWatcher,
        &QFileSystemWatcher::fileChanged,
        &mProjectFileCheckTimer,
        qOverload<>( &QTimer::start )
    );
    connect(
        &mProjectFileWatcher,
        &QFileSystemWatcher::directoryChanged,
        &mProjectFileCheckTimer,
        qOverload<>( &QTimer::start )
    );
    connect(
        &mProjectFileCheckTimer,
        &QTimer::timeout,
        this,
        &UncertaintyCalculation::checkProjectFile
    );
}


void UncertaintyCalculation::emitAllResultsChanged() {
    // Notify that properties are updated
    emit resultsChanged();              // outputName, outputUnit, outputValid
    emit monteCarloResultsListChanged();        // monteCarloResultsList
    emit histogramValuesChanged();              // histogram related properties
    emit monteCarloConvergenceFactorChanged();  // monteCarloConvergenceFactor
}


void UncertaintyCalculation::insertProject(
    const QJsonObject &acceptedProject
) {
    // Inserts the project data accepted by acceptedProjectJson() into the
    // models. Use copy constructor '()' instead of initializer_list
    // constructor '{}' — QJsonArray implicitly converts to QJsonValue, so
    // brace-init would match the initializer_list<QJsonValue> constructor
    // instead, wrapping the whole array as a single element rather than
    // copying it.
    const QJsonArray inputs (
        acceptedProject[ sInputParametersString ].toArray()
    );
    InputParameter::parametersFromJson( inputs, this );

    const QJsonArray correlations (
        acceptedProject[ sCorrelationsString ].toArray()
    );
    Correlation::correlationsFromJson( correlations, this );

    const QJsonArray outputs (
        acceptedProject[ sOutputParametersString ].toArray()
    );
    OutputParameter::parametersFromJson( outputs, this );

    // Create connections between the new OutputParameters and this object's
    // signals and slots
    for ( const OutputParameter *param : OutputParameter::getAll() ) {
        connectToOutputParameter( param );
    }

    updateUnits();

    emitAllResultsChanged();
}


void UncertaintyCalculation::recompileExpressions(
    DiffUtil &diffUtil,
    const bool recompileInvalidExpressions,
    const QUuid inputParamAId,
    const QUuid inputParamBId
) {
    // Recompile invalid expressions, when recompileInvalidExpressions = true,
    // or expressions that reference inputParamAId (when inputParamBId.isNull()
    // ) or both inputParamAId and inputParamBId. So valid parameters that do
    // not reference the InputParameter(s) are left untouched.
    // The passed DiffUtil will be used to take snapshots of the before state of
    // recompiled parameters.
    // Locked parameters are skipped: they are valid and the changed
    // InputParameter(s) don't affect them, else the change would be refused.
    for ( OutputParameter *outputParameter : OutputParameter::getAll() ) {
        if ( outputParameter && !outputParameter->getLocked() && (
            ( recompileInvalidExpressions && !outputParameter->getValid() ) ||
                (
                    outputParameter->isInputParameterReferenced( inputParamAId ) &&
                    inputParamBId.isNull()
                ) ||
                (
                    outputParameter->isInputParameterReferenced( inputParamAId ) &&
                    outputParameter->isInputParameterReferenced( inputParamBId )
                )
            )
        ) {
            diffUtil.takeSnapshot( outputParameter );

            OutputParameter updatedOutputParameter { *outputParameter };
            updatedOutputParameter.compile();

            OutputParameter::update(
                outputParameter->getId(),
                &updatedOutputParameter
            );

            emitAllResultsChanged();
        }
    }
}


void UncertaintyCalculation::registerDiffUtilDataTypeMethods() {
    // Register the methods needed for applying transactions for each Data type
    // with DiffUtil
    DiffUtil::registerApplyDiff(
        DataType::InputParameter,
        &InputParameter::applyDiff
    );
    DiffUtil::registerApplyDiff(
        DataType::OutputParameter,
        &OutputParameter::applyDiff
    );
    DiffUtil::registerApplyDiff(
        DataType::Correlation,
        &Correlation::applyDiff
    );

    DiffUtil::registerCurrentJson(
        DataType::InputParameter,
        &InputParameter::currentJson
    );
    DiffUtil::registerCurrentJson(
        DataType::OutputParameter,
        &OutputParameter::currentJson
        );
    DiffUtil::registerCurrentJson(
        DataType::Correlation,
        &Correlation::currentJson
    );

    DiffUtil::registerGetRowIndex(
        DataType::InputParameter,
        &InputParameter::getRowIndex
    );
    DiffUtil::registerGetRowIndex(
        DataType::OutputParameter,
        &OutputParameter::getRowIndex
    );
    DiffUtil::registerGetRowIndex(
        DataType::Correlation,
        &Correlation::getRowIndex
    );
}


void UncertaintyCalculation::resetDisplay() {
    InputParameter::onDisplayPrecisionChanged();
    OutputParameter::onDisplayPrecisionChanged();
    Correlation::onDisplayPrecisionChanged();
    emitAllResultsChanged();
}


void UncertaintyCalculation::resetProjectFilePath() {
    // No project file: nothing to monitor
    stopWatchingProjectFile();
    mProjectFileBaseline = {};
    mProjectFileModifiedEmitted = false;
    mProjectFileRemovedEmitted = false;
    setProjectFileOutOfSync( false );

    mProjectFilePath.clear();
    emit projectFilePathChanged();
    Settings::setLastProjectFilePath( mProjectFilePath );
}


void UncertaintyCalculation::setProjectFileBaseline(
    const QJsonObject &acceptedProject
) {
    // Called after the project file has been read or written: the file is
    // compared with acceptedProject from now on, and a change or removal is
    // reported again
    mProjectFileBaseline = acceptedProject;
    mProjectFileModifiedEmitted = false;
    mProjectFileRemovedEmitted = false;
    setProjectFileOutOfSync( false );
    stopWatchingProjectFile();
    watchProjectFile();
}


void UncertaintyCalculation::setProjectFileOutOfSync( bool outOfSync ) {
    // When the project file was changed or removed outside of Sigma, the
    // project no longer equals the stored project (also after undo/redo) and
    // Auto Save is paused, so the change isn't overwritten and a removed file
    // isn't recreated without the user's consent. The unsaved changes are
    // updated without Auto Save (via onUndoCleanChanged()). Saving, loading
    // or a new project make the undo state clean again.
    if ( outOfSync ) {
        UndoStack::instance().setUnclean();
    }
    if ( mProjectFileOutOfSync != outOfSync ) {
        mProjectFileOutOfSync = outOfSync;
        emit projectFileOutOfSyncChanged();
    }
}


void UncertaintyCalculation::setProjectFilePath( const QUrl &projectFilePath ) {
    mProjectFilePath = projectFilePath;
    emit projectFilePathChanged();
    Settings::setLastProjectFilePath( mProjectFilePath );
}


void UncertaintyCalculation::stopWatchingProjectFile() {
    mProjectFileCheckTimer.stop();
    if ( !mProjectFileWatcher.files().isEmpty() ) {
        mProjectFileWatcher.removePaths( mProjectFileWatcher.files() );
    }
    if ( !mProjectFileWatcher.directories().isEmpty() ) {
        mProjectFileWatcher.removePaths( mProjectFileWatcher.directories() );
    }
}


void UncertaintyCalculation::updateUnsavedChanges( bool autoSave ) {
    // The unsaved changes state follows the undo system: the project has
    // unsaved changes when the current undo state differs from the clean
    // (saved/loaded/new) state. No-op edits don't create transactions and
    // therefore don't result in unsaved changes. Undoing/redoing back to the
    // saved state results in no unsaved changes. When the project file is
    // changed or removed outside of Sigma, the clean state can no longer be
    // reached (see setProjectFileOutOfSync()): the project then has unsaved
    // changes until it's saved, loaded or new, and Auto Save is paused.
    // Auto Save is postponed while a Monte Carlo simulation runs or is queued:
    // its results aren't complete yet. onMonteCarloFinished() saves the
    // changes.
    if (
        autoSave &&
        !getMonteCarloRunning() &&
        !UndoStack::instance().isClean() &&
        Settings::getAutoSaveProject()
    ) {
        // Check the project file first when a check is pending, so a change
        // that was just made outside of Sigma isn't overwritten
        if ( mProjectFileCheckTimer.isActive() ) {
            mProjectFileCheckTimer.stop();
            checkProjectFile();
        }
        if ( !mProjectFileOutOfSync && saveProject() ) {
            // The changes are Auto Saved (saveProject() marks the undo state
            // as clean and updates the unsaved changes). When saving isn't
            // possible, e.g. for a project without a project file, the
            // changes remain unsaved.
            return;
        }
    }
    const bool unsavedChanges { !UndoStack::instance().isClean() };
    if ( mUnsavedChanges != unsavedChanges ) {
        mUnsavedChanges = unsavedChanges;
        emit unsavedChangesChanged();
    }
}


void UncertaintyCalculation::updateUnits() {
    // Add units of the parameters to the list of units.
    for ( const InputParameter *parameter : InputParameter::getAll() ) {
        addUnit( parameter->getUnit() );
    }
    for ( const OutputParameter *parameter : OutputParameter::getAll() ) {
        addUnit( parameter->getUnit() );
    }
}


void UncertaintyCalculation::watchProjectFile() {
    // Watch the project file and its folder. The folder is needed to notice a
    // file that is recreated after a removal or an atomic replace.
    if ( !mProjectFilePath.isLocalFile() ) {
        return;
    }
    const QString path { mProjectFilePath.toLocalFile() };
    const QString folder { QFileInfo( path ).absolutePath() };
    if (
        QFileInfo::exists( folder ) &&
        !mProjectFileWatcher.directories().contains( folder )
    ) {
        mProjectFileWatcher.addPath( folder );
    }
    if (
        QFileInfo::exists( path ) &&
        !mProjectFileWatcher.files().contains( path )
    ) {
        mProjectFileWatcher.addPath( path );
    }
}


const OutputParameter * UncertaintyCalculation::getSampleExportUser(
    const QString &path
) const {
    if ( path.isEmpty() ) return nullptr;

    for (
        auto it { mSampleExportPaths.cbegin() };
        it != mSampleExportPaths.cend();
        ++it
    ) {
        // Ignore case on all platforms: file names that differ only in case
        // are usually the same file on Windows and macOS
        if ( it.value().compare( path, Qt::CaseInsensitive ) == 0 ) {
            const OutputParameter *parameter {
                OutputParameter::getById( it.key() )
            };
            if ( parameter && parameter->getLocked() ) {
                return parameter;
            }
        }
    }
    return nullptr;
}
