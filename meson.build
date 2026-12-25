# The Wingpanel indicator and the manager. The host is built with CMake from host/ (see README.md).
project('oculus-panel-omarchy', 'vala', 'c', version: '0.1.0', meson_version: '>= 0.58')

prefix = get_option('prefix')
libdir = prefix / get_option('libdir')
libexecdir = prefix / get_option('libexecdir')
datadir = prefix / get_option('datadir')
shell_dir = datadir / 'oculus-panel-omarchy' / 'shell'

wingpanel_dep = dependency('wingpanel-9')
gio_deps = [dependency('gio-2.0'), dependency('gio-unix-2.0'), dependency('json-glib-1.0')]

constants = configuration_data()
constants.set_quoted('HOST_PATH', libexecdir / 'oculus-panel-host')
constants.set_quoted('SHELL_DIR', shell_dir)

config_sources = files('src/manager/Config.vala')

executable(
    'oculus-panel-plugins',
    config_sources,
    files('src/manager/Application.vala', 'src/manager/Host.vala'),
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

configure_file(
    input: 'data/com.oculusdesktop.PanelPlugins.service.in',
    output: 'com.oculusdesktop.PanelPlugins.service',
    configuration: {'libexecdir': libexecdir},
    install_dir: datadir / 'dbus-1' / 'services'
)

# Omarchy's kit, with the host's shell on top
install_subdir('third_party/omarchy-shell/Ui', install_dir: shell_dir)
install_subdir('third_party/omarchy-shell/Commons', install_dir: shell_dir)
install_data('host/shell/shell.qml', install_dir: shell_dir)

test(
    'config',
    executable('test-config', config_sources, files('tests/ConfigTest.vala'), dependencies: gio_deps)
)
