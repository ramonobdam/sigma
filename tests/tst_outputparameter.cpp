// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "correlation.h"
#include "distribution.h"
#include "inputparameter.h"
#include "outputparameter.h"
#include "settings.h"
#include <QAbstractItemModel>
#include <QJsonArray>
#include <QJsonObject>
#include <QJsonValue>
#include <QList>
#include <QModelIndex>
#include <QRegularExpression>
#include <QScopeGuard>
#include <QSignalSpy>
#include <QStringList>
#include <QTest>
#include <QUuid>
#include <QtNumeric>
#include <cmath>
#include <limits>
#include <memory>

// Unit tests for OutputParameter::compile(): the core of the analytic
// uncertainty budget calculation (GUM JCGM 100:2008) — combined standard
// uncertainty, sensitivity coefficients, effective degrees of freedom
// (Welch-Satterthwaite), coverage factor and expanded uncertainty.
//
// The GUM H.1 "End-gauge calibration" case is used as a golden reference: the
// expected numbers were taken from demo_projects/CSV/
// GUM_JCGM_100_H1_End-gauge_calibration.csv, produced by the Sigma CLI for
// that same demo project.
class tst_outputparameter : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();
    void cleanup();

    void compile_emptyFormula_isInvalid();
    void compile_syntaxError_isInvalid();
    void compile_invalidNominalValue_isInvalid();
    void compile_constantFormula_isValidWithoutComponents();

    void compile_simpleSum_combinedUncertaintyIsRootSumOfSquares();
    void compile_correlatedInputs_increaseCombinedUncertainty();
    void compile_negativeCorrelation_decreasesCombinedUncertainty();
    void compile_constantDistribution_doesNotContributeToUncertainty();
    void compile_undefinedSensitivity_resultsHaveNoValue();
    void compile_undefinedSensitivityOfConstant_isIgnored_data();
    void compile_undefinedSensitivityOfConstant_isIgnored();
    void componentsToJson_noInputParameters_isEmpty();
    void resultsToJson_validFormula_containsTheResults();
    void resultsToJson_invalidFormula_hasOnlyTheError_data();
    void resultsToJson_invalidFormula_hasOnlyTheError();
    void resultsToJson_infiniteDOF_isNull();
    void resultsToJson_zeroUncertainty_contributionsAreNull();
    void resultsToJson_undefinedSensitivity_isNull();
    void parametersToJson_withResults_addsTheResults();
    void acceptedFromJson_duplicateId_isLeftOut();
    void effectiveDOF_negativeCorrelation_truncation_data();
    void effectiveDOF_negativeCorrelation_truncation();
    void effectiveDOF_negativeDenominator_isLimitedToOne_data();
    void effectiveDOF_negativeDenominator_isLimitedToOne();

    void latentCorrelation_normalPair_isPearsonDespiteOtherInputs();
    void latentCorrelation_nonNormalPair_isConvertedFromSpearman();
    void latentCorrelation_studentsT_isNormalOnlyForInfiniteDOF();

    void compile_endGaugeCalibration_matchesGumReferenceValues();

    void equality_dependsOnlyOnFormulaAndConfidence();
    void setConfidence_isClampedToValidRange();
    void setConfidence_nanIsCorrected();
    void setLocked_emitsLockedChanged();
    void getLocked_followsTheRunningOutputs();
    void copy_isNotLocked();
    void startMonteCarlo_isLockedUntilFinished();
    void startMonteCarlo_ignoresAnOldStopRequest();
    void copy_ofRunningSimulation_hasNoResults();
    void setQueued_locksAndKeepsTheResults();
    void destructor_stopsRunningSimulation_data();
    void destructor_stopsRunningSimulation();

private:
    static InputParameter *addInput(
        const QString &name,
        double nominal,
        double std,
        Distribution::Type distribution = Distribution::Type::normal,
        bool dofInfinite = true,
        int dof = 1
    );
    static UncertaintyComponent findComponent(
        const OutputParameter &output,
        const QString &name
    );
    static double latentCorrelation(
        const OutputParameter &output,
        const QString &nameA,
        const QString &nameB
    );

    // Latent (Pearson) correlation for an entered Spearman rank correlation
    static double spearmanToPearson( double spearman ) {
        return 2. * std::sin( 3.14159265358979323846 * spearman / 6. );
    }
};


InputParameter * tst_outputparameter::addInput(
    const QString &name,
    double nominal,
    double std,
    Distribution::Type distribution,
    bool dofInfinite,
    int dof
) {
    InputParameter parameter {};
    parameter.setName( name );
    parameter.setNominalValue( nominal );
    parameter.setStdUncertainty( std );
    parameter.setDistribution( distribution );
    parameter.setDOFInfinite( dofInfinite );
    if ( !dofInfinite ) {
        parameter.setDOF( dof );
    }
    return parameter.appendToModel();
}


UncertaintyComponent tst_outputparameter::findComponent(
    const OutputParameter &output,
    const QString &name
) {
    const QList<UncertaintyComponent> &components { output.getComponents() };
    for ( const UncertaintyComponent &component : components ) {
        if ( component.getName() == name ) {
            return component;
        }
    }
    return UncertaintyComponent {};
}


double tst_outputparameter::latentCorrelation(
    const OutputParameter &output,
    const QString &nameA,
    const QString &nameB
) {
    // The rows and columns of the latent correlation matrix are in the order
    // of the components
    const QList<UncertaintyComponent> components { output.getComponents() };
    int a { -1 };
    int b { -1 };
    for ( int i { 0 }; i < components.size(); ++i ) {
        if ( components[ i ].getName() == nameA ) { a = i; }
        if ( components[ i ].getName() == nameB ) { b = i; }
    }
    if ( a < 0 || b < 0 ) {
        return std::numeric_limits<double>::quiet_NaN();
    }
    return output.getLatentCorrelation()( a, b );
}


void tst_outputparameter::initTestCase() {
    // ExprTk must be told to collect the referenced variables so that
    // OutputParameter::compile() can build the uncertainty components
    OutputParameter::setCollectVariables( true );
}


void tst_outputparameter::cleanup() {
    Settings::setTruncateEffectiveDOF(
        Settings::getDefaultTruncateEffectiveDOF()
    );
    OutputParameter::clearModel();
    Correlation::clearModel();
    InputParameter::clearModel();
}


void tst_outputparameter::compile_emptyFormula_isInvalid() {
    OutputParameter output {};
    output.setFormula( "" );
    output.compile();

    QVERIFY( !output.getValid() );
    QCOMPARE( output.getError(), QString( "Measurement function is empty" ) );
}


void tst_outputparameter::compile_syntaxError_isInvalid() {
    OutputParameter output {};
    output.setFormula( "X1 +" );
    output.compile();

    QVERIFY( !output.getValid() );
    QVERIFY( !output.getError().isEmpty() );
}


void tst_outputparameter::compile_invalidNominalValue_isInvalid() {
    OutputParameter output {};
    output.setFormula( "sqrt(-1)" );
    output.compile();

    QVERIFY( !output.getValid() );
    QVERIFY( output.getError().contains( "Nominal output value is invalid" ) );
}


