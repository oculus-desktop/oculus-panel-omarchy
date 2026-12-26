/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/**
 * The emoji picker for plugins that ask for Omarchy's: GTK's own chooser, as apps show it, which copies what is
 * chosen. It is its own program, and the plugin is told nothing of the choice.
 */
public class PanelPlugins.EmojiWindow : Gtk.Window {
    /* Time for the compositor to take over what was copied, before the program ends */
    private const uint KEEP_MS = 500;

    public Gtk.EmojiChooser chooser { get; private set; }

    private bool picked = false;

    public EmojiWindow () {
        Object (title: "Emoji", resizable: false);
    }

    construct {
        var label = new Gtk.Label ("The emoji you choose is copied") {
            margin_top = 24, margin_bottom = 24, margin_start = 36, margin_end = 36
        };
        child = label;

        chooser = new Gtk.EmojiChooser ();
        chooser.set_parent (label);
        chooser.emoji_picked.connect ((emoji) => {
            picked = true;
            get_clipboard ().set_text (emoji);
        });
        chooser.closed.connect (() => {
            if (!picked) {
                close ();
                return;
            }

            Timeout.add (KEEP_MS, () => {
                close ();
                return Source.REMOVE;
            });
        });
        map.connect (() => Idle.add_once (() => chooser.popup ()));
    }
}
