# cmake-module-reuse v0.1.0 | https://github.com/tumlinso/cmake-module-reuse
# MIT License
#
# Copyright (c) 2026 Gavin Tumlinson
# Copyright (c) 2026 anndata.cppm contributors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy
# of this software and associated documentation files (the "Software"), to deal
# in the Software without restriction, including without limitation the rights
# to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
# copies of the Software, and to permit persons to whom the Software is
# furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all
# copies or substantial portions of the Software.
#
# THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
# IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
# FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
# AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
# LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
# OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
# SOFTWARE.

# Compare the declared build environments. Packages can add the identity of
# a dependency or ABI choice that CMake cannot determine from global flags.
function(_mr_context result standard extra)
    file(REAL_PATH "${CMAKE_CXX_COMPILER}" compiler)
    string(TOUPPER "${CMAKE_BUILD_TYPE}" config)
    get_directory_property(options COMPILE_OPTIONS)
    get_directory_property(definitions COMPILE_DEFINITIONS)
    set(dialect "${standard}")
    if(NOT DEFINED CMAKE_CXX_EXTENSIONS OR CMAKE_CXX_EXTENSIONS)
        string(APPEND dialect "-extensions")
    endif()
    string(CONCAT context
        "${compiler};${CMAKE_CXX_COMPILER_ID};${CMAKE_CXX_COMPILER_VERSION};${CMAKE_CXX_COMPILER_ARG1};"
        "${CMAKE_CXX_COMPILER_TARGET};${CMAKE_CXX_COMPILER_EXTERNAL_TOOLCHAIN};${CMAKE_SYSROOT};"
        "${CMAKE_SYSROOT_COMPILE};${CMAKE_SYSTEM_NAME};${CMAKE_SYSTEM_PROCESSOR};${dialect};"
        "${config};${CMAKE_CXX_FLAGS};${CMAKE_CXX_FLAGS_${config}};"
        "options=${options};definitions=${definitions};extra=${extra}")
    string(SHA256 key "${context}")
    set(${result} "${key}" PARENT_SCOPE)
endfunction()

# Opt an exported target into Clang reuse. Normally install(TARGETS ...
# CXX_MODULES_BMI ...) handles the files. DESTINATION is for component installs
# where CMake 3.28's scan-time BMI install script isn't available.
function(module_reuse_install target)
    cmake_parse_arguments(PARSE_ARGV 1 arg "" "DESTINATION;COMPONENT;CONTEXT" "")
    if(arg_UNPARSED_ARGUMENTS)
        message(FATAL_ERROR "module_reuse_install: unexpected ${arg_UNPARSED_ARGUMENTS}")
    endif()
    get_target_property(standard "${target}" CXX_STANDARD)
    if(NOT standard)
        set(standard 20)
    endif()
    set(key disabled)
    get_property(extensions TARGET "${target}" PROPERTY CXX_EXTENSIONS)
    if(CMAKE_CXX_COMPILER_ID STREQUAL "Clang" AND CMAKE_GENERATOR STREQUAL "Ninja"
       AND standard MATCHES "^(20|23)$" AND DEFINED extensions AND NOT extensions)
        set(CMAKE_CXX_EXTENSIONS OFF)
        _mr_context(key "${standard}" "${arg_CONTEXT}")
        if(arg_DESTINATION)
            include(GNUInstallDirs)
            if(IS_ABSOLUTE "${arg_DESTINATION}" OR IS_ABSOLUTE "${CMAKE_INSTALL_LIBDIR}")
                message(FATAL_ERROR "Module and library install directories must be relative")
            endif()
            file(RELATIVE_PATH rel "/${CMAKE_INSTALL_LIBDIR}" "/${arg_DESTINATION}")
            set_property(TARGET ${target} PROPERTY MODULE_REUSE_DIRECTORY "${rel}")
            set_property(TARGET ${target} APPEND PROPERTY EXPORT_PROPERTIES MODULE_REUSE_DIRECTORY)
            set(component)
            if(arg_COMPONENT)
                set(component COMPONENT "${arg_COMPONENT}")
            endif()
            get_target_property(dir ${target} BINARY_DIR)
            get_target_property(files ${target} CXX_MODULE_SET)
            foreach(file IN LISTS files)
                set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${file}")
                file(STRINGS "${file}" line REGEX "^[ \t]*export[ \t]+module[ \t]+" LIMIT_COUNT 1)
                if(NOT line MATCHES "module[ \t]+([a-zA-Z0-9._:]+)")
                    message(FATAL_ERROR "Missing exported module name in ${file}")
                endif()
                string(REPLACE ":" "-" name "${CMAKE_MATCH_1}")
                install(FILES "${dir}/CMakeFiles/${target}.dir/${name}.pcm"
                        DESTINATION "${arg_DESTINATION}" ${component})
            endforeach()
        endif()
    endif()
    set_property(TARGET ${target} PROPERTY MODULE_REUSE_CONTEXT "${key}")
    set_property(TARGET ${target} PROPERTY MODULE_REUSE_ABI
        "${CMAKE_SYSTEM_NAME}-${CMAKE_SYSTEM_PROCESSOR}-${CMAKE_SIZEOF_VOID_P}")
    set_property(TARGET ${target} APPEND PROPERTY EXPORT_PROPERTIES MODULE_REUSE_CONTEXT MODULE_REUSE_ABI)
