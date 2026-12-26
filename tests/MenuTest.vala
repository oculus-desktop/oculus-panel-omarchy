/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

int main (string[] args) {
    Test.init (ref args);

    Test.add_func ("/menu/routes", () => {
        assert_cmpstr (PanelPlugins.Menu.screen (""), EQ, "indicator:app-launcher");
        assert_cmpstr (PanelPlugins.Menu.screen ("root"), EQ, "indicator:app-launcher");
        assert_cmpstr (PanelPlugins.Menu.screen ("power-menu"), EQ, "indicator:quick-settings");
        assert_cmpstr (PanelPlugins.Menu.screen ("setup.network.dns"), EQ, "settings://network");
        assert_cmpstr (PanelPlugins.Menu.screen ("setup.region.timezone"), EQ, "settings://time");
        assert_cmpstr (PanelPlugins.Menu.screen ("keybindings"), EQ, "settings://input/keyboard/shortcuts");
        assert_null (PanelPlugins.Menu.screen ("install.package"));
        assert_null (PanelPlugins.Menu.screen ("settings://network"));
    });

    Test.add_func ("/menu/configs", () => {
        assert_cmpstr (PanelPlugins.Menu.config_screen ("/home/u/.config/hypr/input.lua"), EQ,
                       "settings://input/keyboard/layout");
        assert_cmpstr (PanelPlugins.Menu.config_screen ("/home/u/.config/hypr/bindings.conf"), EQ,
                       "settings://input/keyboard/shortcuts");
        assert_cmpstr (PanelPlugins.Menu.config_screen ("/home/u/.config/hypr/monitors.lua"), EQ, "settings://display");
        assert_null (PanelPlugins.Menu.config_screen ("/home/u/.config/hypr/autostart.lua"));
        assert_null (PanelPlugins.Menu.config_screen ("/home/u/input.lua"));
    });

    return Test.run ();
}
