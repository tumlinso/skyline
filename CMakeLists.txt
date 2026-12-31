cmake_minimum_required(VERSION 3.21)
project(skyline VERSION 0.1.0 LANGUAGES CXX)
include(GNUInstallDirs)
option(SKYLINE_BUILD_MODULE "Build the optional C++20 named module" OFF)

add_library(skyline INTERFACE)
add_library(skyline::skyline ALIAS skyline)
target_compile_features(skyline INTERFACE cxx_std_20)
set(skyline_includes
    "$<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>"
    "$<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>")
target_include_directories(skyline INTERFACE ${skyline_includes})

install(DIRECTORY include/skyline DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
install(FILES LICENSE DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/skyline)
install(TARGETS skyline EXPORT skylineTargets)

set(package_dir ${CMAKE_INSTALL_LIBDIR}/cmake/skyline)
install(EXPORT skylineTargets NAMESPACE skyline:: DESTINATION ${package_dir})
include(CMakePackageConfigHelpers)
configure_package_config_file(cmake/skylineConfig.cmake.in
    "${CMAKE_CURRENT_BINARY_DIR}/skylineConfig.cmake" INSTALL_DESTINATION ${package_dir}
    NO_SET_AND_CHECK_MACRO)
install(FILES "${CMAKE_CURRENT_BINARY_DIR}/skylineConfig.cmake" DESTINATION ${package_dir})

if(SKYLINE_BUILD_MODULE)
    if(CMAKE_VERSION VERSION_LESS 3.28)
        message(FATAL_ERROR "SKYLINE_BUILD_MODULE requires CMake 3.28 or newer")
    endif()
    include(cmake/ModuleReuse.cmake)
    if(NOT DEFINED CMAKE_CXX_EXTENSIONS)
        set(CMAKE_CXX_EXTENSIONS OFF)
    endif()
    add_library(skyline_module STATIC)
    target_compile_features(skyline_module PUBLIC cxx_std_20)
    add_library(skyline::module ALIAS skyline_module)
    set_target_properties(skyline_module PROPERTIES EXPORT_NAME module_binary)
    target_include_directories(skyline_module PUBLIC ${skyline_includes})
    target_sources(skyline_module PUBLIC FILE_SET CXX_MODULES
        BASE_DIRS src FILES src/skyline.cppm)
    # Keep the installed Clang interface usable after the source tree is gone.
    if(CMAKE_CXX_COMPILER_ID STREQUAL "Clang")
        target_compile_options(skyline_module PRIVATE -Xclang=-fmodules-embed-all-files)
    endif()
    module_reuse_install(skyline_module)
    install(TARGETS skyline_module EXPORT skylineModuleTargets
        FILE_SET CXX_MODULES DESTINATION ${CMAKE_INSTALL_DATADIR}/skyline/modules
        CXX_MODULES_BMI DESTINATION ${CMAKE_INSTALL_LIBDIR}/skyline/bmi
        ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR})
    install(EXPORT skylineModuleTargets NAMESPACE skyline:: CXX_MODULES_DIRECTORY cxx-modules
        DESTINATION ${package_dir})
    install(FILES cmake/ModuleReuse.cmake DESTINATION ${package_dir})
endif()

if(PROJECT_IS_TOP_LEVEL)
    include(CTest)
    if(BUILD_TESTING)
        add_executable(test_front tests/front.cc)
        target_link_libraries(test_front PRIVATE skyline)
        add_test(NAME front COMMAND test_front)
        add_executable(routes examples/routes.cc)
        target_link_libraries(routes PRIVATE skyline)
        add_test(NAME routes COMMAND routes)
        if(SKYLINE_BUILD_MODULE)
            add_executable(test_import tests/import.cc)
            set_target_properties(test_import PROPERTIES CXX_SCAN_FOR_MODULES ON)
            target_link_libraries(test_import PRIVATE skyline::module)
            add_test(NAME import COMMAND test_import)
        endif()
    endif()
endif()
