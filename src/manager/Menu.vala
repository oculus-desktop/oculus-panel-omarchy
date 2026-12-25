/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * Omarchy's menu, answered with Oculus's own screens. A plugin names a route of that menu ("setup.network", or an
 * alias of one); it can only ever open one of the screens listed here.
 */
namespace PanelPlugins.Menu {
    /* A route opens the screen of the closest one above it: "setup.network.dns" that of "setup.network" */
    private const string[,] SCREENS = {
        { "root", "indicator:app-launcher" },
        { "apps", "indicator:app-launcher" },
        { "system", "indicator:quick-settings" },
        { "system.about", "settings://about" },
        { "setup", "settings://" },
        { "setup.default", "settings://applications/defaults" },
        { "setup.network", "settings://network" },
        { "setup.keyboard", "settings://input/keyboard" },
        { "setup.keyboard.keybindings", "settings://input/keyboard/shortcuts" },
        { "setup.input", "settings://input/pointer/mouse" },
        { "setup.region.language", "settings://language" },
        { "setup.region.timezone", "settings://time" },
        { "setup.security", "settings://security" },
        { "setup.power", "settings://power" },
        { "setup.audio", "settings://sound" },
        { "setup.bluetooth", "settings://network/bluetooth" },
        { "learn.keybindings", "settings://input/keyboard/shortcuts" },
        { "appearance", "settings://desktop/appearance" },
        { "appearance.background", "settings://desktop/wallpaper" },
        { "appearance.dock", "settings://desktop/dock" },
        { "appearance.font", "settings://desktop/text" }
    };

    private const string[,] ALIASES = {
        { "app", "apps" },
        { "applications", "apps" },
        { "settings", "setup" },
        { "style", "appearance" },
        { "power-menu", "system" },
        { "about", "system.about" },
        { "network", "setup.network" },
        { "dns", "setup.network" },
        { "keybindings", "learn.keybindings" },
        { "theme", "appearance" },
        { "themes", "appearance" },
        { "background", "appearance.background" },
        { "wallpaper", "appearance.background" },
        { "defaults", "setup.default" },
        { "power", "setup.power" }
    };

    /** "indicator:<name>" or a settings:// address, or null where Oculus has nothing for it */
    public string? screen (string route) {
        var id = route == "" ? "root" : route;
        for (int i = 0; i < ALIASES.length[0]; i++) {
            if (ALIASES[i, 0] == id) {
                id = ALIASES[i, 1];
                break;
            }
        }

        while (true) {
            for (int i = 0; i < SCREENS.length[0]; i++) {
                if (SCREENS[i, 0] == id) {
                    return SCREENS[i, 1];
                }
            }

            var dot = id.last_index_of_char ('.');
            if (dot < 0) {
                return null;
            }
            id = id.substring (0, dot);
        }
    }

    public void open (string screen) throws Error {
        if (screen.has_prefix ("indicator:")) {
            new Subprocess (NONE, "com.oculusdesktop.wingpanel", "--toggle-indicator=" + screen.substring (10));
        } else {
            AppInfo.launch_default_for_uri (screen, null);
        }
    }
}
