/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

int main (string[] args) {
    // For Software: what a plugin's code seems to need
    if (args.length == 3 && args[1] == "--scan") {
        print ("%s\n", PanelPlugins.Scan.propose (args[2]));
        return 0;
    }

    return new PanelPlugins.Application ().run (args);
}
