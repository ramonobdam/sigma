// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "inputcalculator.h"
#include "mathconstants.h"
#include "settings.h"
#include "statistics.h"
#include "stringutils.h"
#include <QRegularExpression>
#include <cmath>


InputCalculator::InputCalculator( QObject *parent )
    :   QObject( parent ),
        mLimitDistributionsModel( getLimitDistributionStrings() ),
        mResult {}
{}


Distribution::Type InputCalculator::getDistribution() const {
    return mResult.distribution;
}


QString InputCalculator::getDOFAsString() const {
    if ( mResult.dofInfinite ) {
        return StringUtils::infinite;
    }
    return QString::number( mResult.dof );
}


QString InputCalculator::getDistributionAsString() const {
    return Distribution::distributionToString( mResult.distribution );
}


QString InputCalculator::getError() const {
    return mResult.error;
}


QString InputCalculator::getEstimateAsString() const {
    return StringUtils::doubleToString(
        mResult.estimate,
        Settings::getDisplayPrecision()
    );
}


QString InputCalculator::getStdUncertaintyAsString() const {
    return StringUtils::doubleToString(
        mResult.stdUncertainty,
        Settings::getDisplayPrecision()
    );
}


QStringListModel * InputCalculator::getLimitDistributionsModel() {
    return &mLimitDistributionsModel;
}


bool InputCalculator::getDOFInfinite() const {
    return mResult.dofInfinite;
}


bool InputCalculator::getFewReadings() const {
    return mResult.valid &&
           mResult.numberOfReadings > 0 &&
           mResult.numberOfReadings < sMinReadingsMonteCarlo;
}


bool InputCalculator::getHasDistribution() const {
    return mResult.hasDistribution;
}


bool InputCalculator::getHasEstimate() const {
    return mResult.hasEstimate;
}


bool InputCalculator::getValid() const {
    return mResult.valid;
}


double InputCalculator::getEstimate() const {
    return mResult.estimate;
}


double InputCalculator::getStdUncertainty() const {
    return mResult.stdUncertainty;
}


int InputCalculator::getDOF() const {
    return mResult.dof;
}


int InputCalculator::getNumberOfReadings() const {
    return mResult.numberOfReadings;
}


void InputCalculator::calculateFromConfidence(
    double expandedUncertainty,
    double confidence
) {
    // The conditions are also true for NaN
    if ( !( expandedUncertainty >= 0. ) ) {
        setError( sInvalidExpandedUncertaintyString );
        return;
    }
    if ( !( confidence > 0. && confidence <= sMaxConfidence ) ) {
        setError(
            QString( sInvalidConfidenceString ).arg( sMaxConfidence * 100. )
        );
        return;
    }

    Result result {};
    result.valid = true;
    result.hasDistribution = true;
    result.stdUncertainty = expandedUncertainty / Distribution::coverageFactor(
        confidence,
        MathConstants::maxInfinity
    );
    result.distribution = Distribution::Type::normal;
    result.dofInfinite = true;
    setResult( result );
}


void InputCalculator::calculateFromExpandedUncertainty(
    double expandedUncertainty,
    double coverageFactor
) {
    // The conditions are also true for NaN
    if ( !( expandedUncertainty >= 0. ) ) {
        setError( sInvalidExpandedUncertaintyString );
        return;
    }
    if ( !( coverageFactor > 0. ) ) {
        setError( sInvalidCoverageFactorString );
        return;
    }

    Result result {};
    result.valid = true;
    result.stdUncertainty = expandedUncertainty / coverageFactor;
    setResult( result );
}


void InputCalculator::calculateFromHalfWidth(
    double halfWidth,
    const QString &distribution
) {
    setHalfWidthResult( halfWidth, distribution, Result {} );
}


void InputCalculator::calculateFromLimits(
    double lowerLimit,
    double upperLimit,
    const QString &distribution
) {
    // This is also true for NaN
    if ( !( upperLimit >= lowerLimit ) ) {
        setError( sInvalidLimitsString );
        return;
    }

    Result result {};
    result.hasEstimate = true;
    result.estimate = ( lowerLimit + upperLimit ) / 2.;
    setHalfWidthResult(
        ( upperLimit - lowerLimit ) / 2.,
        distribution,
        result
    );
}


