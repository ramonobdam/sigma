// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#ifndef INPUTPARAMETER_H
#define INPUTPARAMETER_H

#include "datatype.h"
#include "distribution.h"
#include "third_party/exprtk/exprtk.hpp"
#include "jsondiff.h"
#include "modelcontrol.hpp"
#include "parameter.h"
#include <QJsonArray>
#include <QJsonObject>
#include <QLatin1StringView>
#include <QList>
#include <QObject>
#include <QSet>
#include <QString>
#include <QStringList>
#include <QUuid>
#include <QVariant>
#include <QtQmlIntegration/qqmlintegration.h>

typedef exprtk::symbol_table<double> symbol_table_t;

// Class that stores the data of an input parameter and defines static objects
// for the symbol table of ExprTK and the ModelControl that stores the input
// parameters
class InputParameter: public Parameter {
    Q_OBJECT
    QML_ELEMENT

public:
    InputParameter( QObject *parent = nullptr );
    InputParameter( const InputParameter &ip );

    InputParameter & operator= ( const InputParameter &ip );
    bool operator== ( const InputParameter &ip ) const;
    bool operator!= ( const InputParameter &ip ) const;

    DataType dataType() const override;
    Distribution::Type getDistribution() const;
    InputParameter *appendToModel();
    QJsonObject toJson() const override;
    QString getDOFAsString() const;
    QString toCSVString() const;
    QVariant get( int column, bool csvMode = false ) const override;
    QVariant headerData( int column ) const override;
    Distribution::InvCDF getInvCDF() const;
    double getSymbolValue() const;
    int columnCount() const override;
    void resetSymbolValue();
    void set( int column, const QVariant &value ) override;
    void setDistribution( Distribution::Type distribution );
    void setSymbolValue( double value );
    void updateFromJson( const QJsonObject &json ) override;
    // logErrors = false: corrected values (e.g. a negative standard
    // uncertainty) are not logged
    void updateFromJson( const QJsonObject &json, bool logErrors );

    Q_INVOKABLE QString getDistributionAsString() const;
    Q_INVOKABLE bool getDOFInfinite() const;
    // True when a running or queued Monte Carlo simulation uses this input
    // parameter, i.e. a locked output parameter references its id
    Q_INVOKABLE bool getLocked() const override;
    Q_INVOKABLE double getStdUncertainty() const;
    Q_INVOKABLE int getDOF() const;
    // The value is limited to the valid range and truncated to an integer
    Q_INVOKABLE void setDOF( double DOF, bool logErrors = true );
    Q_INVOKABLE void setDOFInfinite( bool DOFInfinite );
    Q_INVOKABLE void setDistribution(
        const QString &distributionString,
        bool logErrors = true
    );
    Q_INVOKABLE void setStdUncertainty(
        double stdUncertainty,
        bool logErrors = true
    );
    Q_INVOKABLE void setToSelected();

    Q_PROPERTY(
        double minStdUncertainty
        READ getMinStdUncertainty
        CONSTANT
    )
    Q_PROPERTY(
        int maxDOF
        READ getMaxDOF
        CONSTANT
    )
    Q_PROPERTY(
        int minDOF
        READ getMinDOF
        CONSTANT
    )