void tst_outputparameter::compile_constantFormula_isValidWithoutComponents() {
    OutputParameter output {};
    output.setFormula( "2 + 3" );
    output.compile();

    QVERIFY( output.getValid() );
    QCOMPARE( output.getNumberOfComponents(), 0 );
    QCOMPARE( output.getNominalValue(), 5. );
    QCOMPARE( output.getError(), QString( "No input parameters detected" ) );
}


void tst_outputparameter::compile_simpleSum_combinedUncertaintyIsRootSumOfSquares(
) {
    addInput( "X1", 10., 3. );
    addInput( "X2", 20., 4. );

    OutputParameter output {};
    output.setFormula( "X1 + X2" );
    output.compile();

    QVERIFY( output.getValid() );
    QCOMPARE( output.getNumberOfComponents(), 2 );
    QCOMPARE( output.getNominalValue(), 30. );

    // Both sensitivities are 1, so u_c = sqrt(3^2 + 4^2) = 5
    QVERIFY( qAbs( output.getCombinedStdUncertainty() - 5. ) < 1e-6 );

    UncertaintyComponent x1 { findComponent( output, "X1" ) };
    UncertaintyComponent x2 { findComponent( output, "X2" ) };
    QVERIFY( qAbs( x1.getSensitivity() - 1. ) < 1e-6 );
    QVERIFY( qAbs( x2.getSensitivity() - 1. ) < 1e-6 );

    // Both inputs have infinite DOF, so the output has infinite DOF too
    QVERIFY( std::isinf( output.getEffectiveDOF() ) );
}


void tst_outputparameter::compile_correlatedInputs_increaseCombinedUncertainty(
) {
    InputParameter *x1 { addInput( "X1", 0., 1. ) };
    QVERIFY( x1 );
    InputParameter *x2 { addInput( "X2", 0., 1. ) };
    QVERIFY( x2 );

    Correlation correlation { nullptr, x1->getId(), x2->getId(), 0.5 };
    QVERIFY( correlation.appendToModel() != nullptr );

    OutputParameter output {};
    output.setFormula( "X1 + X2" );
    output.compile();

    QVERIFY( output.getValid() );
    // u_c^2 = 1^2*1^2 + 1^2*1^2 + 2*1*1*1*1*0.5 = 3  ->  u_c = sqrt(3)
    QVERIFY( qAbs( output.getCombinedStdUncertainty() - std::sqrt( 3. ) ) <
             1e-6 );

    // Without correlation the combined uncertainty would only be sqrt(2)
    QVERIFY( output.getCombinedStdUncertainty() > std::sqrt( 2. ) );
}


void tst_outputparameter::latentCorrelation_normalPair_isPearsonDespiteOtherInputs(
) {
    // A correlation between 2 normal inputs is used as Pearson correlation,
    // also when the formula contains a constant and an (uncorrelated)
    // uniform input
    InputParameter *x1 { addInput( "X1", 0., 1. ) };
    InputParameter *x2 { addInput( "X2", 0., 1. ) };
    QVERIFY( addInput( "K", 5., 0., Distribution::Type::none ) );
    QVERIFY( addInput( "U", 0., 1., Distribution::Type::uniform ) );
    QVERIFY( x1 && x2 );

    Correlation correlation { nullptr, x1->getId(), x2->getId(), 0.5 };
    QVERIFY( correlation.appendToModel() != nullptr );

    OutputParameter output {};
    output.setFormula( "X1 + X2 + K + U" );
    output.compile();
    QVERIFY( output.getValid() );

    QCOMPARE( latentCorrelation( output, "X1", "X2" ), 0.5 );
    QCOMPARE( latentCorrelation( output, "X2", "X1" ), 0.5 );
    QCOMPARE( latentCorrelation( output, "X1", "U" ), 0. );
    QCOMPARE( latentCorrelation( output, "X1", "K" ), 0. );
}


void tst_outputparameter::latentCorrelation_nonNormalPair_isConvertedFromSpearman(
) {
    // A correlation involving a non-normal input is interpreted as Spearman
    // rank correlation, while a normal pair in the same formula is not
    InputParameter *x1 { addInput( "X1", 0., 1. ) };
    InputParameter *x2 { addInput( "X2", 0., 1. ) };
    InputParameter *u { addInput( "U", 0., 1., Distribution::Type::uniform ) };
    QVERIFY( x1 && x2 && u );

    Correlation normalPair { nullptr, x1->getId(), x2->getId(), 0.5 };
    QVERIFY( normalPair.appendToModel() != nullptr );
    Correlation mixedPair { nullptr, x1->getId(), u->getId(), 0.3 };
    QVERIFY( mixedPair.appendToModel() != nullptr );

    OutputParameter output {};
    output.setFormula( "X1 + X2 + U" );
    output.compile();
    QVERIFY( output.getValid() );

    QCOMPARE( latentCorrelation( output, "X1", "X2" ), 0.5 );
    QCOMPARE( latentCorrelation( output, "X1", "U" ), spearmanToPearson( 0.3 ) );
    QCOMPARE( latentCorrelation( output, "U", "X1" ), spearmanToPearson( 0.3 ) );
}


void tst_outputparameter::latentCorrelation_studentsT_isNormalOnlyForInfiniteDOF(
) {
    InputParameter *x1 { addInput( "X1", 0., 1. ) };
    InputParameter *tInfinite {
        addInput( "T1", 0., 1., Distribution::Type::studentst, true )
    };
    InputParameter *tFinite {
        addInput( "T2", 0., 1., Distribution::Type::studentst, false, 5 )
    };
    QVERIFY( x1 && tInfinite && tFinite );

    Correlation infinitePair { nullptr, x1->getId(), tInfinite->getId(), 0.4 };
    QVERIFY( infinitePair.appendToModel() != nullptr );
    Correlation finitePair { nullptr, x1->getId(), tFinite->getId(), 0.4 };
    QVERIFY( finitePair.appendToModel() != nullptr );

    OutputParameter output {};
    output.setFormula( "X1 + T1 + T2" );
    output.compile();
    QVERIFY( output.getValid() );

    // Student's t with infinite DOF is the normal distribution
    QCOMPARE( latentCorrelation( output, "X1", "T1" ), 0.4 );
    QCOMPARE( latentCorrelation( output, "X1", "T2" ), spearmanToPearson( 0.4 ) );
}


void tst_outputparameter::compile_negativeCorrelation_decreasesCombinedUncertainty(
) {
    InputParameter *x1 { addInput( "X1", 0., 1. ) };
    QVERIFY( x1 );
    InputParameter *x2 { addInput( "X2", 0., 1. ) };
    QVERIFY( x2 );

    Correlation correlation { nullptr, x1->getId(), x2->getId(), -0.5 };
    QVERIFY( correlation.appendToModel() != nullptr );

    OutputParameter output {};
    output.setFormula( "X1 + X2" );
    output.compile();

    QVERIFY( output.getValid() );
    // u_c^2 = 1 + 1 - 2*1*1*1*1*0.5 = 1 -> u_c = 1
    QVERIFY( qAbs( output.getCombinedStdUncertainty() - 1. ) < 1e-6 );
    QVERIFY( output.getCombinedStdUncertainty() < std::sqrt( 2. ) );
}


