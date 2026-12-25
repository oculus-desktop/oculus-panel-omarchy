cmake_minimum_required(VERSION 3.20)
project(oculus-panel-host LANGUAGES C CXX)

# The host is Quickshell (third_party/quickshell, pinned to what Omarchy ships) built under our name, with the
# Oculus.Panel module added. Upstream's sources are not edited here.
set(CRASH_HANDLER OFF CACHE BOOL "" FORCE)
set(X11 OFF CACHE BOOL "" FORCE)
set(I3 OFF CACHE BOOL "" FORCE)
set(NO_PCH ON CACHE BOOL "" FORCE)
set(DISTRIBUTOR "Oculus Desktop" CACHE STRING "" FORCE)
add_subdirectory(../third_party/quickshell quickshell)

set(CMAKE_AUTOMOC ON)
set(CMAKE_CXX_STANDARD 20)
find_package(PkgConfig REQUIRED)
pkg_check_modules(wayland-client REQUIRED IMPORTED_TARGET wayland-client)
find_program(WAYLAND_SCANNER wayland-scanner REQUIRED)
find_package(Qt6 REQUIRED COMPONENTS Quick Network GuiPrivate)

set(protocol ${CMAKE_CURRENT_SOURCE_DIR}/module/oculus-desktop-shell-v1.xml)
add_custom_command(
	OUTPUT oculus-desktop-shell-v1-client-protocol.h oculus-desktop-shell-v1-protocol.c
	COMMAND ${WAYLAND_SCANNER} client-header ${protocol} oculus-desktop-shell-v1-client-protocol.h
	COMMAND ${WAYLAND_SCANNER} private-code ${protocol} oculus-desktop-shell-v1-protocol.c
	DEPENDS ${protocol}
	VERBATIM
)

qt_add_library(oculus-panel STATIC
	module/panelattach.cpp
	module/panelipc.cpp
	module/hostlink.cpp
	module/pluginshell.cpp
	module/pluginloader.cpp
	module/selectmodel.cpp
	module/tooltipstate.cpp
	${CMAKE_CURRENT_BINARY_DIR}/oculus-desktop-shell-v1-protocol.c
	${CMAKE_CURRENT_BINARY_DIR}/oculus-desktop-shell-v1-client-protocol.h
)
qt_add_qml_module(oculus-panel URI Oculus.Panel VERSION 1.0)
target_include_directories(oculus-panel PRIVATE module ${CMAKE_CURRENT_BINARY_DIR} ../third_party/quickshell/src)
target_link_libraries(oculus-panel PRIVATE Qt6::Quick Qt6::Network Qt6::GuiPrivate PkgConfig::wayland-client quickshell-io quickshell-core)

set_property(TARGET quickshell PROPERTY OUTPUT_NAME oculus-panel-host)
target_link_libraries(quickshell PRIVATE oculus-panelplugin)
