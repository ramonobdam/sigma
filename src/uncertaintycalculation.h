// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#ifndef UNCERTAINTYCALCULATION_H
#define UNCERTAINTYCALCULATION_H

#include "applicationsettings.h"
#include "budgetmodel.h"
#include "correlation.h"
#include "diffutil.h"
#include "inputparameter.h"
#include "outputparameter.h"
#include "resultsmodel.h"
#include "undohistorymodel.h"
#include <QAbstractTableModel>
#include <QByteArray>
#include <QFileSystemWatcher>
#include <QHash>
#include <QItemSelectionModel>
#include <QJsonObject>
#include <QLatin1StringView>
#include <QList>
#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QStringListModel>
#include <QTimer>
#include <QUrl>
#include <QUuid>

// The UncertaintyCalculation class orchestrates the different parts of the
// uncertainty calculation, wraps data manipulation actions in transactions for
// the undo/redo system, and interfaces with the QML UI layer
class UncertaintyCalculation : public QObject {
    Q_OBJECT

public:
    explicit UncertaintyCalculation(
        QObject *parent = nullptr,
        ApplicationSettings *appSettings = new ApplicationSettings()
    );

    // withResults = true: each output parameter also contains its GUM results
    // (see OutputParameter::resultsToJson()), which aren't loaded: they're
    // calculated when a project is loaded
    QJsonObject projectToJson( bool withResults = false ) const;
    // The models and selection models that QML uses. Their ownership has to
    // remain with C++ (QQmlEngine::CppOwnership).
    QList<QObject *> getQmlModels();
    QString getMonteCarloStatus() const;
    QString getSampleExportMessage() const;
    QString getProjectFileName() const;
    QStringList getOutputParameterNames() const;
    QStringList getUnits() const;
    bool getHistogramValid() const;
    // The sample file of the last simulation of the selected output parameter
    // couldn't be opened, written or committed
    bool getSampleExportError() const;
    bool getSamplesExported() const;
    bool selectOutputParameterByName( const QString &name );
    void projectFromJson( const QJsonObject &json );
    // When parsing fails, 'error' is the reason, to be added to a message
    static bool parseProjectJson(
        const QByteArray &data,
        QJsonObject &project,
        QString &error
    );
    // The first step of loading a project: returns the project data (input
    // parameters, correlations and output parameters) that is accepted and
    // loaded, after the corrections of the setters. Loading inserts exactly
    // this data, and the project file monitor compares it with the data that
    // was last read or written. Fields that aren't loaded (e.g. the Sigma
    // version or unknown fields) are left out. With logErrors, rejected
    // elements and corrected values are logged.
    static QJsonObject acceptedProjectJson(
        const QJsonObject &json,
        bool logErrors
    );

