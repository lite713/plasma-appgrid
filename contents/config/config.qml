/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

import QtQuick

import org.kde.plasma.configuration

import "../ui/i18n.js" as I18n

ConfigModel {
    ConfigCategory {
        name: I18n.t("General", Qt.locale().name)
        icon: "preferences-desktop-plasma"
        source: "config/ConfigGeneral.qml"
    }

}
