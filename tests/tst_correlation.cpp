// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2026 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "correlation.h"
#include "inputparameter.h"
#include <QRegularExpression>
#include <QUuid>
#include <QTest>

// Unit tests for Correlation: the class that stores the correlation
// coefficient between two InputParameters, used by the Monte Carlo simulation
// (via the Gaussian copula) and the analytic uncertainty budget calculation.
class tst_correlation : public QObject {
    Q_OBJECT

private slots:
    void init();
    void cleanup();

    void getValid_requiresTwoDistinctRegisteredParameters();
    void getValid_requiresCorrelationInRange();

    void jsonRoundTrip();
    void acceptedFromJson_duplicateId_isLeftOut();

    void appendToModel_rejectsNonUniqueCorrelation();
    void getCorrelation_isOrderIndependent();
    void getCorrelationsForInputParameter_findsBothSides();

    void remove_removesFromModel();
    void update_requiresUniqueOrSameParameters();

    void applyDiff_addUpdateAndRemove();

    void isConsistent_detectsInconsistentCorrelations();
    void isConsistent_editModeReplacesSelectedCorrelation();

private:
    InputParameter *mParamA;
    InputParameter *mParamB;
    InputParameter *mParamC;
};


void tst_correlation::init() {
    InputParameter a {};
    a.setName( "A" );
    mParamA = a.appendToModel();

    InputParameter b {};
    b.setName( "B" );
    mParamB = b.appendToModel();

    InputParameter c {};
    c.setName( "C" );
    mParamC = c.appendToModel();

    QVERIFY( mParamA && mParamB && mParamC );
}


void tst_correlation::cleanup() {
    Correlation::clearModel();
    InputParameter::clearModel();
}


void tst_correlation::getValid_requiresTwoDistinctRegisteredParameters() {
    Correlation valid { nullptr, mParamA->getId(), mParamB->getId(), 0.5 };
    QVERIFY( valid.getValid() );

    Correlation sameParams { nullptr, mParamA->getId(), mParamA->getId(), 0.5 };
    QVERIFY( !sameParams.getValid() );

    Correlation noParameterB { nullptr, mParamA->getId(), QUuid(), 0.5 };
    QVERIFY( !noParameterB.getValid() );
}


void tst_correlation::getValid_requiresCorrelationInRange() {
    Correlation tooHigh { nullptr, mParamA->getId(), mParamB->getId(), 1.5 };
    QVERIFY( !tooHigh.getValid() );

    Correlation tooLow { nullptr, mParamA->getId(), mParamB->getId(), -1.5 };
    QVERIFY( !tooLow.getValid() );

    Correlation atBound { nullptr, mParamA->getId(), mParamB->getId(), 1. };
    QVERIFY( atBound.getValid() );
}


void tst_correlation::jsonRoundTrip() {
    Correlation original { nullptr, mParamA->getId(), mParamB->getId(), 0.42 };

    QJsonObject json { original.toJson() };
    QCOMPARE(
        json[ "IdInputParameterA" ].toString(),
        mParamA->getId().toString()
    );
    QCOMPARE(
        json[ "IdInputParameterB" ].toString(),
        mParamB->getId().toString()
    );
    QCOMPARE( json[ "correlation" ].toDouble(), original.getCorrelation() );

    Correlation restored { Correlation::fromJson( json, false ) };
    QCOMPARE( restored.getInputParameterAId(), mParamA->getId() );
    QCOMPARE( restored.getInputParameterBId(), mParamB->getId() );
    QCOMPARE( restored.getCorrelation(), original.getCorrelation() );
    QCOMPARE( restored.getId(), original.getId() );
}


void tst_correlation::acceptedFromJson_duplicateId_isLeftOut() {
    // The first correlation keeps its id. A new one is created for the others
    // when they are loaded.
    const Correlation first {
        nullptr, mParamA->getId(), mParamB->getId(), 0.3
    };
    Correlation second { nullptr, mParamA->getId(), mParamC->getId(), 0.3 };
    second.setId( first.getId() );
    QJsonArray json {};
    json.append( first.toJson() );
    json.append( second.toJson() );

    QTest::ignoreMessage(
        QtCriticalMsg,
        "Correlation has the same id as another one and got a new id"
    );
    const QSet<QUuid> inputIds {
        mParamA->getId(), mParamB->getId(), mParamC->getId()
    };
    const QJsonArray accepted (
        Correlation::acceptedFromJson( json, inputIds, true )
    );
    QCOMPARE( accepted.size(), 2 );
    QCOMPARE( accepted[ 0 ].toObject(), first.toJson() );
    QVERIFY( !accepted[ 1 ].toObject().contains( "Id" ) );
}


