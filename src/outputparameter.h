// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#ifndef OUTPUTPARAMETER_H
#define OUTPUTPARAMETER_H

#include "correlation.h"
#include <third_party/Eigen/Dense>
#include "third_party/exprtk/exprtk.hpp"
#include "jsondiff.h"
#include "modelcontrol.hpp"
#include "montecarlo.h"
#include "uncertaintycomponent.h"
#include "parameter.h"
#include <QJsonArray>
#include <QJsonObject>
#include <QJsonValue>
#include <QLatin1StringView>
#include <QList>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QUrl>
#include <QVariant>
#include <QtQmlIntegration/qqmlintegration.h>
#include <string>

typedef exprtk::expression<double> expression_t;
typedef exprtk::parser<double> parser_t;

// Class that stores the data of an output parameter and defines the static
// ModelControl object that stores the output parameters. Combined uncertainty
// and uncertainty budget results (GUM JCGM:100) are calculated using the
// compile() method. The class contains a MonteCarlo object to perform the
// Monte Carlo simulation (GUM JCGM:101), started via startMonteCarlo().
//
// MonteCarlo::run() uses this object from other threads while the simulation
// runs (see getRunning()). Don't change it while it's locked (see getLocked()),
// and don't call functions that read the simulation results while it runs: the
// histogram getters, histogramToCSVString() and toJson(). They are not
// thread-safe and don't check this, the caller must do that. The status, valid
// flag and convergence factor of the simulation can always be read. While the
// simulation runs, getMonteCarloResults() omits the results and getMonteCarlo()
// is empty, so the object can be copied (without results). While it's queued,
// the results of the last simulation are available.
class OutputParameter: public Parameter {
    Q_OBJECT
    QML_ELEMENT

    typedef typename parser_t::dependent_entity_collector::symbol_t symbol_t;

public:
    OutputParameter( QObject *parent = nullptr );
    OutputParameter( const OutputParameter &op );
    ~OutputParameter() override;

    OutputParameter& operator= ( const OutputParameter &op );
    bool operator== ( const OutputParameter &op ) const;
    bool operator!= ( const OutputParameter &op ) const;

    DataType dataType() const override;
    Eigen::MatrixXd getLatentCorrelation() const;
    MonteCarlo getMonteCarlo() const;
    OutputParameter *appendToModel();
    // The uncertainty components in JSON format: one object for each input
    // parameter in the formula, with its sensitivity, component and
    // contributions (see resultsToJson())
    QJsonArray componentsToJson() const;
    // The GUM results in JSON format: the validity and error message of the
    // formula, and for a valid formula the results and componentsToJson().
    // Values that aren't finite (e.g. for an undefined sensitivity or infinite
    // effective DOF) are null.
    QJsonObject resultsToJson() const;
    QJsonObject toJson() const override;
    QList<UncertaintyComponent> getComponents() const;
    QList<double> getHistogramValues() const;
    QString componentsToCSVString() const;
    QString getComponentContributionAsString( int row ) const;
    QString getContributionAsString( int row, int column ) const;
    QString getCorrelationContributionAsString( int row ) const;
    QString getMonteCarloSampleExportMessage() const;
    QString getMonteCarloStatus( bool csvMode = false ) const;
    QString getTotalContributionAsString( int row ) const;
    QString histogramToCSVString() const;
    QString resultsToCSVString() const;
    QString toCSVString() const;
    QStringList getMonteCarloResults( bool csvMode = false ) const;
    QStringList getResults( bool csvMode = false ) const;
    QVariant get( int column, bool csvMode = false ) const override;
    QVariant getResult( int column, bool csvMode = false ) const;
    QVariant headerData( int column ) const override;
    UncertaintyComponent *getComponent( int row ) const;
    // The simulation runs or is queued. Only use it in the GUI thread.
    bool getLocked() const override;
    bool getQueued() const override;
    // True from startMonteCarlo() until monteCarloFinished() is emitted. Only
    // use it in the GUI thread.
    bool getRunning() const;
    bool getMonteCarloSampleExportError() const;
    bool getMonteCarloSamplesExported() const;
    bool getMonteCarloValid() const;
    bool isInputParameterReferenced( const QUuid &id ) const;
    double getCombinedStdUncertainty() const;
    double getComponentContribution( int row ) const;
    double getContribution( int row, int column ) const;
    double getCorrelationContribution( int row ) const;
    double getCoverageFactor() const;
    double getExpandedUncertainty() const;
    double getHistogramXMax() const;
    double getHistogramXMin() const;
    double getHistogramYMax() const;
    double getMonteCarloConvergenceFactor() const;
    double getTotalContribution( int row ) const;
    int columnCount() const override;
    double getEffectiveDOF() const;
    int getHistogramHigherIndex() const;
    int getHistogramLowerIndex() const;
    int getNumberOfComponents() const;
    std::wstring getFormulaStdWString() const;
    void addComponent( const UncertaintyComponent &component );
    void clearComponents();
    void resetResults( bool resetMonteCarlo = true );
    void resetSymbolValues();
    void set( int column, const QVariant &value ) override;
    void setComponents( const QList<UncertaintyComponent> &components );
    void setError( const QString &error = "" );
    void setLatentCorrelation( const Eigen::MatrixXd &rho );
    void setLocked( bool locked ) override;
    void setMonteCarlo( const MonteCarlo &monteCarlo );
    // The simulation is queued until other simulations have finished: the
    // object is locked and the status shows it. The results of the last
    // simulation are kept. Reset by startMonteCarlo(). Only use it in the GUI
    // thread.
    void setQueued( bool queued );
    // Starts the Monte Carlo simulation in a separate thread. When
    // sampleExportUrl is not empty, the samples are exported to that CSV file.
    // Does nothing when the simulation already runs.
    void startMonteCarlo( const QUrl &sampleExportUrl = {} );
    void stopMonteCarlo();
    void updateFromJson( const QJsonObject &json ) override;
    // logErrors = false: a corrected level of confidence is not logged
    void updateFromJson( const QJsonObject &json, bool logErrors );

