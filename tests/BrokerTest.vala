/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

using PanelPlugins;

private string[] run_in_terminal (string[] command) {
    return command;
}

private class Requests {
    public string[] seen = {};
    public bool accept = true;
    public Host.IpcReply? later = null;

    public bool shell (string method, string argument, string function) {
        seen += "%s %s %s".printf (method, argument, function);
        return accept;
    }

    public void target (string target, string function, string[] arguments, owned Host.IpcReply reply) {
        seen += "%s %s %s".printf (target, function, string.joinv (",", arguments));
        if (target == "now") {
            reply (true, "done");
        } else if (target == "no") {
            reply (false, "refused");
        } else {
            later = (owned) reply;
        }
    }
}

private Broker new_broker (Requests requests) {
    return new Broker ("me", run_in_terminal, requests.shell, requests.target);
}

private async string ask (string path, string line) throws Error {
    var connection = yield new SocketClient ().connect_async (new UnixSocketAddress (path));
    yield connection.output_stream.write_all_async ((line + "\n").data, Priority.DEFAULT, null, null);
    var input = new DataInputStream (connection.input_stream);
    var answer = yield input.read_line_async ();
    return answer ?? "";
}

private string wait_for (string path, string line) {
    var loop = new MainLoop ();
    string answer = "";
    ask.begin (path, line, (obj, result) => {
        try {
            answer = ask.end (result);
        } catch (Error e) {
            answer = e.message;
        }
        loop.quit ();
    });
    loop.run ();
    return answer;
}

