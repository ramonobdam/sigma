// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "inputparameter.h"
#include "model.hpp"
#include <QAbstractItemModel>
#include <QByteArray>
#include <QList>
#include <QModelIndex>
#include <QSignalSpy>
#include <QTest>
#include <QVariant>

// Unit tests for Model: the table model template that stores the input
// parameters, correlations and output parameters. The tests use their own
// Model with InputParameters, not the shared static model.
class tst_model : public QObject {
    Q_OBJECT

private slots:
    void empty_emitsNoSignals();
    void removeRows_invalidCountIsRefused();
    void lockedAndQueuedRoles_areNamedAndSignalled();
};


void tst_model::empty_emitsNoSignals() {
    // Regression test: clear() signalled the removal of the invalid rows 0 to
    // -1, and emitAllDataChanged() used invalid indexes
    Model<InputParameter> model {};
    QSignalSpy aboutToBeRemovedSpy {
        &model,
        &QAbstractItemModel::rowsAboutToBeRemoved
    };
    QSignalSpy removedSpy { &model, &QAbstractItemModel::rowsRemoved };
    QSignalSpy dataChangedSpy { &model, &QAbstractItemModel::dataChanged };

    model.clear();
    QVERIFY( !model.removeRows( 0, 0 ) );
    model.emitAllDataChanged();
    QCOMPARE( aboutToBeRemovedSpy.count(), 0 );
    QCOMPARE( removedSpy.count(), 0 );
    QCOMPARE( dataChangedSpy.count(), 0 );

    // With rows, the signals contain all of them
    model.appendRow( InputParameter {} );
    model.appendRow( InputParameter {} );
    model.emitAllDataChanged();
    QCOMPARE( dataChangedSpy.count(), 1 );
    QCOMPARE(
        dataChangedSpy.at( 0 ).at( 0 ).toModelIndex(),
        model.index( 0, 0 )
    );
    QCOMPARE(
        dataChangedSpy.at( 0 ).at( 1 ).toModelIndex(),
        model.index( 1, model.columnCount() - 1 )
    );

    model.clear();
    QCOMPARE( model.rowCount(), 0 );
    QCOMPARE( aboutToBeRemovedSpy.count(), 1 );
    QCOMPARE( removedSpy.count(), 1 );
    QCOMPARE( removedSpy.at( 0 ).at( 1 ).toInt(), 0 );
    QCOMPARE( removedSpy.at( 0 ).at( 2 ).toInt(), 1 );
}


void tst_model::removeRows_invalidCountIsRefused() {
    Model<InputParameter> model {};
    model.appendRow( InputParameter {} );
    model.appendRow( InputParameter {} );
    QSignalSpy removedSpy { &model, &QAbstractItemModel::rowsRemoved };

    QVERIFY( !model.removeRows( 0, 0 ) );
    QVERIFY( !model.removeRows( 1, -1 ) );
    QVERIFY( !model.removeRows( 1, 2 ) );       // beyond the last row
    QCOMPARE( model.rowCount(), 2 );
    QCOMPARE( removedSpy.count(), 0 );

    QVERIFY( model.removeRows( 1, 1 ) );
    QCOMPARE( model.rowCount(), 1 );
    QCOMPARE( removedSpy.count(), 1 );
}


void tst_model::lockedAndQueuedRoles_areNamedAndSignalled() {
    const int lockedRole { Model<InputParameter>::lockedRole };
    const int queuedRole { Model<InputParameter>::queuedRole };
    Model<InputParameter> model {};

    // The default roles are kept
    QCOMPARE( model.roleNames().value( lockedRole ), QByteArray( "locked" ) );
    QCOMPARE( model.roleNames().value( queuedRole ), QByteArray( "queued" ) );
    QCOMPARE(
        model.roleNames().value( Qt::DisplayRole ),
        QByteArray( "display" )
    );

    InputParameter parameter {};
    parameter.setName( "X1" );
    model.appendRow( parameter );
    const QVariant locked { model.data( model.index( 0, 0 ), lockedRole ) };
    QVERIFY( locked.isValid() );
    QVERIFY( !locked.toBool() );
    // Only output parameters can be queued
    const QVariant queued { model.data( model.index( 0, 0 ), queuedRole ) };
    QVERIFY( queued.isValid() );
    QVERIFY( !queued.toBool() );

    // Both roles are part of the signals by default, and can be signalled
    // separately
    QSignalSpy spy { &model, &QAbstractItemModel::dataChanged };
    model.emitRowChanged( 0 );
    model.emitAllDataChanged();
    model.emitAllDataChanged( { lockedRole } );
    QCOMPARE( spy.count(), 3 );
    const QList<int> allRoles {
        Qt::DisplayRole,
        Qt::DecorationRole,
        lockedRole,
        queuedRole
    };
    QCOMPARE( spy.at( 0 ).at( 2 ).value<QList<int>>(), allRoles );
    QCOMPARE( spy.at( 1 ).at( 2 ).value<QList<int>>(), allRoles );
    QCOMPARE(
        spy.at( 2 ).at( 2 ).value<QList<int>>(),
        QList<int>( { lockedRole } )
    );
}


QTEST_MAIN( tst_model )
#include "tst_model.moc"