void tst_correlation::appendToModel_rejectsNonUniqueCorrelation() {
    Correlation first { nullptr, mParamA->getId(), mParamB->getId(), 0.3 };
    QVERIFY( first.appendToModel() != nullptr );
    QCOMPARE( Correlation::getAll().size(), 1 );

    // Same InputParameters, reversed order -> still not unique
    Correlation duplicate { nullptr, mParamB->getId(), mParamA->getId(), 0.7 };
    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Non-unique correlation could not be inserted into the model"
        )
    );
    QVERIFY( !duplicate.appendToModel() );
    QCOMPARE( Correlation::getAll().size(), 1 );

    // A correlation between a different pair is fine
    Correlation other { nullptr, mParamA->getId(), mParamC->getId(), 0.1 };
    QVERIFY( other.appendToModel() );
    QCOMPARE( Correlation::getAll().size(), 2 );
}


void tst_correlation::getCorrelation_isOrderIndependent() {
    Correlation corr { nullptr, mParamA->getId(), mParamB->getId(), 0.55 };
    Correlation *added { corr.appendToModel() };
    QVERIFY( added != nullptr );

    QCOMPARE(
        Correlation::getCorrelation( mParamA->getId(), mParamB->getId() ),
        added
    );
    QCOMPARE(
        Correlation::getCorrelation( mParamB->getId(), mParamA->getId() ),
        added
    );
    QCOMPARE(
        Correlation::getCorrelation( mParamA->getId(), mParamC->getId() ),
        nullptr
    );
}


void tst_correlation::getCorrelationsForInputParameter_findsBothSides() {
    Correlation ab { nullptr, mParamA->getId(), mParamB->getId(), 0.2 };
    ab.appendToModel();
    Correlation ac { nullptr, mParamA->getId(), mParamC->getId(), 0.3 };
    ac.appendToModel();

    QList<Correlation *> forA {
        Correlation::getCorrelationsForInputParameter( mParamA->getId() )
    };
    QCOMPARE( forA.size(), 2 );

    QList<Correlation *> forB {
        Correlation::getCorrelationsForInputParameter( mParamB->getId() )
    };
    QCOMPARE( forB.size(), 1 );

    QList<Correlation *> forNull {
        Correlation::getCorrelationsForInputParameter( QUuid() )
    };
    QCOMPARE( forNull.size(), 0 );
}


void tst_correlation::remove_removesFromModel() {
    Correlation corr { nullptr, mParamA->getId(), mParamB->getId(), 0.5 };
    Correlation *added { corr.appendToModel() };
    QUuid id { added->getId() };

    QVERIFY( Correlation::remove( id ) );
    QCOMPARE( Correlation::getAll().size(), 0 );
    QCOMPARE( Correlation::getById( id ), nullptr );
}


void tst_correlation::update_requiresUniqueOrSameParameters() {
    Correlation ab { nullptr, mParamA->getId(), mParamB->getId(), 0.5 };
    Correlation *addedAB { ab.appendToModel() };
    Correlation ac { nullptr, mParamA->getId(), mParamC->getId(), 0.1 };
    Correlation *addedAC { ac.appendToModel() };
    Q_UNUSED( addedAC )

    // Changing just the coefficient, same parameters -> allowed
    Correlation updatedAB { *addedAB };
    updatedAB.setCorrelation( 0.9 );
    QVERIFY( Correlation::update( addedAB->getId(), &updatedAB ) );
    QCOMPARE(
        Correlation::getById( addedAB->getId() )->getCorrelation(), 0.9
    );

    // Changing to a pair that already exists elsewhere in the model ->
    // rejected
    Correlation conflict { nullptr, mParamA->getId(), mParamC->getId(), 0.2 };
    QTest::ignoreMessage(
        QtCriticalMsg,
        QRegularExpression(
            "Non-unique correlation could not be updated in the model"
        )
    );
    QVERIFY( !Correlation::update( addedAB->getId(), &conflict ) );

    // Changing to an invalid correlation (identical input parameters, or an
    // input parameter that doesn't exist) -> rejected
    Correlation identical { nullptr, mParamA->getId(), mParamA->getId(), 0.2 };
    Correlation unknown { nullptr, mParamA->getId(), QUuid::createUuid(), 0.2 };
    for ( Correlation *invalid : { &identical, &unknown } ) {
        QTest::ignoreMessage(
            QtCriticalMsg,
            QRegularExpression(
                "Invalid correlation could not be updated in the model"
            )
        );
        QVERIFY( !Correlation::update( addedAB->getId(), invalid ) );
    }

    // The correlation is unchanged
    const Correlation *unchanged { Correlation::getById( addedAB->getId() ) };
    QCOMPARE( unchanged->getInputParameterAId(), mParamA->getId() );
    QCOMPARE( unchanged->getInputParameterBId(), mParamB->getId() );
    QCOMPARE( unchanged->getCorrelation(), 0.9 );
}


