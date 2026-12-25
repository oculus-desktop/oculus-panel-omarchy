/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

public struct PanelPlugins.WidgetInfo {
    public string id;
    public uint width;
}

[DBus (name = "com.oculusdesktop.PanelPlugins")]
private interface PanelPlugins.Remote : DBusProxy {
    public signal void changed ();
    public signal void width_changed (string id, uint width);
    public signal void popup_opened (string id);
    public abstract async WidgetInfo[] list () throws Error;
    public abstract async void set_slot (string id, string output, int x, int y, int height, string foreground,
                                         bool visible) throws Error;
    public abstract async void close_popups () throws Error;
}

/** An empty place in the panel, as wide as the widget that another process draws over it */
private class PanelPlugins.Slot : Gtk.Box {
    public string id { get; construct; }
    public string? sent = null;

    public Slot (string id) {
        Object (id: id, height_request: 24, valign: Gtk.Align.CENTER);
    }
}

public class PanelPlugins.Indicator : Wingpanel.Indicator {
    private Gtk.Box box = new Gtk.Box (HORIZONTAL, 0);
    private Remote? remote;
    private Gdk.FrameClock? clock;
    private bool watching_clicks = false;

    public Indicator () {
        Object (code_name: "omarchy");
    }

    construct {
        box.map.connect (on_map);
        box.unmap.connect (() => update_slots ());
        connect_remote.begin ();
    }

    public override Gtk.Widget get_display_widget () {
        return box;
    }

    // Each widget opens its own panel
    public override Gtk.Widget? get_widget () {
        return null;
    }

    public override void opened () {}
    public override void closed () {}

    private async void connect_remote () {
        try {
            remote = yield Bus.get_proxy (SESSION, "com.oculusdesktop.PanelPlugins", "/com/oculusdesktop/PanelPlugins");
            remote.changed.connect (() => reload.begin ());
            remote.width_changed.connect (set_width);
            // Closes whichever native popover is open
            remote.popup_opened.connect (() => close ());
            remote.notify["g-name-owner"].connect (() => reload.begin ());
            yield reload ();
        } catch (Error e) {
            warning ("Panel plugins are not available: %s", e.message);
        }
    }

    private async void reload () {
        WidgetInfo[] widgets = {};
        if (remote.g_name_owner != null) {
            try {
                widgets = yield remote.list ();
            } catch (Error e) {
                warning ("Could not list the panel plugins: %s", e.message);
            }
        }

        Gtk.Widget? child;
        while ((child = box.get_first_child ()) != null) {
            box.remove (child);
        }

        foreach (unowned var widget in widgets) {
            box.append (new Slot (widget.id));
            set_width (widget.id, widget.width);
        }

        // Kept visible while there is anything to show, so that the slots get a place to be measured
        visible = widgets.length > 0;
    }

    private void set_width (string id, uint width) {
        for (var child = box.get_first_child (); child != null; child = child.get_next_sibling ()) {
            var slot = (Slot) child;
            if (slot.id == id) {
                slot.width_request = (int) width;
                // A slot of no width still has to report itself once the widget has one
                slot.queue_resize ();
            }
        }

        box.queue_draw ();
    }

    private void on_map () {
        // Slots move when anything else in the panel changes size, so look again after every frame
        var next = box.get_frame_clock ();
        if (next != clock) {
            clock = next;
            clock.after_paint.connect (update_slots);
        }

        // A click anywhere in the panel closes a plugin's panel; the click still does what it would have done
        unowned var root = box.get_root () as Gtk.Widget;
        if (!watching_clicks && root != null) {
            watching_clicks = true;
            var click = new Gtk.GestureClick () {
                button = 0,
                propagation_phase = CAPTURE
            };
            click.pressed.connect (() => {
                if (remote != null) {
                    remote.close_popups.begin ();
                }
            });
            root.add_controller (click);
        }
    }

    private void update_slots () {
        unowned var root = box.get_root ();
        unowned var native = box.get_native ();
        if (remote == null || root == null || native == null) {
            return;
        }

        var monitor = box.get_display ().get_monitor_at_surface (native.get_surface ());
        var output = monitor?.connector ?? "";

        for (var child = box.get_first_child (); child != null; child = child.get_next_sibling ()) {
            var slot = (Slot) child;
            Graphene.Rect bounds;
            if (!slot.compute_bounds ((Gtk.Widget) root, out bounds)) {
                continue;
            }

            var x = (int) Math.round (bounds.origin.x);
            var y = (int) Math.round (bounds.origin.y);
            var height = (int) Math.round (bounds.size.height);
            var foreground = to_hex (slot.get_color ());
            var shown = slot.get_mapped () && height > 0;

            var state = "%s %d %d %d %s %s".printf (output, x, y, height, foreground, shown.to_string ());
            if (state != slot.sent) {
                slot.sent = state;
                remote.set_slot.begin (slot.id, output, x, y, height, foreground, shown);
            }
        }
    }

    private static string to_hex (Gdk.RGBA color) {
        return "#%02x%02x%02x".printf (
            (uint) (color.red * 255), (uint) (color.green * 255), (uint) (color.blue * 255)
        );
    }
}

public Wingpanel.Indicator? get_indicator (Module module, Wingpanel.ServerType server_type) {
    if (server_type != Wingpanel.ServerType.SESSION) {
        return null; // no plugins on the greeter
    }

    return new PanelPlugins.Indicator ();
}
