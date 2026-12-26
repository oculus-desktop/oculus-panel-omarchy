/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * Reads a plugin's code and proposes the permissions it seems to need, for the user to look at. A scan cannot find
 * everything, and it grants nothing.
 */
namespace PanelPlugins.Scan {
    private const int MAX_FILE = 1024 * 1024;
    private const int MAX_FILES = 500;

    private const string[,] SERVICES = {
        { "system_bus", "Quickshell\\.Services\\.UPower", "org.freedesktop.UPower" },
        { "system_bus", "PowerProfiles", "org.freedesktop.UPower.PowerProfiles" },
        { "system_bus", "Quickshell\\.Bluetooth", "org.bluez" },
        { "system_bus", "Quickshell\\.Networking", "org.freedesktop.NetworkManager" },
        { "session_bus", "Quickshell\\.Services\\.Mpris", "org.mpris.MediaPlayer2.*" }
    };

    public string propose (string plugin_dir) {
        var code = new StringBuilder ();
        int files = 0;
        collect (File.new_for_path (plugin_dir), code, ref files);
        var text = code.str;

        var session = new GenericSet<string> (str_hash, str_equal);
        var system = new GenericSet<string> (str_hash, str_equal);
        for (int i = 0; i < SERVICES.length[0]; i++) {
            if (Regex.match_simple (SERVICES[i, 1], text)) {
                (SERVICES[i, 0] == "system_bus" ? system : session).add (SERVICES[i, 2]);
            }
        }

        // A path only mentioned in a comment is not a folder the plugin uses
        var uncommented = new StringBuilder ();
        foreach (unowned var line in text.split ("\n")) {
            var start = line.chug ();
            if (!start.has_prefix ("//") && !start.has_prefix ("#") && !start.has_prefix ("*")) {
                uncommented.append (line).append_c ('\n');
            }
        }

        var folders = new GenericSet<string> (str_hash, str_equal);
        try {
            MatchInfo match;
            var regex = new Regex ("(?:~|\\$HOME|\\$\\{HOME\\}|env\\([\"']HOME[\"']\\)\\s*\\+\\s*[\"'])/(\\.?[A-Za-z0-9_.-]+(?:/[A-Za-z0-9_.-]+){0,2})");
            for (regex.match (uncommented.str, 0, out match); match.matches (); match.next ()) {
                var folder = proposed_folder (match.fetch (1));
                if (folder != null) {
                    folders.add (folder);
                }
            }
        } catch (RegexError e) {
            critical ("%s", e.message);
        }

        var builder = new Json.Builder ();
        builder.begin_object ()
            .set_member_name ("network")
            .add_boolean_value (Regex.match_simple ("XMLHttpRequest|\\bcurl\\b|\\bwget\\b|\\burllib\\b|\\bfetch\\(", text))
            .set_member_name ("system_monitor")
            .add_boolean_value (Regex.match_simple ("/proc/\\[0-9|/proc/\\$|\\bps -|\\bps aux\\b", text))
            .set_member_name ("windows")
            .add_boolean_value (Regex.match_simple ("\\bhyprctl\\b|Quickshell\\.Hyprland|\\bToplevelManager\\b", text))
            .set_member_name ("previews")
            .add_boolean_value (Regex.match_simple ("\\bScreencopyView\\b", text))
            .set_member_name ("clipboard")
            // Setting Quickshell.clipboardText is copying, which needs nothing
            .add_boolean_value (Regex.match_simple ("\\bwl-paste\\b|\\bcliphist\\b|clipboardText\\b(?!\\s*=[^=])", text))
            .set_member_name ("controls")
            .add_boolean_value (Regex.match_simple (
                "omarchy-(brightness-display|toggle-nightlight|powerprofiles-(set|list)|bluetooth-power)\\b|switchxkblayout|" +
                "omarchy[- ](system[- ]lock|font[- ](set|current)|theme[- ]bg[- ]set)\\b", text))
            .set_member_name ("apps")
            .add_boolean_value (Regex.match_simple ("\\bDesktopEntries\\b|\\bgtk-launch\\b|\\bgio launch\\b|\\buwsm(-| )app\\b", text))
            .set_member_name ("folders").begin_array ();
        folders.foreach ((folder) => {
            builder.begin_object ().set_member_name ("path").add_string_value ("~/" + folder)
                .set_member_name ("write").add_boolean_value (false).end_object ();
        });
        builder.end_array ().set_member_name ("session_bus").begin_array ();
        session.foreach ((name) => builder.add_string_value (name));
        builder.end_array ().set_member_name ("system_bus").begin_array ();
        system.foreach ((name) => builder.add_string_value (name));
        builder.end_array ().end_object ();

        return Json.to_string (builder.get_root (), true);
    }

    // One program's own folder, such as ".config/nvim" or ".local/share/mise", and never the folders that hold them all
    private string? proposed_folder (string path) {
        var relative = Permissions.relative_folder ("~/" + path);
        if (relative == null) {
            return null;
        }

        var parts = relative.split ("/");
        var depth = parts[0] == ".local" ? 3 : 2;
        if (parts.length > depth) {
            relative = string.joinv ("/", parts[0:depth]);
        }

        // Its own settings and folder are there anyway
        var too_wide = relative == ".config" || relative == ".local" || relative == ".cache" ||
                       relative == ".local/share" || relative == ".local/state" || relative == ".config/omarchy";
        return too_wide || Permissions.is_private (relative) ? null : relative;
    }

    private void collect (File dir, StringBuilder code, ref int files) {
        try {
            var children = dir.enumerate_children ("standard::name,standard::type,standard::size", NOFOLLOW_SYMLINKS);
            FileInfo? info;
            while ((info = children.next_file ()) != null && files < MAX_FILES) {
                var name = info.get_name ();
                var child = dir.get_child (name);
                if (info.get_file_type () == DIRECTORY) {
                    if (name != ".git" && name != "tests" && name != "node_modules") {
                        collect (child, code, ref files);
                    }
                } else if (info.get_file_type () == REGULAR && info.get_size () <= MAX_FILE && is_code (name)) {
                    uint8[] contents;
                    child.load_contents (null, out contents, null);
                    var text = (string) contents;
                    if (text.validate ()) {
                        code.append (text).append_c ('\n');
                        files++;
                    }
                }
            }
        } catch (Error e) {
            warning ("Could not scan %s: %s", dir.get_path (), e.message);
        }
    }

    private bool is_code (string name) {
        foreach (unowned var suffix in new string[] { ".qml", ".js", ".sh", ".py" }) {
            if (name.has_suffix (suffix)) {
                return true;
            }
        }

        return !("." in name) && name != "LICENSE";
    }
}
