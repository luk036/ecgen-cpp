set_languages("c++20")
set_version("1.1.8")

-- Termux/Android: xmake may resolve system fmt/spdlog/abseil whose include
-- dir is $PREFIX/include. Added as `-isystem`, that dir shadows libc++'s
-- C wrappers (<string.h>, <math.h>, ...). Treat external package headers as
-- normal `-I` so the compiler keeps its own libc++ search order.
if os.getenv("PREFIX") then
    set_policy("package.include_external_headers", false)
end

-- MSVC has no gcov runtime, so only add the coverage mode where it can work.
if is_plat("windows") then
    add_rules("mode.debug", "mode.release")
else
    add_rules("mode.debug", "mode.release", "mode.coverage")
end

add_requires("doctest", "fmt", "nanobench", "spdlog")
add_requires("cxxopts", {optional = true})

-- ---------------------------------------------------------------------------
-- Options (mirror the CMake configuration)
-- ---------------------------------------------------------------------------
option("tests")
    set_default(true)
    set_showmenu(true)
    set_description("Build the doctest suite")

option("benchmarks")
    set_default(false)
    set_showmenu(true)
    set_description("Build the nanobench micro-benchmarks")

option("standalone")
    set_default(true)
    set_showmenu(true)
    set_description("Build the standalone example")

option("native")
    set_default(false)
    set_showmenu(true)
    set_description("Tune release builds for the host CPU")

if is_mode("coverage") and is_plat("windows") then
    print("warning: coverage mode requires GCC/Clang (gcov); MSVC builds will not be instrumented")
end

if is_plat("linux") then
    set_warnings("all", "error")
    -- Termux/Android ships its libc++ headers under $PREFIX
    local prefix = os.getenv("PREFIX")
    if prefix then
        add_cxflags("-Wno-unused-command-line-argument", {force = true})
        add_sysincludedirs(prefix .. "/include/c++/v1", {public = true})
    end
    -- host-native tuning is opt-in so that artifacts stay portable
    if is_mode("release") and has_config("native") then
        add_cxflags("-march=native", "-mtune=native", {force = true})
    end
elseif is_plat("windows") then
    add_cxflags("/EHsc /utf-8 /W4 /WX /wd4702", {force = true})
    if is_mode("release") and has_config("native") then
        add_cxflags("/arch:AVX2", {force = true})
    end
end

-- ---------------------------------------------------------------------------
-- Library target
-- ---------------------------------------------------------------------------
target("Ecgen")
    set_kind("static")
    add_files("source/*.cpp")
    add_packages("fmt", "spdlog")
    add_headerfiles("include/(ecgen/**.hpp)")
    add_includedirs("include", {public = true})
    -- public headers include <py2cpp/...>, so Py2Cpp headers must be public
    add_includedirs("$(projectdir)/../py2cpp/include", {public = true})
    add_rules("utils.install.cmake_importfiles")

-- ---------------------------------------------------------------------------
-- Tests
-- ---------------------------------------------------------------------------
if has_config("tests") then
    target("test_ecgen")
        set_kind("binary")
        add_deps("Ecgen")
        add_files("test/source/*.cpp")
        add_packages("doctest", "fmt", "spdlog")
        add_tests("default")
end

-- ---------------------------------------------------------------------------
-- Benchmarks: one target per bench/*.cpp, matching the CMake glob
-- ---------------------------------------------------------------------------
if has_config("benchmarks") then
    target("test_emk")
        set_kind("binary")
        add_deps("Ecgen")
        add_files("bench/BM_EMK.cpp")
        add_packages("nanobench")

    target("test_set_partition")
        set_kind("binary")
        add_deps("Ecgen")
        add_files("bench/BM_set_partition.cpp")
        add_packages("nanobench")

    target("bench_compare")
        set_kind("binary")
        add_deps("Ecgen")
        add_files("bench/compare.cpp")
        add_packages("fmt", "spdlog")

    target("verify_output")
        set_kind("binary")
        add_deps("Ecgen")
        add_files("bench/verify_output.cpp")
        add_packages("fmt", "spdlog")

    target("verify_old_new")
        set_kind("binary")
        add_deps("Ecgen")
        add_files("bench/verify_old_new.cpp")
        add_packages("fmt", "spdlog")
end

-- ---------------------------------------------------------------------------
-- Examples
-- ---------------------------------------------------------------------------
target("spdlog_example")
    set_kind("binary")
    add_deps("Ecgen")
    add_files("examples/spdlog_example.cpp")
    add_packages("fmt", "spdlog")

-- ---------------------------------------------------------------------------
-- Standalone executable
-- ---------------------------------------------------------------------------
if has_config("standalone") then
    target("EcGenStandalone")
        set_kind("binary")
        add_deps("Ecgen")
        add_files("standalone/source/*.cpp")
        add_packages("cxxopts", "fmt", "spdlog")
        -- set_basename keeps the platform extension (.exe on Windows)
        set_basename("EcGen")
        -- CMake's packageProject() generates <ns>/version.h; mirror it for xmake builds.
        on_load(function (target)
            local ver_inc = path.join(target:autogendir(), "include")
            local ver_hdr = path.join(ver_inc, "ecgen", "version.h")
            if not os.isfile(ver_hdr) then
                os.mkdir(path.directory(ver_hdr))
                io.writefile(ver_hdr, "#pragma once\n\n" ..
                    "#define ECGEN_VERSION \"1.1.8\"\n\n" ..
                    "#define ECGEN_VERSION_MAJOR 1\n" ..
                    "#define ECGEN_VERSION_MINOR 1\n" ..
                    "#define ECGEN_VERSION_PATCH 8\n" ..
                    "#define ECGEN_VERSION_TWEAK 0\n")
            end
            target:add("includedirs", ver_inc)
        end)
end
