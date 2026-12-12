/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later

    Optional bridge to the C++ QML plugin. Loaded through a Loader so the
    widget still works when the plugin is not installed (--no-plugin): the
    launcher then simply has no KWin blur / task-bar skipping and no
    application categories.
*/

import QtQuick

import org.kde.appgrid 1.0 as AppGridSync

Item {
    visible: false

    AppGridSync.AppCategories {
        id: categories
    }

    function categoryMap() {
        return categories.categories();
    }

    function adopt(window) {
        AppGridSync.WindowEffects.adopt(window);
    }
}