    Q_INVOKABLE QString getConfidenceAsString() const;
    Q_INVOKABLE QString getError( bool csvMode = false ) const;
    Q_INVOKABLE QString getFormula( bool csvMode = false ) const;
    Q_INVOKABLE QString getNominalValueAsString( bool csvMode = false ) const;
    Q_INVOKABLE double getConfidence() const;
    Q_INVOKABLE void compile( bool resetMonteCarlo = true );
    Q_INVOKABLE void setConfidence( double confidence, bool logErrors = true );
    Q_INVOKABLE void setFormula( const QString &formula );
    Q_INVOKABLE void setToSelected();

    Q_PROPERTY(
        double maxConfidence
        READ getMaxConfidence
        CONSTANT
    )
    Q_PROPERTY(
        double minConfidence
        READ getMinConfidence
        CONSTANT
    )

    static ModelControl<OutputParameter *> *getOutputModel();
    static OutputParameter fromJson(
        const QJsonObject &json,
        bool appendToModel = true,
        QObject *parent = nullptr,
        bool logErrors = true
    );
    // Returns the JSON of the output parameters of jsonArray that the loader
    // accepts (in the same way as insertIntoModel(), after the corrections of
    // the setters), without changing the model. The 'Id' is left out when an
    // element has none, or the same one as an earlier element (a random one is
    // created when loading).
    static QJsonArray acceptedFromJson(
        const QJsonArray &jsonArray,
        bool logErrors
    );
    static OutputParameter *getByName( const QString &name );
    static OutputParameter *getById( const QUuid &id );
    static OutputParameter *getSelected();
    // withResults = true: each output parameter also contains its
    // resultsToJson() (not loaded by parametersFromJson())
    static QJsonArray parametersToJson( bool withResults = false );
    static QJsonObject currentJson( const QUuid &id );
    static const QList<OutputParameter *> &getAll();
    static QString parametersToCSVString();
    static QUuid getSelectedId();
    static bool remove( const QUuid &id );
    static bool selectRowByName( const QString &name );
    static bool update( const QUuid &id, OutputParameter *parameter );
    static bool validName(
        const QString &name,
        bool checkCurrentSelection = false
    );
    static int getRowIndex( const QUuid &id );
    static int getSelectedRow();
    static void applyDiff( const JsonDiff &diff );
    static void clearModel();
    static void parametersFromJson(
        const QJsonArray &jsonArray,
        QObject *parent = nullptr
    );
    static void onDisplayPrecisionChanged();
    static void recompileAllExpressions( bool resetMonteCarlo = false );
    static void setCollectVariables( bool collect );
    // Notify the model that the locked state of its objects can have changed
    static void notifyLockedChanged();

    static constexpr QLatin1StringView defaultName { "Y" };
    inline static const QList<int> columnWidths { 120, 180, 55, 140 };
    inline static const QList<int> resultColumnWidths {
        100,
        55,
        120,
        212,
        198,
        120,
        155,
        140
    };
    inline static const QStringList headerLabels {
        "Output name",
        "Measurement function",
        "Unit",
        "Level of confidence"
    };
    inline static const QStringList resultLabels {
        "Output name",
        "Unit",
        "Output estimate",
        "Combined standard uncertainty",
        "Effective degrees of freedom",
        "Coverage factor",
        "Expanded uncertainty",
        "Level of confidence"
    };
    inline static parser_t parser {};

signals:
    void lockedChanged();
    void monteCarloConvergenceFactorChanged();
    void monteCarloFinished();
    void monteCarloStarted();
    void monteCarloStatusChanged();

private slots:
    void onMonteCarloFinished();

private:
    OutputParameter *insertIntoModel( int row );
    QString getCombinedStdUncertaintyAsString( bool csvMode = false ) const;
    QString getCoverageFactorAsString( bool csvMode = false ) const;
    QString getEffectiveDOFAsString( bool csvMode = false ) const;
    QString getExpandedUncertaintyAsString( bool csvMode = false ) const;
    QString getVariables() const;
    void createConnections();

