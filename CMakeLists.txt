cmake_minimum_required(VERSION 3.15)

if(POLICY CMP0091)
    cmake_policy(SET CMP0091 NEW)
endif()

project(gemini-proxy LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

option(STATIC_RUNTIME "使用静态运行库(/MT)，零运行库依赖" ON)

if(MSVC)
    add_compile_options(/utf-8)
    if(STATIC_RUNTIME)
        set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
    else()
        set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL")
    endif()
    add_compile_definitions(NOMINMAX)
endif()

set(SOURCES_MINHOOK
    "src/buffer.c"
    "src/hook.c"
    "src/trampoline.c"
)

if(CMAKE_SIZEOF_VOID_P EQUAL 8)
    set(SOURCES_HDE "src/hde/hde64.c")
else()
    set(SOURCES_HDE "src/hde/hde32.c")
endif()

set(SOURCES_PROXY
    "src/main.cpp"
    "src/hooks/Hooks.cpp"
    "src/proxy/VersionProxy.cpp"
)

add_library(version SHARED ${SOURCES_MINHOOK} ${SOURCES_HDE} ${SOURCES_PROXY})

if(MSVC)
    set_target_properties(version PROPERTIES
        LINK_FLAGS "/DEF:\"${CMAKE_CURRENT_SOURCE_DIR}/src/proxy/version.def\""
    )
else()
    target_link_options(version PRIVATE
        "-Wl,${CMAKE_CURRENT_SOURCE_DIR}/src/proxy/version.def"
    )
endif()

target_include_directories(version PRIVATE
    "${CMAKE_CURRENT_SOURCE_DIR}/include"
    "${CMAKE_CURRENT_SOURCE_DIR}/src"
    "${CMAKE_CURRENT_SOURCE_DIR}/src/hde"
)

target_link_libraries(version PRIVATE ws2_32)

if(NOT MSVC AND STATIC_RUNTIME)
    target_link_options(version PRIVATE -static-libstdc++ -static-libgcc)
endif()

if(WIN32)
    set_target_properties(version PROPERTIES
        PREFIX ""
        OUTPUT_NAME "version"
        RELEASE_POSTFIX ""
    )
endif()