endfunction()

# The export maps each module name to its interface source and optional BMI.
# Reuse all of a target's partitions together or rebuild them together.
function(_mr_prebuilt binary key dependencies)
    set(flags "" PARENT_SCOPE)
    set(reason "compiler context differs or reuse is disabled" PARENT_SCOPE)
    get_target_property(installed ${binary} MODULE_REUSE_CONTEXT)
    if(NOT installed STREQUAL key OR NOT CMAKE_GENERATOR STREQUAL "Ninja"
       OR NOT DEFINED CMAKE_CXX_EXTENSIONS OR CMAKE_CXX_EXTENSIONS)
        return()
    endif()
    foreach(dep IN LISTS dependencies)
        if(TARGET "${dep}")
            get_target_property(mode "${dep}" MODULE_REUSE_MODE)
            if(mode STREQUAL "REBUILD")
                set(reason "dependency ${dep} requires a local interface" PARENT_SCOPE)
                return()
            endif()
        endif()
    endforeach()
    string(TOUPPER "${CMAKE_BUILD_TYPE}" config)
    if(NOT config)
        set(config NOCONFIG)
    endif()
    get_target_property(modules ${binary} IMPORTED_CXX_MODULES_${config})
    get_target_property(files ${binary} CXX_MODULE_SET)
    list(LENGTH modules n)
    list(LENGTH files expected)
    set(reason "missing module export metadata for ${config}" PARENT_SCOPE)
    if(NOT modules OR NOT n EQUAL expected)
        return()
    endif()
    get_target_property(dir ${binary} MODULE_REUSE_DIRECTORY)
    get_target_property(location ${binary} IMPORTED_LOCATION_${config})
    cmake_path(GET location PARENT_PATH libdir)
    set(options "")
    foreach(entry IN LISTS modules)
        if(NOT entry MATCHES "^([^=]+)=[^,]+(,(.*))?$")
            return()
        endif()
        set(name "${CMAKE_MATCH_1}")
        set(pcm "${CMAKE_MATCH_3}")
        if(dir)
            string(REPLACE ":" "-" file "${name}")
            set(pcm "${libdir}/${dir}/${file}.pcm")
        endif()
        if(NOT pcm OR NOT EXISTS "${pcm}")
            set(reason "missing compiled interface for ${name}" PARENT_SCOPE)
            return()
        endif()
        list(APPEND options "$<$<COMPILE_LANGUAGE:CXX>:-fmodule-file=${name}=${pcm}>")
    endforeach()
    # Make the build tool track only the PCMs each translation unit reads.
    list(APPEND options "$<$<COMPILE_LANGUAGE:CXX>:-Xclang=-module-file-deps>")
    set(flags "${options}" PARENT_SCOPE)
    set(reason "matching installed Clang interfaces" PARENT_SCOPE)
