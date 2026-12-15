// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#ifndef APPLICATIONSETTINGS_H
#define APPLICATIONSETTINGS_H

#include "settings.h"
#include <QLatin1StringView>
#include <QObject>
#include <QSettings>
#include <QtQmlIntegration/qqmlintegration.h>

// Class that loads and saves the application persistent settings and manages
// QML integration
class ApplicationSettings : public QObject, public Settings {
    Q_OBJECT

public:
    ApplicationSettings( QObject *parent = nullptr );

    Q_INVOKABLE void notifyAllChanged();
    Q_INVOKABLE void load();
    Q_INVOKABLE void save();
    Q_INVOKABLE void setAutoSaveProject( bool autoSaveProject );
    Q_INVOKABLE void setCSVPrecision( int csvPrecision );
    Q_INVOKABLE void setDisplayPrecision( int numberOfDigits );
    Q_INVOKABLE void setDisplayTheme( DisplayTheme theme );
    Q_INVOKABLE void setLastProjectFilePath( const QUrl &lastProjectFilePath );
    Q_INVOKABLE void setMonteCarloBatchSize( int batchSize );
    Q_INVOKABLE void setMonteCarloDigits( int numberOfDigits );
    Q_INVOKABLE void setMonteCarloMaxNumOfBatches( int maxNumOfBatches );
    Q_INVOKABLE void setMonteCarloMaxSimulations( int maxSimulations );
    Q_INVOKABLE void setRestoreLastProject( bool restoreLastProject );
    Q_INVOKABLE void setToDefaults();
    Q_INVOKABLE void setTruncateEffectiveDOF( bool truncateEffectiveDOF );

    Q_PROPERTY(
        bool autoSaveProject
        READ getAutoSaveProject
        NOTIFY autoSaveProjectChanged
    )
    Q_PROPERTY(
        bool restoreLastProject
        READ getRestoreLastProject
        NOTIFY restoreLastProjectChanged
    )
    Q_PROPERTY(
        int csvPrecision
        READ getCSVPrecision
        NOTIFY csvPrecisionChanged
    )
    Q_PROPERTY(
        int displayPrecision
        READ getDisplayPrecision
        NOTIFY displayPrecisionChanged
    )
    Q_PROPERTY(
        QUrl lastProjectFilePath
        READ getLastProjectFilePath
        NOTIFY lastProjectFilePathChanged
    )
    Q_PROPERTY(
        DisplayTheme displayTheme
        READ getDisplayTheme
        NOTIFY displayThemeChanged
    )
    Q_PROPERTY(
        int minCSVPrecision
        READ getMinCSVPrecision
        CONSTANT
    )
    Q_PROPERTY(
        int minDisplayPrecision
        READ getMinDisplayPrecision
        CONSTANT
    )
    Q_PROPERTY(
        int minMonteCarloBatchSize
        READ getMinMonteCarloBatchSize
        CONSTANT
    )
    Q_PROPERTY(
        int minMonteCarloDigits
        READ getMinMonteCarloDigits
        CONSTANT
    )
    Q_PROPERTY(
        int minMonteCarloMaxNumOfBatches
        READ getMinMonteCarloMaxNumOfBatches
        CONSTANT
    )
    Q_PROPERTY(
        int minMonteCarloMaxSimulations
        READ getMinMonteCarloMaxSimulations
        CONSTANT
    )
    Q_PROPERTY(
        int maxCSVPrecision
        READ getMaxCSVPrecision
        CONSTANT
        )
    Q_PROPERTY(
        int maxDisplayPrecision
        READ getMaxDisplayPrecision
        CONSTANT
        )
    Q_PROPERTY(
        int maxMonteCarloBatchSize
        READ getMaxMonteCarloBatchSize
        CONSTANT
        )
    Q_PROPERTY(
        int maxMonteCarloDigits
        READ getMaxMonteCarloDigits
        CONSTANT
        )
    Q_PROPERTY(
        int maxMonteCarloMaxNumOfBatches
        READ getMaxMonteCarloMaxNumOfBatches
        CONSTANT
    )
    Q_PROPERTY(
        int maxMonteCarloMaxSimulations
        READ getMaxMonteCarloMaxSimulations
        CONSTANT
    )
    Q_PROPERTY(
        int monteCarloBatchSize
        READ getMonteCarloBatchSize
        NOTIFY monteCarloBatchSizeChanged
    )
    Q_PROPERTY(
        int monteCarloDigits
        READ getMonteCarloDigits
        NOTIFY monteCarloDigitsChanged
    )
    Q_PROPERTY(
        int monteCarloMaxNumOfBatches
        READ getMonteCarloMaxNumOfBatches
        NOTIFY monteCarloMaxNumOfBatchesChanged
    )
    Q_PROPERTY(
        int monteCarloMaxSimulations
        READ getMonteCarloMaxSimulations
        NOTIFY monteCarloMaxSimulationsChanged
    )
    Q_PROPERTY(
        bool truncateEffectiveDOF
        READ getTruncateEffectiveDOF
        NOTIFY truncateEffectiveDOFChanged
    )

signals:
    void autoSaveProjectChanged();
    void csvPrecisionChanged();
    void displayPrecisionChanged();
    void displayThemeChanged();
    void lastProjectFilePathChanged();
    void monteCarloBatchSizeChanged();
    void monteCarloDigitsChanged();
    void monteCarloMaxNumOfBatchesChanged();
    void monteCarloMaxSimulationsChanged();
    void restoreLastProjectChanged();
    void truncateEffectiveDOFChanged();

private:
    static constexpr QLatin1StringView sAutoSaveProjectString {
        "autoSaveProject"
    };
    static constexpr QLatin1StringView sCSVPrecisionString { "csvPrecision" };
    static constexpr QLatin1StringView sDisplayPrecisionString {
        "displayPrecision"
    };
    static constexpr QLatin1StringView sDisplayThemeString { "displayTheme" };
    static constexpr QLatin1StringView sLastProjectFilePathString {
        "lastProjectFilePath"
    };
    static constexpr QLatin1StringView sMonteCarloBatchSizeString {
        "monteCarloBatchSize"
    };
    static constexpr QLatin1StringView sMonteCarloDigitsString {
        "monteCarloDigits"
    };
    static constexpr QLatin1StringView sMonteCarloMaxNumOfBatchesString {
        "monteCarloMaxNumOfBatches"
    };
    static constexpr QLatin1StringView sMonteCarloMaxSimulationsString {
        "monteCarloMaxSimulations"
    };
    static constexpr QLatin1StringView sRestoreLastProjectString {
        "restoreLastProject"
    };
    static constexpr QLatin1StringView sTruncateEffectiveDOFString {
        "truncateEffectiveDOF"
    };

    QSettings mPersistentSettings;
};

#endif // APPLICATIONSETTINGS_H
