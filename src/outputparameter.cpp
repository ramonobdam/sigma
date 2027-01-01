// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "distribution.h"
#include "mathconstants.h"
#include "outputparameter.h"
#include "settings.h"
#include "stringutils.h"
#include <third_party/Eigen/Dense>
#include <QRegularExpression>
#include <QSet>
#include <QUuid>
#include <QtAssert>
#include <QtLogging>
#include <QtMinMax>
#include <algorithm>
#include <cmath>
#include <deque>


ModelControl<OutputParameter *> OutputParameter::mOutputModel = {};


OutputParameter::OutputParameter( QObject *parent )
    :   Parameter { parent },
        mFormula {},
        mConfidence { sDefaultConfidence },
        mError {},
        mComponents {},
        mMonteCarloRunning { false },
        mQueued { false },
        mMonteCarlo { MonteCarlo( this ) },
        mLatentCorrelation {}
{
    setNominalValue( MathConstants::nan );
    createConnections();
}


OutputParameter::OutputParameter( const OutputParameter &op )
    :   Parameter { op },
        mFormula { op.getFormula() },
        mConfidence { op.getConfidence() },
        mError { op.getError() },
        mComponents { op.getComponents() },
        mMonteCarloRunning { false },       // Not copied
        mQueued { false },                  // Not copied
        mMonteCarlo { op.getMonteCarlo() },
        mLatentCorrelation { op.getLatentCorrelation() }
{
    mMonteCarlo.setOutputParameter( this );
    createConnections();
}


OutputParameter::~OutputParameter() {
    // Stop a running simulation and wait for its thread, which uses the members
    // of this object. This can't be left to the destructor of mMonteCarlo: the
    // members declared after it are already destroyed by then.
    mMonteCarlo.stop();
    mMonteCarlo.wait();
}


OutputParameter & OutputParameter::operator= ( const OutputParameter &op ) {
    if ( this != &op ) {
        Parameter::operator=( op );
        setFormula( op.getFormula() );
        setConfidence( op.getConfidence() );
        setError( op.getError() );
        setComponents( op.getComponents() );
        setMonteCarlo( op.getMonteCarlo() );
        setLatentCorrelation( op.getLatentCorrelation() );
        mMonteCarlo.setOutputParameter( this );
        createConnections();
    }

    return *this;
}


bool OutputParameter::operator== ( const OutputParameter &op ) const {
    // Two OutputParameters are considered equal when their numerical output
    // results are the same.
    // So their name and unit can be different.
    return ( mFormula == op.getFormula() && mConfidence == op.getConfidence() );
}


bool OutputParameter::operator!= ( const OutputParameter &op ) const {
    return !( *this == op );
}


DataType OutputParameter::OutputParameter::dataType() const {
    return DataType::OutputParameter;
}


Eigen::MatrixXd OutputParameter::getLatentCorrelation() const {
    return mLatentCorrelation;
}


MonteCarlo OutputParameter::getMonteCarlo() const {
    if ( getRunning() ) {
        // The simulation thread changes the results: they can't be copied
        return MonteCarlo {};
    }
    return mMonteCarlo;
}


OutputParameter * OutputParameter::appendToModel() {
    // Append this OutputParameter to the model if the name is valid
    return insertIntoModel( mOutputModel.rowCount() );
}


QJsonArray OutputParameter::componentsToJson() const {
    QJsonArray componentsArray {};
    for ( int row { 0 }; row < mComponents.size(); ++row ) {
        const UncertaintyComponent &component { mComponents.at( row ) };
        QJsonObject json {};
        json[ sIdInputParameterString ] =
            component.getInputParameterId().toString();
        json[ sSensitivityString ] = numberToJson( component.getSensitivity() );
        json[ sComponentString ] =
            numberToJson( component.getComponentValue() );
        json[ sVarianceContributionString ] =
            numberToJson( getComponentContribution( row ) );
        json[ sCorrelationContributionString ] =
            numberToJson( getCorrelationContribution( row ) );
        json[ sTotalContributionString ] =
            numberToJson( getTotalContribution( row ) );
        componentsArray.append( json );
    }
    return componentsArray;
}


QJsonObject OutputParameter::resultsToJson() const {
    QJsonObject json {};
    json[ sValidString ] = getValid();
    json[ sErrorString ] = getError();
    if ( getValid() ) {
        json[ sEstimateString ] = numberToJson( getNominalValue() );
        json[ sStandardUncertaintyString ] =
            numberToJson( getCombinedStdUncertainty() );
        json[ sEffectiveDOFString ] = numberToJson( getEffectiveDOF() );
        json[ sCoverageFactorString ] = numberToJson( getCoverageFactor() );
        json[ sExpandedUncertaintyString ] =
            numberToJson( getExpandedUncertainty() );
        json[ sComponentsString ] = componentsToJson();
    }
    return json;
}


QJsonObject OutputParameter::toJson() const {
    QJsonObject json {};
    json[ sIdString ] = getId().toString();
    json[ sNameString ] = getName();
    json[ sUnitString ] = getUnit();
    json[ sFormulaString ] = getFormula();
    json[ sConfidenceString] = getConfidence();
    json[ sMonteCarloString ] = mMonteCarlo.toJson();
    return json;
}


QList<UncertaintyComponent> OutputParameter::getComponents() const {
    return mComponents;
}


