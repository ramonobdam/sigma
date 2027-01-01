// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#include "transaction.h"


Transaction::Transaction() : mDiffs {}, mLabel {} {}


QString Transaction::getLabel() const {
    return mLabel;
}


const QList<JsonDiff> & Transaction::getDiffs() const {
    return mDiffs;
}


bool Transaction::isEmpty() const {
    return mDiffs.isEmpty();
}


void Transaction::addDiff( const JsonDiff &diff ) {
    mDiffs.append( diff );
}


void Transaction::setLabel( const QString &label ) {
    mLabel = label;
}
