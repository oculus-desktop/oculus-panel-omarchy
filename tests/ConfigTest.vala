/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

private string make_config (string shell_json) throws Error {
    var dir = DirUtils.make_tmp ("panel-plugins-XXXXXX");
    FileUtils.set_contents (Path.build_filename (dir, "shell.json"), shell_json);
    return dir;
}

private void add_plugin (string dir, string id, string manifest) throws Error {
    var folder = Path.build_filename (dir, "plugins", id);
    DirUtils.create_with_parents (folder, 0700);
    FileUtils.set_contents (Path.build_filename (folder, "manifest.json"), manifest);
    FileUtils.set_contents (Path.build_filename (folder, "Widget.qml"), "");
}

private const string MANIFEST = "{\"entryPoints\":{\"barWidget\":\"Widget.qml\"}}";

void main (string[] args) {
    Test.init (ref args);

    Test.add_func ("/config/layout-order-and-settings", () => {
        try {
            var dir = make_config ("""{"bar":{"layout":{"right":[{"id":"b","n":2}],"left":["a",{"id":"b"}]}}}""");
            add_plugin (dir, "a", MANIFEST);
            add_plugin (dir, "b", MANIFEST);
            var widgets = PanelPlugins.Config.load (dir);
            assert (widgets.length == 2);
            assert (widgets[0].id == "a" && widgets[1].id == "b");
            assert (widgets[1].settings == "{}");
        } catch (Error e) {
            Test.fail_printf ("%s", e.message);
        }
    });

    Test.add_func ("/config/leaves-out-what-it-cannot-use", () => {
        try {
            var dir = make_config ("""{"bar":{"layout":{"right":[
                {"id":"omarchy.clock"}, {"id":"../a"}, 7, {"id":"escape"}, {"id":"panel-only"}, {"id":"ok","x":1}
            ]}}}""");
            add_plugin (dir, "escape", "{\"entryPoints\":{\"barWidget\":\"../ok/Widget.qml\"}}");
            add_plugin (dir, "panel-only", "{\"entryPoints\":{\"panel\":\"Widget.qml\"}}");
            add_plugin (dir, "ok", MANIFEST);
            var widgets = PanelPlugins.Config.load (dir);
            assert (widgets.length == 1);
            assert (widgets[0].id == "ok" && widgets[0].settings == "{\"x\":1}");
        } catch (Error e) {
            Test.fail_printf ("%s", e.message);
        }
    });

    Test.add_func ("/config/panels", () => {
        try {
            var dir = make_config ("""{"bar":{"layout":{"right":["both"]}},"plugins":[{"id":"panel"},"both","widget-only"]}""");
            add_plugin (dir, "both", "{\"entryPoints\":{\"barWidget\":\"Widget.qml\",\"overlay\":\"Widget.qml\"}}");
            add_plugin (dir, "panel", "{\"entryPoints\":{\"panel\":\"Widget.qml\"}}");
            add_plugin (dir, "widget-only", MANIFEST);
            var widgets = PanelPlugins.Config.load (dir);
            assert (widgets.length == 2);
            assert (widgets[0].id == "both" && widgets[0].widget_path != "" && widgets[0].panel_path != "");
            assert (widgets[1].id == "panel" && widgets[1].widget_path == "" && widgets[1].panel_path != "");
        } catch (Error e) {
            Test.fail_printf ("%s", e.message);
        }
    });

    Test.add_func ("/config/bad-files", () => {
        try {
            Test.expect_message (null, LogLevelFlags.LEVEL_WARNING, "*Could not read*");
            assert (PanelPlugins.Config.load (make_config ("not json")).length == 0);
            Test.assert_expected_messages ();
            assert (PanelPlugins.Config.load (make_config ("""{"bar":{"layout":{"right":{}}}}""")).length == 0);
            assert (PanelPlugins.Config.load ("/nonexistent").length == 0);
        } catch (Error e) {
            Test.fail_printf ("%s", e.message);
        }
    });

    Test.add_func ("/config/save-settings", () => {
        try {
            var dir = DirUtils.make_tmp ("config-XXXXXX");
            var path = Path.build_filename (dir, "shell.json");
            FileUtils.set_contents (path, """{"version":1,"bar":{"layout":{"right":["other",{"id":"a","mode":"x"}]}},"plugins":[{"id":"b","secret":"y"}]}""");

            var settings = new Json.Object ();
            settings.set_string_member ("mode", "z");
            settings.set_string_member ("id", "other");
            assert (PanelPlugins.Config.save_settings (dir, "a", settings));
            assert (!PanelPlugins.Config.save_settings (dir, "a", settings));
            assert (!PanelPlugins.Config.save_settings (dir, "absent", settings));

            var written = PanelPlugins.Config.own_settings ("{\"plugins\":[{\"id\":\"a\",\"mode\":\"w\"}]}", "a");
            assert_cmpstr (written.get_string_member ("mode"), EQ, "w");
            foreach (unowned var none in new string[] { "", "3", "{", "{\"plugins\":[\"a\"]}", "{\"plugins\":[{\"id\":\"b\"}]}" }) {
                assert_null (PanelPlugins.Config.own_settings (none, "a"));
            }

            var own = PanelPlugins.Config.own_shell_json (dir, "a");
            assert ("\"z\"" in own && !("secret" in own) && !("other" in own));
            string whole;
            FileUtils.get_contents (path, out whole);
            assert ("secret" in whole && "\"other\"" in whole && !("\"x\"" in whole));
        } catch (Error e) {
            assert_not_reached ();
        }
    });

    Test.run ();
}