QList<double> OutputParameter::getHistogramValues() const {
    return mMonteCarlo.getHistogramValues();
}


QString OutputParameter::componentsToCSVString() const {
    // Add title and header labels
    QString componentsString {
        sUncertaintyComponentsHeaderString + getName() + ":"
    };
    QString result {};
    result += StringUtils::addQuotes( componentsString ) + StringUtils::endl;
    result += UncertaintyComponent::headerLabels.join(
                  StringUtils::csvSeparator
              ) +
              StringUtils::endl;

    // Add a data row for each component
    qsizetype rows { mComponents.size() };
    for ( int row { 0 }; row < rows; ++row ) {
        UncertaintyComponent *component { getComponent( row ) };
        if ( component ) {
            int columns {
                static_cast<int>( UncertaintyComponent::headerLabels.size() )
            };

            // The first columns contain component data
            for ( int column { 0 }; column < columns - 3; ++column ) {
                QVariant var { component->get( column, true ) };
                result += var.toString() + StringUtils::csvSeparator;
            }

            // The last 3 columns with contribution percentages depend on the
            // combined standard uncertainty of the OutputParameter
            for ( int column { columns - 3 }; column < columns; ++column ) {
                result += getContributionAsString( row, column );
                if ( column < columns - 1 ) {
                    result += StringUtils::csvSeparator;
                }
            }
            result += StringUtils::endl;
        }
    }

    return result;
}


QString OutputParameter::getComponentContributionAsString( int row ) const {
    double contri { getComponentContribution( row ) };
    return StringUtils::contributionToPercentageString( contri );
}


QString OutputParameter::getContributionAsString( int row, int column ) const {
    double contri { getContribution( row, column )};
    return StringUtils::contributionToPercentageString( contri );
}


QString OutputParameter::getCorrelationContributionAsString( int row ) const {
    double contri { getCorrelationContribution( row ) };
    return StringUtils::contributionToPercentageString( contri );
}


QString OutputParameter::getTotalContributionAsString( int row ) const {
    double contri { getTotalContribution( row ) };
    return StringUtils::contributionToPercentageString( contri );;
}


QString OutputParameter::histogramToCSVString() const {
    return mMonteCarlo.histogramToCSVString();
}


QString OutputParameter::resultsToCSVString() const {
    QStringList results { getResults( true ) };
    return results.join( StringUtils::csvSeparator );
}


QString OutputParameter::toCSVString() const {
    QStringList results {};
    for ( int column { 0 }; column < columnCount(); ++column ) {
        results.append( get( column, true ).toString() );
    }
    return results.join( StringUtils::csvSeparator );
}


QStringList OutputParameter::getMonteCarloResults( bool csvMode ) const {
    QStringList results {};
    results.fill( "", MonteCarlo::headerLabels.size() );
    if ( mValid ) {
        results[ 0 ] = getName( csvMode );
        results[ 1 ] = getUnit( csvMode );
        results[ 2 ] = getMonteCarloStatus( csvMode );
        if ( !getRunning() && mMonteCarlo.getValid() ) {
            results[ 3 ] = mMonteCarlo.getNumericalToleranceAsString();
            results[ 4 ] = mMonteCarlo.getMeanAsString( csvMode );
            results[ 5 ] = mMonteCarlo.getStdDeviationAsString( csvMode );
            results[ 6 ] = mMonteCarlo.getExpandedUncertaintyAsString( csvMode);
            results[ 7 ] = getConfidenceAsString();
        }
    }
    return results;
}


QStringList OutputParameter::getResults( bool csvMode ) const {
    QStringList results {};
    results.fill( "", resultLabels.size() );
    if ( mValid ) {
        results[ 0 ] = getName( csvMode );
        results[ 1 ] = getUnit( csvMode );
        results[ 2 ] = getNominalValueAsString( csvMode );
        results[ 3 ] = getCombinedStdUncertaintyAsString( csvMode );
        results[ 4 ] = getEffectiveDOFAsString( csvMode );
        results[ 5 ] = getCoverageFactorAsString( csvMode );
        results[ 6 ] = getExpandedUncertaintyAsString( csvMode );
        results[ 7 ] = getConfidenceAsString();
    }
    return results;
}


QVariant OutputParameter::get( int column, bool csvMode ) const {
    switch( column ) {
        case 0:
            return QVariant( getName( csvMode ) );
        case 1:
            return QVariant( getFormula( csvMode ) );
        case 2:
            return QVariant( getUnit( csvMode ) );
        case 3:
            return QVariant( getConfidenceAsString() );
        case 4:
            return QVariant( getError( csvMode ) );
        case 5:
            return QVariant( getValid() );
        default:
            return QVariant();
    }
}


QVariant OutputParameter::getResult( int column, bool csvMode ) const {
    switch( column ) {
        case 0:
            return getName( csvMode );
        case 1:
            return getUnit( csvMode );
        case 2:
            return getNominalValueAsString( csvMode );
        case 3:
            return getCombinedStdUncertaintyAsString( csvMode );
        case 4:
            return getEffectiveDOFAsString( csvMode );
        case 5:
            return getCoverageFactorAsString( csvMode );
        case 6:
            return getExpandedUncertaintyAsString( csvMode );
        case 7:
            return getConfidenceAsString();
        default:
            return QVariant();
    }
}


QVariant OutputParameter::headerData( int column ) const {
    if ( column >= 0 && column < headerLabels.size() ) {
        return headerLabels[ column ];
    }
    return QVariant();
}


