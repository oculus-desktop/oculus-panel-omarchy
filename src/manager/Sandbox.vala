/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

/** The bubblewrap command line of one plugin. */
namespace PanelPlugins.Sandbox {
    public class Paths : Object {
        public string home;
        public string runtime_dir;
        public string plugin_dir;
        /** shell.json with this plugin's entry only, to read */
        public string? shell_config;
        /** What the plugin sees as its home folder, apart from the folders it was given */
        public string state_dir;
        /** Where the stand-ins for Omarchy's commands are, as OMARCHY_PATH */
        public string omarchy_path;
        /** Holds colors.toml */
        public string theme_dir;
    }

    private void add (GenericArray<string> args, string[] more) {
        foreach (unowned var arg in more) {
            args.add (arg);
        }
    }

    private void bind (GenericArray<string> args, string kind, string source, string? target = null) {
        add (args, { kind, source, target ?? source });
    }

    /** Everything but the sockets and the command, which differ between the host and a terminal */
    public GenericArray<string> arguments (Paths paths, Permissions permissions, string id) {
        var args = new GenericArray<string> ();
        add (args, {
            "bwrap", "--unshare-all", "--unshare-user", "--disable-userns", "--die-with-parent", "--clearenv",
            "--ro-bind", "/usr", "/usr", "--symlink", "usr/lib", "/lib", "--symlink", "usr/lib64", "/lib64",
            "--symlink", "usr/bin", "/bin", "--symlink", "usr/sbin", "/sbin", "--dev", "/dev", "--tmpfs", "/tmp"
        });

        foreach (unowned var path in new string[] { "/etc/fonts", "/etc/ld.so.cache", "/etc/alternatives",
                                                    "/etc/localtime", "/sys/dev", "/sys/devices", "/sys/class",
                                                    "/sys/bus" }) {
            bind (args, "--ro-bind-try", path);
        }

        // To draw with the graphics card
        foreach (unowned var device in new string[] { "/dev/dri", "/dev/nvidia0", "/dev/nvidiactl", "/dev/nvidia-modeset",
                                                      "/dev/nvidia-uvm" }) {
            bind (args, "--dev-bind-try", device);
        }

        if (permissions.network) {
            add (args, { "--share-net" });
            foreach (unowned var path in new string[] { "/etc/resolv.conf", "/etc/hosts", "/etc/nsswitch.conf",
                                                        "/etc/ssl", "/etc/pki", "/etc/crypto-policies",
                                                        "/run/systemd/resolve" }) {
                bind (args, "--ro-bind-try", path);
            }
        }

        if (permissions.system_monitor) {
            bind (args, "--ro-bind", "/proc");
        } else {
            add (args, { "--proc", "/proc" });
        }

        bind (args, "--bind", paths.state_dir, paths.home);
        for (uint i = 0; i < permissions.folders.length; i++) {
            var folder = permissions.folders[i];
            bind (args, folder.write ? "--bind-try" : "--ro-bind-try", Path.build_filename (paths.home, folder.path));
        }
        bind (args, "--ro-bind-try", paths.theme_dir,
              Path.build_filename (paths.home, ".local/state/omarchy/current/theme"));
        if (paths.shell_config != null) {
            bind (args, "--ro-bind-try", paths.shell_config, Path.build_filename (paths.home, ".config/omarchy/shell.json"));
        }
        // After the folders, so that none of them makes the plugin's own code writable
        bind (args, "--ro-bind", paths.plugin_dir);

        add (args, {
            "--dir", paths.runtime_dir, "--chdir", paths.home,
            "--setenv", "HOME", paths.home, "--setenv", "XDG_RUNTIME_DIR", paths.runtime_dir,
            "--setenv", "PATH", Path.build_filename (paths.omarchy_path, "bin") + ":/usr/bin",
            "--setenv", "OMARCHY_PATH", paths.omarchy_path, "--setenv", "LANG", Environment.get_variable ("LANG") ?? "C.UTF-8",
            "--setenv", "OCULUS_PLUGIN_ID", id
        });

        return args;
    }
}