    Q_INVOKABLE QList<int> getBudgetColumnWidths() const;
    Q_INVOKABLE QList<int> getCorrelationColumnWidths() const;
    Q_INVOKABLE QList<int> getInputColumnWidths() const;
    Q_INVOKABLE QList<int> getOutputColumnWidths() const;
    Q_INVOKABLE QList<int> getResultsColumnWidths() const;
    Q_INVOKABLE QString getMonteCarloHeader( int column ) const;
    Q_INVOKABLE QString getNewInputParameterName() const;
    Q_INVOKABLE QString getNewOutputParameterName() const;
    Q_INVOKABLE QString getSelectedCorrelationReferences() const;
    Q_INVOKABLE QString getSelectedInputParameterReferences() const;
    Q_INVOKABLE QString urlToFileName( const QUrl &url ) const;
    Q_INVOKABLE bool inputParameterIsConstant( const QString &name ) const;
    // loadProject(), newProject(), saveCSV() and saveProject() do nothing and
    // return false while a Monte Carlo simulation runs or is queued (of any
    // output parameter)
    Q_INVOKABLE bool loadProject( const QUrl &url );
    Q_INVOKABLE bool newProject();
    Q_INVOKABLE bool saveCSV( const QUrl &url );
    Q_INVOKABLE bool saveProject();
    Q_INVOKABLE bool saveProject( const QUrl &url );
    Q_INVOKABLE bool validInputName(
        const QString &name,
        const bool &checkCurrentSelection = false
    ) const;
    Q_INVOKABLE bool validOutputName(
        const QString &name,
        const bool &checkCurrentSelection = false
    ) const;
    Q_INVOKABLE BudgetModel *budgetItemModel();
    Q_INVOKABLE QItemSelectionModel *correlationSelectionModel();
    Q_INVOKABLE QItemSelectionModel *inputSelectionModel();
    Q_INVOKABLE QItemSelectionModel *outputSelectionModel();
    Q_INVOKABLE QAbstractTableModel *correlationItemModel();
    Q_INVOKABLE QAbstractTableModel *inputItemModel();
    Q_INVOKABLE QAbstractTableModel *outputItemModel();
    Q_INVOKABLE QStringListModel *distributionsModel();
    Q_INVOKABLE QStringListModel *unitsModel();
    Q_INVOKABLE ResultsModel *resultsItemModel();
    Q_INVOKABLE UndoHistoryModel *undoHistoryModel();
    // Objects that are used by or affect a Monte Carlo simulation that runs or
    // is queued are locked (see getLocked()). Updating or removing them is
    // refused and logged, as well as adding a correlation that would be locked.
    Q_INVOKABLE void addCorrelation( const Correlation *correlation );
    Q_INVOKABLE void addInputParameter( const InputParameter *parameter );
    Q_INVOKABLE void addOutputParameter( const OutputParameter *parameter );
    // Adds a unit to the list of units (if it isn't in it yet). Adding and
    // updating a parameter adds its unit.
    void addUnit( const QString &name );
    // Compares the project file with the project data that was last read or
    // written, and emits projectFileModified() or projectFileRemoved() (once,
    // until the file is read or written again). Called after the file system
    // reports a change of the project file or its folder, and can be called
    // directly (e.g. when the main window becomes active).
    Q_INVOKABLE void checkProjectFile();
    // Adds a copy of the selected parameter with a new default name, which
    // becomes the selected parameter. A locked parameter can be duplicated
    // too. The correlations of an input parameter and the Monte Carlo results
    // of an output parameter aren't copied.
    Q_INVOKABLE void duplicateInputParameter();
    Q_INVOKABLE void duplicateOutputParameter();
    Q_INVOKABLE void removeCorrelation();
    Q_INVOKABLE void removeInputParameter();
    Q_INVOKABLE void removeOutputParameter();
    // restoreState(), undo(), redo() and userClearProject() do nothing while a
    // Monte Carlo simulation runs or is queued
    Q_INVOKABLE void restoreState( int index );
    // Runs the Monte Carlo simulation for the selected output parameter. When
    // sampleExportUrl is not empty, the samples are exported to that CSV file
    // (only when the simulation converges). When the maximum number of
    // simultaneous simulations already runs, the simulation is queued until
    // it's its turn. Returns true when the simulation was started or queued.
    // It's refused when the output parameter is invalid (logged) or already
    // runs or is queued, or when another simulation exports to the same file
    // (logged and reported via sampleExportFinished()); monteCarloFinished()
    // isn't emitted then.
    Q_INVOKABLE bool runMonteCarlo( const QUrl &sampleExportUrl = {} );
    // Starts the simulations of all valid output parameters that aren't running
    // or queued, without sample export, in the order of the output parameters
    // (see runMonteCarlo()). The selection doesn't change.
    Q_INVOKABLE void startAllMonteCarlo();
    // Stops the running simulations and removes the queued ones
    Q_INVOKABLE void stopAllMonteCarlo();
    // Stops the simulation of the selected output parameter. When it's queued,
    // it will not be started: the last results are kept and
    // monteCarloFinished() isn't emitted.
    Q_INVOKABLE void stopMonteCarlo();
    Q_INVOKABLE bool updateCorrelation( const Correlation *correlation );
    Q_INVOKABLE bool updateInputParameter( const InputParameter *parameter );
    Q_INVOKABLE bool updateOutputParameter( const OutputParameter *parameter );
    Q_INVOKABLE void userClearProject();
    Q_INVOKABLE void undo();
    Q_INVOKABLE void redo();