    // A JSON number, or null when the value isn't finite (JSON has no NaN or
    // infinity)
    static QJsonValue numberToJson( double value );
    // The correction of setConfidence(). wasCorrected is set to true when the
    // value is corrected.
    static double correctedConfidence( double confidence, bool &wasCorrected );
    static double getMaxConfidence();
    static double getMinConfidence();
    // A name is valid when it isn't empty and not present yet (compared
    // case-insensitively by the caller)
    static bool nameIsValid( const QString &name, bool nameIsPresent );

    Eigen::MatrixXd mLatentCorrelation;
    MonteCarlo mMonteCarlo;
    QList<UncertaintyComponent> mComponents;
    QString mError;
    QString mFormula;
    // Only used in the GUI thread and not copied. mLocked is set when the
    // simulation thread is already running and reset before it has finished,
    // this flag also locks the object in between.
    bool mMonteCarloRunning;
    // Only used in the GUI thread and not copied
    bool mQueued;
    double mConfidence;

    static ModelControl<OutputParameter *> mOutputModel;

    static constexpr QLatin1StringView sEmptyExpressionString {
        "Measurement function is empty"
    };
    static constexpr QLatin1StringView sInvalidNominalString {
        "Nominal output value is invalid: "
    };
    static constexpr QLatin1StringView sNoInputParametersString {
        "No input parameters detected"
    };
    static constexpr QLatin1StringView sRegExErrorReplace { "!" };
    static constexpr QLatin1StringView sValidExpressionString {
        "Input parameters detected: "
    };
    static constexpr QLatin1StringView sCombinedUncertaintyHeaderString {
        "Combined uncertainty:"
    };
    static constexpr QLatin1StringView sConfidenceString { "confidence" };
    static constexpr QLatin1StringView sDuplicateIdString {
        "Output parameter '%1' has the same id as another one and got a new id"
    };
    static constexpr QLatin1StringView sFormulaString { "formula" };
    static constexpr QLatin1StringView sInsertErrorString {
        "Invalid output parameter '%1' could not be inserted into the model"
    };
    static constexpr QLatin1StringView sInvalidConfidenceString {
        "Invalid level of confidence value of '%1' set to '%2'"
    };
    static constexpr QLatin1StringView sMonteCarloHeaderString {
        "Monte Carlo simulation:"
    };
    static constexpr QLatin1StringView sMonteCarloString { "monteCarlo" };
    static constexpr QLatin1StringView sQueuedString {
        "Waiting for another simulation to finish"
    };
    static constexpr QLatin1StringView sOutputParametersHeaderString {
        "Output parameters:"
    };
    static constexpr QLatin1StringView sUncertaintyComponentsHeaderString {
        "Uncertainty components "
    };
    static constexpr QLatin1StringView sUpdateErrorString {
        "Invalid output parameter '%1' could not be updated in the model"
    };
    // Keys of resultsToJson() and componentsToJson()
    static constexpr QLatin1StringView sComponentString { "component" };
    static constexpr QLatin1StringView sComponentsString { "components" };
    static constexpr QLatin1StringView sCorrelationContributionString {
        "correlationContribution"
    };
    static constexpr QLatin1StringView sCoverageFactorString {
        "coverageFactor"
    };
    static constexpr QLatin1StringView sEffectiveDOFString { "effectiveDOF" };
    static constexpr QLatin1StringView sErrorString { "error" };
    static constexpr QLatin1StringView sEstimateString { "estimate" };
    static constexpr QLatin1StringView sExpandedUncertaintyString {
        "expandedUncertainty"
    };
    static constexpr QLatin1StringView sIdInputParameterString {
        "IdInputParameter"
    };
    static constexpr QLatin1StringView sResultsString { "results" };
    static constexpr QLatin1StringView sSensitivityString { "sensitivity" };
    static constexpr QLatin1StringView sStandardUncertaintyString {
        "standardUncertainty"
    };
    static constexpr QLatin1StringView sTotalContributionString {
        "totalContribution"
    };
    static constexpr QLatin1StringView sVarianceContributionString {
        "varianceContribution"
    };
    static constexpr double sDefaultConfidence { 0.95 };
    static constexpr double sMaxConfidence { 0.999 };
    static constexpr double sMinConfidence { 0. };
    static constexpr int sErrorCodeLength { 9 };
    static constexpr double sMinEffectiveDOF { 1. };
};

#endif // OUTPUTPARAMETER_H
