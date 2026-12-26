/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

using PanelPlugins;

private void wait (uint ms) {
    var loop = new MainLoop ();
    Timeout.add (ms, () => { loop.quit (); return Source.REMOVE; });
    loop.run ();
}

private void test_copies () {
    var window = new EmojiWindow ();
    var closed = false;
    window.close_request.connect (() => { closed = true; return false; });
    window.present ();
    wait (300);
    assert_true (window.chooser.visible);

    window.chooser.emoji_picked ("\xf0\x9f\x98\x80");
    var loop = new MainLoop ();
    string? text = null;
    window.get_clipboard ().read_text_async.begin (null, (obj, result) => {
        try {
            text = window.get_clipboard ().read_text_async.end (result);
        } catch (Error e) {
            debug ("%s", e.message);
        }
        loop.quit ();
    });
    loop.run ();
    assert_cmpstr (text, EQ, "\xf0\x9f\x98\x80");

    window.chooser.popdown ();
    wait (900);
    assert_true (closed);
}

private void test_closes_with_nothing_chosen () {
    var window = new EmojiWindow ();
    var closed = false;
    window.close_request.connect (() => { closed = true; return false; });
    window.present ();
    wait (300);
    window.chooser.popdown ();
    wait (200);
    assert_true (closed);
}

int main (string[] args) {
    Test.init (ref args);
    if (!Gtk.init_check ()) {
        return 77; // no display: skipped
    }
    // Without a real display GTK warns about its own frame timing
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    Test.add_func ("/emoji/copies", test_copies);
    Test.add_func ("/emoji/nothing-chosen", test_closes_with_nothing_chosen);
    return Test.run ();
}
