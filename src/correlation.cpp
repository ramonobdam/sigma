// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "correlation.h"
#include "inputparameter.h"
#include "mixedcopulasampler.hpp"
#include "outputparameter.h"
#include "settings.h"
#include "stringutils.h"
#include <QHash>
#include <QPair>
#include <QtAssert>
#include <QtLogging>


ModelControl<Correlation *> Correlation::mCorrelationModel = {};


Correlation::Correlation(
    QObject *parent,
    const QUuid &inputParameterAId,
    const QUuid &inputParameterBId,
    double correlation
)   :   QObject { parent },
        Data {},
        mInputParameterAId { inputParameterAId },
        mInputParameterBId { inputParameterBId },
        mCorrelation { correlation }
{}


Correlation::Correlation( const Correlation &cor )
    :   QObject {},
        Data { cor },
        mInputParameterAId { cor.getInputParameterAId() },
        mInputParameterBId { cor.getInputParameterBId() },
        mCorrelation { cor.getCorrelation() }
{}


Correlation & Correlation::operator= ( const Correlation &cor ) {
    if ( this != &cor ) {
        Data::operator=( cor );
        setInputParameterAId( cor.getInputParameterAId() );
        setInputParameterBId( cor.getInputParameterBId() );
        setCorrelation( cor.getCorrelation() );
    }

    return *this;
}


bool Correlation::operator== ( const Correlation &cor ) const {
    // Two Correlations are considered equal when both reference the same
    // InputParameters (in arbitrary order) and their correlation coefficient is
    // equal.
    return (
        sameInputParameters( this, &cor ) &&
        mCorrelation == cor.getCorrelation()
    );
}


bool Correlation::operator!= ( const Correlation &cor ) const {
    return !( *this == cor );
}


Correlation * Correlation::appendToModel() {
    // Append this Correlation to the model if it is unique
    return insertIntoModel( mCorrelationModel.rowCount() );
}


DataType Correlation::dataType() const {
    return DataType::Correlation;
}


QJsonObject Correlation::toJson() const {
    QJsonObject json {};
    json[ sIdString ] = getId().toString();
    json[ sIdInputAString ] = getInputParameterAId().toString();
    json[ sIdInputBString ] = getInputParameterBId().toString();
    json[ sCorrelationString ] = getCorrelation();
    return json;
}


QString Correlation::getName( bool csvMode ) const {
    // A corralation does not have a name, return the name of the two
    // InputParameters
    return getInputParameterNameA( csvMode ) +
           "_" +
           getInputParameterNameB( csvMode );
}


QString Correlation::toCSVString() const {
    QStringList resultList {};
    for ( int i { 0 }; i < columnCount(); ++i ) {
        resultList.append( get( i, true ).toString() );
    }
    return resultList.join( StringUtils::csvSeparator );
}


QVariant Correlation::get( int column, bool csvMode ) const {
    const int precision = {
        csvMode ? Settings::getCSVPrecision() : Settings::getDisplayPrecision()
    };

    switch ( column ) {
        case 0:
            return getInputParameterNameA( csvMode );
        case 1:
            return getInputParameterNameB( csvMode );
        case 2:
            return QVariant(
                StringUtils::doubleToString( getCorrelation(), precision )
            );
        default:
            return QVariant();
    }
}


QVariant Correlation::headerData( int column ) const {
    if ( column >= 0 && column < headerLabels.size() ) {
        return headerLabels[ column ];
    }
    return QVariant();
}


QUuid Correlation::getInputParameterAId() const {
    return mInputParameterAId;
}


QUuid Correlation::getInputParameterBId() const {
    return mInputParameterBId;
}


bool Correlation::getLocked() const {
    for ( const OutputParameter *output : OutputParameter::getAll() ) {
        if (
            output->getLocked() &&
            output->isInputParameterReferenced( mInputParameterAId ) &&
            output->isInputParameterReferenced( mInputParameterBId )
        ) {
            return true;
        }
    }
    return false;
}