void tst_outputparameter::compile_constantDistribution_doesNotContributeToUncertainty(
) {
    addInput( "X1", 5., 2. );
    addInput( "K", 100., 99., Distribution::Type::none );

    OutputParameter output {};
    output.setFormula( "X1 + K" );
    output.compile();

    QVERIFY( output.getValid() );
    QCOMPARE( output.getNominalValue(), 105. );
    // K is a constant ('none' distribution): its component value is zero, so
    // it must not contribute to the combined uncertainty
    QVERIFY( qAbs( output.getCombinedStdUncertainty() - 2. ) < 1e-6 );
}


// The partial derivative of sqrt(Z) doesn't exist at Z = 0 (the measurement
// function is NaN below it): the sensitivity is undefined, the combined and
// expanded uncertainty, effective DOF and coverage factor have no value. The
// output parameter stays valid.
void tst_outputparameter::compile_undefinedSensitivity_resultsHaveNoValue() {
    addInput( "Z", 0., 0.1, Distribution::Type::normal, false, 5 );
    addInput( "X1", 1., 1. );

    OutputParameter output {};
    output.setName( "Y" );
    output.setFormula( "sqrt(Z) + X1" );
    output.compile();

    QVERIFY( output.getValid() );
    QCOMPARE( output.getNominalValue(), 1. );
    QVERIFY( !findComponent( output, "Z" ).getSensitivityDefined() );
    QVERIFY( findComponent( output, "X1" ).getSensitivityDefined() );
    QVERIFY( std::isnan( output.getCombinedStdUncertainty() ) );
    QVERIFY( std::isnan( output.getEffectiveDOF() ) );
    QVERIFY( std::isnan( output.getCoverageFactor() ) );
    QVERIFY( std::isnan( output.getExpandedUncertainty() ) );

    for ( const bool csvMode : { false, true } ) {
        const QStringList results { output.getResults( csvMode ) };
        QCOMPARE( results[ 2 ], QString( "1" ) );
        for ( int column { 3 }; column <= 6; ++column ) {
            QCOMPARE( results[ column ], QString( "-" ) );
            QCOMPARE( output.getResult( column, csvMode ).toString(),
                      QString( "-" ) );
        }
        QCOMPARE( results[ 7 ], output.getConfidenceAsString() );
    }

    // The contributions of all components have no value
    const int columns {
        static_cast<int>( UncertaintyComponent::headerLabels.size() )
    };
    for ( int row { 0 }; row < output.getNumberOfComponents(); ++row ) {
        for ( int column { columns - 3 }; column < columns; ++column ) {
            QCOMPARE( output.getContributionAsString( row, column ),
                      QString( "-" ) );
        }
    }
    QVERIFY( output.componentsToCSVString().contains(
        "undefined at input estimate" ) );
}


// A constant (the distribution none or a standard uncertainty of 0) doesn't
// contribute: its undefined sensitivity doesn't affect the results
void tst_outputparameter::compile_undefinedSensitivityOfConstant_isIgnored_data(
) {
    QTest::addColumn<Distribution::Type>( "distribution" );
    QTest::addColumn<double>( "stdUncertainty" );

    QTest::newRow( "none" ) << Distribution::Type::none << 0.1;
    QTest::newRow( "zeroUncertainty" ) << Distribution::Type::normal << 0.;
}


void tst_outputparameter::compile_undefinedSensitivityOfConstant_isIgnored() {
    QFETCH( Distribution::Type, distribution );
    QFETCH( double, stdUncertainty );

    addInput( "Z", 0., stdUncertainty, distribution );
    addInput( "X1", 1., 2. );

    OutputParameter output {};
    output.setFormula( "sqrt(Z) + X1" );
    output.compile();

    QVERIFY( output.getValid() );
    QVERIFY( !findComponent( output, "Z" ).getSensitivityDefined() );
    QVERIFY( qAbs( output.getCombinedStdUncertainty() - 2. ) < 1e-6 );
    QVERIFY( std::isinf( output.getEffectiveDOF() ) );
    QVERIFY( std::isfinite( output.getExpandedUncertainty() ) );
}


void tst_outputparameter::componentsToJson_noInputParameters_isEmpty() {
    OutputParameter output {};
    output.setFormula( "2 + 3" );
    output.compile();

    QVERIFY( output.componentsToJson().isEmpty() );
    const QJsonObject json { output.resultsToJson() };
    QCOMPARE( json[ "valid" ].toBool(), true );
    QCOMPARE( json[ "error" ].toString(),
              QString( "No input parameters detected" ) );
    QCOMPARE( json[ "estimate" ].toDouble(), 5. );
    QCOMPARE( json[ "standardUncertainty" ].toDouble(), 0. );
    QVERIFY( json[ "components" ].isArray() );
    QVERIFY( json[ "components" ].toArray().isEmpty() );
}


void tst_outputparameter::resultsToJson_validFormula_containsTheResults() {
    InputParameter *x1 {
        addInput( "X1", 10., 0.3, Distribution::Type::normal, false, 10 )
    };
    QVERIFY( x1 );
    InputParameter *x2 {
        addInput( "X2", 5., 0.4, Distribution::Type::normal, false, 20 )
    };
    QVERIFY( x2 );
    Correlation correlation { nullptr, x1->getId(), x2->getId(), 0.5 };
    QVERIFY( correlation.appendToModel() != nullptr );

    OutputParameter output {};
    output.setFormula( "X1 + 2 * X2" );
    output.compile();
    QVERIFY( output.getValid() );

    const QJsonObject json { output.resultsToJson() };
    QCOMPARE( json[ "valid" ].toBool(), true );
    QCOMPARE( json[ "error" ].toString(), output.getError() );
    QVERIFY( json[ "error" ].toString().startsWith(
        "Input parameters detected: " ) );
    QCOMPARE( json[ "estimate" ].toDouble(), 20. );
    QCOMPARE( json[ "standardUncertainty" ].toDouble(),
              output.getCombinedStdUncertainty() );
    QVERIFY( std::isfinite( output.getEffectiveDOF() ) );
    QCOMPARE( json[ "effectiveDOF" ].toDouble(), output.getEffectiveDOF() );
    QCOMPARE( json[ "coverageFactor" ].toDouble(),
              output.getCoverageFactor() );
    QCOMPARE( json[ "expandedUncertainty" ].toDouble(),
              output.getExpandedUncertainty() );

    // The components are those of componentsToJson(), in the same order as
    // getComponents()
    const QJsonArray components( json[ "components" ].toArray() );
    QCOMPARE( components, output.componentsToJson() );
    const QList<UncertaintyComponent> expected { output.getComponents() };
    QCOMPARE( components.size(), 2 );
    double totalContribution { 0. };
    for ( int row { 0 }; row < components.size(); ++row ) {
        const UncertaintyComponent &component { expected.at( row ) };
        const QJsonObject componentJson { components.at( row ).toObject() };
        QCOMPARE( componentJson[ "IdInputParameter" ].toString(),
                  component.getInputParameterId().toString() );
        QCOMPARE( componentJson[ "sensitivity" ].toDouble(),
                  component.getSensitivity() );
        QCOMPARE( componentJson[ "component" ].toDouble(),
                  component.getComponentValue() );
        QCOMPARE( componentJson[ "varianceContribution" ].toDouble(),
                  output.getComponentContribution( row ) );
        QCOMPARE( componentJson[ "correlationContribution" ].toDouble(),
                  output.getCorrelationContribution( row ) );
        QVERIFY( componentJson[ "correlationContribution" ].toDouble() > 0. );
        QCOMPARE( componentJson[ "totalContribution" ].toDouble(),
                  output.getTotalContribution( row ) );
        totalContribution += componentJson[ "totalContribution" ].toDouble();
    }
    QVERIFY( qAbs( totalContribution - 1. ) < 1e-9 );
}


