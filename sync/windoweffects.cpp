/*
    SPDX-FileCopyrightText: 2026 App Grid contributors

    SPDX-License-Identifier: GPL-2.0-or-later
*/

#include "windoweffects.h"

#include <QWindow>

#include <KWindowEffects>

#include <dlfcn.h>

namespace
{
using GetPlasmaShellIntegration = void *(*)(QWindow *);

// The upstream class is exported from libPlasmaQuick, but its public header
// pulls a private, uninstalled wayland-scanner header. Resolve the factory at
// runtime instead of linking it: if a Plasma update moves or drops the symbol,
// the window simply loses the skip-taskbar hint instead of failing to load.
GetPlasmaShellIntegration plasmaShellIntegration()
{
    static const GetPlasmaShellIntegration factory = [] {
        const char *const symbol = "_ZN29PlasmaShellWaylandIntegration3getEP7QWindow";
        return reinterpret_cast<GetPlasmaShellIntegration>(dlsym(RTLD_DEFAULT, symbol));
    }();
    return factory;
}
}

WindowEffects::WindowEffects(QObject *parent)
    : QObject(parent)
{
}

void WindowEffects::adopt(QWindow *window)
{
    if (!window) {
        return;
    }

    // Registers the window with KWin's plasma-shell extension: this takes
    // care of SkipSwitcher and SkipTaskbar, exactly like DashboardWindow.
    // Missing symbol (different Plasma version) is a silent no-op.
    if (const auto integration = plasmaShellIntegration()) {
        integration(window);
    }

    // Frosted glass behind the window; safe to re-call on every show.
    KWindowEffects::enableBlurBehind(window, true);
}
