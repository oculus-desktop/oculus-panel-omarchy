/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

[DBus (name = "com.oculusdesktop.PanelPlugins")]
public class FakePlugins : Object {
    public struct Info {
        public string id;
        public uint width;
    }

    public signal void changed ();
    public signal void width_changed (string id, uint width);
    public signal void popup_opened (string id);

    [DBus (visible = false)]
    public Info[] widgets = {};
    [DBus (visible = false)]
    public GenericArray<string> slots = new GenericArray<string> ();

    public Info[] list () throws Error {
        return widgets;
    }

    public void set_slot (string id, string output, int x, int y, int height, string foreground, bool visible) throws Error {
        slots.add ("%s %d %s".printf (id, height, visible.to_string ()));
    }

    public void close_popups () throws Error {
    }
}

private delegate bool Condition ();

private void wait_until (Condition condition, string what) {
    var context = MainContext.default ();
    var deadline = get_monotonic_time () + 10 * TimeSpan.SECOND;
    var tick = Timeout.add (20, () => Source.CONTINUE);
    while (!condition ()) {
        if (get_monotonic_time () > deadline) {
            error ("Timed out waiting for %s", what);
        }
        context.iteration (true);
    }
    Source.remove (tick);
}

private uint children (Gtk.Widget box) {
    uint count = 0;
    for (var child = box.get_first_child (); child != null; child = child.get_next_sibling ()) {
        count++;
    }
    return count;
}

private bool slot_seen (FakePlugins service, string start) {
    for (uint i = 0; i < service.slots.length; i++) {
        if (service.slots[i].has_prefix (start) && service.slots[i].has_suffix ("true")) {
            return true;
        }
    }
    return false;
}

private TestDBus test_bus;

int main (string[] args) {
    Test.init (ref args);
    var display = Environment.get_variable ("DISPLAY");
    test_bus = new TestDBus (NONE);
    test_bus.up ();
    // which unsets this
    Environment.set_variable ("DISPLAY", display ?? "", true);
    // The package's build has no display to show a panel on
    if (!Gtk.init_check ()) {
        return 77;
    }

    Test.add_func ("/indicator/slots", () => {
        var service = new FakePlugins ();
        service.widgets = { FakePlugins.Info () { id = "a", width = 30 } };
        DBusConnection bus;
        try {
            bus = Bus.get_sync (SESSION);
            bus.exit_on_close = false;
            bus.register_object ("/com/oculusdesktop/PanelPlugins", service);
            bus.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
                           new Variant ("(su)", "com.oculusdesktop.PanelPlugins", 0), null, NONE, -1);
        } catch (Error e) {
            error ("%s", e.message);
        }

        var indicator = new PanelPlugins.Indicator ();
        assert_null (indicator.get_widget ());
        indicator.opened ();
        indicator.closed ();
        var box = indicator.get_display_widget ();
        wait_until (() => children (box) == 1 && indicator.visible, "a slot");

        var window = new Gtk.Window () { child = box, default_width = 300, default_height = 40 };
        window.present ();
        wait_until (() => slot_seen (service, "a "), "the slot's place");

        service.width_changed ("a", 50);
        wait_until (() => box.get_first_child ().width_request == 50, "the new width");
        service.popup_opened ("a");

        service.widgets = {};
        service.changed ();
        wait_until (() => children (box) == 0 && !indicator.visible, "no slots");

        window.destroy ();
    });

    Test.add_func ("/indicator/sessions-only", () => {
        var module = Module.open (null, LAZY);
        assert_null (get_indicator (module, Wingpanel.ServerType.GREETER));
        assert_nonnull (get_indicator (module, Wingpanel.ServerType.SESSION));
    });

    return Test.run ();
}