void tst_outputparameter::resultsToJson_invalidFormula_hasOnlyTheError_data() {
    QTest::addColumn<QString>( "formula" );

    QTest::newRow( "empty" ) << "";
    QTest::newRow( "syntaxError" ) << "X1 +";
    QTest::newRow( "invalidNominalValue" ) << "sqrt(-1)";
}


void tst_outputparameter::resultsToJson_invalidFormula_hasOnlyTheError() {
    QFETCH( QString, formula );

    OutputParameter output {};
    output.setFormula( formula );
    output.compile();
    QVERIFY( !output.getValid() );

    const QJsonObject json { output.resultsToJson() };
    QCOMPARE( json.keys(), QStringList( { "error", "valid" } ) );
    QCOMPARE( json[ "valid" ].toBool(), false );
    QCOMPARE( json[ "error" ].toString(), output.getError() );
    QVERIFY( !json[ "error" ].toString().isEmpty() );
}


void tst_outputparameter::resultsToJson_infiniteDOF_isNull() {
    addInput( "X1", 10., 3. );
    addInput( "X2", 20., 4. );

    OutputParameter output {};
    output.setFormula( "X1 + X2" );
    output.compile();
    QVERIFY( std::isinf( output.getEffectiveDOF() ) );

    const QJsonObject json { output.resultsToJson() };
    QVERIFY( json.contains( "effectiveDOF" ) );
    QVERIFY( json[ "effectiveDOF" ].isNull() );
    QVERIFY( qAbs( json[ "standardUncertainty" ].toDouble() - 5. ) < 1e-6 );
    QCOMPARE( json[ "coverageFactor" ].toDouble(),
              output.getCoverageFactor() );
    QCOMPARE( json[ "expandedUncertainty" ].toDouble(),
              output.getExpandedUncertainty() );
}


// The contributions are fractions of the combined variance, so they have no
// value when it's 0
void tst_outputparameter::resultsToJson_zeroUncertainty_contributionsAreNull(
) {
    addInput( "X1", 5., 0. );

    OutputParameter output {};
    output.setFormula( "X1" );
    output.compile();
    QVERIFY( output.getValid() );

    const QJsonObject json { output.resultsToJson() };
    QCOMPARE( json[ "standardUncertainty" ].toDouble(), 0. );
    QCOMPARE( json[ "expandedUncertainty" ].toDouble(), 0. );
    const QJsonArray components( json[ "components" ].toArray() );
    QCOMPARE( components.size(), 1 );
    const QJsonObject componentJson { components.at( 0 ).toObject() };
    QVERIFY( qAbs( componentJson[ "sensitivity" ].toDouble() - 1. ) < 1e-6 );
    QCOMPARE( componentJson[ "component" ].toDouble(), 0. );
    for ( const QString &key : {
            "varianceContribution",
            "correlationContribution",
            "totalContribution"
        } ) {
        QVERIFY2( componentJson.contains( key ), qPrintable( key ) );
        QVERIFY2( componentJson[ key ].isNull(), qPrintable( key ) );
    }
}


// See compile_undefinedSensitivity_resultsHaveNoValue()
void tst_outputparameter::resultsToJson_undefinedSensitivity_isNull() {
    addInput( "Z", 0., 0.1, Distribution::Type::normal, false, 5 );
    addInput( "X1", 1., 1. );

    OutputParameter output {};
    output.setFormula( "sqrt(Z) + X1" );
    output.compile();
    QVERIFY( output.getValid() );

    const QJsonObject json { output.resultsToJson() };
    QCOMPARE( json[ "valid" ].toBool(), true );
    QCOMPARE( json[ "estimate" ].toDouble(), 1. );
    for ( const QString &key : {
            "standardUncertainty",
            "effectiveDOF",
            "coverageFactor",
            "expandedUncertainty"
        } ) {
        QVERIFY2( json.contains( key ), qPrintable( key ) );
        QVERIFY2( json[ key ].isNull(), qPrintable( key ) );
    }

    const QJsonArray components( json[ "components" ].toArray() );
    QCOMPARE( components.size(), 2 );
    for ( const QJsonValue &value : components ) {
        const QJsonObject componentJson { value.toObject() };
        const InputParameter *input {
            InputParameter::getById(
                QUuid( componentJson[ "IdInputParameter" ].toString() )
            )
        };
        QVERIFY( input );
        if ( input->getName() == "Z" ) {
            QVERIFY( componentJson[ "sensitivity" ].isNull() );
            QVERIFY( componentJson[ "component" ].isNull() );
        }
        else {
            QVERIFY(
                qAbs( componentJson[ "sensitivity" ].toDouble() - 1. ) < 1e-6
            );
            QVERIFY(
                qAbs( componentJson[ "component" ].toDouble() - 1. ) < 1e-6
            );
        }
        for ( const QString &key : {
                "varianceContribution",
                "correlationContribution",
                "totalContribution"
            } ) {
            QVERIFY2( componentJson.contains( key ), qPrintable( key ) );
            QVERIFY2( componentJson[ key ].isNull(), qPrintable( key ) );
        }
    }
}