    Q_PROPERTY(
        QList<double> histogramValues
        READ getHistogramValues
        NOTIFY histogramValuesChanged
    )
    Q_PROPERTY(
        QString inputName
        READ getInputName
        NOTIFY inputParameterChanged
    )
    Q_PROPERTY(
        QString outputName
        READ getOutputName
        NOTIFY resultsChanged
    )
    Q_PROPERTY(
        QString outputUnit
        READ getOutputUnit
        NOTIFY resultsChanged
    )
    Q_PROPERTY(
        QString projectFileName
        READ getProjectFileName
        NOTIFY projectFilePathChanged
    )
    Q_PROPERTY(
        QStringList monteCarloResultsList
        READ getMonteCarloResults
        NOTIFY monteCarloResultsListChanged
    )
    Q_PROPERTY(
        QUrl projectFilePath
        READ getProjectFilePath
        NOTIFY projectFilePathChanged
    )
    Q_PROPERTY(
        bool canRedo
        READ canRedo
        NOTIFY canRedoChanged
    )
    // The simulation of at least one valid output parameter isn't running or
    // queued
    Q_PROPERTY(
        bool canStartAllMonteCarlo
        READ canStartAllMonteCarlo
        NOTIFY canStartAllMonteCarloChanged
    )
    Q_PROPERTY(
        bool canUndo
        READ canUndo
        NOTIFY canUndoChanged
    )
    // The selected correlation is locked
    Q_PROPERTY(
        bool correlationLocked
        READ getCorrelationLocked
        NOTIFY correlationLockedChanged
    )
    Q_PROPERTY(
        bool histogramValid
        READ getHistogramValid
        NOTIFY histogramValuesChanged
    )
    // The selected input parameter is locked
    Q_PROPERTY(
        bool inputLocked
        READ getInputLocked
        NOTIFY inputLockedChanged
    )
    // The simulation of any output parameter runs or is queued
    Q_PROPERTY(
        bool monteCarloRunning
        READ getMonteCarloRunning
        NOTIFY monteCarloRunningChanged
    )
    // The simulation of the selected output parameter runs or is queued
    Q_PROPERTY(
        bool outputLocked
        READ getOutputLocked
        NOTIFY outputLockedChanged
    )
    // The simulation of the selected output parameter is queued
    Q_PROPERTY(
        bool outputQueued
        READ getOutputQueued
        NOTIFY outputQueuedChanged
    )
    Q_PROPERTY(
        bool outputValid
        READ getOutputValid
        NOTIFY resultsChanged
    )
    // True after a change or removal of the project file has been detected,
    // until the project is saved, loaded or new (Auto Save is paused)
    Q_PROPERTY(
        bool projectFileOutOfSync
        READ getProjectFileOutOfSync
        NOTIFY projectFileOutOfSyncChanged
    )
    Q_PROPERTY(
        bool unsavedChanges
        READ getUnsavedChanges
        NOTIFY unsavedChangesChanged
    )
    Q_PROPERTY(
        double histogramXMax
        READ getHistogramXMax
        NOTIFY histogramValuesChanged
    )
    Q_PROPERTY(
        double histogramXMin
        READ getHistogramXMin
        NOTIFY histogramValuesChanged
    )
    Q_PROPERTY(
        double histogramYMax
        READ getHistogramYMax
        NOTIFY histogramValuesChanged
    )
    Q_PROPERTY(
        double monteCarloConvergenceFactor
        READ getMonteCarloConvergenceFactor
        NOTIFY monteCarloConvergenceFactorChanged
    )
    Q_PROPERTY(
        int histogramHigherIndex
        READ getHistogramHigherIndex
        NOTIFY histogramValuesChanged
    )
    Q_PROPERTY(
        int histogramLowerIndex
        READ getHistogramLowerIndex
        NOTIFY histogramValuesChanged
    )
    Q_PROPERTY(
        int undoCursor
        READ getUndoCursor
        NOTIFY undoCursorChanged
    )

public slots:
    void onLockedChanged();
    void onMonteCarloFinished();
    void onTransactionApplied();
    void onUndoCleanChanged();
    void onUndoCursorChanged();

signals:
    void canUndoChanged();
    void canRedoChanged();
    void canStartAllMonteCarloChanged();
    void correlationLockedChanged();
    void inputLockedChanged();
    void inputParameterChanged();
    void monteCarloConvergenceFactorChanged();
    void monteCarloFinished();
    void monteCarloResultsChanged();
    void monteCarloResultsListChanged();
    void monteCarloRunningChanged();
    void histogramValuesChanged();
    // Emitted after a Monte Carlo run with sample export has finished, or when
    // it's refused because the file is in use
    void sampleExportFinished( bool exported, const QString &message );
    void outputLockedChanged();
    void outputQueuedChanged();
    void projectFilePathChanged();
    // The project data in the project file differs from the data that was
    // last read or written (also when the file can no longer be loaded)
    void projectFileModified();
    void projectFileOutOfSyncChanged();
    void projectFileRemoved();
    // Emitted after a project has been loaded successfully
    void projectLoaded();
    void resultsChanged();
    void undoCursorChanged();
    void unsavedChangesChanged();

private:
    QList<double> getHistogramValues() const;
    QString getInputName() const;
    QString getOutputName() const;
    QString getOutputUnit() const;
    QString outputParameterReferencesToString(
        const QStringList &references
    ) const;
    QString projectToCSVString() const;
    QStringList getDistributionStrings() const;
    QStringList getInputParameterReferences( const QUuid &parameterId ) const;
    QStringList getMonteCarloResults() const;
    QUrl getProjectFilePath() const;
    bool canRedo() const;
    bool canStartAllMonteCarlo() const;
    bool canUndo() const;
    bool getCorrelationLocked() const;
    bool getInputLocked() const;
    bool getMonteCarloRunning() const;
    bool getOutputLocked() const;
    bool getOutputQueued() const;
    bool getOutputValid() const;
    bool getProjectFileOutOfSync() const;
    bool getUnsavedChanges() const;
    double getHistogramXMax() const;
    double getHistogramXMin() const;
    double getHistogramYMax() const;
    double getMonteCarloConvergenceFactor() const;
    int getHistogramHigherIndex() const;
    int getHistogramLowerIndex() const;
    int getUndoCursor() const;
    void clearProject();
    void connectToOutputParameter( const OutputParameter *parameter);
    void createConnections();
    void emitAllResultsChanged();
    void insertProject( const QJsonObject &acceptedProject );
    void recompileExpressions(
        DiffUtil &diffUtil,
        const bool recompileInvalidExpressions,
        const QUuid inputParamAId = QUuid(),
        const QUuid inputParamBId = QUuid()
    );
    void registerDiffUtilDataTypeMethods();
    void resetDisplay();
    void resetProjectFilePath();
    void setProjectFileBaseline( const QJsonObject &acceptedProject );
    void setProjectFileOutOfSync( bool outOfSync );
    void setProjectFilePath( const QUrl &projectFilePath );
    // Removes a queued simulation from the queue
    void removeFromMonteCarloQueue( OutputParameter *parameter );
    void startMonteCarlo(
        OutputParameter *parameter,
        const QUrl &sampleExportUrl
    );
    // Starts the simulation of a valid output parameter that isn't locked, or
    // adds it to the queue when the maximum number of simulations runs
    void startOrQueueMonteCarlo(
        OutputParameter *parameter,
        const QUrl &sampleExportUrl = {}
    );
    // Starts the queued simulations, as many as the maximum number of
    // simultaneous simulations allows
    void startQueuedMonteCarlo();
    void stopWatchingProjectFile();
    // Auto Save is postponed while a Monte Carlo simulation runs or is queued
    void updateUnsavedChanges( bool autoSave = false );
    void updateUnits();
    void watchProjectFile();

