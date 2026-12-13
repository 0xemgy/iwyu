# IWYU standalone for Windows

[include-what-you-use](https://include-what-you-use.org) as a single portable EXE, and a CMake module that checks and
fixes the `#include` lines of a project.

## Get it

The EXE is stored with [Git LFS](https://git-lfs.com): run `git lfs install` once before cloning. A 1 KB
`include-what-you-use.exe` means that LFS was missing; `git lfs pull` fetches the real file. Nothing has to be built.

`dist/include-what-you-use.exe` is IWYU 0.23 (Clang 19.1.7), the version that Ubuntu 26.04 ships as package `iwyu`. It
needs no installation, but finds the C/C++ standard library only through the compiler in use.

## Use it with CMake

```cmake
include(path/to/dist/cmake/Iwyu.cmake)   # before creating the targets
add_executable(app main.c)
add_iwyu_target(CHECK_TARGET iwyu FIX_TARGET iwyu_fix TARGETS app)
```

```
cmake --build build --target iwyu        # every finding is an error and fails the build
cmake --build build --target iwyu_fix    # corrects the #includes in the sources
```

Commit before running the fix target and review its changes. Needs CMake 3.27, Ninja or Makefiles, and Python 3 for the
fix target. GCC, Clang, MSVC and cross compilers work. All options are documented in
[Iwyu.cmake](dist/cmake/Iwyu.cmake).

On Linux, install the `iwyu` package; the module finds it in the `PATH`.

## Examples

[dist/examples](dist/examples): `run_all.bat` runs IWYU directly on small cases, `06_cmake` shows the CMake module and VS
Code tasks. Their findings are intentional.

## Limits

IWYU for Windows cannot open files whose path contains non-ASCII characters such as umlauts.

## License

`include-what-you-use.exe` and `fix_includes.py` come from the include-what-you-use project, see
[its license](dist/cmake/fix_includes.LICENSE.TXT). The source changes are in `dist/embedded-headers-0.23.patch`.
