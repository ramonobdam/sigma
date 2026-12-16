// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#ifndef INPUTCALCULATOR_H
#define INPUTCALCULATOR_H

#include "distribution.h"
#include <QLatin1StringView>
#include <QObject>
#include <QString>
#include <QStringList>
#include <QStringListModel>
#include <QtQmlIntegration/qqmlintegration.h>
#include <vector>

// Calculates the values of an input parameter from repeated readings, from the
// half-width or limits of its distribution, or from an expanded uncertainty.
// Each calculation replaces the previous result. When it fails, the result is
// not valid and getError() gives the reason.
class InputCalculator : public QObject {
    Q_OBJECT
    QML_ELEMENT

public:
    explicit InputCalculator( QObject *parent = nullptr );

    Distribution::Type getDistribution() const;
    QString getDOFAsString() const;
    QString getDistributionAsString() const;
    QString getError() const;
    // The numbers are rounded to the display precision
    QString getEstimateAsString() const;
    QString getStdUncertaintyAsString() const;
    QStringListModel *getLimitDistributionsModel();
    bool getDOFInfinite() const;
    bool getFewReadings() const;
    bool getHasDistribution() const;
    bool getHasEstimate() const;
    bool getValid() const;
    double getEstimate() const;
    double getStdUncertainty() const;
    int getDOF() const;
    int getNumberOfReadings() const;

    // Expanded uncertainty (half-width of the interval) with its level of
    // confidence as a fraction, for a normal distribution with infinite degrees
    // of freedom (JCGM 100:2008 4.3.4)
    Q_INVOKABLE void calculateFromConfidence(
        double expandedUncertainty,
        double confidence
    );
    // Expanded uncertainty with its coverage factor (JCGM 100:2008 4.3.3)
    Q_INVOKABLE void calculateFromExpandedUncertainty(
        double expandedUncertainty,
        double coverageFactor
    );
    // Half-width of a distribution with limits, with infinite degrees of
    // freedom
    Q_INVOKABLE void calculateFromHalfWidth(
        double halfWidth,
        const QString &distribution
    );
    // Lower and upper limit of a distribution, with infinite degrees of
    // freedom. The estimate is the midpoint (JCGM 100:2008 4.3.7).
    Q_INVOKABLE void calculateFromLimits(
        double lowerLimit,
        double upperLimit,
        const QString &distribution
    );
    // Type A evaluation of repeated, independent readings (JCGM 100:2008 4.2).
    // The distribution is the scaled and shifted Student's t-distribution
    // (JCGM 101:2008 6.4.9). The readings are separated by whitespace,
    // semicolons, or commas followed by whitespace. The result of an empty
    // text is not valid, but has no error.
    Q_INVOKABLE void calculateFromReadings( const QString &text );
    // Remove the result
    Q_INVOKABLE void clear();

    Q_PROPERTY(
        QString distribution
        READ getDistributionAsString
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        QString dofString
        READ getDOFAsString
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        QString error
        READ getError
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        QString estimateString
        READ getEstimateAsString
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        QString stdUncertaintyString
        READ getStdUncertaintyAsString
        NOTIFY resultChanged
    )
    // The distributions with limits, for calculateFromHalfWidth() and
    // calculateFromLimits()
    Q_PROPERTY(
        QStringListModel *limitDistributionsModel
        READ getLimitDistributionsModel
        CONSTANT
    )
    Q_PROPERTY(
        bool dofInfinite
        READ getDOFInfinite
        NOTIFY resultChanged
    )
    // There are too few readings for a reliable Monte Carlo simulation
    Q_PROPERTY(
        bool fewReadings
        READ getFewReadings
        NOTIFY resultChanged
    )
    // The calculation gives the distribution and degrees of freedom
    Q_PROPERTY(
        bool hasDistribution
        READ getHasDistribution
        NOTIFY resultChanged
    )
    // The calculation gives the input estimate
    Q_PROPERTY(
        bool hasEstimate
        READ getHasEstimate
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        bool valid
        READ getValid
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        double estimate
        READ getEstimate
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        double maxConfidence
        READ getMaxConfidence
        CONSTANT
    )
    Q_PROPERTY(
        double stdUncertainty
        READ getStdUncertainty
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        int dof
        READ getDOF
        NOTIFY resultChanged
    )
    Q_PROPERTY(
        int numberOfReadings
        READ getNumberOfReadings
        NOTIFY resultChanged
    )

signals:
    void resultChanged();

private:
    struct Result {
        Distribution::Type distribution { Distribution::defaultType };
        QString error {};
        bool dofInfinite { true };
        bool hasDistribution { false };
        bool hasEstimate { false };
        bool valid { false };
        double estimate { 0. };
        double stdUncertainty { 0. };
        int dof { 1 };
        int numberOfReadings { 0 };
    };

    void setError( const QString &error );
    // Completes and sets the result for the half-width of a distribution with
    // limits, or only sets an error when the half-width or distribution is not
    // valid
    void setHalfWidthResult(
        double halfWidth,
        const QString &distribution,
        Result result
    );
    // Sets the result, or only an error when a value is not finite
    void setResult( const Result &result );

    static QStringList getLimitDistributionStrings();
    static double getMaxConfidence();
    // Returns false and sets the error when the text contains something else
    // than readings
    static bool parseReadings(
        const QString &text,
        std::vector<double> &readings,
        QString &error
    );

    QStringListModel mLimitDistributionsModel;
    Result mResult;

    static constexpr QLatin1StringView sCommaString {
        "'%1' contains a comma: use a point as decimal separator and a space "
        "between readings"
    };
    static constexpr QLatin1StringView sInvalidConfidenceString {
        "The level of confidence must be higher than 0% and at most %1%"
    };
    static constexpr QLatin1StringView sInvalidCoverageFactorString {
        "The coverage factor must be higher than 0"
    };
    static constexpr QLatin1StringView sInvalidExpandedUncertaintyString {
        "The expanded uncertainty must be 0 or higher"
    };
    static constexpr QLatin1StringView sInvalidHalfWidthString {
        "The half-width must be 0 or higher"
    };
    static constexpr QLatin1StringView sInvalidLimitsString {
        "The upper limit must not be lower than the lower limit"
    };
    static constexpr QLatin1StringView sInvalidNumberString {
        "'%1' is not a valid number"
    };
    static constexpr QLatin1StringView sNoLimitsString {
        "The distribution '%1' has no limits"
    };
    static constexpr QLatin1StringView sNotFiniteString {
        "The result is too large"
    };
    static constexpr QLatin1StringView sTooFewReadingsString {
        "At least %1 readings are needed"
    };
    // The same maximum as for an output parameter
    static constexpr double sMaxConfidence { 0.999 };
    static constexpr int sMinReadings { 2 };
    // The standard deviation of the Student's t-distribution is only finite
    // for at least 3 degrees of freedom
    static constexpr int sMinReadingsMonteCarlo { 4 };
};

#endif // INPUTCALCULATOR_H