bool Correlation::getValid() const {
    // Both InputParameters must be different and exist in the model. The
    // correlation coefficient must be between -1 and 1
    QSet<QUuid> inputIds {};
    for ( const InputParameter *parameter : InputParameter::getAll() ) {
        inputIds.insert( parameter->getId() );
    }
    return valid(
        mInputParameterAId,
        mInputParameterBId,
        mCorrelation,
        inputIds
    );
}


int Correlation::columnCount() const {
    return headerLabels.size();
}


void Correlation::reset() {
    setInputParameterAId();
    setInputParameterBId();
    setCorrelation();
}


void Correlation::set( int column, const QVariant &value ) {
    switch ( column ) {
        case 0:
            setInputParameterAByName( value.toString() );
            break;
        case 1:
            setInputParameterBByName( value.toString() );
            break;
        case 2:
            setCorrelation( value.toDouble() );
            break;
    }
}


void Correlation::setInputParameterAId( const QUuid &id ) {
    mInputParameterAId = id;
}


void Correlation::setInputParameterBId( const QUuid &id ) {
    mInputParameterBId = id;
}


void Correlation::updateFromJson( const QJsonObject &json ) {
    if ( const QJsonValue v = json[ sIdString ]; v.isString() ) {
        setId( QUuid::fromString( v.toString() ) );
    }
    if ( const QJsonValue v = json[ sIdInputAString ]; v.isString() ) {
        setInputParameterAId( QUuid::fromString( v.toString() ) );
    }
    if ( const QJsonValue v = json[ sIdInputBString ]; v.isString() ) {
        setInputParameterBId( QUuid::fromString( v.toString() ) );
    }
    if ( const QJsonValue v = json[ sCorrelationString ]; v.isDouble() ) {
        setCorrelation( v.toDouble() );
    }
}


QString Correlation::getInputParameterNameA( bool csvMode ) const {
    InputParameter *param { InputParameter::getById( mInputParameterAId ) };
    return param ? param->getName( csvMode ) : "";
}


QString Correlation::getInputParameterNameB( bool csvMode ) const {
    InputParameter *param { InputParameter::getById( mInputParameterBId ) };
    return param ? param->getName( csvMode ) : "";
}


bool Correlation::isUnique( bool checkCurrentSelection ) const {
    return correlationIsUnique( this, checkCurrentSelection );
}


bool Correlation::isConsistent( bool checkCurrentSelection ) const {
    // Is this (proposed) correlation consistent with the correlations in the
    // model? The correlations between all input parameters must form a valid
    // (positive semi-definite) correlation matrix, independent of the output
    // parameters that use them. When checkCurrentSelection = true, this
    // correlation replaces the currently selected one (i.e. edit mode).
    const QList<InputParameter *> &parameters { InputParameter::getAll() };
    QHash<QUuid, int> index {};
    for ( int i { 0 }; i < parameters.size(); ++i ) {
        index.insert( parameters[ i ]->getId(), i );
    }

    const int n { static_cast<int>( parameters.size() ) };
    Eigen::MatrixXd rho { Eigen::MatrixXd::Identity( n, n ) };
    const auto setCorrelation = [ & ]( const Correlation *correlation ) {
        const int a { index.value( correlation->getInputParameterAId(), -1 ) };
        const int b { index.value( correlation->getInputParameterBId(), -1 ) };
        if ( a >= 0 && b >= 0 && a != b ) {
            rho( a, b ) = correlation->getCorrelation();
            rho( b, a ) = correlation->getCorrelation();
        }
    };

    const Correlation *selected {
        checkCurrentSelection ? mCorrelationModel.getSelected() : nullptr
    };
    const QList<Correlation *> &correlations { getAll() };
    for ( const Correlation *correlation : correlations ) {
        if ( correlation != selected ) {
            setCorrelation( correlation );
        }
    }
    setCorrelation( this );

    return CorrelationMatrix::isValid( rho );
}


bool Correlation::setInputParameterAByName( const QString &name ) {
    InputParameter *parameter { InputParameter::getByName( name ) };
    if ( parameter ) {
        setInputParameterAId( parameter->getId() );
        return true;
    }
    return false;
}