endfunction()

# Link the implementation without importing its module file set a second
# time. Otherwise CMake may emit duplicate Ninja rules for multiple consumers.
function(_mr_archive archive binary dependencies)
    get_target_property(kind ${binary} TYPE)
    string(REGEX REPLACE "_LIBRARY$" "" kind "${kind}")
    add_library(${archive} ${kind} IMPORTED GLOBAL)
    get_target_property(configs ${binary} IMPORTED_CONFIGURATIONS)
    set(properties IMPORTED_LOCATION IMPORTED_IMPLIB IMPORTED_SONAME IMPORTED_NO_SONAME
                   IMPORTED_LINK_DEPENDENT_LIBRARIES IMPORTED_LINK_INTERFACE_LANGUAGES)
    set(copy IMPORTED_CONFIGURATIONS INTERFACE_LINK_OPTIONS INTERFACE_LINK_DIRECTORIES ${properties})
    foreach(config IN LISTS configs)
        foreach(prop IN LISTS properties)
            list(APPEND copy "${prop}_${config}")
        endforeach()
    endforeach()
    foreach(prop IN LISTS copy)
        get_property(value TARGET ${binary} PROPERTY ${prop})
        if(DEFINED value)
            set_property(TARGET ${archive} PROPERTY ${prop} "${value}")
        endif()
    endforeach()
    get_property(links TARGET ${binary} PROPERTY INTERFACE_LINK_LIBRARIES)
    foreach(dep IN LISTS dependencies)
        if(TARGET "${dep}")
            get_target_property(link "${dep}" MODULE_REUSE_ARCHIVE)
            if(NOT link)
                set(link "${dep}")
            endif()
            string(REPLACE "${dep}_binary" "${link}" links "${links}")
        endif()
    endforeach()
    set_property(TARGET ${archive} PROPERTY INTERFACE_LINK_LIBRARIES "${links}")
endfunction()