UncertaintyComponent * OutputParameter::getComponent( int row ) const {
    if ( row >= 0 && row < getNumberOfComponents() ) {
        return const_cast<UncertaintyComponent *> ( &mComponents[ row ] );
    }
    return nullptr;
}


bool OutputParameter::getLocked() const {
    return getRunning() || mQueued;
}


bool OutputParameter::getQueued() const {
    return mQueued;
}


bool OutputParameter::getRunning() const {
    return mLocked || mMonteCarloRunning;
}


bool OutputParameter::getMonteCarloSampleExportError() const {
    return mMonteCarlo.getSampleExportError();
}


bool OutputParameter::getMonteCarloSamplesExported() const {
    return mMonteCarlo.getSamplesExported();
}


QString OutputParameter::getMonteCarloSampleExportMessage() const {
    return mMonteCarlo.getSampleExportMessage();
}


QString OutputParameter::getMonteCarloStatus( bool csvMode ) const {
    if ( mQueued ) {
        return csvMode ? StringUtils::addQuotes( sQueuedString ) :
                         QString( sQueuedString );
    }
    return mMonteCarlo.getStatus( csvMode );
}


bool OutputParameter::getMonteCarloValid() const {
    return mMonteCarlo.getValid();
}


bool OutputParameter::isInputParameterReferenced( const QUuid &id ) const {
    if ( !id.isNull() ) {
        for ( const UncertaintyComponent &component : mComponents ) {
            if ( component.getInputParameterId() == id )  {
                return true;
            }
        }
    }
    return false;
}


double OutputParameter::getCombinedStdUncertainty() const {
    // NaN when the sensitivity of a component that contributes is undefined
    double combinedUncertainty { 0. };
    for ( const UncertaintyComponent &component : mComponents ) {
        // Constants (the distribution none or a standard uncertainty of 0)
        // don't contribute to the combined uncertainty
        if ( component.getContributes() ) {
            combinedUncertainty += std::pow( component.getComponentValue(), 2 );
            combinedUncertainty += component.getCorrelationValue();
        }
    }
    return std::sqrt( combinedUncertainty );
}


double OutputParameter::getComponentContribution( int row ) const {
    // The coefficient of contribution needs to be calculated based
    // on the combined uncertainty of all components. This term gives the
    // relative contribution due to the variance only.
    UncertaintyComponent *component { getComponent( row ) };
    if ( component ) {
        return (
            std::pow( component->getComponentValue(), 2 )
            /
            std::pow( getCombinedStdUncertainty(), 2 )
        );
    }
    return 0.;
}


double OutputParameter::getContribution( int row, int column ) const {
    // Return the contributions for the last 3 columns of the uncertainty
    // components table
    if ( column == UncertaintyComponent::headerLabels.size() - 3 ) {
        return getComponentContribution( row );
    }
    else if ( column == UncertaintyComponent::headerLabels.size() - 2 ) {
        return getCorrelationContribution( row );
    }
    else if ( column == UncertaintyComponent::headerLabels.size() - 1 ) {
        return getTotalContribution( row );
    }
    return 0.;
}


double OutputParameter::getCorrelationContribution( int row ) const {
    // The coefficient of contribution needs to be calculated based
    // on the combined uncertainty of all components. This term gives the
    // contribution due to the correlations of this component and can be
    // negative.
    UncertaintyComponent *component { getComponent( row ) };
    if ( component ) {
        return (
            component->getCorrelationValue() /
            std::pow( getCombinedStdUncertainty(), 2 )
        );
    }
    return 0.;
}


double OutputParameter::getCoverageFactor() const {
    // The coverage factor is the Student's t quantile for the effective DOF
    // (also non-integer) such that the interval [-k, k] contains the fraction
    // 'confidence' of the distribution (JCGM 100:2008 G.4.1) [-]
    const double DOF { getEffectiveDOF() };
    const double confidence { getConfidence() };
    if ( std::isnan( DOF ) ) {
        // The combined uncertainty is undefined
        return MathConstants::nan;
    }
    if ( DOF > 0. && confidence >= 0. && confidence < 1. ) {
        return Distribution::coverageFactor( confidence, DOF );
    }
    return 0.;
}


double OutputParameter::getExpandedUncertainty() const {
    return getCoverageFactor() * getCombinedStdUncertainty();
}


double OutputParameter::getHistogramXMax() const {
    return mMonteCarlo.getHistogramXMax();
}


double OutputParameter::getHistogramXMin() const {
    return mMonteCarlo.getHistogramXMin();
}


double OutputParameter::getHistogramYMax() const {
    return mMonteCarlo.getHistogramYMax();
}


double OutputParameter::getMonteCarloConvergenceFactor() const {
    return mMonteCarlo.getConvergenceFactor();
}


double OutputParameter::getTotalContribution( int row ) const {
    return getComponentContribution( row ) + getCorrelationContribution( row );
}


int OutputParameter::columnCount() const {
    return headerLabels.size();
}