    // The simulation that exports its samples to the file 'path' (see
    // StringUtils::urlToAbsolutePath()), nullptr when the file isn't in use
    const OutputParameter *getSampleExportUser( const QString &path ) const;

    // A simulation that is queued until the running simulations have finished
    struct QueuedMonteCarlo {
        QUuid outputId;
        QUrl sampleExportUrl;
    };

    static constexpr QLatin1StringView sCorrelationsString {
        "correlations"
    };
    static constexpr QLatin1StringView sCSVFailedString {
        "CSV file '%1' could not be saved"
    };
    static constexpr QLatin1StringView sElementNotAnObjectString {
        "field '%1' contains an element that is not an object"
    };
    static constexpr QLatin1StringView sFieldNotAnArrayString {
        "field '%1' is not an array"
    };
    static constexpr QLatin1StringView sInputParametersString {
        "inputParameters"
    };
    static constexpr QLatin1StringView sInvalidJsonString {
        "invalid JSON at offset %1: %2"
    };
    static constexpr QLatin1StringView sInvalidMonteCarloString {
        "Monte Carlo simulation of invalid output parameter '%1' could not be "
        "started: %2"
    };
    static constexpr QLatin1StringView sAddAffectingCorrelationString {
        "Correlation affecting a running or waiting simulation could not be "
        "inserted into the model"
    };
    static constexpr QLatin1StringView sUpdateAffectingCorrelationString {
        "Correlation affecting a running or waiting simulation could not be "
        "updated in the model"
    };
    static constexpr QLatin1StringView sRemoveLockedCorrelationString {
        "Locked correlation could not be removed from the model"
    };
    static constexpr QLatin1StringView sRemoveLockedInputString {
        "Locked input parameter '%1' could not be removed from the model"
    };
    static constexpr QLatin1StringView sRemoveLockedOutputString {
        "Locked output parameter '%1' could not be removed from the model"
    };
    static constexpr QLatin1StringView sUpdateLockedCorrelationString {
        "Locked correlation could not be updated in the model"
    };
    static constexpr QLatin1StringView sUpdateLockedInputString {
        "Locked input parameter '%1' could not be updated in the model"
    };
    static constexpr QLatin1StringView sUpdateLockedOutputString {
        "Locked output parameter '%1' could not be updated in the model"
    };
    static constexpr QLatin1StringView sLoadFailedString {
        "Project file '%1' could not be loaded"
    };
    static constexpr QLatin1StringView sNoProjectFieldsString {
        "the JSON object doesn't contain any of the project fields"
    };
    static constexpr QLatin1StringView sNotAnObjectString {
        "the JSON data is not an object"
    };
    static constexpr QLatin1StringView sOutputParametersString {
        "outputParameters"
    };
    static constexpr QLatin1StringView sSampleFileInUseString {
        "Samples could not be exported: file '%1' is used by the simulation "
        "of output parameter '%2'"
    };
    static constexpr QLatin1StringView sSaveFailedString {
        "Project file '%1' could not be saved"
    };
    static constexpr QLatin1StringView sVersionString { "Sigma version" };
    static constexpr int sMaxNameAttempts { 100 };
    // Delay before the project file is checked after a file system
    // notification, so a file that is written in several steps is read once
    static constexpr int sProjectFileCheckDelay { 200 };   // [ms]
    inline static const QStringList sDefaultUnits {
        "A",
        "°F",
        "cd",
        "h",
        "Hz",
        "J",
        "K",
        "L",
        "N",
        "Nm",
        "Pa",
        "V",
        "W",
        "deg",
        "g",
        "gram",
        "km/h",
        "kN",
        "kg",
        "kW",
        "m",
        "m/s",
        "m/s²",
        "m²",
        "m³",
        "mm",
        "Ω",
        "rad",
        "s",
        "°C",
        "%"
    };