int main (string[] args) {
    // No apps but what a test puts there, so that nothing is opened
    var data = DirUtils.mkdtemp ("/tmp/broker-data-XXXXXX");
    Environment.set_variable ("XDG_DATA_HOME", data, true);
    Environment.set_variable ("XDG_DATA_DIRS", data, true);
    Environment.set_variable ("XDG_CONFIG_HOME", data, true);
    DirUtils.create_with_parents (data + "/applications", 0700);
    try {
        FileUtils.set_contents (data + "/applications/test-app.desktop",
                                "[Desktop Entry]\nType=Application\nName=Test\nExec=true\nActions=new;\n" +
                                "[Desktop Action new]\nName=New\nExec=true\n");
    } catch (Error e) {
        error ("%s", e.message);
    }
    Test.init (ref args);

    Test.add_func ("/broker/refusals", () => {
        var requests = new Requests ();
        var broker = new_broker (requests);
        assert_cmpstr (broker.handle ("x"), EQ, "not JSON");
        assert_cmpstr (broker.handle ("3"), EQ, "not an object");
        assert_cmpstr (broker.handle ("{}"), EQ, "unknown action");
        assert_cmpstr (broker.handle ("{\"action\":\"shell\",\"method\":\"run\"}"), EQ, "unknown method");
        assert_cmpstr (broker.handle ("{\"action\":\"shell\",\"method\":\"summon\",\"id\":\"them\"}"), EQ,
                       "only its own panel");
        assert_null (broker.handle ("{\"action\":\"shell\",\"method\":\"summon\",\"id\":\"me\",\"payload\":\"p\"}"));
        assert_cmpstr (requests.seen[0], EQ, "summon p ");
        requests.accept = false;
        assert_cmpstr (broker.handle ("{\"action\":\"shell\",\"method\":\"hide\",\"id\":\"me\"}"), EQ, "no panel");
    });

    Test.add_func ("/broker/menu", () => {
        var requests = new Requests ();
        var broker = new_broker (requests);
        var menu = "{\"action\":\"shell\",\"id\":\"omarchy.menu\",\"method\":\"%s\",\"payload\":%s}";
        assert_null (broker.handle (menu.printf ("hide", "\"\"")));
        assert_cmpstr (broker.handle (menu.printf ("summon", "\"x\"")), EQ, "not JSON");
        assert_cmpstr (broker.handle (menu.printf ("summon", "\"3\"")), EQ, "not an object");
        assert_null (broker.handle (menu.printf ("summon", "\"{\\\"mode\\\":\\\"select\\\"}\"")));
        requests.accept = false;
        assert_cmpstr (broker.handle (menu.printf ("toggle", "\"{\\\"mode\\\":\\\"select\\\"}\"")), EQ,
                       "cannot show a list here");
        assert_cmpstr (broker.handle (menu.printf ("toggle", "\"{\\\"menu\\\":\\\"install\\\"}\"")), EQ,
                       "not on Oculus");
    });

    Test.add_func ("/broker/actions", () => {
        var broker = new_broker (new Requests ());
        assert_cmpstr (broker.handle ("{\"action\":\"open-url\",\"url\":\"file:///etc/passwd\"}"), EQ,
                       "not a web or mail address");
        assert_cmpstr (broker.handle ("{\"action\":\"open-url\",\"url\":\"https://x\"}"), EQ, "too soon");

        assert_cmpstr (broker.handle ("{\"action\":\"terminal\"}"), EQ, "no command");

        var other = new_broker (new Requests ());
        assert_cmpstr (other.handle ("{\"action\":\"terminal\",\"command\":[1]}"), EQ, "not a command");
    });

    Test.add_func ("/broker/permitted", () => {
        var broker = new_broker (new Requests ());
        var path = Path.build_filename (DirUtils.mkdtemp ("/tmp/broker-XXXXXX"), "b.sock");
        try {
            broker.start (path);
        } catch (Error e) {
            error ("%s", e.message);
        }

        var control = "{\"action\":\"control\",\"what\":\"fans\",\"args\":[\"a\"]}";
        assert_true ("not allowed" in wait_for (path, control));
        var focus = "{\"action\":\"focus\",\"pattern\":\"x\"}";
        assert_true ("\"result\":\"no\"" in wait_for (path, focus));
        broker.may_launch = true;
        // There is no gala to ask here
        assert_true ("\"result\":\"no\"" in wait_for (path, focus));
        broker.may_control = true;
        assert_true ("not supported on Oculus" in wait_for (path, control));
        broker.stop ();

        var edit = "{\"action\":\"edit\",\"path\":\"/x\"}";
        assert_cmpstr (broker.handle (edit), EQ, "not a file this plugin can see");
        var other = new_broker (new Requests ());
        other.host_path = (p) => null;
        assert_cmpstr (other.handle (edit), EQ, "not a file this plugin can see");
        var third = new_broker (new Requests ());
        third.host_path = (p) => "/etc/hostname";
        assert_cmpstr (third.handle (edit), EQ, "no text editor");

        var launch = "{\"action\":\"launch\",\"id\":\"%s\",\"app_action\":\"%s\"}";
        assert_cmpstr (new_broker (new Requests ()).handle (launch.printf ("x", "")), EQ, "not allowed to open apps");
        string[,] cases = { { "none", "", "no such app" }, { "test-app", "fly", "no such action" },
                            { "test-app.desktop", "", null }, { "test-app", "new", null } };
        for (int i = 0; i < cases.length[0]; i++) {
            var allowed = new_broker (new Requests ());
            allowed.may_launch = true;
            assert_cmpstr (allowed.handle (launch.printf (cases[i, 0], cases[i, 1])), EQ, cases[i, 2]);
        }

        var plugin = "{\"action\":\"plugin\",\"verb\":\"%s\",\"id\":\"%s\"}";
        assert_cmpstr (new_broker (new Requests ()).handle (plugin.printf ("remove", "them")), EQ,
                       "only updating or removing itself");
        assert_cmpstr (new_broker (new Requests ()).handle (plugin.printf ("add", "me")), EQ,
                       "only updating or removing itself");
    });

    // Omarchy's emoji picker is IBus's here, one at a time
    Test.add_func ("/broker/emoji", () => {
        var dir = "";
        var path = Environment.get_variable ("PATH");
        try {
            dir = DirUtils.make_tmp ("emoji-XXXXXX");
            FileUtils.set_contents (dir + "/ibus", "#!/bin/sh\necho \"$*\" >> %s/ran\nsleep 0.3\n".printf (dir));
        } catch (Error e) {
            error ("%s", e.message);
        }
        FileUtils.chmod (dir + "/ibus", 0700);
        var broker = new_broker (new Requests ());
        var request = "{\"action\":\"shell\",\"id\":\"omarchy.emojis\",\"method\":\"%s\"}";

        Environment.set_variable ("PATH", dir, true);
        assert_null (broker.handle (request.printf ("hide")));
        Environment.set_variable ("PATH", dir + "/none", true);
        assert_cmpstr (broker.handle (request.printf ("toggle")), EQ, "no emoji picker");
        Environment.set_variable ("PATH", dir + ":" + path, true);
        assert_null (broker.handle (request.printf ("toggle")));
        assert_null (broker.handle (request.printf ("toggle")));
        var loop = new MainLoop ();
        Timeout.add (800, () => { loop.quit (); return Source.REMOVE; });
        loop.run ();
        Environment.set_variable ("PATH", path, true);
        try {
            string ran;
            FileUtils.get_contents (dir + "/ran", out ran);
            assert_cmpstr (ran, EQ, "emoji\n");
        } catch (Error e) {
            error ("%s", e.message);
        }

        // Not a file to edit, but the keyboard's settings: there are none to open here
        var edit = broker.handle ("{\"action\":\"edit\",\"path\":\"/h/.config/hypr/input.lua\"}");
        assert_true (edit != "not a file this plugin can see");
    });

    Test.add_func ("/broker/socket", () => {
        var requests = new Requests ();
        var broker = new_broker (requests);
        var path = Path.build_filename (DirUtils.mkdtemp ("/tmp/broker-XXXXXX"), "b.sock");
        try {
            broker.start (path);
        } catch (Error e) {
            error ("%s", e.message);
        }

        assert_cmpstr (wait_for (path, "x"), EQ, "{\"ok\":false,\"error\":\"not JSON\"}");
        assert_cmpstr (wait_for (path, "{\"action\":\"ipc\",\"target\":\"now\",\"function\":\"f\",\"args\":[\"a\",2]}"),
                       EQ, "{\"ok\":true,\"result\":\"done\"}");
        assert_cmpstr (requests.seen[0], EQ, "now f a");
        assert_cmpstr (wait_for (path, "{\"action\":\"ipc\",\"target\":\"no\"}"), EQ,
                       "{\"ok\":false,\"error\":\"refused\"}");

        Timeout.add (100, () => {
            if (requests.later == null) {
                return Source.CONTINUE;
            }
            requests.later (true, "slow");
            return Source.REMOVE;
        });
        assert_cmpstr (wait_for (path, "{\"action\":\"ipc\",\"target\":\"slow\"}"), EQ,
                       "{\"ok\":true,\"result\":\"slow\"}");
        broker.stop ();
    });

    return Test.run ();
}