double OutputParameter::getEffectiveDOF() const {
    // Calculate the effective degrees of freedom using the Welch-Satterthwaite
    // formula (JCGM 100:2008 G.4.1), extended for correlated input parameters
    // by the 'Welch-Satterthwaite Relation for Correlated Errors' (H. Castrup).
    // NaN when the combined uncertainty is undefined.
    const double combinedUncertainty { getCombinedStdUncertainty() };
    if ( std::isnan( combinedUncertainty ) ) {
        return MathConstants::nan;
    }
    double numerator { std::pow( combinedUncertainty, 4 ) };
    double denominator { 0. };

    // Sum the denominator terms
    for ( const UncertaintyComponent &component : mComponents ) {
        denominator += component.getWelchSatterthwaiteTerms();
    }

    // Calculate the effective DOF
    if ( denominator > 0. ) {
        double effectiveDOF { numerator / denominator };
        // Values that cannot be represented by an int are considered infinite
        if ( effectiveDOF >= static_cast<double>( MathConstants::maxInt ) ) {
            return MathConstants::maxInfinity;
        }
        if ( !Settings::getTruncateEffectiveDOF() ) {
            return effectiveDOF;
        }

        // Truncate to the next lower integer (JCGM 100:2008 G.4.1 note 1).
        // With negative correlations, the effective DOF can be below 1 (and
        // would be truncated to 0, giving a coverage factor of 0). It's limited
        // to 1 instead. Note that such a low value indicates that the GUM
        // uncertainty framework is not reliable for this output parameter.
        return std::max( std::floor( effectiveDOF ), sMinEffectiveDOF );
    }

    if ( denominator < 0. ) {
        // With negative correlations, the denominator of the extension for
        // correlated input parameters can be negative (for a valid correlation
        // matrix), which is outside the valid domain of the formula. The
        // effective DOF are limited to 1 (with and without truncation) as a
        // conservative value instead of being treated as infinite.
        return sMinEffectiveDOF;
    }

    // Infinite DOF (all input parameters have infinite DOF)
    return MathConstants::maxInfinity;
}


int OutputParameter::getHistogramHigherIndex() const {
    return mMonteCarlo.getHistogramHigherIndex();
}


int OutputParameter::getHistogramLowerIndex() const {
    return mMonteCarlo.getHistogramLowerIndex();
}


int OutputParameter::getNumberOfComponents() const {
    return mComponents.size();
}


std::wstring OutputParameter::getFormulaStdWString() const {
    return mFormula.toStdWString();
}


void OutputParameter::addComponent( const UncertaintyComponent &component ) {
    mComponents.append( component );
}


void OutputParameter::clearComponents() {
    mComponents.clear();
}


void OutputParameter::resetResults( bool resetMonteCarlo ) {
    setNominalValue( MathConstants::nan );
    setError();
    clearComponents();
    if ( resetMonteCarlo ) {
        mMonteCarlo.resetResults();
    }
}


void OutputParameter::resetSymbolValues() {
    for ( UncertaintyComponent &component : mComponents ) {
        component.resetSymbolValue();
    }
}


void OutputParameter::set( int column, const QVariant &value ) {
    switch ( column ) {
        case 0:
            setName( value.toString() );
            break;
        case 1:
            setFormula( value.toString() );
            break;
        case 2:
            setUnit( value.toString() );
            break;
        case 3:
            setConfidence( value.toDouble() );
            break;
    }
}


void OutputParameter::setComponents(
    const QList<UncertaintyComponent> &components
) {
    mComponents = components;
}


void OutputParameter::setError( const QString &error ) {
    mError = error;
}


void OutputParameter::setLatentCorrelation( const Eigen::MatrixXd &rho ) {
    mLatentCorrelation = rho;
}


void OutputParameter::setLocked( bool locked ) {
    mLocked = locked;
    emit lockedChanged();
}


void OutputParameter::setMonteCarlo( const MonteCarlo &monteCarlo ) {
    mMonteCarlo = monteCarlo;
}


void OutputParameter::setQueued( bool queued ) {
    if ( mQueued == queued ) return;

    mQueued = queued;
    emit lockedChanged();
    emit monteCarloStatusChanged();
}


void OutputParameter::startMonteCarlo( const QUrl &sampleExportUrl ) {
    if ( mMonteCarloRunning ) return;

    // Lock the object before the thread starts
    mMonteCarloRunning = true;
    mQueued = false;
    emit lockedChanged();

    // Ignore a stop request that was made after the previous simulation had
    // handled its own
    mMonteCarlo.setRequestStop( false );
    mMonteCarlo.setSampleExportUrl( sampleExportUrl );
    mMonteCarlo.start();
}


void OutputParameter::stopMonteCarlo() {
    mMonteCarlo.stop();
}


void OutputParameter::updateFromJson( const QJsonObject &json ) {
    updateFromJson( json, true );
}


void OutputParameter::updateFromJson(
    const QJsonObject &json,
    bool logErrors
) {
    if ( const QJsonValue v = json[ sIdString ]; v.isString() ) {
        setId( QUuid::fromString( v.toString() ) );
    }
    if ( const QJsonValue v = json[ sNameString ]; v.isString() ) {
        setName( v.toString() );
    }
    if ( const QJsonValue v = json[ sUnitString ]; v.isString() ) {
        setUnit( v.toString() );
    }
    if ( const QJsonValue v = json[ sFormulaString ]; v.isString() ) {
        setFormula( v.toString() );
    }
    if ( const QJsonValue v = json[ sConfidenceString ]; v.isDouble() ) {
        setConfidence( v.toDouble(), logErrors );
    }
    if ( const QJsonValue v = json[ sMonteCarloString ]; v.isObject() ) {
        MonteCarlo monteCarlo { MonteCarlo::fromJson( v.toObject() ) };
        setMonteCarlo( monteCarlo );
    }
}

