/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include <QObject>
#include <QVariantMap>

// Maps "applications:foo.desktop" ids to the desktop entry's Categories.
class AppCategories : public QObject
{
    Q_OBJECT

public:
    explicit AppCategories(QObject *parent = nullptr);

    Q_INVOKABLE QVariantMap categories() const;
};
