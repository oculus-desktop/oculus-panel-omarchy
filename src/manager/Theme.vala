/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * The theme files Omarchy's kit reads: colors.toml from the desktop's light or dark style and accent color, and a
 * shell.toml that gives panels the Oculus look. The kit watches them, so plugins follow a change at once.
 *
 * Under the Stained Glass theme shell.toml also asks for glass: the kit's panels and menus turn see-through, take a
 * little of the accent color and ask the compositor to blur what is behind them. Never under high contrast.
 */
public class PanelPlugins.Theme : Object {
    public string dir { get; construct; }

    private bool dark = false;
    private string accent = "#3689e6";
    private bool stained_glass = false;
    private bool high_contrast = false;

    private const string APPEARANCE = "org.freedesktop.appearance";
    private const string DESKTOP = "io.elementary.settings-daemon.interface";

    public Theme (string dir) {
        Object (dir: dir);
    }

    public async void start () {
        DirUtils.create_with_parents (dir, 0700);
        write ();

        try {
            var bus = yield Bus.get (BusType.SESSION);
            bus.signal_subscribe ("org.freedesktop.portal.Desktop", "org.freedesktop.portal.Settings", "SettingChanged",
                                  "/org/freedesktop/portal/desktop", null, NONE,
                                  (c, sender, path, iface, name, parameters) => {
                var space = parameters.get_child_value (0).get_string ();
                var key = parameters.get_child_value (1).get_string ();
                if (apply (space, key, parameters.get_child_value (2).get_variant ())) {
                    write ();
                }
            });

            var reply = yield bus.call ("org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
                                        "org.freedesktop.portal.Settings", "ReadAll",
                                        new Variant ("(^as)", new string[] { APPEARANCE, DESKTOP }),
                                        new VariantType ("(a{sa{sv}})"), NONE, 5000);
            var all = reply.get_child_value (0);
            for (size_t i = 0; i < all.n_children (); i++) {
                var space = all.get_child_value (i).get_child_value (0).get_string ();
                var settings = all.get_child_value (i).get_child_value (1);
                for (size_t j = 0; j < settings.n_children (); j++) {
                    var entry = settings.get_child_value (j);
                    apply (space, entry.get_child_value (0).get_string (), entry.get_child_value (1).get_variant ());
                }
            }
            write ();
        } catch (Error e) {
            debug ("No desktop style to follow: %s", e.message);
        }
    }

    private bool apply (string space, string key, Variant value) {
        if (space == DESKTOP) {
            if (key == "theme" && value.is_of_type (VariantType.STRING)) {
                stained_glass = value.get_string () == "stained-glass";
                return true;
            }
            return false;
        }

        if (space != APPEARANCE) {
            return false;
        }

        if (key == "contrast" && value.is_of_type (VariantType.UINT32)) {
            high_contrast = value.get_uint32 () == 1;
            return true;
        }

        if (key == "color-scheme" && value.is_of_type (VariantType.UINT32)) {
            dark = value.get_uint32 () == 1;
            return true;
        }

        if (key == "accent-color" && value.is_of_type (new VariantType ("(ddd)"))) {
            double red, green, blue;
            value.get ("(ddd)", out red, out green, out blue);
            if (red >= 0 && red <= 1 && green >= 0 && green <= 1 && blue >= 0 && blue <= 1) {
                accent = "#%02x%02x%02x".printf ((uint) (red * 255), (uint) (green * 255), (uint) (blue * 255));
                return true;
            }
        }

        return false;
    }

    /* A quiet border like a popover's, and the accent color for what is chosen or has the keyboard */
    public const string SHELL = """[popups]
border = "foreground"
border-alpha = 0.18

[menu]
border = "foreground"
border-alpha = 0.18
selected-background = "accent"
selected-background-alpha = 0.18

[tooltip]
background = "#1a1a1a"
background-alpha = 0.9
text = "#ffffff"
border-alpha = 0

[controls]
normal-border-alpha = 0.18
selected-color = "accent"
selected-fill-alpha = 0.22
focus-color = "accent"
focus-border = "accent"
focus-border-width = 2
focus-border-alpha = 0.8
""";

    /* How solid a glass panel is and how much of the accent it takes: the values of the desktop's stylesheet */
    private const string GLASS = """
[glass]
alpha = 0.75
stain = 0.1
""";

    public static string shell (bool glass) {
        return glass ? SHELL + GLASS : SHELL;
    }

    public static string colors (bool dark, string accent) {
        string[,] values = {
            { "mode", dark ? "dark" : "light" },
            { "accent", accent },
            { "selection", dark ? "#4d4d4d" : "#d4d4d4" },
            { "muted", dark ? "#95a3ab" : "#667885" },
            { "background", dark ? "#333333" : "#fafafa" },
            { "foreground", dark ? "#fafafa" : "#333333" },
            { "urgent", dark ? "#ed5353" : "#c6262e" },
            { "red", dark ? "#ed5353" : "#c6262e" },
            { "orange", dark ? "#ffa154" : "#cc3b02" },
            { "yellow", dark ? "#ffe16b" : "#ad5f00" },
            { "green", dark ? "#9bdb4d" : "#3a9104" },
            { "cyan", dark ? "#43d6b5" : "#007367" },
            { "blue", dark ? "#64baff" : "#0d52bf" },
            { "magenta", dark ? "#cd9ef7" : "#7a36b1" }
        };

        var text = new StringBuilder ();
        for (int i = 0; i < values.length[0]; i++) {
            text.append_printf ("%s = \"%s\"\n", values[i, 0], values[i, 1]);
        }
        return text.str;
    }

    private void write () {
        try {
            FileUtils.set_contents (Path.build_filename (dir, "colors.toml"), colors (dark, accent));
            FileUtils.set_contents (Path.build_filename (dir, "shell.toml"), shell (stained_glass && !high_contrast));
        } catch (FileError e) {
            warning ("Could not write the theme: %s", e.message);
        }
    }
}
