# Development notes

Decisions behind the current code. Only conclusions are kept here; the
pre-public history (with the experiments) is not part of this repository.

## Adopted

- Plain frameless maximized window (not a Plasma popup / DashboardWindow).
- GNOME-style adaptive grid; 7×4 maximum per page.
- One unified manual order (`gridOrder`) for apps and folders.
- Folders as a separate level with a KWin-blurred backdrop; default 5×3.
- Search + top-level category filter (Office, Development, Graphics,
  Multimedia, Internet, Games, Education, System, Utilities, Settings,
  Accessibility, Wine, Waydroid).
- Power actions (suspend, shut down, reboot, switch user).
- Panel icon: monochrome closed, colourful open; custom icons untouched.
- Close on Escape, empty-space click or panel button; context menu never
  closes the launcher.
- Full keyboard navigation.
- Page position kept across open/close.
- `install.sh` (install / `--no-plugin` / `--uninstall`), bilingual README,
  GPL-2.0-or-later, Plasma 6.2 minimum.

## Not adopted

- Favorites page and drag-to-favorite.
- Frequently-used page (`RecentUsageModel`).
- Automatic folder seeding from categories.
- Hiding task-manager-pinned apps from the grid.
- Custom “Unpin from task manager” action.
- “Sort applications by name” context-menu entry.
- Static panel active indicator (highlight/underline).
- Folder backdrop from a content snapshot + MultiEffect blur.
- Plasma popup launcher, KWin scripts, LayerShell app, declarative KWin effect.