QString OutputParameter::getConfidenceAsString() const {
    return QString::number( mConfidence * 100., 'f', 1 ) + "%";
}


QString OutputParameter::getError( bool csvMode ) const {
    return csvMode ? StringUtils::addQuotes( mError ) : mError;
}


QString OutputParameter::getFormula( bool csvMode ) const {
    return csvMode ? StringUtils::addQuotes( mFormula ) : mFormula;
}


QString OutputParameter::getNominalValueAsString( bool csvMode ) const {
    // Convert possible inf and nan using conversion to std::string
    const int precision = {
        csvMode ? Settings::getCSVPrecision() : Settings::getDisplayPrecision()
    };

    std::string stdStringVersion { std::to_string( mNominalValue ) };
    QString ret { QString::fromStdString( stdStringVersion ) };
    if ( std::isfinite( getNominalValue() ) ) {
        ret = StringUtils::doubleToString( getNominalValue(), precision );
    }
    return ret;
}


double OutputParameter::getConfidence() const {
    return mConfidence;
}


void OutputParameter::compile( bool resetMonteCarlo ) {
    resetResults( resetMonteCarlo );
    bool valid { true };
    expression_t expression {};

    // Make sure that the expression (i.e. measurement formula) is not empty.
    if ( mFormula.size() == 0 ) {
        setError( sEmptyExpressionString );
        valid = false;
    }

    if ( valid ) {
        // Try to compile the expression.
        static QRegularExpression re = QRegularExpression( sRegExErrorReplace );
        expression.register_symbol_table( InputParameter::getSymbolTable() );
        if ( !parser.compile(mFormula.toStdWString(), expression ) ) {
            // Compilation error
            QString errorString {};
            errorString = QString::fromStdWString( parser.error() );
            errorString = errorString.mid( sErrorCodeLength );
            errorString.replace( re, "" );
            setError( errorString );
            valid = false;
        }
    }

    if ( valid ) {
        // The expression successfully compiled.
        setNominalValue( expression.value() );
        if ( !std::isfinite( getNominalValue() ) ) {
            // The nominal value is invalid.
            setError( sInvalidNominalString + getNominalValueAsString() );
            valid = false;
        }

        // Store the components.
        std::deque<symbol_t> variables {};
        parser.dec().symbols( variables );

        for ( auto &variable: variables ) {
            QString inputName { QString::fromStdWString( variable.first ) };
            InputParameter *inputParameter {
                InputParameter::getByName( inputName )
            };
            if ( inputParameter ) {
                UncertaintyComponent component {
                    UncertaintyComponent( inputParameter )
                };
                if ( valid ) {
                    // Calculate the sensitivity coefficient (i.e. the partial
                    // derivative)
                    bool validSensitivity { true };

                    // Obtain the component values to evaluate and the stepsize
                    QList<double> evaluationValues {
                        component.getEvaluationValues()
                    };
                    double stepSize {
                        ( evaluationValues[1] - evaluationValues[2] ) / 2.
                    };

                    // Calculate the output parameter values by setting the
                    // symbol value to the evaluation values
                    QList<double> outputValues {};
                    for ( double &value : evaluationValues ) {
                        component.setSymbolValue( value );
                        double outputValue { expression.value() };
                        if ( std::isfinite( outputValue ) ) {
                            // The output value is finite, so valid
                            outputValues.append( outputValue );
                        }
                        else {
                            // The output value is not valid, so stop
                            validSensitivity = false;
                            break;
                        }
                    }
                    if ( validSensitivity ) {
                        component.calculateSensitivity(
                            stepSize,
                            outputValues
                        );
                    }
                    else {
                        // The partial derivative is undefined at the input
                        // estimate: the results that depend on it as well
                        component.setSentitivity( MathConstants::nan );
                    }
                    // Set the symbol value back to its nominal value
                    component.resetSymbolValue();
                }
                addComponent( component );
            }
        }

        qsizetype n { mComponents.size() };
        if ( valid && n > 0 ) {
            // Valid and at least one input parameter detected
            setError( sValidExpressionString + getVariables() );

            // Set latent correlation matrix
            mLatentCorrelation = Eigen::MatrixXd::Identity( n, n );

            // Determine the correlations between the components
            for ( int i { 0 }; i < n; ++i ) {
                InputParameter *paramI { mComponents[ i ].getInputParameter() };
                for ( int j { 0 }; j < n; ++j ) {
                    if ( i != j ) {
                        InputParameter *paramJ {
                            mComponents[ j ].getInputParameter()
                        };
                        Correlation *correlation {
                            Correlation::getCorrelation(
                                paramI->getId(),
                                paramJ->getId()
                            )
                        };
                        if ( correlation ) {
                            // Correlation is defined, store pointer to the
                            // component
                            mComponents[ i ].addCorrelatedComponent(
                                &mComponents[ j ]
                            );

                            double c { correlation->getCorrelation() };
                            // The interpretation of the entered correlation
                            // depends only on the pair of input parameters:
                            // - Both normal: the Pearson correlation of the
                            //   inputs equals the latent correlation, so the
                            //   entered correlation is used as Pearson
                            //   correlation (as in the GUM framework).
                            // - Otherwise: the entered correlation is
                            //   interpreted as Spearman rank correlation,
                            //   which is invariant under the inverse CDF
                            //   mapping, and converted to the latent
                            //   (Pearson) correlation using
                            //   Pearson = 2 * sin( pi * Spearman / 6 )
                            const bool bothNormal {
                                Distribution::isNormal(
                                    paramI->getDistribution(),
                                    paramI->getDOFInfinite()
                                ) &&
                                Distribution::isNormal(
                                    paramJ->getDistribution(),
                                    paramJ->getDOFInfinite()
                                )
                            };
                            if ( !bothNormal ) {
                                c = 2. * std::sin( MathConstants::pi * c / 6. );
                            }

                            // Set latent correlation matrix
                            mLatentCorrelation( i , j ) = c;
                        }
                    }
                }
            }
        }
        else if ( valid ) {
            // Valid but no input parameters detected.
            setError( sNoInputParametersString );
        }
    }

    setValid( valid );
}