bool Correlation::setInputParameterBByName( const QString &name ) {
    InputParameter *parameter { InputParameter::getByName( name ) };
    if ( parameter ) {
        setInputParameterBId( parameter->getId() );
        return true;
    }
    return false;
}


double Correlation::getCorrelation() const {
    return mCorrelation;
}


void Correlation::setCorrelation( double correlation ) {
    mCorrelation = correlation;
}


void Correlation::setToSelected() {
    // Set this Correlation to the values of the selected Correlation, or reset
    // if no Correlation is selected
    const Correlation *correlation { mCorrelationModel.getSelected() };
    if ( correlation ) {
        *this = *correlation;
    }
    else {
        reset();
    }
}

Correlation * Correlation::getById( const QUuid &id ) {
    return mCorrelationModel.getById( id );
}


Correlation * Correlation::getCorrelation(
    const QUuid &idA,
    const QUuid &idB
) {
    // Return a pointer to the correlation between the InputParameters with idA
    // and idB, if it exists
    if ( !idA.isNull() && !idB.isNull() ) {
        for ( Correlation *correlation : getAll() ) {
            QUuid corParAid { correlation->getInputParameterAId() };
            QUuid corParBid { correlation->getInputParameterBId() };
            if (
                ( idA == corParAid && idB == corParBid ) ||
                ( idA == corParBid && idB == corParAid )
            ) {
                // Correlation found
                return correlation;
            }
        }
    }
    return nullptr;
}


Correlation * Correlation::getSelected() {
    return mCorrelationModel.getSelected();
}


Correlation Correlation::fromJson(
    const QJsonObject &json,
    bool appendToModel,
    QObject *parent
) {
    Correlation correlation { Correlation( parent ) };
    correlation.updateFromJson( json );

    if ( appendToModel ) {
        correlation.appendToModel();
    }

    return correlation;
}


QJsonArray Correlation::acceptedFromJson(
    const QJsonArray &jsonArray,
    const QSet<QUuid> &inputIds,
    bool logErrors
) {
    // Uses the same checks as insertIntoModel(), with inputIds instead of the
    // input parameters in the model and the accepted correlations instead of
    // the correlations in the model
    // The input parameter ids (A, B) of the accepted correlations
    QList<QPair<QUuid, QUuid>> acceptedInputIds {};
    QSet<QUuid> acceptedIds {};
    QJsonArray accepted {};
    for ( const QJsonValue &value : jsonArray ) {
        const QJsonObject json { value.toObject() };
        const Correlation correlation { fromJson( json, false ) };
        const QUuid idA { correlation.getInputParameterAId() };
        const QUuid idB { correlation.getInputParameterBId() };
        if ( !valid( idA, idB, correlation.getCorrelation(), inputIds ) ) {
            if ( logErrors ) {
                qCritical().noquote() << sInvalidCorrelationString;
            }
            continue;
        }
        bool unique { true };
        for ( const QPair<QUuid, QUuid> &ids : acceptedInputIds ) {
            if ( sameInputParameters( idA, idB, ids.first, ids.second ) ) {
                unique = false;
                break;
            }
        }
        if ( !unique ) {
            if ( logErrors ) {
                qCritical().noquote() << sNonUniqueCorrelationString;
            }
            continue;
        }
        acceptedInputIds.append( { idA, idB } );

        // Without 'Id' in the accepted JSON, the object that is created from
        // it gets a new id
        const bool duplicateId { acceptedIds.contains( correlation.getId() ) };
        if ( duplicateId && logErrors ) {
            qCritical().noquote() << sDuplicateIdString;
        }
        acceptedIds.insert( correlation.getId() );

        QJsonObject acceptedJson { correlation.toJson() };
        if ( duplicateId || !json[ sIdString ].isString() ) {
            acceptedJson.remove( sIdString );
        }
        accepted.append( acceptedJson );
    }
    return accepted;
}


