// Sigma – Measurement Uncertainty Toolkit
// Copyright (c) 2025–2027 Ramon Obdam
// Licensed under the MIT License. See LICENSE file for details.

#ifndef STRINGUTILS_H
#define STRINGUTILS_H

#include <QLatin1StringView>
#include <QString>
#include <QUrl>

// Namespace with string conversion functions and string constants
namespace StringUtils {
    QString doubleToString( double value, int precision, char format = 'g' );
    QString addQuotes( const QString &string );
    QString contributionToPercentageString( double contri, int decimals = 1 );
    // Convergence factor (below 1) of a simulation that didn't converge, with 2
    // significant digits. At most 0.99: it's not rounded to 1.
    QString convergenceFactorToString( double factor );
    void setupLocale();

    // Cleaned absolute path of a file URL, to compare files. Empty when the URL
    // isn't a local file.
    QString urlToAbsolutePath( const QUrl &url );
    // Path of a (file) URL for display, with the native separators of the
    // platform (e.g. C:\dir\project.sig on Windows)
    QString urlToLocalPath( const QUrl &url );
    // File name of a (file) URL for display (e.g. project.sig)
    QString urlToFileName( const QUrl &url );

    constexpr QLatin1StringView csvSeparator { "," };
    constexpr QLatin1StringView endl { "\n" };
    constexpr QLatin1StringView infinite { "infinite" };
    // A result that has no value (e.g. it isn't finite)
    constexpr QLatin1StringView noValue { "-" };
    constexpr QLatin1StringView quote { "\"" };
}

#endif // STRINGUTILS_H