void OutputParameter::setConfidence( double confidence, bool logErrors ) {
    bool wasCorrected { false };
    mConfidence = correctedConfidence( confidence, wasCorrected );
    if ( wasCorrected && logErrors ) {
        int precison { Settings::getDefaultDisplayPrecision() };
        qCritical().noquote() << sInvalidConfidenceString.arg(
            StringUtils::doubleToString( confidence, precison ),
            StringUtils::doubleToString( mConfidence, precison )
        );
    }
}


void OutputParameter::setFormula( const QString &formula ) {
    mFormula = formula.trimmed();
}


void OutputParameter::setToSelected() {
    const OutputParameter *parameter { mOutputModel.getSelected() };
    if ( parameter ) {
        *this = *parameter;
    }
}


ModelControl<OutputParameter *> * OutputParameter::getOutputModel() {
    return &mOutputModel;
}


OutputParameter OutputParameter::fromJson(
    const QJsonObject &json,
    bool appendToModel,
    QObject *parent,
    bool logErrors
) {
    OutputParameter parameter { OutputParameter( parent ) };
    parameter.updateFromJson( json, logErrors );

    if ( appendToModel ) {
        parameter.compile( false );
        parameter.appendToModel();
    }

    return parameter;
}


QJsonArray OutputParameter::acceptedFromJson(
    const QJsonArray &jsonArray,
    bool logErrors
) {
    // Uses the same check as insertIntoModel(), with the names of the
    // accepted output parameters instead of the names in the model
    QSet<QString> acceptedNames {};     // Lower case
    QSet<QUuid> acceptedIds {};
    QJsonArray accepted {};
    for ( const QJsonValue &value : jsonArray ) {
        const QJsonObject json { value.toObject() };
        const OutputParameter parameter {
            fromJson( json, false, nullptr, logErrors )
        };
        const QString name { parameter.getName() };
        if ( !nameIsValid( name, acceptedNames.contains( name.toLower() ) ) ) {
            if ( logErrors ) {
                qCritical().noquote() << sInsertErrorString.arg( name );
            }
            continue;
        }
        acceptedNames.insert( name.toLower() );

        // Without 'Id' in the accepted JSON, the object that is created from
        // it gets a new id
        const bool duplicateId { acceptedIds.contains( parameter.getId() ) };
        if ( duplicateId && logErrors ) {
            qCritical().noquote() <<
                sDuplicateIdString.arg( parameter.getName() );
        }
        acceptedIds.insert( parameter.getId() );

        QJsonObject acceptedJson { parameter.toJson() };
        if ( duplicateId || !json[ sIdString ].isString() ) {
            acceptedJson.remove( sIdString );
        }
        accepted.append( acceptedJson );
    }
    return accepted;
}


OutputParameter * OutputParameter::getByName( const QString &name ) {
    return mOutputModel.getByName( name );
}


OutputParameter * OutputParameter::getById( const QUuid &id ) {
    return mOutputModel.getById( id );
}


OutputParameter * OutputParameter::getSelected() {
    return mOutputModel.getSelected();
}

QJsonArray OutputParameter::parametersToJson( bool withResults ) {
    QJsonArray paramArray {};
    for ( const OutputParameter *parameter : getAll() ) {
        QJsonObject json { parameter->toJson() };
        if ( withResults ) {
            json[ sResultsString ] = parameter->resultsToJson();
        }
        paramArray.append( json );
    }
    return paramArray;
}


QJsonObject OutputParameter::currentJson( const QUuid &id ) {
    OutputParameter *parameter { getById( id ) };
    return parameter ? parameter->toJson() : QJsonObject {};
}


const QList<OutputParameter *> & OutputParameter::getAll() {
    return mOutputModel.getAllRows();
}


