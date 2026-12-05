# Replaces Telegram/cmake/lib_widget_helper_rust.cmake: instead of running cargo at
# build time (which needs network access), link the twidget_helper_ffi static
# library built by the twidget-helper derivation.

find_library(TWIDGET_HELPER_FFI_LIBRARY twidget_helper_ffi REQUIRED)
find_path(TWIDGET_HELPER_FFI_INCLUDE_DIR twidget_helper.h REQUIRED)

add_library(lib_widget_helper_rust_static STATIC IMPORTED GLOBAL)
set_target_properties(lib_widget_helper_rust_static PROPERTIES IMPORTED_LOCATION ${TWIDGET_HELPER_FFI_LIBRARY})
add_library(lib_widget_helper_rust INTERFACE)
add_library(tdesktop::lib_widget_helper_rust ALIAS lib_widget_helper_rust)
target_link_libraries(lib_widget_helper_rust INTERFACE lib_widget_helper_rust_static)
target_include_directories(lib_widget_helper_rust INTERFACE ${TWIDGET_HELPER_FFI_INCLUDE_DIR})

if (NOT APPLE AND NOT WIN32)
    target_link_libraries(lib_widget_helper_rust INTERFACE ${CMAKE_DL_LIBS} m)
endif()