ModelControl<Correlation *> * Correlation::getCorrelationModel() {
    return &mCorrelationModel;
}


QJsonArray Correlation::correlationsToJson() {
    QJsonArray correlationsArray {};
    for ( const Correlation *correlation : getAll() ) {
        correlationsArray.append( correlation->toJson() );
    }
    return correlationsArray;
}


QJsonObject Correlation::currentJson( const QUuid &id ) {
    Correlation *correlation { getById( id ) };
    return correlation ? correlation->toJson() : QJsonObject {};
}


const QList<Correlation *> & Correlation::getAll() {
    return mCorrelationModel.getAllRows();
}


QList<Correlation *> Correlation::getCorrelationsForInputParameter(
    const QUuid &id
) {
    // Return the correlations that reference the InputParameter with id
    QList<Correlation *> result {};
    if ( !id.isNull() ) {
        for ( Correlation *correlation : getAll() ) {
            if (
                correlation->getInputParameterAId() == id ||
                correlation->getInputParameterBId() == id
            ) {
                result.append( correlation );
            }
        }
    }
    return result;
}


QString Correlation::correlationsToCSVString() {
    QString result { sCorrelationsHeaderString + StringUtils::endl };
    result += headerLabels.join( StringUtils::csvSeparator ) +
              StringUtils::endl;
    for ( const Correlation *correlation : getAll() ) {
        result += correlation->toCSVString() + StringUtils::endl;
    }
    return result;
}


QUuid Correlation::getSelectedId() {
    return mCorrelationModel.getSelectedId();
}


bool Correlation::correlationIsUnique(
    const Correlation *newCorrelation,
    bool checkCurrentSelection
) {
    // Is the same correlation already stored in the model? When
    // checkCurrentSelection = True, the correlation is allowed to be the same
    // as the currently selected one (i.e. can use the same InputParameters).
    Correlation *correlation {
        getCorrelation(
            newCorrelation->getInputParameterAId(),
            newCorrelation->getInputParameterBId()
        )
    };
    Correlation *selectedCorrelation { mCorrelationModel.getSelected() };

    if ( correlation && !(
                            checkCurrentSelection &&
                            selectedCorrelation &&
                            sameInputParameters(
                                correlation,
                                selectedCorrelation
                            )
                        )
    ) {
        return false;
    }
    return true;
}


bool Correlation::remove( const QUuid &id ) {
    bool correlationRemoved { mCorrelationModel.removeById( id ) };
    Q_ASSERT_X(
        correlationRemoved,
        "Correlation::remove",
        "Correlation could not be removed"
    );
    return correlationRemoved;
}


bool Correlation::valid(
    const QUuid &inputParameterAId,
    const QUuid &inputParameterBId,
    double correlation,
    const QSet<QUuid> &inputIds
) {
    return (
        !inputParameterAId.isNull() &&
        !inputParameterBId.isNull() &&
        inputParameterAId != inputParameterBId &&
        correlation >= sMinCorrelation &&
        correlation <= sMaxCorrelation &&
        inputIds.contains( inputParameterAId ) &&
        inputIds.contains( inputParameterBId )
    );
}


bool Correlation::update( const QUuid &id, Correlation *correlation ) {
    // The new correlation has to be valid and unique, or use the same
    // InputParameters as the original correlation
    Correlation *originalCorrelation { getById( id ) };
    Q_ASSERT_X(
        originalCorrelation,
        "Correlation::update",
        "Original correlation not found"
    );
    if ( !correlation || !originalCorrelation || !correlation->getValid() ) {
        qCritical().noquote() << sInvalidCorrelationUpdateString;
        return false;
    }
    if (
        !correlationIsUnique( correlation, false ) &&
        !sameInputParameters( correlation, originalCorrelation )
    ) {
        qCritical().noquote() << sNonUniqueCorrelationUpdateString;
        return false;
    }
    const bool correlationUpdated {
        mCorrelationModel.updateById( id, *correlation ) != nullptr
    };
    Q_ASSERT_X(
        correlationUpdated,
        "Correlation::update",
        "Correlation could not be updated"
    );
    return correlationUpdated;
}


