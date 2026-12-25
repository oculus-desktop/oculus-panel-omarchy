/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/** The process that draws one widget, and the socket it talks over: one JSON object per line. */
public class PanelPlugins.Host : Object {
    public Widget widget { get; construct; }
    public uint width { get; private set; default = 0; }
    public signal void popup_changed (bool open);

    private const uint MAX_WIDTH = 2000;
    private const int MAX_RESTARTS = 3;

    private SocketService service = new SocketService ();
    private SocketConnection? connection;
    private Subprocess? process;
    private string socket_path;
    private string? slot_message;
    private bool popup_open = false;
    private int restarts = 0;
    private bool stopped = false;

    public Host (Widget widget) {
        Object (widget: widget);
    }

    public void start (string runtime_dir) throws Error {
        socket_path = Path.build_filename (runtime_dir, widget.id + ".sock");
        FileUtils.unlink (socket_path);
        service.add_address (new UnixSocketAddress (socket_path), STREAM, DEFAULT, null, null);
        service.incoming.connect ((incoming) => {
            read.begin (incoming);
            return true;
        });
        service.start ();
        spawn ();
    }

    public void stop () {
        stopped = true;
        service.stop ();
        service.close ();
        process?.force_exit ();
        FileUtils.unlink (socket_path);
    }

    public void set_slot (string output, int x, int y, int height, string foreground, bool visible) {
        var builder = new Json.Builder ();
        builder.begin_object ()
            .set_member_name ("type").add_string_value ("slot")
            .set_member_name ("output").add_string_value (output)
            .set_member_name ("x").add_int_value (x)
            .set_member_name ("y").add_int_value (y)
            .set_member_name ("height").add_int_value (height)
            .set_member_name ("foreground").add_string_value (foreground)
            .set_member_name ("visible").add_boolean_value (visible)
            .end_object ();
        slot_message = Json.to_string (builder.get_root (), false);
        send (slot_message);
    }

    public void close_popup () {
        if (popup_open) {
            send ("{\"type\":\"close\"}");
        }
    }

    private void send (string line) {
        if (connection == null) {
            return;
        }

        try {
            connection.output_stream.write_all ((line + "\n").data, null);
        } catch (Error e) {
            warning ("%s: %s", widget.id, e.message);
        }
    }

    private void spawn () {
        var launcher = new SubprocessLauncher (NONE);
        launcher.setenv ("OCULUS_PLUGIN_ID", widget.id, true);
        launcher.setenv ("OCULUS_PLUGIN_WIDGET", widget.widget_path, true);
        launcher.setenv ("OCULUS_PLUGIN_SERVICE", widget.service_path, true);
        launcher.setenv ("OCULUS_PLUGIN_SETTINGS", widget.settings, true);
        launcher.setenv ("OCULUS_PLUGIN_SOCKET", socket_path, true);

        // The override is for tests, which wrap the host
        var command = Environment.get_variable ("OCULUS_PANEL_PLUGINS_HOST") ?? HOST_PATH;
        try {
            process = launcher.spawnv ({ command, "-p", Path.build_filename (SHELL_DIR, "shell.qml") });
        } catch (Error e) {
            warning ("Could not start the host of %s: %s", widget.id, e.message);
            return;
        }

        process.wait_async.begin (null, (obj, result) => {
            try {
                process.wait_async.end (result);
            } catch (Error e) {
                warning ("%s: %s", widget.id, e.message);
            }

            if (stopped) {
                return;
            }

            connection = null;
            width = 0;
            set_popup (false);

            if (restarts++ < MAX_RESTARTS) {
                Timeout.add_seconds_once (1, () => {
                    if (!stopped) {
                        spawn ();
                    }
                });
            } else {
                warning ("The host of %s keeps stopping; giving up", widget.id);
            }
        });
    }

    private async void read (SocketConnection incoming) {
        connection = incoming;
        if (slot_message != null) {
            send (slot_message);
        }

        var input = new DataInputStream (incoming.input_stream);
        try {
            string? line;
            while ((line = yield input.read_line_utf8_async ()) != null) {
                receive (line);
            }
        } catch (Error e) {
            debug ("%s: %s", widget.id, e.message);
        }
    }

    // What the host says comes from plugin code: take nothing on trust
    private void receive (string line) {
        var parser = new Json.Parser ();
        try {
            parser.load_from_data (line);
        } catch (Error e) {
            return;
        }

        var root = parser.get_root ();
        if (root == null || root.get_node_type () != OBJECT) {
            return;
        }

        var message = root.get_object ();
        var type = message.get_member ("type");
        if (type == null || type.get_value_type () != typeof (string)) {
            return;
        }

        var value = message.get_member (type.get_string () == "width" ? "width" : "open");
        if (value == null || value.get_node_type () != VALUE) {
            return;
        }

        if (type.get_string () == "width" && value.get_value_type () == typeof (int64)) {
            width = (uint) value.get_int ().clamp (0, MAX_WIDTH);
        } else if (type.get_string () == "popup" && value.get_value_type () == typeof (bool)) {
            set_popup (value.get_boolean ());
        }
    }

    private void set_popup (bool open) {
        if (open != popup_open) {
            popup_open = open;
            popup_changed (open);
        }
    }
}