void tst_outputparameter::parametersToJson_withResults_addsTheResults() {
    addInput( "X1", 1., 0.1 );

    OutputParameter valid {};
    valid.setName( "Y1" );
    valid.setFormula( "X1" );
    QVERIFY( valid.appendToModel() );
    OutputParameter invalid {};
    invalid.setName( "Y2" );
    invalid.setFormula( "" );
    QVERIFY( invalid.appendToModel() );
    OutputParameter::recompileAllExpressions();

    const QList<OutputParameter *> &outputs { OutputParameter::getAll() };
    QCOMPARE( outputs.size(), 2 );

    // Without results (the project file format)
    const QJsonArray plain( OutputParameter::parametersToJson() );
    QCOMPARE( plain.size(), 2 );
    for ( int i { 0 }; i < plain.size(); ++i ) {
        QCOMPARE( plain.at( i ).toObject(), outputs.at( i )->toJson() );
        QVERIFY( !plain.at( i ).toObject().contains( "results" ) );
    }

    // With results: the same data and the results of each output parameter
    const QJsonArray withResults( OutputParameter::parametersToJson( true ) );
    QCOMPARE( withResults.size(), 2 );
    for ( int i { 0 }; i < withResults.size(); ++i ) {
        QJsonObject json { withResults.at( i ).toObject() };
        QCOMPARE( json[ "results" ].toObject(),
                  outputs.at( i )->resultsToJson() );
        json.remove( "results" );
        QCOMPARE( json, outputs.at( i )->toJson() );
    }
    QCOMPARE(
        withResults.at( 0 ).toObject()[ "results" ].toObject()[ "valid" ],
        QJsonValue( true )
    );
    QCOMPARE(
        withResults.at( 1 ).toObject()[ "results" ].toObject()[ "valid" ],
        QJsonValue( false )
    );
}


void tst_outputparameter::acceptedFromJson_duplicateId_isLeftOut() {
    // The first output parameter keeps its id. A new one is created for the
    // others when they are loaded.
    OutputParameter parameter {};
    parameter.setName( "Y1" );
    const QJsonObject first { parameter.toJson() };
    QJsonObject second { first };
    second[ "name" ] = "Y2";
    QJsonArray json {};
    json.append( first );
    json.append( second );

    QTest::ignoreMessage(
        QtCriticalMsg,
        "Output parameter 'Y2' has the same id as another one and got a new id"
    );
    const QJsonArray accepted (
        OutputParameter::acceptedFromJson( json, true )
    );
    QCOMPARE( accepted.size(), 2 );
    QCOMPARE( accepted[ 0 ].toObject(), first );
    QVERIFY( !accepted[ 1 ].toObject().contains( "Id" ) );
}


void tst_outputparameter::effectiveDOF_negativeCorrelation_truncation_data(
) {
    // Y = X1 + X2 with u = 1 and DOF = 1 for both inputs and correlation r.
    // The Welch-Satterthwaite relation for correlated errors (Castrup) gives
    // nu_eff = 2 (1 + r)^2 / (1 + 2r + 1.25r^2). When truncated, it's
    // truncated to an integer of at least 1. The coverage factor is the 95%
    // t-quantile; for non-integer DOF it is checked via the CDF.
    QTest::addColumn<bool>( "truncate" );
    QTest::addColumn<double>( "correlation" );
    QTest::addColumn<double>( "effectiveDOF" );
    QTest::addColumn<double>( "coverageFactor" );

    const double t1 { 12.706204736174707 };
    QTest::newRow( "truncated, r = 0 (nu_eff = 2)" )
        << true << 0. << 2. << 4.302652729749464;
    QTest::newRow( "truncated, r = -0.5 (nu_eff = 1.6)" )
        << true << -0.5 << 1. << t1;
    QTest::newRow( "truncated, r = -0.7 (nu_eff = 0.85)" )
        << true << -0.7 << 1. << t1;
    QTest::newRow( "truncated, r = -0.99 (nu_eff = 0.0008)" )
        << true << -0.99 << 1. << t1;

    QTest::newRow( "not truncated, r = 0" )
        << false << 0. << 2. << 4.302652729749464;
    QTest::newRow( "not truncated, r = -0.5" )
        << false << -0.5 << 1.6 << 0.;
    QTest::newRow( "not truncated, r = -0.7" )
        << false << -0.7 << 0.18 / 0.2125 << 0.;
}


void tst_outputparameter::effectiveDOF_negativeCorrelation_truncation() {
    QFETCH( bool, truncate );
    QFETCH( double, correlation );
    QFETCH( double, effectiveDOF );
    QFETCH( double, coverageFactor );

    QVERIFY( Settings::setTruncateEffectiveDOF( truncate ) );

    InputParameter *x1 {
        addInput( "X1", 0., 1., Distribution::Type::normal, false, 1 )
    };
    QVERIFY( x1 );
    InputParameter *x2 {
        addInput( "X2", 0., 1., Distribution::Type::normal, false, 1 )
    };
    QVERIFY( x2 );
    if ( correlation != 0. ) {
        Correlation corr { nullptr, x1->getId(), x2->getId(), correlation };
        QVERIFY( corr.appendToModel() != nullptr );
    }

    OutputParameter output {};
    output.setFormula( "X1 + X2" );
    output.setConfidence( 0.95 );
    output.compile();
    QVERIFY( output.getValid() );

    QVERIFY( qAbs( output.getEffectiveDOF() / effectiveDOF - 1. ) < 1e-12 );
    const double k { output.getCoverageFactor() };
    if ( coverageFactor > 0. ) {
        QVERIFY( qAbs( k / coverageFactor - 1. ) < 1e-9 );
    }
    else {
        // Non-integer DOF: [-k, k] contains 95% of the distribution, and k is
        // larger than for the next higher integer DOF
        const double central {
            2. * Distribution::studentTCDF( k, effectiveDOF ) - 1.
        };
        QVERIFY( qAbs( central - 0.95 ) < 1e-12 );
        QVERIFY(
            k > Distribution::coverageFactor( 0.95, std::ceil( effectiveDOF ) )
        );
    }
    // u_c^2 = 2 + 2r
    const double combined { std::sqrt( 2. + 2. * correlation ) };
    QVERIFY( qAbs( output.getCombinedStdUncertainty() - combined ) < 1e-9 );
    QVERIFY( qAbs( output.getExpandedUncertainty() - k * combined ) < 1e-9 );
}


void tst_outputparameter::effectiveDOF_negativeDenominator_isLimitedToOne_data(
) {
    QTest::addColumn<bool>( "truncate" );
    QTest::newRow( "truncated" ) << true;
    QTest::newRow( "not truncated" ) << false;
}


