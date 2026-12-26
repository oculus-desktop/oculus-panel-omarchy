/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/** A plugin that shell.json places in the bar or enables, and that is installed. */
public class PanelPlugins.Widget : Object {
    public string id { get; construct; }
    /** Empty for a plugin that is not in the bar */
    public string widget_path { get; construct; }
    /** The panel, overlay or menu it can be asked to show; empty without one */
    public string panel_path { get; construct; }
    public string service_path { get; construct; }
    /** The layout entry without its id, as JSON */
    public string settings { get; construct; }

    public Widget (string id, string widget_path, string panel_path, string service_path, string settings) {
        Object (id: id, widget_path: widget_path, panel_path: panel_path, service_path: service_path, settings: settings);
    }

    public bool equals (Widget other) {
        return id == other.id && widget_path == other.widget_path && service_path == other.service_path &&
               panel_path == other.panel_path && settings == other.settings;
    }
}

/** Omarchy's configuration: ~/.config/omarchy/shell.json and ~/.config/omarchy/plugins/<id>/manifest.json */
namespace PanelPlugins.Config {
    private const string[] SECTIONS = { "left", "centerBegin", "center", "centerEnd", "right", "tray" };

    /**
     * The plugins to run: those of the bar layout in its order, then those "plugins" enables. An entry that cannot be
     * used is left out.
     */
    public GenericArray<Widget> load (string config_dir) {
        var widgets = new GenericArray<Widget> ();
        var seen = new GenericSet<string> (str_hash, str_equal);

        var root = parse (Path.build_filename (config_dir, "shell.json"));
        var layout = get_object (get_object (root, "bar"), "layout");

        foreach (unowned var section in SECTIONS) {
            var node = layout == null ? null : layout.get_member (section);
            if (node == null || node.get_node_type () != ARRAY) {
                continue;
            }

            foreach (var entry in node.get_array ().get_elements ()) {
                var widget = load_entry (config_dir, entry, true);
                if (widget != null && !(widget.id in seen)) {
                    seen.add (widget.id);
                    widgets.add (widget);
                }
            }
        }

        var enabled = root == null ? null : root.get_member ("plugins");
        if (enabled != null && enabled.get_node_type () == ARRAY) {
            foreach (var entry in enabled.get_array ().get_elements ()) {
                var widget = load_entry (config_dir, entry, false);
                if (widget != null && !(widget.id in seen)) {
                    seen.add (widget.id);
                    widgets.add (widget);
                }
            }
        }

        return widgets;
    }

    private Widget? load_entry (string config_dir, Json.Node entry, bool in_bar) {
        var settings = new Json.Object ();
        string? id = null;

        if (entry.get_node_type () == OBJECT) {
            var object = entry.get_object ();
            id = get_string (object, "id");
            object.foreach_member ((o, name, value) => {
                if (name != "id") {
                    settings.set_member (name, value.copy ());
                }
            });
        } else if (entry.get_value_type () == typeof (string)) {
            id = entry.get_string ();
        }

        // Omarchy's own widgets have no folder, and an id must not lead out of the plugins folder
        if (id == null || !is_valid_id (id)) {
            return null;
        }

        var folder = Path.build_filename (config_dir, "plugins", id);
        var manifest = parse (Path.build_filename (folder, "manifest.json"));
        var entry_points = get_object (manifest, "entryPoints");
        var widget_path = in_bar ? resolve (folder, get_string (entry_points, "barWidget")) : null;
        var panel_path = resolve (folder, get_string (entry_points, "panel")) ??
                         resolve (folder, get_string (entry_points, "overlay")) ??
                         resolve (folder, get_string (entry_points, "menu"));
        var service_path = resolve (folder, get_string (entry_points, "service"));
        if (widget_path == null && (in_bar || (panel_path == null && service_path == null))) {
            return null;
        }

        var node = new Json.Node (OBJECT);
        node.set_object (settings);
        return new Widget (id, widget_path ?? "", panel_path ?? "", service_path ?? "",
                           Json.to_string (node, false));
    }

    /**
     * Keeps a plugin's new settings in its own entry of shell.json, where Omarchy keeps them. It changes no other
     * entry and adds none. False if there is nothing to change.
     */
    public bool save_settings (string config_dir, string id, Json.Object settings) throws Error {
        var path = Path.build_filename (config_dir, "shell.json");
        var parser = new Json.Parser ();
        parser.load_from_file (path);
        var root = parser.get_root ();
        if (root == null || root.get_node_type () != OBJECT) {
            return false;
        }

        var changed = false;
        var layout = get_object (get_object (root.get_object (), "bar"), "layout");
        foreach (unowned var section in SECTIONS) {
            changed = replace_entry (layout, section, id, settings) || changed;
        }
        changed = replace_entry (root.get_object (), "plugins", id, settings) || changed;

        if (changed) {
            var generator = new Json.Generator () { root = root, pretty = true, indent = 2 };
            FileUtils.set_contents (path, generator.to_data (null) + "\n");
        }
        return changed;
    }

