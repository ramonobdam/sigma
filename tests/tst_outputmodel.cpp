// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "budgetmodel.h"
#include "inputparameter.h"
#include "model.hpp"
#include "outputparameter.h"
#include "resultsmodel.h"
#include <QAbstractItemModel>
#include <QSignalSpy>
#include <QString>
#include <QTest>

// Unit tests for OutputModel: the base class of the table models that show the
// results and the uncertainty budget of the selected output parameter. It's
// abstract, so the tests use a ResultsModel or BudgetModel. These are connected
// to the shared static models of the input and output parameters.
class tst_outputmodel : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();
    void cleanup();

    void selection_showsSelectedOutput();
    void outputChange_resetsOnlyForSelectedOutput();
    void inputChange_nameAndUnit_resets();
    void removeSelectedOutput_showsNoOutdatedResults();
    void ignoresLockedChanges();
};


namespace {
    // Adds the input parameter X1 to the model
    InputParameter *addInput() {
        InputParameter input {};
        input.setName( "X1" );
        return input.appendToModel();
    }


    // Adds the output parameter 'name' = X1 to the model and selects it
    OutputParameter *addOutput( const QString &name ) {
        OutputParameter output {};
        output.setName( name );
        output.setFormula( "X1" );
        output.compile();
        return output.appendToModel();
    }


    // The text of a cell, empty when the cell doesn't exist
    QString text( const QAbstractItemModel &model, int row, int column ) {
        return model.index( row, column ).data().toString();
    }
}


void tst_outputmodel::initTestCase() {
    OutputParameter::setCollectVariables( true );
}


void tst_outputmodel::cleanup() {
    OutputParameter::clearModel();
    InputParameter::clearModel();
}


void tst_outputmodel::selection_showsSelectedOutput() {
    ResultsModel results {};
    QCOMPARE( results.rowCount(), 0 );
    QVERIFY( addInput() );
    QVERIFY( addOutput( "Y1" ) );
    QVERIFY( addOutput( "Y2" ) );
    QCOMPARE( text( results, 0, 0 ), "Y2" );

    QSignalSpy resetSpy { &results, &QAbstractItemModel::modelReset };
    QVERIFY( OutputParameter::selectRowByName( "Y1" ) );
    QCOMPARE( resetSpy.count(), 1 );
    QCOMPARE( results.rowCount(), 1 );
    QCOMPARE( text( results, 0, 0 ), "Y1" );
}


void tst_outputmodel::outputChange_resetsOnlyForSelectedOutput() {
    ResultsModel results {};
    QVERIFY( addInput() );
    OutputParameter *y1 { addOutput( "Y1" ) };
    OutputParameter *y2 { addOutput( "Y2" ) };      // selected
    QVERIFY( y1 && y2 );
    QSignalSpy resetSpy { &results, &QAbstractItemModel::modelReset };

    OutputParameter changedY1 { *y1 };
    changedY1.setUnit( "mm" );
    QVERIFY( OutputParameter::update( y1->getId(), &changedY1 ) );
    QCOMPARE( y1->getUnit(), "mm" );
    QCOMPARE( resetSpy.count(), 0 );

    OutputParameter changedY2 { *y2 };
    changedY2.setUnit( "kg" );
    QVERIFY( OutputParameter::update( y2->getId(), &changedY2 ) );
    QCOMPARE( resetSpy.count(), 1 );
    QCOMPARE( text( results, 0, 1 ), "kg" );
}


void tst_outputmodel::inputChange_nameAndUnit_resets() {
    // The output parameters aren't recompiled for a change that isn't
    // numerical, but the uncertainty budget shows the name and unit. The name
    // differs only in case, so the formula remains valid.
    BudgetModel budget {};
    const InputParameter *x1 { addInput() };
    QVERIFY( x1 );
    QVERIFY( addOutput( "Y1" ) );
    QCOMPARE( text( budget, 0, 0 ), "X1" );
    QSignalSpy resetSpy { &budget, &QAbstractItemModel::modelReset };

    InputParameter changed { *x1 };
    changed.setName( "x1" );
    QVERIFY( InputParameter::update( x1->getId(), &changed ) );
    QCOMPARE( resetSpy.count(), 1 );
    QCOMPARE( text( budget, 0, 0 ), "x1" );

    changed.setUnit( "mm" );
    QVERIFY( InputParameter::update( x1->getId(), &changed ) );
    QCOMPARE( resetSpy.count(), 2 );
    QCOMPARE( text( budget, 0, 1 ), "mm" );
}


void tst_outputmodel::removeSelectedOutput_showsNoOutdatedResults() {
    ResultsModel results {};
    QVERIFY( addInput() );
    QVERIFY( addOutput( "Y1" ) );
    QVERIFY( addOutput( "Y2" ) );
    QVERIFY( OutputParameter::selectRowByName( "Y1" ) );

    // A view reads the results when the model is reset: what it shows must
    // remain equal to the actual results
    QString shown { text( results, 0, 0 ) };
    QCOMPARE( shown, "Y1" );
    connect(
        &results,
        &QAbstractItemModel::modelReset,
        &results,
        [ & ]() { shown = text( results, 0, 0 ); }
    );

    // The remaining output parameter is selected
    OutputParameter *selected { OutputParameter::getSelected() };
    QVERIFY( selected );
    QVERIFY( OutputParameter::remove( selected->getId() ) );
    QCOMPARE( shown, "Y2" );
    QCOMPARE( text( results, 0, 0 ), "Y2" );

    // No output parameters left
    selected = OutputParameter::getSelected();
    QVERIFY( selected );
    QVERIFY( OutputParameter::remove( selected->getId() ) );
    QCOMPARE( shown, QString() );
    QCOMPARE( results.rowCount(), 0 );
}


void tst_outputmodel::ignoresLockedChanges() {
    // A change of only the locked and queued state must not reset the results
    const int lockedRole { Model<InputParameter>::lockedRole };
    const int queuedRole { Model<InputParameter>::queuedRole };
    ResultsModel results {};
    QVERIFY( addInput() );
    QVERIFY( addOutput( "Y1" ) );
    QVERIFY( results.getCurrentIndex().isValid() );

    Model<InputParameter> *inputModel {
        InputParameter::getInputModel()->itemModel()
    };
    Model<OutputParameter> *outputModel {
        OutputParameter::getOutputModel()->itemModel()
    };
    QSignalSpy resetSpy { &results, &QAbstractItemModel::modelReset };

    inputModel->emitAllDataChanged( { lockedRole } );
    outputModel->emitAllDataChanged( { lockedRole } );
    inputModel->emitAllDataChanged( { queuedRole } );
    outputModel->emitAllDataChanged( { queuedRole } );
    InputParameter::notifyLockedChanged();
    OutputParameter::notifyLockedChanged();
    QCOMPARE( resetSpy.count(), 0 );

    inputModel->emitAllDataChanged();
    QCOMPARE( resetSpy.count(), 1 );
    outputModel->emitAllDataChanged();
    QCOMPARE( resetSpy.count(), 2 );
    // An empty list of roles means that everything can have changed
    inputModel->emitAllDataChanged( {} );
    outputModel->emitAllDataChanged( {} );
    QCOMPARE( resetSpy.count(), 4 );
}


QTEST_MAIN( tst_outputmodel )
#include "tst_outputmodel.moc"