void tst_outputparameter::effectiveDOF_negativeDenominator_isLimitedToOne() {
    // Y = X1 + X2 + X3 with u = 1, DOF = 1, 10, 10, r12 = r13 = -0.5 and
    // r23 = 0.7 (valid correlation matrix, determinant 0.36). The denominator
    // of the Welch-Satterthwaite relation for correlated errors (Castrup) is
    // negative (-0.0446). The effective DOF are limited to 1 instead of being
    // treated as infinite, with and without truncation.
    QFETCH( bool, truncate );
    QVERIFY( Settings::setTruncateEffectiveDOF( truncate ) );

    InputParameter *x1 {
        addInput( "X1", 0., 1., Distribution::Type::normal, false, 1 )
    };
    QVERIFY( x1 );
    InputParameter *x2 {
        addInput( "X2", 0., 1., Distribution::Type::normal, false, 10 )
    };
    QVERIFY( x2 );
    InputParameter *x3 {
        addInput( "X3", 0., 1., Distribution::Type::normal, false, 10 )
    };
    QVERIFY( x3 );
    Correlation r12 { nullptr, x1->getId(), x2->getId(), -0.5 };
    QVERIFY( r12.appendToModel() != nullptr );
    Correlation r13 { nullptr, x1->getId(), x3->getId(), -0.5 };
    QVERIFY( r13.appendToModel() != nullptr );
    Correlation r23 { nullptr, x2->getId(), x3->getId(), 0.7 };
    QVERIFY( r23.appendToModel() != nullptr );

    OutputParameter output {};
    output.setFormula( "X1 + X2 + X3" );
    output.setConfidence( 0.95 );
    output.compile();
    QVERIFY( output.getValid() );

    // The denominator is negative
    double denominator { 0. };
    for ( const UncertaintyComponent &component : output.getComponents() ) {
        denominator += component.getWelchSatterthwaiteTerms();
    }
    QVERIFY( qAbs( denominator + 0.04455 ) < 1e-4 );

    // u_c^2 = 3 + 2 * ( -0.5 - 0.5 + 0.7 ) = 2.4
    const double combined { std::sqrt( 2.4 ) };
    QVERIFY( qAbs( output.getCombinedStdUncertainty() - combined ) < 1e-9 );

    // Effective DOF 1: coverage factor tan( pi / 2 * 0.95 )
    QCOMPARE( output.getEffectiveDOF(), 1. );
    const double t1 { 12.706204736174707 };
    QVERIFY( qAbs( output.getCoverageFactor() / t1 - 1. ) < 1e-12 );
    QVERIFY(
        qAbs( output.getExpandedUncertainty() / ( t1 * combined ) - 1. ) <
        1e-12
    );
}


void tst_outputparameter::compile_endGaugeCalibration_matchesGumReferenceValues(
) {
    // JCGM 100:2008, Annex H.1 — End-gauge calibration
    addInput( "l_S", 50000623., 25., Distribution::Type::normal, false, 18 );
    addInput( "d", 215., 9.7, Distribution::Type::normal, false, 25 );
    addInput(
        "alpha_S", 1.15e-05, 1.2e-06, Distribution::Type::uniform, true
    );
    addInput( "theta", -0.1, 0.41, Distribution::Type::normal, true );
    addInput( "delta_alpha", 0., 5.8e-07, Distribution::Type::uniform, false,
               50 );
    addInput( "delta_theta", 0., 0.029, Distribution::Type::uniform, false,
               2 );

    OutputParameter output {};
    output.setFormula(
        "l_S + d - l_S * ( delta_alpha * theta + alpha_S * delta_theta )"
    );
    output.setConfidence( 0.99 );
    output.compile();

    QVERIFY2(
        output.getValid(),
        qPrintable( "compile() failed: " + output.getError() )
    );
    QCOMPARE( output.getNumberOfComponents(), 6 );

    // At the nominal values, delta_alpha = delta_theta = 0, so the
    // correction term vanishes exactly
    QVERIFY( qAbs( output.getNominalValue() - 50000838. ) < 1e-6 );

    // Reference values from the demo project CSV export
    QVERIFY(
        qAbs( output.getCombinedStdUncertainty() - 31.71062853 ) < 1e-4
    );
    QCOMPARE( output.getEffectiveDOF(), 16. );
    QVERIFY( qAbs( output.getCoverageFactor() - 2.920781622 ) < 1e-4 );
    QVERIFY( qAbs( output.getExpandedUncertainty() - 92.61982103 ) < 1e-3 );

    // Without truncation, the effective DOF is between 16 and 17, so the
    // coverage factor is between the t-quantiles for 17 and 16 DOF
    QVERIFY( Settings::setTruncateEffectiveDOF( false ) );
    const double dof { output.getEffectiveDOF() };
    const double k { output.getCoverageFactor() };
    QVERIFY( Settings::setTruncateEffectiveDOF( true ) );
    QVERIFY( dof > 16. && dof < 17. );
    QVERIFY( k < 2.920781622 && k > Distribution::coverageFactor( 0.99, 17. ) );

    // Per-component sensitivities from the CSV export
    UncertaintyComponent lS { findComponent( output, "l_S" ) };
    QVERIFY( qAbs( lS.getSensitivity() - 1. ) < 1e-6 );

    UncertaintyComponent d { findComponent( output, "d" ) };
    QVERIFY( qAbs( d.getSensitivity() - 1.000012307 ) < 1e-6 );

    UncertaintyComponent deltaTheta { findComponent( output, "delta_theta" ) };
    QVERIFY( qAbs( deltaTheta.getSensitivity() - ( -575.0060081 ) ) < 1e-2 );

    // Depends on the sign of theta: -l_S * theta
    UncertaintyComponent deltaAlpha { findComponent( output, "delta_alpha" ) };
    QVERIFY( qAbs( deltaAlpha.getSensitivity() - 5000062.3 ) < 1. );

    UncertaintyComponent alphaS { findComponent( output, "alpha_S" ) };
    QVERIFY( qAbs( alphaS.getSensitivity() ) < 1e-6 );  // ~0
}


void tst_outputparameter::equality_dependsOnlyOnFormulaAndConfidence() {
    OutputParameter a {};
    a.setName( "Y1" );
    a.setUnit( "mm" );
    a.setFormula( "X1 + X2" );
    a.setConfidence( 0.95 );

    OutputParameter b { a };
    b.setName( "Y2" );      // different name
    b.setUnit( "cm" );      // different unit
    QVERIFY( a == b );

    OutputParameter c { a };
    c.setConfidence( 0.99 );
    QVERIFY( a != c );

    OutputParameter d { a };
    d.setFormula( "X1 - X2" );
    QVERIFY( a != d );
}


void tst_outputparameter::setConfidence_isClampedToValidRange() {
    OutputParameter output {};

    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Invalid level of confidence value of '1.5' set to '0.999'"
        )
    );
    output.setConfidence( 1.5 );          // above maximum (0.999)
    QCOMPARE( output.getConfidence(), 0.999 );

    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Invalid level of confidence value of '-0.5' set to '0'"
        )
    );
    output.setConfidence( -0.5 );         // below minimum (0.)
    QCOMPARE( output.getConfidence(), 0. );

    // Infinity is out of range like any other value: set to the nearest
    // limit
    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Invalid level of confidence value of '.*' set to '0.999'"
        )
    );
    output.setConfidence( qInf() );       // above maximum (0.999)
    QCOMPARE( output.getConfidence(), 0.999 );

    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Invalid level of confidence value of '.*' set to '0'"
        )
    );
    output.setConfidence( -qInf() );      // below minimum (0.)
    QCOMPARE( output.getConfidence(), 0. );

    output.setConfidence( 0.95 );
    QCOMPARE( output.getConfidence(), 0.95 );
}


