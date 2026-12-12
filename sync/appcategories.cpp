/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "appcategories.h"

#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QStandardPaths>

#include <KService>

AppCategories::AppCategories(QObject *parent)
    : QObject(parent)
{
}

QVariantMap AppCategories::categories() const
{
    QVariantMap result;

    const QStringList directories = QStandardPaths::standardLocations(QStandardPaths::ApplicationsLocation);
    for (const QString &directory : directories) {
        QDirIterator iterator(directory, {QStringLiteral("*.desktop")}, QDir::Files,
                              QDirIterator::Subdirectories);
        while (iterator.hasNext()) {
            const QString path = iterator.next();
            const KService::Ptr service = KService::serviceByDesktopPath(path);
            if (!service || service->noDisplay()) {
                continue;
            }

            const QString id = QStringLiteral("applications:") + QFileInfo(path).fileName();
            // Same desktop file name in another directory: keep the first one
            // so ids stay stable regardless of scan order.
            if (!result.contains(id)) {
                result.insert(id, service->categories());
            }
        }
    }

    return result;
}