    ApplicationSettings *mAppSettings;
    BudgetModel mBudgetModel;
    // The snapshot of each running Monte Carlo simulation, by the id of its
    // output parameter. Added by startMonteCarlo() and removed by
    // onMonteCarloFinished().
    QHash<QUuid, DiffUtil> mMonteCarloDiffUtils;
    // The queued simulations, in the order in which they will be started. Their
    // output parameters are locked, so they can't be changed or removed.
    QList<QueuedMonteCarlo> mMonteCarloQueue;
    // The sample export file (if any) of each running and queued simulation, by
    // the id of its output parameter
    QHash<QUuid, QString> mSampleExportPaths;
    // The output parameters that were locked and queued at the last
    // notification, used by onLockedChanged() to only signal actual changes
    QSet<QUuid> mLockedOutputIds;
    QSet<QUuid> mQueuedOutputIds;
    QStringList mUnits;
    QStringListModel mDistributionModel;
    QStringListModel mUnitsModel;
    QUrl mProjectFilePath;
    ResultsModel mResultsModel;
    UndoHistoryModel mUndoHistoryModel;
    bool mUnsavedChanges;

    // Project file monitor: the accepted project data that was last read or
    // written (see acceptedProjectJson()), and whether the change or removal
    // of the file has been reported since then
    QFileSystemWatcher mProjectFileWatcher;
    QTimer mProjectFileCheckTimer;
    QJsonObject mProjectFileBaseline;
    bool mProjectFileModifiedEmitted;
    bool mProjectFileRemovedEmitted;
    // Set when a change or removal of the project file has been detected:
    // Auto Save is paused until the project is saved, loaded or new
    bool mProjectFileOutOfSync;
};

#endif // UNCERTAINTYCALCULATION_H