void tst_correlation::applyDiff_addUpdateAndRemove() {
    Correlation corr { nullptr, mParamA->getId(), mParamB->getId(), 0.25 };
    Correlation *added { corr.appendToModel() };
    QUuid id { added->getId() };
    QJsonObject afterAdd { added->toJson() };

    // Simulate undo of an "add" transaction: before is empty, after is empty
    // -> the object must be removed
    Correlation::applyDiff( JsonDiff { id, DataType::Correlation, 0,
                                        QJsonObject {}, QJsonObject {} } );
    QCOMPARE( Correlation::getById( id ), nullptr );

    // Simulate redo of the "add" transaction: before empty, after contains
    // the full object state -> it must be re-inserted at the stored row
    Correlation::applyDiff( JsonDiff { id, DataType::Correlation, 0,
                                        QJsonObject {}, afterAdd } );
    Correlation *reAdded { Correlation::getById( id ) };
    QVERIFY( reAdded != nullptr );
    QCOMPARE( reAdded->getCorrelation(), 0.25 );

    // Simulate an update: only the changed key needs to be present
    QJsonObject patch {};
    patch[ "correlation" ] = 0.8;
    Correlation::applyDiff(
        JsonDiff { id, DataType::Correlation, 0, afterAdd, patch }
    );
    QCOMPARE( Correlation::getById( id )->getCorrelation(), 0.8 );
}


void tst_correlation::isConsistent_detectsInconsistentCorrelations() {
    // A perfect correlation on its own is consistent
    Correlation perfect { nullptr, mParamA->getId(), mParamB->getId(), 1. };
    QVERIFY( perfect.isConsistent() );

    Correlation ab { nullptr, mParamA->getId(), mParamB->getId(), 0.9 };
    QVERIFY( ab.appendToModel() );
    Correlation ac { nullptr, mParamA->getId(), mParamC->getId(), 0.9 };
    QVERIFY( ac.appendToModel() );

    // With r(A,B) = r(A,C) = 0.9, r(B,C) must be at least
    // 0.81 - 0.19 = 0.62
    Correlation inconsistent {
        nullptr, mParamB->getId(), mParamC->getId(), -0.9
    };
    QVERIFY( !inconsistent.isConsistent() );

    Correlation consistent { nullptr, mParamB->getId(), mParamC->getId(), 0.9 };
    QVERIFY( consistent.isConsistent() );

    // Exactly at the boundary the correlation matrix is positive
    // semi-definite (singular), which is consistent
    Correlation boundary { nullptr, mParamB->getId(), mParamC->getId(), 0.62 };
    QVERIFY( boundary.isConsistent() );
}


void tst_correlation::isConsistent_editModeReplacesSelectedCorrelation() {
    Correlation ab { nullptr, mParamA->getId(), mParamB->getId(), 0.9 };
    QVERIFY( ab.appendToModel() );
    Correlation ac { nullptr, mParamA->getId(), mParamC->getId(), 0.9 };
    QVERIFY( ac.appendToModel() );
    Correlation bc { nullptr, mParamB->getId(), mParamC->getId(), 0.9 };
    QVERIFY( bc.appendToModel() );   // The new correlation is selected
    QCOMPARE(
        Correlation::getSelected()->getInputParameterBId(),
        mParamC->getId()
    );

    // Editing the selected correlation B-C: the proposed value replaces 0.9
    Correlation edit { nullptr, mParamB->getId(), mParamC->getId(), -0.9 };
    QVERIFY( !edit.isConsistent( true ) );
    edit.setCorrelation( 0.8 );
    QVERIFY( edit.isConsistent( true ) );
}


QTEST_MAIN( tst_correlation )
#include "tst_correlation.moc"
