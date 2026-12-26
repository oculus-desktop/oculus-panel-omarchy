/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * The desktop as Hyprland would describe it: the answers and events of Hyprland's IPC, made from gala's windows and
 * workspaces. Workspaces are numbered from 1, and a window's address is gala's id of it.
 */
namespace PanelPlugins.Hyprland {
    public class Window : Object {
        public uint64 uid;
        public string title = "";
        public string app_class = "";
        public int workspace;
        public bool focused;
        public bool hidden;
        public uint width;
        public uint height;
    }

    public class Monitor : Object {
        public string name = "";
        public int x;
        public int y;
        public int width;
        public int height;
        public double scale = 1;
        public bool primary;
    }

    public class Snapshot : Object {
        public GenericArray<Window> windows = new GenericArray<Window> ();
        public GenericArray<Monitor> monitors = new GenericArray<Monitor> ();
        public int n_workspaces = 1;
        /** From 0, as gala counts */
        public int active_workspace = 0;

        public Window? find (uint64 uid) {
            for (uint i = 0; i < windows.length; i++) {
                if (windows[i].uid == uid) {
                    return windows[i];
                }
            }
            return null;
        }
    }

    public enum ActionKind {
        NONE,
        ACTIVATE_WORKSPACE,
        FOCUS_WINDOW,
        MOVE_WINDOW,
        CLOSE_WINDOW
    }

    /** What a dispatch asks of the desktop */
    public class Action {
        public ActionKind kind = NONE;
        public uint64 uid = 0;
        /** From 0 */
        public int workspace = -1;
    }

    private string primary_name (Snapshot state) {
        for (uint i = 0; i < state.monitors.length; i++) {
            if (state.monitors[i].primary) {
                return state.monitors[i].name;
            }
        }
        return state.monitors.length > 0 ? state.monitors[0].name : "";
    }

    private void add_workspace_ref (Json.Builder builder, string member, int index) {
        builder.set_member_name (member).begin_object ()
            .set_member_name ("id").add_int_value (index + 1)
            .set_member_name ("name").add_string_value ((index + 1).to_string ())
            .end_object ();
    }

    private void add_window (Json.Builder builder, Window window) {
        builder.begin_object ()
            .set_member_name ("address").add_string_value ("0x%llx".printf (window.uid))
            .set_member_name ("title").add_string_value (window.title)
            .set_member_name ("initialTitle").add_string_value (window.title)
            .set_member_name ("class").add_string_value (window.app_class)
            .set_member_name ("initialClass").add_string_value (window.app_class)
            .set_member_name ("mapped").add_boolean_value (true)
            .set_member_name ("hidden").add_boolean_value (window.hidden)
            .set_member_name ("floating").add_boolean_value (true)
            .set_member_name ("monitor").add_int_value (0)
            .set_member_name ("pid").add_int_value (-1)
            .set_member_name ("focusHistoryID").add_int_value (window.focused ? 0 : 1);
        add_workspace_ref (builder, "workspace", window.workspace);
        builder.set_member_name ("at").begin_array ().add_int_value (0).add_int_value (0).end_array ()
            .set_member_name ("size").begin_array ().add_int_value (window.width).add_int_value (window.height).end_array ()
            .end_object ();
    }

    private void add_workspace (Json.Builder builder, Snapshot state, int index) {
        int count = 0;
        for (uint i = 0; i < state.windows.length; i++) {
            if (state.windows[i].workspace == index) {
                count++;
            }
        }

        builder.begin_object ()
            .set_member_name ("id").add_int_value (index + 1)
            .set_member_name ("name").add_string_value ((index + 1).to_string ())
            .set_member_name ("monitor").add_string_value (primary_name (state))
            .set_member_name ("monitorID").add_int_value (0)
            .set_member_name ("windows").add_int_value (count)
            .set_member_name ("hasfullscreen").add_boolean_value (false)
            .end_object ();
    }

    private string text (Json.Builder builder) {
        return Json.to_string (builder.get_root (), false);
    }

