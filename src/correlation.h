// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#ifndef CORRELATION_H
#define CORRELATION_H

#include "data.h"
#include "datatype.h"
#include "jsondiff.h"
#include "modelcontrol.hpp"
#include <QJsonArray>
#include <QJsonObject>
#include <QLatin1StringView>
#include <QList>
#include <QObject>
#include <QSet>
#include <QVariant>
#include <QString>
#include <QStringList>
#include <QUuid>
#include <QtQmlIntegration/qqmlintegration.h>

// Class that stores the correlation coefficient between 2 InputParameters and
// defines the static ModelControl object that stores the correlations
class Correlation : public QObject, public Data {
    Q_OBJECT
    QML_ELEMENT

public:
    Correlation(
        QObject *parent = nullptr,
        const QUuid &inputParameterAId = QUuid(),
        const QUuid &inputParameterBId = QUuid(),
        double correlation = 0.
    );
    Correlation( const Correlation &cor );

    Correlation & operator= ( const Correlation &cor );
    bool operator== ( const Correlation &cor ) const;
    bool operator!= ( const Correlation &cor ) const;

    Correlation *appendToModel();
    DataType dataType() const override;
    QJsonObject toJson() const override;
    QString getName( bool csvMode = false ) const override;
    QString toCSVString() const;
    QVariant get( int column, bool csvMode = false ) const override;
    QVariant headerData( int column ) const override;
    QUuid getInputParameterAId() const;
    QUuid getInputParameterBId() const;
    bool getValid() const override;
    int columnCount() const override;
    void reset();
    void set( int column, const QVariant &value ) override;
    void setInputParameterAId( const QUuid &id = QUuid() );
    void setInputParameterBId( const QUuid &id = QUuid() );
    void updateFromJson( const QJsonObject &json ) override;

    Q_INVOKABLE QString getInputParameterNameA( bool csvMode = false ) const;
    Q_INVOKABLE QString getInputParameterNameB( bool csvMode = false ) const;
    // True when this correlation affects a running or queued simulation, i.e.
    // one locked output parameter references both input parameters. Only the
    // ids are used, so this correlation doesn't have to be in the model.
    Q_INVOKABLE bool getLocked() const override;
    Q_INVOKABLE bool isUnique( bool checkCurrentSelection = false ) const;
    // Returns true when this correlation is consistent with the other
    // correlations: together they must form a valid (positive semi-definite)
    // correlation matrix of all input parameters
    Q_INVOKABLE bool isConsistent( bool checkCurrentSelection = false ) const;
    Q_INVOKABLE bool setInputParameterAByName( const QString &name );
    Q_INVOKABLE bool setInputParameterBByName( const QString &name );
    Q_INVOKABLE double getCorrelation() const;
    Q_INVOKABLE void setCorrelation( double correlation = 0. );
    Q_INVOKABLE void setToSelected();

    Q_PROPERTY(
        double maxCorrelation
        READ getMaxCorrelation
        CONSTANT
    )
    Q_PROPERTY(
        double minCorrelation
        READ getMinCorrelation
        CONSTANT
    )

    static Correlation *getById( const QUuid &id );
    static Correlation *getCorrelation( const QUuid &idA, const QUuid &idB );
    static Correlation *getSelected();
    static Correlation fromJson(
        const QJsonObject &json,
        bool appendToModel = true,
        QObject *parent = nullptr
    );
    // Returns the JSON of the correlations of jsonArray that the loader
    // accepts (in the same way as insertIntoModel()) when the input
    // parameters with inputIds are present, without changing the model. The
    // 'Id' is left out when an element has none, or the same one as an earlier
    // element (a random one is created when loading).
    static QJsonArray acceptedFromJson(
        const QJsonArray &jsonArray,
        const QSet<QUuid> &inputIds,
        bool logErrors
    );
    static ModelControl<Correlation *> *getCorrelationModel();
    static QJsonArray correlationsToJson();
    static QJsonObject currentJson( const QUuid &id );
    static const QList<Correlation *> &getAll();
    static QList<Correlation *> getCorrelationsForInputParameter(
        const QUuid &id
    );
    static QString correlationsToCSVString();
    static QUuid getSelectedId();
    static bool correlationIsUnique(
        const Correlation *newCorrelation,
        bool checkCurrentSelection = false
    );
    static bool remove(  const QUuid &id );
    static bool update( const QUuid &id, Correlation *correlation );
    // Both input parameters must be different and present in inputIds, and
    // the correlation coefficient must be between -1 and 1
    static bool valid(
        const QUuid &inputParameterAId,
        const QUuid &inputParameterBId,
        double correlation,
        const QSet<QUuid> &inputIds
    );
    static int getRowIndex( const QUuid &id );
    static void applyDiff( const JsonDiff &diff );
    static void clearModel();
    static void correlationsFromJson(
        const QJsonArray &jsonArray,
        QObject *parent = nullptr
    );
    static void notifyInputParameterChanged( const QUuid &id );
    static void onDisplayPrecisionChanged();
    // Notify the model that the locked state of its objects can have changed
    static void notifyLockedChanged();

    inline const static QList<int> columnWidths { 164, 146, 158 };
    inline const static QStringList headerLabels {
        "Input parameter A",
        "Input parameter B",
        "Correlation coefficient"
    };

private:
    Correlation *insertIntoModel( int row );

    static bool sameInputParameters(
        const Correlation *corrA,
        const Correlation *corrB
    );
    static bool sameInputParameters(
        const QUuid &corrAInputAId,
        const QUuid &corrAInputBId,
        const QUuid &corrBInputAId,
        const QUuid &corrBInputBId
    );
    static double getMaxCorrelation();
    static double getMinCorrelation();

    QUuid mInputParameterAId;
    QUuid mInputParameterBId;
    double mCorrelation;

    static ModelControl<Correlation *> mCorrelationModel;
    static constexpr QLatin1StringView sCorrelationsHeaderString {
        "Correlations:"
    };
    static constexpr QLatin1StringView sCorrelationString { "correlation" };
    static constexpr QLatin1StringView sDuplicateIdString {
        "Correlation has the same id as another one and got a new id"
    };
    static constexpr QLatin1StringView sIdInputAString { "IdInputParameterA" };
    static constexpr QLatin1StringView sIdInputBString { "IdInputParameterB" };
    static constexpr QLatin1StringView sInvalidCorrelationString {
        "Invalid correlation could not be inserted into the model"
    };
    static constexpr QLatin1StringView sInvalidCorrelationUpdateString {
        "Invalid correlation could not be updated in the model"
    };
    static constexpr QLatin1StringView sNonUniqueCorrelationString {
        "Non-unique correlation could not be inserted into the model"
    };
    static constexpr QLatin1StringView sNonUniqueCorrelationUpdateString {
        "Non-unique correlation could not be updated in the model"
    };
    static constexpr double sMaxCorrelation { 1. };
    static constexpr double sMinCorrelation { -1. };
};

#endif // CORRELATION_H