void tst_outputparameter::setConfidence_nanIsCorrected() {
    // Regression test: NaN passed the range checks of correctedConfidence(),
    // so it was stored as the level of confidence. It's set to the default.
    OutputParameter output {};
    output.setConfidence( 0.99 );

    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Invalid level of confidence value of '.*' set to '0.95'"
        )
    );
    output.setConfidence( qQNaN() );
    QCOMPARE( output.getConfidence(), 0.95 );

    output.setConfidence( 0.99 );
    output.setConfidence( qQNaN(), false );     // without logging
    QCOMPARE( output.getConfidence(), 0.95 );
}


void tst_outputparameter::setLocked_emitsLockedChanged() {
    OutputParameter output {};
    QSignalSpy spy { &output, &OutputParameter::lockedChanged };

    output.setLocked( true );
    QCOMPARE( spy.count(), 1 );
    QVERIFY( output.getLocked() );

    output.setLocked( false );
    QCOMPARE( spy.count(), 2 );
    QVERIFY( !output.getLocked() );
}


void tst_outputparameter::getLocked_followsTheRunningOutputs() {
    // Y1 = X1 + X2 and Y2 = X2 + X3: an input parameter is locked when a
    // locked output parameter references it, and a correlation when one locked
    // output parameter references both of its input parameters
    const InputParameter *x1 { addInput( "X1", 0., 1. ) };
    const InputParameter *x2 { addInput( "X2", 0., 1. ) };
    const InputParameter *x3 { addInput( "X3", 0., 1. ) };
    QVERIFY( x1 && x2 && x3 );
    Correlation newCorrelation12 { nullptr, x1->getId(), x2->getId(), 0.5 };
    const Correlation *correlation12 { newCorrelation12.appendToModel() };
    QVERIFY( correlation12 );
    // These correlations are not in the model. The order of the input
    // parameters doesn't matter, nor does the coefficient.
    const Correlation correlation32 { nullptr, x3->getId(), x2->getId(), 0. };
    const Correlation correlation13 { nullptr, x1->getId(), x3->getId(), 0.1 };
    const Correlation emptyCorrelation {};

    OutputParameter newY1 {};
    newY1.setName( "Y1" );
    newY1.setFormula( "X1 + X2" );
    newY1.compile();
    OutputParameter *y1 { newY1.appendToModel() };
    OutputParameter newY2 {};
    newY2.setName( "Y2" );
    newY2.setFormula( "X2 + X3" );
    newY2.compile();
    OutputParameter *y2 { newY2.appendToModel() };
    QVERIFY( y1 && y2 );

    // Returns the locked objects, via getLocked()
    const auto locked = [ & ]() {
        QStringList names {};
        if ( y1->getLocked() ) names.append( "Y1" );
        if ( y2->getLocked() ) names.append( "Y2" );
        if ( x1->getLocked() ) names.append( "X1" );
        if ( x2->getLocked() ) names.append( "X2" );
        if ( x3->getLocked() ) names.append( "X3" );
        if ( correlation12->getLocked() ) names.append( "X1-X2" );
        if ( correlation32.getLocked() ) names.append( "X3-X2" );
        if ( correlation13.getLocked() ) names.append( "X1-X3" );
        if ( emptyCorrelation.getLocked() ) names.append( "empty" );
        return names;
    };
    // Returns the locked rows of the model, via the locked role
    const auto lockedRows = []( const QAbstractItemModel *model ) {
        QList<int> rows {};
        for ( int row { 0 }; row < model->rowCount(); ++row ) {
            const QModelIndex index { model->index( row, 0 ) };
            if ( index.data( Model<OutputParameter>::lockedRole ).toBool() ) {
                rows.append( row );
            }
        }
        return rows;
    };
    const QAbstractItemModel *inputs {
        InputParameter::getInputModel()->itemModel()
    };
    const QAbstractItemModel *outputs {
        OutputParameter::getOutputModel()->itemModel()
    };
    const QAbstractItemModel *correlations {
        Correlation::getCorrelationModel()->itemModel()
    };

    QCOMPARE( locked(), QStringList {} );
    QCOMPARE( lockedRows( inputs ), QList<int> {} );

    y1->setLocked( true );
    QCOMPARE( locked(), QStringList( { "Y1", "X1", "X2", "X1-X2" } ) );
    QCOMPARE( lockedRows( outputs ), QList<int>( { 0 } ) );
    QCOMPARE( lockedRows( inputs ), QList<int>( { 0, 1 } ) );
    QCOMPARE( lockedRows( correlations ), QList<int>( { 0 } ) );

    // X1 and X3 are both locked, but their correlation doesn't affect a
    // simulation
    y2->setLocked( true );
    QCOMPARE(
        locked(),
        QStringList( { "Y1", "Y2", "X1", "X2", "X3", "X1-X2", "X3-X2" } )
    );

    y1->setLocked( false );
    QCOMPARE( locked(), QStringList( { "Y2", "X2", "X3", "X3-X2" } ) );
    QCOMPARE( lockedRows( outputs ), QList<int>( { 1 } ) );
    QCOMPARE( lockedRows( inputs ), QList<int>( { 1, 2 } ) );
    QCOMPARE( lockedRows( correlations ), QList<int> {} );

    y2->setLocked( false );
    QCOMPARE( locked(), QStringList {} );
}


void tst_outputparameter::copy_isNotLocked() {
    // The simulation of the original doesn't run for its copy, so nothing
    // would unlock the copy
    OutputParameter original {};
    original.setLocked( true );

    const OutputParameter copy { original };
    QVERIFY( !copy.getLocked() );

    OutputParameter assigned {};
    assigned = original;
    QVERIFY( !assigned.getLocked() );

    // Assigning to a locked object doesn't unlock it
    original = assigned;
    QVERIFY( original.getLocked() );
}


void tst_outputparameter::startMonteCarlo_isLockedUntilFinished() {
    const InputParameter *x1 { addInput( "X1", 0., 1. ) };
    QVERIFY( x1 );
    OutputParameter newOutput {};
    newOutput.setName( "Y1" );
    newOutput.setFormula( "X1" );
    newOutput.compile();
    OutputParameter *output { newOutput.appendToModel() };
    QVERIFY( output && output->getValid() );

    // With a context object, signals of the simulation thread are handled in
    // this thread by the event loop. It's destroyed before the variables that
    // the lambdas use, which ends the connections.
    int lockedChanges { 0 };
    bool lockedWhenFinished { true };
    QStringList resultsWhenFinished {};
    QObject context {};
    connect(
        output,
        &OutputParameter::lockedChanged,
        &context,
        [ & ]() { ++lockedChanges; }
    );
    connect(
        output,
        &OutputParameter::monteCarloFinished,
        &context,
        [ & ]() {
            lockedWhenFinished = output->getLocked();
            resultsWhenFinished = output->getMonteCarloResults();
        }
    );
    QSignalSpy finishedSpy { output, &OutputParameter::monteCarloFinished };

    // Locked directly after the start, without waiting for the thread. The
    // event loop doesn't run here, so it stays locked: also when the
    // simulation itself has already finished.
    output->startMonteCarlo();
    QCOMPARE( lockedChanges, 1 );
    QVERIFY( output->getLocked() );
    QVERIFY( x1->getLocked() );
    QCOMPARE( output->getMonteCarloResults().at( 4 ), QString() );
    output->startMonteCarlo();      // ignored

    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( !lockedWhenFinished );
    QVERIFY( !resultsWhenFinished.at( 4 ).isEmpty() );
    QVERIFY( !output->getLocked() );
    QVERIFY( !x1->getLocked() );
    QVERIFY( output->getMonteCarloValid() );
    QVERIFY( !finishedSpy.wait( 200 ) );
    QCOMPARE( finishedSpy.count(), 1 );
}