    static InputParameter fromJson(
        const QJsonObject &json,
        bool appendToModel = true,
        QObject *parent = nullptr,
        bool logErrors = true
    );
    // Returns the JSON of the input parameters of jsonArray that the loader
    // accepts (in the same way as insertIntoModel(), after the corrections of
    // the setters), without changing the model or the global symbol table.
    // The 'Id' is left out when an element has none, or the same one as an
    // earlier element (a random one is created when loading). The ids of the
    // accepted parameters are added to acceptedIds.
    static QJsonArray acceptedFromJson(
        const QJsonArray &jsonArray,
        bool logErrors,
        QSet<QUuid> &acceptedIds
    );
    static InputParameter *getByName( const QString &name );
    static InputParameter *getById( const QUuid &id );
    static InputParameter *getSelected();
    static ModelControl<InputParameter *> *getInputModel();
    static QJsonArray parametersToJson();
    static QJsonObject currentJson( const QUuid &id );
    static const QList<InputParameter *> &getAll();
    static QString parametersToCSVString();
    static QUuid getSelectedId();
    static bool inputParameterIsConstant( const QString &name );
    static bool remove( const QUuid &id );
    static bool update( const QUuid &id, InputParameter *parameter );
    // The name is checked against symbolTable (default: the global symbol
    // table of the model)
    static bool validName(
        const QString &name,
        bool checkCurrentSelection = false,
        symbol_table_t &symbolTable = getSymbolTable()
    );
    static int getRowIndex( const QUuid &id );
    static symbol_table_t & getSymbolTable();
    static void addConstantsToSymbolTable();
    static void applyDiff( const JsonDiff &diff );
    static void clearModel();
    static void clearSymbolTable();
    static void onDisplayPrecisionChanged();
    static void parametersFromJson(
        const QJsonArray &jsonArray,
        QObject *parent = nullptr
    );
    // Notify the model that the locked state of its objects can have changed
    static void notifyLockedChanged();

    static constexpr QLatin1StringView defaultName { "X" };
    inline static const QList<int> columnWidths { 108, 55, 105, 148, 92, 144 };
    inline static const QStringList headerLabels {
        "Input name",
        "Unit",
        "Input estimate",
        "Standard uncertainty",
        "Distribution",
        "Degrees of freedom"
    };

private:
    InputParameter *insertIntoModel( int row );
    bool addToSymbolTable();

    static bool removeSymbol( const QString &name );
    static bool symbolExists(
        const QString &name,
        symbol_table_t &symbolTable = getSymbolTable()
    );
    static bool validSymbol(
        const QString &name,
        symbol_table_t &symbolTable = getSymbolTable()
    );
    // The corrections of the setters. wasCorrected is set to true when the
    // value is corrected.
    static double correctedStdUncertainty(
        double stdUncertainty,
        bool &wasCorrected
    );
    static int correctedDOF( double DOF, bool &wasCorrected );
    static double getMinStdUncertainty();
    static int getMaxDOF();
    static int getMinDOF();

    Distribution::Type mDistribution;
    bool mDOFInfinite;
    double mSymbolValue;
    double mStdUncertainty;
    int mDOF;

    static ModelControl<InputParameter *> mInputModel;
    static constexpr QLatin1StringView sDOFInfiniteString { "DOFInfinite" };
    static constexpr QLatin1StringView sDOFString { "DOF" };
    static constexpr QLatin1StringView sDistributionString { "distribution" };
    static constexpr QLatin1StringView sInputParametersHeaderString {
        "Input parameters:"
    };
    static constexpr QLatin1StringView sInvalidDistributionString {
        "Distribution type '%1' not recognized and set to '%2'"
    };
    static constexpr QLatin1StringView sInvalidDOFString {
        "Invalid degrees of freedom value of '%1' is set to '%2'"
    };
    static constexpr QLatin1StringView sDuplicateIdString {
        "Input parameter '%1' has the same id as another one and got a new id"
    };
    static constexpr QLatin1StringView sInsertErrorString {
        "Invalid input parameter '%1' could not be inserted into the model"
    };
    static constexpr QLatin1StringView sNegativeStdUncertaintyString {
        "Negative standard uncertainty value of '%1' is set to absolute value"
    };
    static constexpr QLatin1StringView sStdUncertaintyString {
        "stdUncertainty"
    };
    static constexpr QLatin1StringView sUpdateErrorString {
        "Invalid input parameter '%1' could not be updated in the model"
    };
    static constexpr double sMinStdUncertainty { 0. };
    static constexpr int sDOFMessagePrecision { 10 };
    static constexpr int sMaxDOF { 1000000 };
    static constexpr int sMinDOF { 1 };
};

#endif // INPUTPARAMETER_H
