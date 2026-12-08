// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "applicationsettings.h"
#include "stringutils.h"
#include "uncertaintycalculation.h"
#include "windowscaptionhelper.h"
#include <QCoreApplication>
#include <QObject>
#include <QQmlContext>
#include <QQmlEngine>
#include <QRegularExpression>
#include <QTest>
#include <QtQml/qqmlextensionplugin.h>
#include <QtQuickTest>
#include <memory>

// Runner of the Qt Quick tests of the QML components: all tst_*.qml files in
// this folder. The QML module 'Sigma' is the static library of the
// application (SigmaLib), its plugin is imported.
Q_IMPORT_QML_PLUGIN( SigmaPlugin )

// The context property 'testLog' of the tests: TestCase.ignoreWarning()
// only ignores qWarning() messages
class TestLog : public QObject {
    Q_OBJECT

public:
    // Ignore the next qCritical() message that matches the regular expression
    // pattern, like TestCase.ignoreWarning(). The test fails when the message
    // isn't logged.
    Q_INVOKABLE void ignoreCritical( const QString &pattern ) {
        QTest::ignoreMessage( QtCriticalMsg, QRegularExpression( pattern ) );
    }
};


// Provides the same context properties as main.cpp (calculation, appSettings
// and captionHelper), with the real application logic, and testLog. Each tst_*.qml file
// gets its own QML engine, the objects are shared by all files.
class Setup : public QObject {
    Q_OBJECT

public slots:
    void applicationAvailable() {
        // Dedicated organization/application name for QSettings (the tests
        // don't touch the real user configuration)
        QCoreApplication::setOrganizationName( "SigmaTests" );
        QCoreApplication::setApplicationName( "SigmaQmlTests" );
        StringUtils::setupLocale();

        // Created here (not in the constructor): the QGuiApplication has to
        // exist first
        mAppSettings = std::make_unique<ApplicationSettings>();
        mCalculation = std::make_unique<UncertaintyCalculation>(
            nullptr,
            mAppSettings.get()
        );
        mCaptionHelper = std::make_unique<WindowsCaptionHelper>();
        mTestLog = std::make_unique<TestLog>();
    }

    void qmlEngineAvailable( QQmlEngine *engine ) {
        QQmlContext *rootContext { engine->rootContext() };
        rootContext->setContextProperty( "calculation", mCalculation.get() );
        rootContext->setContextProperty( "appSettings", mAppSettings.get() );
        rootContext->setContextProperty(
            "captionHelper",
            mCaptionHelper.get()
        );
        rootContext->setContextProperty( "testLog", mTestLog.get() );

        // QObject ownership should remain with C++
        for ( QObject *object : mCalculation->getQmlModels() ) {
            engine->setObjectOwnership( object, QQmlEngine::CppOwnership );
        }
    }

    void cleanupTestCase() {
        // Destroyed before the QGuiApplication
        mTestLog.reset();
        mCaptionHelper.reset();
        mCalculation.reset();
        mAppSettings.reset();
    }

private:
    std::unique_ptr<ApplicationSettings> mAppSettings;
    std::unique_ptr<UncertaintyCalculation> mCalculation;
    std::unique_ptr<WindowsCaptionHelper> mCaptionHelper;
    std::unique_ptr<TestLog> mTestLog;
};


QUICK_TEST_MAIN_WITH_SETUP( tst_qml, Setup )
#include "tst_qml.moc"
