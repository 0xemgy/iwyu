# IWYU standalone for Windows

Portable single-file builds of include-what-you-use plus a CMake integration. Usage is in `README.md`.

| Path | Content |
|---|---|
| `dist/include-what-you-use.exe` | 0.23 (30e221f), LLVM 19.1.7: same as the Ubuntu 26.04 package `8.23-1build1`. Git LFS |
| `dist/include-what-you-use-0.27.exe` | 0.27 (c9cbc83), LLVM 23.1.7. Local only, ignored by Git |
| `dist/embedded-headers-*.patch` | Our only source changes, against upstream tags `0.23` and `0.27` |
| `build-scripts/` | `build.sh` and what it needs to rebuild the EXEs |
| `dist/cmake/Iwyu.cmake` | `add_iwyu_target()` (check and fix target), `target_iwyu_target()`, `target_iwyu_sources()`; options are documented in its header |
| `dist/cmake/fix_includes.py` | Unmodified from IWYU 0.23, used by the fix target |
| `dist/examples/` | `run_all.bat` (01-05), `06_cmake/run.bat` and VS Code tasks |

## Decisions

- Commit the EXE, so that nobody has to build it, through Git LFS. Only 0.23, without version suffix, so Windows and
  Ubuntu 26.04 report the same (user).
- Zero tolerance: every finding is an error, and there is no option to weaken that (user).
- Clang's builtin headers are embedded in the EXE through an in-memory file system. The C/C++ standard library is
  deliberately not embedded: IWYU must see the headers of the real toolchain.
- GCC-style diagnostics are produced in `Iwyu.cmake`, not by patching IWYU, so that the stock Linux package works too.
- The target checks all files, prints everything, then fails. Reports are never cached, because any header can change
  the result.
- `Iwyu.cmake` mirrors the structure of the user's clang-format module (`add_format_target()` etc.): sources are
  attached to the check target, written to a plain file list at generation time, and passed to one command together with visible
  parameters such as the compiler path (user). That command is `Iwyu.cmake` itself in script mode, because IWYU has no
  `--files` option.

## Rebuilding the EXEs

`build-scripts/build.sh` does steps 3 to 5 except for applying the patch; its header lists the expected folders.
`build-scripts/getcrt.py` downloads the files for step 2.

1. Use the official `clang+llvm-<ver>-x86_64-pc-windows-msvc` archive; IWYU and Clang versions must match (table in the
   IWYU README). Its libraries are static `/MT`. Unpack LLVM 23 `.tar.zst` with `zstd -d --long=31`; Windows `tar`
   alone fails.
2. LLVM 23 needs the MSVC 14.44 STL; the installed 14.39 lacks `__std_*` symbols. We took the CRT headers and x64 libs
   from Microsoft's VS 17 channel manifest instead of changing the Visual Studio installation.
3. Compile with LLVM 23's `clang-cl`/`lld-link`, Ninja, Release, `CMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded`, Windows
   SDK 10.0.22621.0. `-j 3` was used on this 8 GB machine.
4. Link static zlib 1.3.1 and zstd 1.5.7 (LLVM 23). `LibXml2::LibXml2` and `DIASDK::Diaguids` can be empty interface
   targets. For LLVM 19, remove the hard-coded `diaguids.lib` path from `LLVMExports.cmake`.
5. Apply the patch and configure with `-DIWYU_RESOURCE_RELATIVE_TO=iwyu` and
   `-DIWYU_EMBED_HEADERS_DIR=<llvm>/lib/clang/<major>/include`.
6. Compare the IWYU test suite with an unpatched build. Failing upstream on Windows, identically in both: 24 of 245
   CTest tests (0.27), 15 of 206 (0.23). Check that only Windows system DLLs are imported.

## Pitfalls

- IWYU returns 0 even with findings unless `-Xiwyu --error[=N]` is given.
- 0.23 and 0.27 can report different findings for the same code.
- `module.c` inherits the justified includes of its associated `module.h`; IWYU does not ask to repeat them.
- `Iwyu.cmake` needs `compile_commands.json`: Ninja or Makefiles, not the Visual Studio generator. Include it before
  creating targets.
- A source compiled by several targets is checked once, with the flags of its first compile command.
- Do not pass values starting with `/` (such as path regexes) on the command line: MSYS make rewrites them. `EXCLUDE` is
  therefore applied when the file list is generated.
- IWYU cannot open paths with non-ASCII characters on Windows (both versions).
- The fix target uses `--nosafe_headers`: it also removes includes from headers, because the check reports them.
- The findings in the examples are intentional; do not fix them.
