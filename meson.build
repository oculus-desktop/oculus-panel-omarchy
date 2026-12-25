# The Wingpanel indicator and the manager. The host is built with CMake from host/ (see README.md).
project('oculus-panel-omarchy', 'vala', 'c', version: '0.1.0', meson_version: '>= 0.58')

prefix = get_option('prefix')
libdir = prefix / get_option('libdir')
libexecdir = prefix / get_option('libexecdir')
datadir = prefix / get_option('datadir')
shell_dir = datadir / 'oculus-panel-omarchy' / 'shell'

wingpanel_dep = dependency('wingpanel-9')
gio_deps = [dependency('gio-2.0'), dependency('gio-unix-2.0'), dependency('json-glib-1.0'), meson.get_compiler('vala').find_library('posix')]

# The launcher that puts a host behind a Wayland security context
scanner = find_program('wayland-scanner')
security_context = dependency('wayland-protocols').get_variable('pkgdatadir') / 'staging/security-context/security-context-v1.xml'
executable(
    'oculus-panel-sandbox',
    'src/sandbox/launcher.c',
    custom_target(output: 'security-context-v1-client-protocol.h', input: security_context,
                  command: [scanner, 'client-header', '@INPUT@', '@OUTPUT@']),
    custom_target(output: 'security-context-v1-protocol.c', input: security_context,
                  command: [scanner, 'private-code', '@INPUT@', '@OUTPUT@']),
    dependencies: dependency('wayland-client'),
    install: true,
    install_dir: libexecdir
)

constants = configuration_data()
constants.set_quoted('HOST_PATH', libexecdir / 'oculus-panel-host')
constants.set_quoted('SHELL_DIR', shell_dir)
constants.set_quoted('LAUNCHER_PATH', libexecdir / 'oculus-panel-sandbox')

config_sources = files('src/manager/Config.vala', 'src/manager/Permissions.vala', 'src/manager/Sandbox.vala', 'src/manager/Scan.vala', 'src/manager/Theme.vala',
                       'src/manager/Menu.vala', 'src/manager/HyprlandModel.vala', 'src/manager/Desktop.vala', 'src/manager/HyprlandServer.vala')

executable(
    'oculus-panel-plugins',
    config_sources,
    files('src/manager/Application.vala', 'src/manager/Host.vala', 'src/manager/Broker.vala'),
    configure_file(input: 'src/manager/Constants.vala.in', output: '@BASENAME@', configuration: constants),
    dependencies: gio_deps,
    install: true,
    install_dir: libexecdir
)

shared_module(
    'omarchy',
    files('src/indicator/Indicator.vala'),
    dependencies: [dependency('gtk4', version: '>=4.10'), dependency('graphene-gobject-1.0'), wingpanel_dep,
                   meson.get_compiler('c').find_library('m')],
    install: true,
    install_dir: wingpanel_dep.get_variable('indicatorsdir', pkgconfig_define: ['libdir', libdir])
)

# The stand-ins for Omarchy's commands: one program under many names
bin_dir = datadir / 'oculus-panel-omarchy' / 'bin'
install_data('shims/omarchy-shim', install_dir: bin_dir, install_mode: 'rwxr-xr-x')
foreach name : ['omarchy-notification-send', 'notify-send', 'omarchy-launch-floating-terminal-with-presentation',
                'omarchy-launch-tui', 'omarchy-launch-or-focus-tui', 'omarchy-launch-terminal', 'xdg-terminal-exec',
                'omarchy-launch-browser', 'omarchy-launch-webapp', 'xdg-open', 'omarchy-cmd-present',
                'omarchy-cmd-missing', 'omarchy-pkg-present', 'omarchy-pkg-missing', 'omarchy-version',
                'omarchy-menu', 'omarchy-menu-select', 'omarchy-menu-file', 'omarchy-menu-timezone',
                'omarchy-menu-keybindings', 'hyprctl', 'omarchy-shell']
    install_symlink(name, pointing_to: 'omarchy-shim', install_dir: bin_dir)
endforeach

configure_file(
    input: 'data/com.oculusdesktop.PanelPlugins.service.in',
    output: 'com.oculusdesktop.PanelPlugins.service',
    configuration: {'libexecdir': libexecdir},
    install_dir: datadir / 'dbus-1' / 'services'
)

# For keyboard shortcuts and scripts outside the sandbox
install_data('shims/omarchy-shell', install_dir: prefix / get_option('bindir'), install_mode: 'rwxr-xr-x')

install_data('store/omarchy', install_dir: prefix / get_option('bindir'), install_mode: 'rwxr-xr-x')
test('store', find_program('python3'), args: ['-I', files('tests/store_test.py')])

# Omarchy's kit, with the host's shell on top
# Some plugins name Omarchy's own folder, not OMARCHY_PATH
install_symlink('omarchy', pointing_to: 'oculus-panel-omarchy', install_dir: datadir)

install_subdir('third_party/omarchy-shell/Ui', install_dir: shell_dir)
install_subdir('third_party/omarchy-shell/Commons', install_dir: shell_dir)
install_data('host/shell/shell.qml', 'host/shell/SelectMenu.qml', 'host/shell/Tooltip.qml', install_dir: shell_dir)

test(
    'config',
    executable('test-config', config_sources, files('tests/ConfigTest.vala'), dependencies: gio_deps)
)

test(
    'hyprland',
    executable('test-hyprland', config_sources, files('tests/HyprlandTest.vala'), dependencies: gio_deps)
)

test(
    'sandbox',
    executable('test-sandbox', config_sources, files('tests/SandboxTest.vala'), dependencies: gio_deps)
)

test(
    'menu',
    executable('test-menu', config_sources, files('tests/MenuTest.vala'), dependencies: gio_deps)
)
