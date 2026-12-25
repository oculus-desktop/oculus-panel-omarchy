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
