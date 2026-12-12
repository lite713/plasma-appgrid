/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "appcategories.h"
#include "windoweffects.h"

#include <QQmlEngine>
#include <QQmlExtensionPlugin>

class AppGridSyncPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)

public:
    void registerTypes(const char *uri) override
    {
        qmlRegisterType<AppCategories>(uri, 1, 0, "AppCategories");

        qmlRegisterSingletonType<WindowEffects>(uri, 1, 0, "WindowEffects",
            [](QQmlEngine *, QJSEngine *) -> QObject * {
                return new WindowEffects();
            });
    }
};

#include "plugin.moc"