QString OutputParameter::parametersToCSVString() {
    QString result {};
    // Add title, header labels and OutputParameter data
    result += sOutputParametersHeaderString + StringUtils::endl;
    result += headerLabels.join( StringUtils::csvSeparator ) +
              StringUtils::endl;
    for ( OutputParameter *parameter : getAll() ) {
        if ( parameter) {
            result += parameter->toCSVString() + StringUtils::endl;
        }
    }
    result += StringUtils::endl;

    // Add title, header labels and combined uncertainty for each valid
    // OutputParameter
    result += sCombinedUncertaintyHeaderString + StringUtils::endl;
    result += resultLabels.join( StringUtils::csvSeparator ) +
              StringUtils::endl;
    for ( const OutputParameter *parameter : getAll() ) {
        if ( parameter && parameter->getValid() ) {
            result += parameter->resultsToCSVString() + StringUtils::endl;
        }
    }
    result += StringUtils::endl;

    // Add the components for each valid OutputParameter. This already includes
    // a title and header labels
    for ( const OutputParameter *parameter : getAll() ) {
        if ( parameter && parameter->getValid() ) {
            result += parameter->componentsToCSVString() + StringUtils::endl;
        }
    }

    // Add title, header labels and Monte Carlo simulation results for each
    // valid OutputParameter
    result += sMonteCarloHeaderString + StringUtils::endl;
    result += MonteCarlo::headerLabels.join( StringUtils::csvSeparator ) +
              StringUtils::endl;
    for ( const OutputParameter *parameter : getAll() ) {
        if ( parameter && parameter->getValid() ) {
            QStringList mcResults { parameter->getMonteCarloResults( true ) };
            result += mcResults.join( StringUtils::csvSeparator ) +
                      StringUtils::endl;
        }
    }
    result += StringUtils::endl;

    // Add title, header labels and histogram data for each valid
    // OutputParameter
    for ( const OutputParameter *parameter : getAll() ) {
        if ( parameter && parameter->getValid() ) {
            QString histogramString { parameter->histogramToCSVString() };
            if ( histogramString.size() > 0 ) {
                result += histogramString + StringUtils::endl;
            }
        }
    }

    return result;
}


QUuid OutputParameter::getSelectedId() {
    return mOutputModel.getSelectedId();
}


bool OutputParameter::remove( const QUuid &id ) {
    bool parameterRemoved { mOutputModel.removeById( id ) };
    Q_ASSERT_X(
        parameterRemoved,
        "OutputParameter::remove",
        "Parameter could not be removed"
    );
    return parameterRemoved;
}


bool OutputParameter::selectRowByName( const QString &name ) {
    OutputParameter *parameter { mOutputModel.getByName( name ) };
    if ( parameter ) {
        int row { getRowIndex( parameter->getId() ) };
        if ( row >= 0 ) {
            mOutputModel.selectRow( row );
            return true;
        }
    }
    return false;
}


bool OutputParameter::update( const QUuid &id, OutputParameter *parameter ) {
    // The new name has to be valid (unique) or equal to the original parameter
    OutputParameter *originalParameter { getById( id )};
    Q_ASSERT_X(
        originalParameter,
        "OutputParameter::update",
        "Original parameter not found"
    );
    if (
        parameter &&
        originalParameter &&
        (
            validName( parameter->getName(), false ) ||
            (
                parameter->getName().toLower() ==
                originalParameter->getName().toLower()
            )
        )
    ) {
        bool parameterUpdated = mOutputModel.updateById( id, *parameter );
        Q_ASSERT_X(
            parameterUpdated,
            "OutputParameter::update",
            "Parameter could not be updated"
        );
        return parameterUpdated;
    }
    qCritical().noquote() << sUpdateErrorString.arg(
        parameter ? parameter->getName() : QString()
    );
    return false;
}


bool OutputParameter::validName(
    const QString &name,
    bool checkCurrentSelection
) {
    // The name has to be unique or equal to the current selected parameter when
    // checkCurrentSelection = true
    if ( checkCurrentSelection && mOutputModel.nameIsSelected( name ) ) {
        return true;
    }
    return nameIsValid( name, mOutputModel.nameIsPresent( name ) );
}


int OutputParameter::getRowIndex( const QUuid &id ) {
    return mOutputModel.getRowIndex( id );
}


int OutputParameter::getSelectedRow() {
    return mOutputModel.selectedRow();
}


void OutputParameter::applyDiff( const JsonDiff &diff ) {
    if ( diff.after.isEmpty() ) {
        // Target state is empty — remove from model
        bool parameterRemoved { remove( diff.objectId ) };
        Q_ASSERT_X(
            parameterRemoved,
            "OutputParameter::applyDiff",
            "After empty - Parameter could not be removed"
        );
        Q_UNUSED( parameterRemoved )    // Only checked in debug builds
    } else if ( diff.before.isEmpty() ) {
        // Before state is empty — insert in the previous position
        OutputParameter parameter { fromJson( diff.after, false ) };
        bool parameterInserted = parameter.insertIntoModel( diff.row );
        Q_ASSERT_X(
            parameterInserted,
            "OutputParameter::applyDiff",
            "Before empty - Parameter could not be inserted"
        );
        Q_UNUSED( parameterInserted )    // Only checked in debug builds
    } else {
        // Update the existing parameter in the model
        OutputParameter afterParam { *( getById( diff.objectId ) ) };
        afterParam.updateFromJson( diff.after );
        bool parameterUpdated { update( diff.objectId, &afterParam ) };
        Q_ASSERT_X(
            parameterUpdated,
            "OutputParameter::applyDiff",
            "Update - Parameter could not be updated"
        );
        Q_UNUSED( parameterUpdated )    // Only checked in debug builds
    }
}


void OutputParameter::clearModel() {
    mOutputModel.clear();
}


void OutputParameter::parametersFromJson(
    const QJsonArray &jsonArray,
    QObject *parent
) {
    for ( const QJsonValue &parameter : jsonArray ) {
        fromJson( parameter.toObject(), true, parent );
    }
}