# Expose one public target. An interface-only archive is unnecessary when
# its module sources are compiled locally. The package owns dependency lookup.
function(module_reuse_import public)
    cmake_parse_arguments(PARSE_ARGV 1 arg "INTERFACE_ONLY" "FROM;MODE;CONTEXT" "DEPENDENCIES")
    if(NOT arg_FROM OR arg_UNPARSED_ARGUMENTS)
        message(FATAL_ERROR "module_reuse_import requires FROM <binary> and known options")
    endif()
    if(NOT arg_MODE)
        set(arg_MODE AUTO)
    elseif(NOT arg_MODE MATCHES "^(AUTO|REBUILD|REQUIRE_PREBUILT)$")
        message(FATAL_ERROR "Unknown module reuse mode: ${arg_MODE}")
    endif()
    set(binary "${arg_FROM}")
    _mr_context(key "${CMAKE_CXX_STANDARD}" "${arg_CONTEXT}")
    if(TARGET "${public}")
        get_target_property(previous ${public} MODULE_REUSE_REQUEST)
        get_target_property(mode ${public} MODULE_REUSE_MODE)
        if(NOT previous STREQUAL "${binary};${key}")
            message(FATAL_ERROR "${public} already has a module provider with a different compiler context or binary")
        elseif(mode STREQUAL "REBUILD" AND arg_MODE STREQUAL "REQUIRE_PREBUILT")
            message(FATAL_ERROR "${public} already uses rebuilt module interfaces")
        elseif(mode STREQUAL "PREBUILT" AND arg_MODE STREQUAL "REBUILD")
            message(FATAL_ERROR "${public} already uses prebuilt modules")
        endif()
        return()
    endif()

    # A second package may check for this export in a sibling directory.
    # Only the directory which imported a target can promote it.
    get_property(imports DIRECTORY PROPERTY IMPORTED_TARGETS)
    if(binary IN_LIST imports)
        set_property(TARGET ${binary} PROPERTY IMPORTED_GLOBAL TRUE)
    endif()
    get_target_property(abi ${binary} MODULE_REUSE_ABI)
    if(abi AND NOT abi STREQUAL "${CMAKE_SYSTEM_NAME}-${CMAKE_SYSTEM_PROCESSOR}-${CMAKE_SIZEOF_VOID_P}")
        message(FATAL_ERROR "${binary} has an incompatible platform ABI (${abi})")
    endif()
    # Private language switches on an exported module affect the BMI but
    # never reach its importers. Rebuilding with those switches also fails.
    get_property(options TARGET ${binary} PROPERTY IMPORTED_CXX_MODULES_COMPILE_OPTIONS)
    get_property(exposed TARGET ${binary} PROPERTY INTERFACE_COMPILE_OPTIONS)
    get_directory_property(local COMPILE_OPTIONS)
    foreach(option IN LISTS options)
        if(option MATCHES "^(-f(no-)?(exceptions|rtti)|-std(lib)?=.+)$"
           AND NOT option IN_LIST exposed AND NOT option IN_LIST local)
            message(FATAL_ERROR "${binary}: export ${option} as a PUBLIC compile option")
        endif()
    endforeach()
    set(reason "forced source build")
    set(flags "")
    if(NOT arg_MODE STREQUAL "REBUILD")
        _mr_prebuilt("${binary}" "${key}" "${arg_DEPENDENCIES}")
        if(NOT flags AND arg_MODE STREQUAL "REQUIRE_PREBUILT")
            message(FATAL_ERROR "No compatible prebuilt module for ${public}: ${reason}")
        endif()
    endif()

    string(REPLACE "::" "+" stem "${public}")
    set(archive "_mr_${stem}_archive")
    set(provider "_mr_${stem}_interfaces")
    _mr_archive("${archive}" "${binary}" "${arg_DEPENDENCIES}")
    add_library(${public} INTERFACE IMPORTED GLOBAL)
    set(links ${arg_DEPENDENCIES})
    if(flags OR NOT arg_INTERFACE_ONLY)
        list(PREPEND links "${archive}")
    endif()
    if(flags)
        set(mode PREBUILT)
        set(provider "${public}")
        target_compile_options(${public} INTERFACE ${flags})
        target_link_libraries(${public} INTERFACE ${links})
    else()
        set(mode REBUILD)
        get_target_property(files ${binary} CXX_MODULE_SET)
        get_target_property(dirs ${binary} CXX_MODULE_DIRS)
        if(NOT files OR NOT dirs)
            message(FATAL_ERROR "No installed CXX_MODULES file set for ${binary}")
        endif()
        add_library(${provider} STATIC EXCLUDE_FROM_ALL)
        set_target_properties(${provider} PROPERTIES POSITION_INDEPENDENT_CODE ON)
        target_sources(${provider} PUBLIC FILE_SET CXX_MODULES BASE_DIRS ${dirs} FILES ${files})
        target_compile_features(${provider} PUBLIC cxx_std_20)
        target_link_libraries(${provider} PUBLIC ${links})
        target_link_libraries(${public} INTERFACE ${provider})
    endif()
    foreach(prop IN ITEMS COMPILE_DEFINITIONS COMPILE_FEATURES COMPILE_OPTIONS INCLUDE_DIRECTORIES)
        get_property(usage TARGET ${binary} PROPERTY INTERFACE_${prop})
        set_property(TARGET ${provider} APPEND PROPERTY INTERFACE_${prop} "${usage}")
        if(NOT flags)
            get_property(required TARGET ${binary} PROPERTY IMPORTED_CXX_MODULES_${prop})
            set_property(TARGET ${provider} APPEND PROPERTY ${prop} "${usage};${required}")
        endif()
    endforeach()
    set_target_properties(${public} PROPERTIES MODULE_REUSE_MODE "${mode}"
        MODULE_REUSE_REASON "${reason}" MODULE_REUSE_PROVIDER "${provider}"
        MODULE_REUSE_ARCHIVE "${archive}" MODULE_REUSE_REQUEST "${binary};${key}")
    message(VERBOSE "${public}: ${mode} (${reason})")
endfunction()
