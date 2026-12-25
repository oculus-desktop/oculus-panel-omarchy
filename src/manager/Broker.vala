/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * The few things a sandboxed plugin may ask to have done outside its sandbox: one socket per plugin, one JSON request
 * per line, one JSON answer per line. Every request comes from plugin code.
 */
public class PanelPlugins.Broker : Object {
    private const size_t MAX_LINE = 16 * 1024;
    private const int64 MIN_INTERVAL = 2 * TimeSpan.SECOND;
    private const uint MAX_CONNECTIONS = 8;
    private uint connections = 0;

    public string id { get; construct; }
    /** The command line that runs argv in a terminal, in the plugin's sandbox */
    public delegate string[] TerminalCommand (string[] argv);

    /** The plugin's own panel; it cannot name another plugin's */
    public delegate bool ShellRequest (string method, string argument, string function);

    private TerminalCommand terminal_command;
    private unowned ShellRequest shell_request;
    private SocketService service = new SocketService ();
    private HashTable<string, int64?> last = new HashTable<string, int64?> (str_hash, str_equal);

    public Broker (string id, owned TerminalCommand terminal_command, ShellRequest shell_request) {
        Object (id: id);
        this.terminal_command = (owned) terminal_command;
        this.shell_request = shell_request;
    }

    public void start (string socket_path) throws Error {
        FileUtils.unlink (socket_path);
        service.add_address (new UnixSocketAddress (socket_path), STREAM, DEFAULT, null, null);
        service.incoming.connect ((connection) => {
            // Plugin code may open as many as it likes and say nothing
            if (connections >= MAX_CONNECTIONS) {
                return true;
            }
            connections++;
            serve.begin (connection, (obj, result) => {
                serve.end (result);
                connections--;
            });
            return true;
        });
        service.start ();
    }

    public void stop () {
        service.stop ();
        service.close ();
    }

    private async void serve (SocketConnection connection) {
        try {
            connection.socket.timeout = 10;
            var buffer = new uint8[MAX_LINE];
            size_t length = 0;
            while (length < MAX_LINE && !("\n" in (string) buffer)) {
                var read = yield connection.input_stream.read_async (buffer[length:MAX_LINE - 1]);
                if (read <= 0) {
                    return;
                }
                length += read;
            }

            var error = handle ((string) buffer);
            var builder = new Json.Builder ();
            builder.begin_object ().set_member_name ("ok").add_boolean_value (error == null);
            if (error != null) {
                builder.set_member_name ("error").add_string_value (error);
            }
            builder.end_object ();
            yield connection.output_stream.write_all_async ((Json.to_string (builder.get_root (), false) + "\n").data,
                                                            Priority.DEFAULT, null, null);
        } catch (Error e) {
            debug ("%s: %s", id, e.message);
        }
    }

    /** Null when done, otherwise why not */
    public string? handle (string line) {
        var parser = new Json.Parser ();
        try {
            parser.load_from_data (line.split ("\n")[0]);
        } catch (Error e) {
            return "not JSON";
        }

        var root = parser.get_root ();
        if (root == null || root.get_node_type () != OBJECT) {
            return "not an object";
        }

        var request = root.get_object ();
        var action = get_string (request, "action");
        if (action == "shell") {
            var method = get_string (request, "method");
            if (method != "summon" && method != "hide" && method != "toggle" && method != "call") {
                return "unknown method";
            }
            if (get_string (request, "id") != id) {
                return "only its own panel";
            }
            return shell_request (method, get_string (request, "payload"), get_string (request, "function")) ? null :
                   "no panel";
        }

        if (action != "notify" && action != "open-url" && action != "terminal") {
            return "unknown action";
        }

        var now = get_monotonic_time ();
        if (last.contains (action) && now - last[action] < MIN_INTERVAL) {
            return "too soon";
        }
        last[action] = now;

        try {
            switch (action) {
                case "notify":
                    var notification = new Notification (get_string (request, "summary").make_valid ().substring (0, -1));
                    // Says which plugin it is from, whatever the plugin writes
                    notification.set_body ("%s\n%s".printf (get_string (request, "body"), "— " + id));
                    GLib.Application.get_default ().send_notification (null, notification);
                    return null;

                case "open-url":
                    var url = get_string (request, "url");
                    var scheme = Uri.parse_scheme (url);
                    if (scheme != "https" && scheme != "http" && scheme != "mailto") {
                        return "not a web or mail address";
                    }
                    AppInfo.launch_default_for_uri (url, null);
                    return null;

                default:
                    var argv = request.has_member ("command") ? request.get_member ("command") : null;
                    if (argv == null || argv.get_node_type () != ARRAY || argv.get_array ().get_length () == 0) {
                        return "no command";
                    }

                    string[] command = {};
                    foreach (var node in argv.get_array ().get_elements ()) {
                        if (node.get_value_type () != typeof (string)) {
                            return "not a command";
                        }
                        command += node.get_string ();
                    }

                    string[] quoted = {};
                    foreach (unowned var arg in terminal_command (command)) {
                        quoted += Shell.quote (arg);
                    }
                    new Subprocess (NONE, "com.oculusdesktop.terminal", "--execute=" + string.joinv (" ", quoted));
                    return null;
            }
        } catch (Error e) {
            return e.message;
        }
    }

    private static string get_string (Json.Object object, string member) {
        var node = object.has_member (member) ? object.get_member (member) : null;
        return node != null && node.get_value_type () == typeof (string) ? node.get_string () : "";
    }
}
