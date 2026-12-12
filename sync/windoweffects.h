/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#pragma once

#include <QObject>

class QWindow;

// QML singleton that adopts the launcher window the same way Kicker's
// DashboardWindow does: plasma-shell integration (skip taskbar/switcher on
// Wayland) plus KWin blur behind.
class WindowEffects : public QObject
{
    Q_OBJECT

public:
    explicit WindowEffects(QObject *parent = nullptr);

    Q_INVOKABLE void adopt(QWindow *window);
};
