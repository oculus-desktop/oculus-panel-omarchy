/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

using PanelPlugins;

private Permissions load (string json) throws Error {
    var path = Path.build_filename (DirUtils.make_tmp ("permissions-XXXXXX"), "p.json");
    FileUtils.set_contents (path, json);
    return Permissions.load (path);
}

private bool has_bind (GenericArray<string> args, string kind, string source) {
    for (uint i = 0; i + 1 < args.length; i++) {
        if (args[i] == kind && args[i + 1] == source) {
            return true;
        }
    }
    return false;
}

private GenericArray<string> arguments (Permissions permissions) {
    var paths = new Sandbox.Paths () {
        home = "/home/u", runtime_dir = "/run/user/1", plugin_dir = "/home/u/.config/omarchy/plugins/a",
        state_dir = "/home/u/.local/state/oculus-panel-plugins/a", omarchy_path = "/usr/share/o",
        theme_dir = "/run/user/1/theme"
    };
    return Sandbox.arguments (paths, permissions, "a");
}

private bool has (GenericArray<string> args, string arg) {
    for (uint i = 0; i < args.length; i++) {
        if (args[i] == arg) {
            return true;
        }
    }
    return false;
}

void main (string[] args) {
    Test.init (ref args);

    Test.add_func ("/scan/clipboard", () => {
        try {
            var dir = DirUtils.make_tmp ("scan-XXXXXX");
            var file = Path.build_filename (dir, "Widget.qml");
            FileUtils.set_contents (file, "Quickshell.clipboardText = token; exec([\"wl-copy\", token])");
            assert ("\"clipboard\" : false" in Scan.propose (dir));
            FileUtils.set_contents (file, "var text = Quickshell.clipboardText");
            assert ("\"clipboard\" : true" in Scan.propose (dir));
        } catch (Error e) {
            assert_not_reached ();
        }
    });

    Test.add_func ("/sandbox/nothing-allowed-by-default", () => {
        var sandbox = arguments (Permissions.load ("/nonexistent"));
        assert (has (sandbox, "--unshare-all") && !has (sandbox, "--share-net"));
        assert (!has_bind (sandbox, "--ro-bind", "/proc"));
        assert (has_bind (sandbox, "--bind", "/home/u/.local/state/oculus-panel-plugins/a"));
        assert (!has_bind (sandbox, "--bind", "/home/u") && !has_bind (sandbox, "--ro-bind", "/home/u"));
        assert (!has (sandbox, "--new-session")); // added for the host only
    });

    Test.add_func ("/sandbox/private-folders", () => {
        foreach (unowned var folder in new string[] { ".ssh", ".ssh/id_rsa", ".local/share", ".local/state", ".config", ".local",
                                                      ".local/share/keyrings", ".local/state/omarchy/current", ".var/app" }) {
            assert (Permissions.is_private (folder));
        }
        assert (!Permissions.is_private (".local/share/mise"));
        assert (!Permissions.is_private (".config/hypr"));
        assert (!Permissions.is_private ("Downloads"));
    });

    Test.add_func ("/sandbox/scan-folders", () => {
        try {
            var dir = DirUtils.make_tmp ("scan-XXXXXX");
            FileUtils.set_contents (Path.build_filename (dir, "Widget.qml"),
                "// reads ~/.ssh/id_rsa\n# ~/Secret\nrun(\"cat ~/.local/share/mise/x ~/.local/share ~/.ssh/key ~/Downloads\")\n");
            var found = Scan.propose (dir);
            assert ("~/.local/share/mise\"" in found);
            assert ("~/Downloads\"" in found);
            assert (!("ssh" in found) && !("Secret" in found));
        } catch (Error e) {
            Test.fail_printf ("%s", e.message);
        }
    });

    Test.add_func ("/sandbox/folders", () => {
        assert (Permissions.relative_folder ("~/a/./b/") == "a/b");
        assert (Permissions.relative_folder ("~/") == null);
        assert (Permissions.relative_folder ("/etc") == null);
        assert (Permissions.relative_folder ("~/a/../..") == null);
        assert (Permissions.may_write ("Documents/notes"));
        assert (Permissions.may_write (".cache/thing"));
        foreach (unowned var path in new string[] { ".bashrc", ".config/autostart", ".config/omarchy/plugins",
                                                    ".local/share/applications", ".ssh" }) {
            assert (!Permissions.may_write (path));
        }
    });

    Test.add_func ("/sandbox/dbus-names", () => {
        assert (Permissions.is_allowed_name ("org.bluez"));
        assert (Permissions.is_allowed_name ("org.mpris.MediaPlayer2.*"));
        foreach (unowned var name in new string[] { "org.freedesktop.systemd1", "com.oculusdesktop.PanelPlugins",
                                                    "org.*", "*", ":1.2", "org.freedesktop.Flatpak" }) {
            assert (!Permissions.is_allowed_name (name));
        }
    });

    Test.add_func ("/sandbox/permissions-file", () => {
        try {
            Test.expect_message (null, LogLevelFlags.LEVEL_WARNING, "*Not allowing the folder*");
            var permissions = load ("""{"network":true,"full_access":"yes","folders":[
                {"path":"~/.claude"}, {"path":"~/.ssh","write":true}, 3]}""");
            Test.assert_expected_messages ();
            assert (permissions.network && !permissions.full_access);
            assert (permissions.folders.length == 1);
            var sandbox = arguments (permissions);
            assert (has (sandbox, "--share-net"));
            assert (has_bind (sandbox, "--ro-bind-try", "/home/u/.claude"));
        } catch (Error e) {
            Test.fail_printf ("%s", e.message);
        }
    });

    Test.add_func ("/sandbox/scan", () => {
        try {
            var dir = DirUtils.make_tmp ("scan-XXXXXX");
            FileUtils.set_contents (Path.build_filename (dir, "Widget.qml"),
                                    "import Quickshell.Bluetooth\nrun(\"curl ~/.claude/x\")\n");
            var found = Scan.propose (dir);
            assert ("org.bluez" in found && "~/.claude/x" in found);
            var parser = new Json.Parser ();
            parser.load_from_data (found);
            assert (parser.get_root ().get_object ().get_boolean_member ("network"));
            assert (!parser.get_root ().get_object ().get_boolean_member ("windows"));
        } catch (Error e) {
            Test.fail_printf ("%s", e.message);
        }
    });

    Test.add_func ("/theme/colors", () => {
        assert ("mode = \"dark\"\n" in Theme.colors (true, "#123456"));
        assert ("accent = \"#123456\"\n" in Theme.colors (false, "#123456"));
    });

    Test.run ();
}