void InputCalculator::calculateFromReadings( const QString &text ) {
    std::vector<double> readings {};
    QString error {};
    if ( !parseReadings( text, readings, error ) ) {
        setError( error );
        return;
    }

    Result result {};
    result.numberOfReadings = static_cast<int>( readings.size() );
    if ( result.numberOfReadings < sMinReadings ) {
        // No error when nothing has been entered yet
        if ( result.numberOfReadings > 0 ) {
            result.error = QString( sTooFewReadingsString ).arg( sMinReadings );
        }
        setResult( result );
        return;
    }

    // The differences with the first reading are used to limit the rounding
    // errors: equal readings give a standard uncertainty of exactly 0
    const double offset { readings.front() };
    for ( double &reading : readings ) {
        reading -= offset;
    }
    Statistics statistics { 0., readings };

    result.valid = true;
    result.hasEstimate = true;
    result.hasDistribution = true;
    result.estimate = offset + statistics.getMean();
    result.stdUncertainty = statistics.getStdDevOfTheMean();
    result.distribution = Distribution::Type::studentst;
    result.dofInfinite = false;
    result.dof = result.numberOfReadings - 1;
    setResult( result );
}


void InputCalculator::clear() {
    setResult( Result {} );
}


void InputCalculator::setError( const QString &error ) {
    mResult = Result {};
    mResult.error = error;
    emit resultChanged();
}


void InputCalculator::setHalfWidthResult(
    double halfWidth,
    const QString &distribution,
    Result result
) {
    Distribution::Type type {};
    const bool recognized {
        Distribution::stringToDistribution( distribution, type )
    };
    const double factor { Distribution::halfWidthFactor( type ) };
    if ( !recognized || std::isnan( factor ) ) {
        setError( QString( sNoLimitsString ).arg( distribution ) );
        return;
    }
    // This is also true for NaN
    if ( !( halfWidth >= 0. ) ) {
        setError( sInvalidHalfWidthString );
        return;
    }

    result.valid = true;
    result.hasDistribution = true;
    result.stdUncertainty = halfWidth / factor;
    result.distribution = type;
    result.dofInfinite = true;
    setResult( result );
}


void InputCalculator::setResult( const Result &result ) {
    if (
        !std::isfinite( result.estimate ) ||
        !std::isfinite( result.stdUncertainty )
    ) {
        setError( sNotFiniteString );
        return;
    }
    mResult = result;
    emit resultChanged();
}


QStringList InputCalculator::getLimitDistributionStrings() {
    QStringList distributions {};
    for ( Distribution::Type type : Distribution::getDistributions() ) {
        if ( !std::isnan( Distribution::halfWidthFactor( type ) ) ) {
            distributions.append( Distribution::distributionToString( type ) );
        }
    }
    return distributions;
}


double InputCalculator::getMaxConfidence() {
    return sMaxConfidence;
}


bool InputCalculator::parseReadings(
    const QString &text,
    std::vector<double> &readings,
    QString &error
) {
    // With this option, \s also matches e.g. the non-breaking space
    static const QRegularExpression separators {
        "[\\s;]+",
        QRegularExpression::UseUnicodePropertiesOption
    };
    const QStringList items { text.split( separators, Qt::SkipEmptyParts ) };
    for ( QString item : items ) {
        // A comma at the end is followed by whitespace: it's a separator. Any
        // other comma can be a decimal separator (e.g. pasted from a
        // spreadsheet), a thousands separator or a separator of readings.
        // It's refused, because a wrong guess would give a wrong result.
        if ( item.endsWith( ',' ) ) {
            item.chop( 1 );
            if ( item.isEmpty() ) continue;
        }
        if ( item.contains( ',' ) ) {
            error = QString( sCommaString ).arg( item );
            return false;
        }

        // toDouble() always uses the point as decimal separator and also
        // accepts 'nan' and 'inf'
        bool ok { false };
        const double reading { item.toDouble( &ok ) };
        if ( !ok || !std::isfinite( reading ) ) {
            error = QString( sInvalidNumberString ).arg( item );
            return false;
        }
        readings.push_back( reading );
    }
    return true;
}
