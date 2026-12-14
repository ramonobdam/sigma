// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "inputparameter.h"
#include "model.hpp"
#include "outputparameter.h"
#include "resultsmodel.h"
#include <QAbstractItemModel>
#include <QSignalSpy>
#include <QTest>

// Unit tests for OutputModel: the base class of the table models that show the
// results and the uncertainty budget of the selected output parameter. It's
// abstract, so the tests use a ResultsModel. It's connected to the shared
// static models of the input and output parameters.
class tst_outputmodel : public QObject {
    Q_OBJECT

private slots:
    void initTestCase();
    void cleanup();

    void ignoresLockedChanges();
};


void tst_outputmodel::initTestCase() {
    OutputParameter::setCollectVariables( true );
}


void tst_outputmodel::cleanup() {
    OutputParameter::clearModel();
    InputParameter::clearModel();
}


void tst_outputmodel::ignoresLockedChanges() {
    // A change of only the locked state must not reset the results
    const int lockedRole { Model<InputParameter>::lockedRole };
    ResultsModel results {};
    InputParameter input {};
    input.setName( "X1" );
    QVERIFY( input.appendToModel() );
    OutputParameter output {};
    output.setName( "Y1" );
    output.setFormula( "X1" );
    output.compile();
    QVERIFY( output.appendToModel() );      // also selects Y1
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