    private bool replace_entry (Json.Object? parent, string name, string id, Json.Object settings) {
        var node = parent == null ? null : parent.get_member (name);
        if (node == null || node.get_node_type () != ARRAY) {
            return false;
        }

        var array = new Json.Array ();
        var changed = false;
        foreach (var entry in node.get_array ().get_elements ()) {
            if (entry_id (entry) != id) {
                array.add_element (entry.copy ());
                continue;
            }

            var next = new Json.Object ();
            next.set_string_member ("id", id);
            settings.foreach_member ((o, key, value) => {
                if (key != "id") {
                    next.set_member (key, value.copy ());
                }
            });
            var replacement = new Json.Node (OBJECT);
            replacement.set_object (next);
            changed = changed || !replacement.equal (entry);
            array.add_element (replacement);
        }

        if (changed) {
            parent.set_array_member (name, array);
        }
        return changed;
    }

    private string? entry_id (Json.Node entry) {
        if (entry.get_node_type () == OBJECT) {
            return get_string (entry.get_object (), "id");
        }
        return entry.get_value_type () == typeof (string) ? entry.get_string () : null;
    }

    /** shell.json as a plugin may read it: its own entries and nothing of the others */
    public string own_shell_json (string config_dir, string id) {
        var root = parse (Path.build_filename (config_dir, "shell.json"));
        var layout = get_object (get_object (root, "bar"), "layout");
        var own_layout = new Json.Object ();
        foreach (unowned var section in SECTIONS) {
            own_layout.set_array_member (section, own_entries (layout, section, id));
        }

        var bar = new Json.Object ();
        bar.set_object_member ("layout", own_layout);
        var own = new Json.Object ();
        own.set_int_member ("version", 1);
        own.set_object_member ("bar", bar);
        own.set_array_member ("plugins", own_entries (root, "plugins", id));

        var node = new Json.Node (OBJECT);
        node.set_object (own);
        return Json.to_string (node, true);
    }

    /** The settings a plugin wrote into its copy of shell.json, or null if it has no entry there */
    public Json.Object? own_settings (string json, string id) {
        var parser = new Json.Parser ();
        try {
            parser.load_from_data (json);
        } catch (Error e) {
            return null;
        }
        var node = parser.get_root ();
        if (node == null || node.get_node_type () != OBJECT) {
            return null;
        }

        var root = node.get_object ();
        var layout = get_object (get_object (root, "bar"), "layout");
        Json.Array[] places = {};
        foreach (unowned var section in SECTIONS) {
            places += own_entries (layout, section, id);
        }
        places += own_entries (root, "plugins", id);
        foreach (unowned var entries in places) {
            foreach (var entry in entries.get_elements ()) {
                if (entry.get_node_type () == OBJECT) {
                    return entry.get_object ();
                }
            }
        }
        return null;
    }

    private Json.Array own_entries (Json.Object? parent, string name, string id) {
        var found = new Json.Array ();
        var node = parent == null ? null : parent.get_member (name);
        if (node != null && node.get_node_type () == ARRAY) {
            foreach (var entry in node.get_array ().get_elements ()) {
                if (entry_id (entry) == id) {
                    found.add_element (entry.copy ());
                }
            }
        }
        return found;
    }

    public bool is_valid_id (string id) {
        return Regex.match_simple ("^[A-Za-z0-9][A-Za-z0-9._-]*$", id) && !id.contains ("..");
    }

    /** A file of the plugin, or null if the name points anywhere else */
    private string? resolve (string folder, string? name) {
        if (name == null || Path.is_absolute (name) || ".." in name.split ("/")) {
            return null;
        }

        var path = Path.build_filename (folder, name);
        return FileUtils.test (path, IS_REGULAR) ? path : null;
    }

    private Json.Object? parse (string path) {
        try {
            var parser = new Json.Parser ();
            parser.load_from_file (path);
            var root = parser.get_root ();
            return root != null && root.get_node_type () == OBJECT ? root.get_object () : null;
        } catch (Error e) {
            if (!(e is FileError.NOENT)) {
                warning ("Could not read %s: %s", path, e.message);
            }
            return null;
        }
    }

    private Json.Object? get_object (Json.Object? parent, string name) {
        var node = parent == null ? null : parent.get_member (name);
        return node != null && node.get_node_type () == OBJECT ? node.get_object () : null;
    }

    private string? get_string (Json.Object? parent, string name) {
        var node = parent == null ? null : parent.get_member (name);
        return node != null && node.get_value_type () == typeof (string) ? node.get_string () : null;
    }
}