void OutputParameter::onDisplayPrecisionChanged() {
    mOutputModel.emitAllDataChanged();
}


void OutputParameter::recompileAllExpressions( bool resetMonteCarlo ) {
    const QList<OutputParameter *> &params { mOutputModel.getAllRows() };
    for ( OutputParameter *parameter : params ) {
        parameter->compile( resetMonteCarlo );
        mOutputModel.emitIdChanged( parameter->getId() );
    }
}


void OutputParameter::setCollectVariables( bool collect ) {
    parser.dec().collect_variables() = collect;
}


void OutputParameter::notifyLockedChanged() {
    mOutputModel.emitLockedChanged();
}


OutputParameter * OutputParameter::insertIntoModel( int row ) {
    // Insert this OutputParameter into the model at row if the name is valid
    if ( validName( mName ) ) {
        const int boundedRow { qBound( 0, row, mOutputModel.rowCount() ) };
        return mOutputModel.insertRow( boundedRow, *this );
    }
    qCritical().noquote() << sInsertErrorString.arg( mName );
    return nullptr;
}


QString OutputParameter::getCombinedStdUncertaintyAsString(
    bool csvMode
) const {
    const int precision = {
        csvMode ? Settings::getCSVPrecision() : Settings::getDisplayPrecision()
    };

    const double uncertainty { getCombinedStdUncertainty() };
    if ( !std::isfinite( uncertainty ) ) {
        return StringUtils::noValue;
    }
    return StringUtils::doubleToString( uncertainty, precision );
}


QString OutputParameter::getCoverageFactorAsString( bool csvMode ) const {
    const int precision = {
        csvMode ? Settings::getCSVPrecision() : Settings::getDisplayPrecision()
    };

    const double factor { getCoverageFactor() };
    if ( !std::isfinite( factor ) ) {
        return StringUtils::noValue;
    }
    return StringUtils::doubleToString( factor, precision );
}


QString OutputParameter::getEffectiveDOFAsString( bool csvMode ) const {
    const double DOF { getEffectiveDOF() };
    if ( std::isnan( DOF ) ) {
        return StringUtils::noValue;
    }
    if ( std::isinf( DOF ) ) {
        return StringUtils::infinite;
    }
    if ( Settings::getTruncateEffectiveDOF() ) {
        return QString::number( DOF, 'f', 0 );
    }
    const int precision = {
        csvMode ? Settings::getCSVPrecision() : Settings::getDisplayPrecision()
    };
    return StringUtils::doubleToString( DOF, precision );
}


QString OutputParameter::getExpandedUncertaintyAsString( bool csvMode ) const {
    const int precision = {
        csvMode ? Settings::getCSVPrecision() : Settings::getDisplayPrecision()
    };

    const double uncertainty { getExpandedUncertainty() };
    if ( !std::isfinite( uncertainty ) ) {
        return StringUtils::noValue;
    }
    return QString( "±" ) +
           StringUtils::doubleToString( uncertainty, precision );
}


QString OutputParameter::getVariables() const {
    QStringList variableList {};
    for ( const UncertaintyComponent &component : mComponents ) {
        variableList.append( component.getName() );
    }
    return variableList.join( ", " );
}


void OutputParameter::onMonteCarloFinished() {
    // Release the lock before the results are used
    mMonteCarloRunning = false;
    emit lockedChanged();
    emit monteCarloFinished();
}


void OutputParameter::createConnections() {
    // Connect to the Monte Carlo object. The UniqueConnection flag is used in
    // case the assignment operator is used and the connections already exist.
    connect(
        &mMonteCarlo,
        &MonteCarlo::started,
        this,
        &OutputParameter::monteCarloStarted,
        Qt::UniqueConnection
    );
    connect(
        &mMonteCarlo,
        &MonteCarlo::finished,
        this,
        &OutputParameter::onMonteCarloFinished,
        Qt::UniqueConnection
    );
    connect(
        &mMonteCarlo,
        &MonteCarlo::monteCarloStatusChanged,
        this,
        &OutputParameter::monteCarloStatusChanged,
        Qt::UniqueConnection
    );
    connect(
        &mMonteCarlo,
        &MonteCarlo::convergenceFactorChanged,
        this,
        &OutputParameter::monteCarloConvergenceFactorChanged,
        Qt::UniqueConnection
    );
}


QJsonValue OutputParameter::numberToJson( double value ) {
    if ( std::isfinite( value ) ) {
        return QJsonValue( value );
    }
    return QJsonValue( QJsonValue::Null );
}


double OutputParameter::correctedConfidence(
    double confidence,
    bool &wasCorrected
) {
    // The level of confidence is limited to [sMinConfidence, sMaxConfidence].
    // NaN (e.g. converted from an empty text) is set to the default.
    wasCorrected = true;
    if ( std::isnan( confidence ) ) {
        return sDefaultConfidence;
    }
    if ( confidence < sMinConfidence ) {
        return sMinConfidence;
    }
    if ( confidence > sMaxConfidence ) {
        return sMaxConfidence;
    }
    wasCorrected = false;
    return confidence;
}


double OutputParameter::getMaxConfidence() {
    return sMaxConfidence;
}


double OutputParameter::getMinConfidence() {
    return sMinConfidence;
}


bool OutputParameter::nameIsValid( const QString &name, bool nameIsPresent ) {
    return !nameIsPresent && name.size() > 0;
}