    /** The answer to "monitors", "workspaces" and the like, with or without the leading "j/" */
    public string? query (Snapshot state, string command) {
        var builder = new Json.Builder ();
        switch (command) {
            case "clients":
                builder.begin_array ();
                for (uint i = 0; i < state.windows.length; i++) {
                    add_window (builder, state.windows[i]);
                }
                builder.end_array ();
                return text (builder);

            case "activewindow":
                for (uint i = 0; i < state.windows.length; i++) {
                    if (state.windows[i].focused) {
                        add_window (builder, state.windows[i]);
                        return text (builder);
                    }
                }
                return "{}";

            case "workspaces":
                builder.begin_array ();
                for (int i = 0; i < state.n_workspaces; i++) {
                    add_workspace (builder, state, i);
                }
                builder.end_array ();
                return text (builder);

            case "activeworkspace":
                add_workspace (builder, state, state.active_workspace);
                return text (builder);

            case "monitors":
                builder.begin_array ();
                for (uint i = 0; i < state.monitors.length; i++) {
                    var monitor = state.monitors[i];
                    builder.begin_object ()
                        .set_member_name ("id").add_int_value (i)
                        .set_member_name ("name").add_string_value (monitor.name)
                        .set_member_name ("description").add_string_value (monitor.name)
                        .set_member_name ("x").add_int_value (monitor.x)
                        .set_member_name ("y").add_int_value (monitor.y)
                        .set_member_name ("width").add_int_value (monitor.width)
                        .set_member_name ("height").add_int_value (monitor.height)
                        .set_member_name ("scale").add_double_value (monitor.scale)
                        .set_member_name ("focused").add_boolean_value (monitor.primary);
                    add_workspace_ref (builder, "activeWorkspace", state.active_workspace);
                    builder.end_object ();
                }
                builder.end_array ();
                return text (builder);

            default:
                return null;
        }
    }

    private bool parse_window (Snapshot state, string selector, out uint64 uid) {
        uid = 0;
        return selector.has_prefix ("address:0x") &&
               uint64.try_parse (selector.substring (10), out uid, null, 16) && state.find (uid) != null;
    }

    // "3", "+1", "e-1": a workspace that exists, from 0; -1 otherwise
    private int parse_workspace (Snapshot state, string selector) {
        var value = selector.has_prefix ("e") || selector.has_prefix ("m") ? selector.substring (1) : selector;
        var relative = value.has_prefix ("+") || value.has_prefix ("-");
        int number;
        if (!int.try_parse (value.has_prefix ("+") ? value.substring (1) : value, out number)) {
            return -1;
        }

        var index = relative ? state.active_workspace + number : number - 1;
        return index >= 0 && index < state.n_workspaces ? index : -1;
    }

    /** The "dispatch" requests gala can carry out. Null for the others. */
    public Action? dispatch (Snapshot state, string request) {
        var space = request.index_of_char (' ');
        if (space < 0) {
            return null;
        }

        var name = request.substring (0, space);
        var argument = request.substring (space + 1).strip ();
        var action = new Action ();

        switch (name) {
            case "workspace":
                action.kind = ACTIVATE_WORKSPACE;
                action.workspace = parse_workspace (state, argument);
                return action.workspace < 0 ? null : action;

            case "focuswindow":
                action.kind = FOCUS_WINDOW;
                return parse_window (state, argument, out action.uid) ? action : null;

            case "closewindow":
                action.kind = CLOSE_WINDOW;
                return parse_window (state, argument, out action.uid) ? action : null;

            case "movetoworkspace":
            case "movetoworkspacesilent":
                var parts = argument.split (",", 2);
                action.kind = MOVE_WINDOW;
                action.workspace = parse_workspace (state, parts[0]);
                if (parts.length == 2) {
                    parse_window (state, parts[1], out action.uid);
                } else {
                    for (uint i = 0; i < state.windows.length; i++) {
                        if (state.windows[i].focused) {
                            action.uid = state.windows[i].uid;
                        }
                    }
                }
                return action.workspace < 0 || action.uid == 0 ? null : action;

            default:
                return null;
        }
    }

    /** What the event socket says after a change */
    public string[] events (Snapshot before, Snapshot after) {
        string[] result = {};

        for (int i = before.n_workspaces; i < after.n_workspaces; i++) {
            result += "createworkspacev2>>%d,%d".printf (i + 1, i + 1);
        }

        for (uint i = 0; i < after.windows.length; i++) {
            var window = after.windows[i];
            var old = before.find (window.uid);
            // A title with a line break in it must not become an event of its own
            var title = window.title.delimit ("\n\r", ' ');
            if (old == null) {
                result += "openwindow>>%llx,%d,%s,%s".printf (window.uid, window.workspace + 1,
                                                             window.app_class.delimit ("\n\r,", ' '), title);
            } else {
                if (old.workspace != window.workspace) {
                    result += "movewindowv2>>%llx,%d,%d".printf (window.uid, window.workspace + 1, window.workspace + 1);
                }
                if (old.title != window.title) {
                    result += "windowtitlev2>>%llx,%s".printf (window.uid, title);
                }
            }
            if (window.focused && (old == null || !old.focused)) {
                result += "activewindowv2>>%llx".printf (window.uid);
            }
        }

        for (uint i = 0; i < before.windows.length; i++) {
            if (after.find (before.windows[i].uid) == null) {
                result += "closewindow>>%llx".printf (before.windows[i].uid);
            }
        }

        if (before.active_workspace != after.active_workspace) {
            result += "workspacev2>>%d,%d".printf (after.active_workspace + 1, after.active_workspace + 1);
        }

        for (int i = before.n_workspaces - 1; i >= after.n_workspaces; i--) {
            result += "destroyworkspacev2>>%d,%d".printf (i + 1, i + 1);
        }

        return result;
    }
}