void tst_outputparameter::copy_ofRunningSimulation_hasNoResults() {
    // The simulation thread changes the results while the simulation runs, so
    // they can't be copied (e.g. by the window to add an output parameter,
    // which starts with a copy of the selected one)
    QVERIFY( addInput( "X1", 0., 1. ) );
    OutputParameter output {};
    output.setFormula( "X1" );
    output.compile();
    QVERIFY( output.getValid() );
    QSignalSpy finishedSpy { &output, &OutputParameter::monteCarloFinished };

    // With results
    output.startMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( output.getMonteCarloValid() );
    QVERIFY( OutputParameter { output }.getMonteCarloValid() );

    // The simulation runs again: locked until the event loop runs
    output.startMonteCarlo();
    QVERIFY( output.getLocked() );
    const OutputParameter copy { output };
    OutputParameter assigned {};
    assigned = output;
    const QList<const OutputParameter *> copies { &copy, &assigned };
    for ( const OutputParameter *parameter : copies ) {
        QCOMPARE( parameter->getFormula(), output.getFormula() );
        QVERIFY( !parameter->getLocked() );
        QVERIFY( !parameter->getMonteCarloValid() );
        QCOMPARE(
            parameter->getMonteCarlo().getStatus(),
            QString( "Click 'Start' to run Monte Carlo simulation" )
        );
    }

    // The simulation itself isn't affected
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( output.getMonteCarloValid() );
}


void tst_outputparameter::startMonteCarlo_ignoresAnOldStopRequest() {
    // Stop can be clicked when the simulation has just finished, but the GUI
    // thread hasn't handled that yet. It must not stop the next simulation.
    QVERIFY( addInput( "X1", 0., 1. ) );
    OutputParameter output {};
    output.setFormula( "X1" );
    output.compile();
    QVERIFY( output.getValid() );
    QSignalSpy finishedSpy { &output, &OutputParameter::monteCarloFinished };

    output.stopMonteCarlo();
    output.startMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY2(
        output.getMonteCarloStatus().startsWith( "Converged after" ),
        qPrintable( output.getMonteCarloStatus() )
    );
}


void tst_outputparameter::setQueued_locksAndKeepsTheResults() {
    QVERIFY( addInput( "X1", 0., 1. ) );
    OutputParameter output {};
    output.setName( "Y1" );
    output.setFormula( "X1" );
    output.compile();
    QVERIFY( output.getValid() );
    QSignalSpy finishedSpy { &output, &OutputParameter::monteCarloFinished };
    output.startMonteCarlo();
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( output.getMonteCarloValid() );
    const QStringList results { output.getMonteCarloResults() };
    const QJsonObject json { output.toJson() };
    const QString waiting { "Waiting for another simulation to finish" };

    // Locked while it's queued, with the results of the last simulation. The
    // saved status isn't affected, and a copy isn't queued.
    QSignalSpy lockedSpy { &output, &OutputParameter::lockedChanged };
    QSignalSpy statusSpy { &output, &OutputParameter::monteCarloStatusChanged };
    output.setQueued( true );
    QVERIFY( output.getQueued() );
    QVERIFY( output.getLocked() );
    QVERIFY( !output.getRunning() );
    QCOMPARE( output.getMonteCarloStatus(), waiting );
    QCOMPARE( output.getMonteCarloStatus( true ), "\"" + waiting + "\"" );
    QStringList queuedResults { results };
    queuedResults[ 2 ] = waiting;
    QCOMPARE( output.getMonteCarloResults(), queuedResults );
    QCOMPARE( output.toJson(), json );
    const OutputParameter copy { output };
    QVERIFY( !copy.getQueued() );
    QVERIFY( !copy.getLocked() );
    QCOMPARE( copy.getMonteCarloResults(), results );

    // Only changes are signalled
    output.setQueued( true );
    QCOMPARE( lockedSpy.count(), 1 );
    QCOMPARE( statusSpy.count(), 1 );

    // No longer queued: the results are still there
    output.setQueued( false );
    QVERIFY( !output.getQueued() );
    QVERIFY( !output.getLocked() );
    QCOMPARE( output.getMonteCarloResults(), results );
    QCOMPARE( lockedSpy.count(), 2 );
    QCOMPARE( statusSpy.count(), 2 );

    // Started: it stays locked, but isn't queued anymore and has no results
    output.setQueued( true );
    output.startMonteCarlo();
    QVERIFY( !output.getQueued() );
    QVERIFY( output.getLocked() );
    QVERIFY( output.getRunning() );
    QCOMPARE( output.getMonteCarloResults().at( 4 ), QString() );
    QVERIFY( finishedSpy.wait( 30000 ) );
    QVERIFY( !output.getLocked() );
    QCOMPARE( output.getMonteCarloResults(), results );
}


void tst_outputparameter::destructor_stopsRunningSimulation_data() {
    QTest::addColumn<bool>( "waitForThread" );
    QTest::newRow( "directly after the start" ) << false;
    QTest::newRow( "while running" ) << true;
}


void tst_outputparameter::destructor_stopsRunningSimulation() {
    // The destructor must stop the simulation and wait for its thread, which
    // uses the members of the OutputParameter. Waiting until the simulation
    // converges would freeze the application.
    QFETCH( bool, waitForThread );

    // A simulation that takes long enough to destroy the object while it runs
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

    QVERIFY( addInput( "X1", 0., 1. ) );
    auto output = std::make_unique<OutputParameter>();
    output->setFormula( "X1" );
    output->compile();
    QVERIFY( output->getValid() );

    // The simulation thread emits lockedChanged() when it starts and as its
    // last step. Without a context object the lambda is called in that thread,
    // while the destructor waits for it. The last call gets the final status.
    QString finalStatus {};
    const OutputParameter *pointer { output.get() };
    connect(
        pointer,
        &OutputParameter::lockedChanged,
        [ &finalStatus, pointer ]() {
            finalStatus = pointer->getMonteCarloStatus();
        }
    );

    output->startMonteCarlo();
    if ( waitForThread ) {
        QTRY_COMPARE_WITH_TIMEOUT(
            output->getMonteCarloStatus(),
            QString( "Monte Carlo Simulation running" ),
            10000
        );
    }
    output.reset();

    QVERIFY2(
        finalStatus.startsWith( "Stopped after" ),
        qPrintable( finalStatus )
    );
}


QTEST_MAIN( tst_outputparameter )
#include "tst_outputparameter.moc"