int Correlation::getRowIndex( const QUuid &id ) {
    return mCorrelationModel.getRowIndex( id );
}


void Correlation::applyDiff( const JsonDiff &diff ) {
    if ( diff.after.isEmpty() ) {
        // Target state is empty — remove from model
        bool correlationRemoved { remove( diff.objectId ) };
        Q_ASSERT_X(
            correlationRemoved,
            "Correlation::applyDiff",
            "After empty - Correlation could not be removed"
        );
        Q_UNUSED( correlationRemoved )    // Only checked in debug builds
    } else if ( diff.before.isEmpty() ) {
        // Before state is empty — insert in the previous position
        Correlation correlation { fromJson( diff.after, false ) };
        bool correlationInserted = correlation.insertIntoModel( diff.row );
        Q_ASSERT_X(
            correlationInserted,
            "Correlation::applyDiff",
            "Before empty - Correlation could not be inserted"
        );
        Q_UNUSED( correlationInserted )    // Only checked in debug builds
    } else {
        // Update the existing correlation in the model
        Correlation afterCorrelation { *( getById( diff.objectId ) ) };
        afterCorrelation.updateFromJson( diff.after );
        bool correlationUpdated { update( diff.objectId, &afterCorrelation ) };
        Q_ASSERT_X(
            correlationUpdated,
            "Correlation::applyDiff",
            "Update - Correlation could not be updated"
        );
        Q_UNUSED( correlationUpdated )    // Only checked in debug builds

    }
}


void Correlation::clearModel() {
    mCorrelationModel.clear();
}


void Correlation::correlationsFromJson(
    const QJsonArray &jsonArray,
    QObject *parent
) {
    for ( const QJsonValue &correlation : jsonArray ) {
        fromJson( correlation.toObject(), true, parent );
    }
}


void Correlation::notifyInputParameterChanged( const QUuid &id ) {
    // Emit the 'dataChanged' signal for rows containing a Correlation that
    // references the changed InputParameter
    QList<Correlation *> corrs { getCorrelationsForInputParameter( id ) };
    for ( Correlation *correlation : corrs ) {
        mCorrelationModel.emitIdChanged( correlation->getId() );
    }
}


void Correlation::onDisplayPrecisionChanged() {
    mCorrelationModel.emitAllDataChanged();
}


void Correlation::notifyLockedChanged() {
    mCorrelationModel.emitLockedChanged();
}


Correlation * Correlation::insertIntoModel( int row ) {
    // Insert this Correlation into the model at row if it is valid and unique
    if ( !getValid() ) {
        qCritical().noquote() << sInvalidCorrelationString;
        return nullptr;
    }
    if ( !isUnique() ) {
        qCritical().noquote() << sNonUniqueCorrelationString;
        return nullptr;
    }
    const int boundedRow { qBound( 0, row, mCorrelationModel.rowCount() ) };
    return mCorrelationModel.insertRow( boundedRow, *this );
}


bool Correlation::sameInputParameters(
    const Correlation *corrA,
    const Correlation *corrB
) {
    // Do two correlations reference the same InputParameters (in arbitrary
    // order)
    if ( corrA && corrB ) {
        return sameInputParameters(
            corrA->getInputParameterAId(),
            corrA->getInputParameterBId(),
            corrB->getInputParameterAId(),
            corrB->getInputParameterBId()
        );
    }
    return false;
}


bool Correlation::sameInputParameters(
    const QUuid &corrAInputAId,
    const QUuid &corrAInputBId,
    const QUuid &corrBInputAId,
    const QUuid &corrBInputBId
) {
    return (
        ( corrAInputAId == corrBInputAId && corrAInputBId == corrBInputBId ) ||
        ( corrAInputAId == corrBInputBId && corrAInputBId == corrBInputAId )
    );
}


double Correlation::getMaxCorrelation() {
    return sMaxCorrelation;
}


double Correlation::getMinCorrelation() {
    return sMinCorrelation;
}
