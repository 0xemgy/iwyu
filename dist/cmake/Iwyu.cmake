# Iwyu.cmake - run include-what-you-use from CMake, with GCC-style diagnostics.
#
#   include(path/to/Iwyu.cmake)     # before creating the checked targets
#   add_iwyu_target(CHECK_TARGET iwyu FIX_TARGET iwyu_fix TARGETS my_app my_lib)
#
#   cmake --build build --target iwyu        # report findings as errors
#   cmake --build build --target iwyu_fix    # correct the #includes
#
# Findings are printed as "<file>:<line>:<col>: error: ... [iwyu]", which the
# VS Code "$gcc" problem matcher and CMake Tools understand.
#
# Set IWYU_EXECUTABLE to choose a specific binary. Needs CMake 3.27 and a Ninja
# or Makefile generator (compile_commands.json). Works with GCC, Clang and MSVC,
# including cross compilers, and with an unmodified IWYU (e.g. Ubuntu's "iwyu").

if(NOT CMAKE_SCRIPT_MODE_FILE)
  if(CMAKE_VERSION VERSION_LESS 3.27)
    message(FATAL_ERROR "Iwyu.cmake needs CMake 3.27 or newer.")
  endif()
  cmake_policy(VERSION 3.27)

  # Has to be set before the checked targets are created.
  set(CMAKE_EXPORT_COMPILE_COMMANDS ON)

  # Add source files of a compilation target to an IWYU target
  #
  # If both a check and a fix target have been added, the source files are
  # included in both, regardless of which target you add them to.
  #
  # Note: The list of source files is collected at generation time. This allows
  #       to include target source files whose paths are generator expressions.
  #
  # Arguments:
  #   IWYU_TARGET   Name of an IWYU target (either CHECK or FIX) to which the source files are added
  #   TARGET        Name of a compilation target whose source files to add.
  #                 Generator expressions are supported.
  function(target_iwyu_target IWYU_TARGET TARGET)
    target_sources(${IWYU_TARGET} PRIVATE "$<PATH:ABSOLUTE_PATH,NORMALIZE,$<TARGET_PROPERTY:${TARGET},SOURCES>,$<TARGET_PROPERTY:${TARGET},SOURCE_DIR>>")
  endfunction()

  # Add source files to an IWYU target
  #
  # If both a check and a fix target have been added, the source files are
  # included in both, regardless of which target you add them to.
  #
  # This function may be called multiple times to iteratively add source files.
  #
  # Arguments:
  #   IWYU_TARGET   Name of an IWYU target (either CHECK or FIX) to which the source files are added
  #   ...           One or more source files to add. Generator expressions are
  #                 supported. Each file must be compiled by some target of the
  #                 project, because IWYU needs its compiler flags.
  function(target_iwyu_sources IWYU_TARGET)
    target_sources(${IWYU_TARGET} PRIVATE "$<PATH:ABSOLUTE_PATH,NORMALIZE,${ARGN},${CMAKE_CURRENT_SOURCE_DIR}>")
  endfunction()

  # Declare targets for checking and fixing #includes
  #
  # The check target checks all files, prints every finding as an error, and then
  # fails if there were any. This is useful for pre-commit hooks or CI validation.
  #
  # The fix target adds and removes #include lines and forward declarations in
  # the sources and their associated headers. This is useful for manual
  # execution. Review the changes: an #include that is removed from a header may
  # be missing in files that are not part of the list. Needs Python 3.
  #
  # You may include individual source files by calling target_iwyu_sources() or
  # by supplying them to the SOURCES argument. For convenience, you may also
  # include all source files of compilation targets by calling
  # target_iwyu_target() or by supplying them to the TARGETS argument.
  #
  # Headers in the list are ignored: IWYU checks a header together with its
  # associated source file (or see --check_also in IWYU_ARGS). A file that is
  # compiled by several targets is checked once, with the flags of the first.
  #
  # Arguments:
  #   CHECK_TARGET    Name of the check target to add (optional, one of
  #                   CHECK_TARGET or FIX_TARGET is required)
  #   FIX_TARGET      Name of the fix target to add (optional, one of
  #                   CHECK_TARGET or FIX_TARGET is required)
  #   TARGETS         List of targets whose sources to include (see remarks of
  #                   target_iwyu_target). Generator expressions are supported.
  #   SOURCES         List of source files to include. Generator expressions are
  #                   supported.
  #   EXCLUDE         Regexes; skip sources whose absolute path matches
  #   REMOVE_FLAGS    Regexes; compiler flags that clang does not understand
  #   IWYU_ARGS       IWYU options, e.g. --no_fwd_decls --mapping_file=<path>
  function(add_iwyu_target)
    set(options "")
    set(oneValueArgs CHECK_TARGET FIX_TARGET)
    set(multiValueArgs TARGETS SOURCES EXCLUDE REMOVE_FLAGS IWYU_ARGS)
    cmake_parse_arguments(PARSE_ARGV 0 arg "${options}" "${oneValueArgs}" "${multiValueArgs}")
    if(arg_UNPARSED_ARGUMENTS)
      message(FATAL_ERROR "Unknown arguments: ${arg_UNPARSED_ARGUMENTS}")
    endif()
    if(NOT arg_CHECK_TARGET AND NOT arg_FIX_TARGET)
      message(FATAL_ERROR "Must specify at least one of CHECK_TARGET or FIX_TARGET")
    endif()
    if(NOT CMAKE_GENERATOR MATCHES "Ninja|Makefiles")
      message(FATAL_ERROR "IWYU needs a Ninja or Makefile generator, not '${CMAKE_GENERATOR}'")
    endif()

    # Find include-what-you-use in our environment
    find_program(IWYU_EXECUTABLE
      NAMES include-what-you-use iwyu
      HINTS "${CMAKE_CURRENT_FUNCTION_LIST_DIR}/.."
      DOC "include-what-you-use executable"
      REQUIRED)
    if(arg_FIX_TARGET)
      find_package(Python3 REQUIRED COMPONENTS Interpreter)
    endif()

    # Generate list of input files for IWYU
    set(CHECK_FILE_LIST "${CMAKE_CURRENT_BINARY_DIR}/${arg_CHECK_TARGET}-${arg_FIX_TARGET}-iwyu-input-files")
    set(SOURCE_LIST "")
    foreach(IWYU_TARGET IN ITEMS ${arg_CHECK_TARGET} ${arg_FIX_TARGET})
      list(APPEND SOURCE_LIST "$<TARGET_PROPERTY:${IWYU_TARGET},SOURCES>")
    endforeach()
    set(SOURCE_LIST "$<LIST:FILTER,${SOURCE_LIST},INCLUDE,\\.(c|C|cc|cp|cpp|cxx|c\\+\\+)$>")
    # cmake_pch: added by CMake itself for precompiled headers
    foreach(REGEX IN ITEMS "/cmake_pch\\.[^/]*$" LISTS arg_EXCLUDE)
      set(SOURCE_LIST "$<LIST:FILTER,${SOURCE_LIST},EXCLUDE,${REGEX}>")
    endforeach()
    set(SOURCE_LIST "$<PATH:RELATIVE_PATH,${SOURCE_LIST},${PROJECT_SOURCE_DIR}>")
    file(GENERATE OUTPUT "${CHECK_FILE_LIST}"
      CONTENT "$<LIST:JOIN,$<LIST:REMOVE_DUPLICATES,${SOURCE_LIST}>,\n>"
    )

    # Add check and fix target. IWYU has no --files option and needs the flags and
    # system headers of the real compiler, so this file runs it as a script.
    set(COMMENT_CHECK "Checking includes with include-what-you-use")
    set(COMMENT_FIX "Fixing includes with include-what-you-use")
    foreach(MODE IN ITEMS CHECK FIX)
      if(NOT arg_${MODE}_TARGET)
        continue()
      endif()
      add_custom_target(${arg_${MODE}_TARGET}
        ${CMAKE_COMMAND}
          "-DMODE=${MODE}"
          "-DIWYU=${IWYU_EXECUTABLE}"
          "-DFILES=${CHECK_FILE_LIST}"
          "-DCOMPILE_COMMANDS=${CMAKE_BINARY_DIR}/compile_commands.json"
          "-DC_COMPILER=${CMAKE_C_COMPILER}"
          "-DC_INCLUDE_DIRS=${CMAKE_C_IMPLICIT_INCLUDE_DIRECTORIES}"
          "-DCXX_COMPILER=${CMAKE_CXX_COMPILER}"
          "-DCXX_INCLUDE_DIRS=${CMAKE_CXX_IMPLICIT_INCLUDE_DIRECTORIES}"
          "-DREMOVE_FLAGS=${arg_REMOVE_FLAGS}"
          "-DIWYU_ARGS=${arg_IWYU_ARGS}"
          "-DPYTHON=${Python3_EXECUTABLE}"
          -P "${CMAKE_CURRENT_FUNCTION_LIST_FILE}"
        DEPENDS "${CHECK_FILE_LIST}"
        COMMENT "${COMMENT_${MODE}}"
        VERBATIM
        USES_TERMINAL
        WORKING_DIRECTORY "${PROJECT_SOURCE_DIR}"
      )
    endforeach()

    # Add given list of targets and sources
    set(IWYU_TARGET "${arg_CHECK_TARGET}")
    if(NOT IWYU_TARGET)
      set(IWYU_TARGET "${arg_FIX_TARGET}")
    endif()
    foreach(TARGET ${arg_TARGETS})
      target_iwyu_target(${IWYU_TARGET} ${TARGET})
    endforeach()
    if(arg_SOURCES)
      target_iwyu_sources(${IWYU_TARGET} ${arg_SOURCES})
    endif()
  endfunction()

  return()
endif()

# ------------------------------------------------------------------------------
# Script mode (cmake -P): checks or fixes all files listed in FILES. The
# parameters are passed by the custom target above.
# ------------------------------------------------------------------------------
cmake_policy(VERSION 3.27)

# Arguments that make clang see the same target and system headers as the real
# compiler.
function(_iwyu_toolchain_args lang out)
  if(${lang}_COMPILER MATCHES "[/\\](clang-)?cl(\\.exe)?$")
    # IWYU locates Visual Studio and the Windows SDK itself.
    set(${out} --driver-mode=cl PARENT_SCOPE)
    return()
  endif()
  set(args "")
  execute_process(
    COMMAND "${${lang}_COMPILER}" -dumpmachine
    OUTPUT_VARIABLE triple OUTPUT_STRIP_TRAILING_WHITESPACE ERROR_QUIET)
  if(triple)
    list(APPEND args "--target=${triple}")
  endif()
  list(APPEND args -nostdlibinc)
  foreach(dir IN LISTS ${lang}_INCLUDE_DIRS)
    # Skip the compiler's own stddef.h & co.; IWYU uses clang's versions.
    if(NOT dir MATCHES "/lib(64|exec)?/(gcc|gcc-cross|clang|llvm-[0-9]+/lib/clang)/([^/]+/)?[^/]+/include(-fixed)?$")
      list(APPEND args -isystem "${dir}")
    endif()
  endforeach()
  set(${out} "${args}" PARENT_SCOPE)
endfunction()

# Finds the first compile command of SOURCE. Works on the raw text, because
# string(JSON) would parse the whole database again for every entry.
function(_iwyu_find_command out_command out_directory)
  set(${out_command} "" PARENT_SCOPE)
  file(READ "${COMPILE_COMMANDS}" database)
  string(REPLACE "/" "\\\\" native_source "${SOURCE}")
  foreach(path IN ITEMS "${SOURCE}" "${native_source}")
    string(FIND "${database}" "\"file\": \"${path}\"" pos)
    if(pos EQUAL -1)
      continue()
    endif()
    string(SUBSTRING "${database}" 0 ${pos} head)
    string(FIND "${head}" "\"directory\":" start REVERSE)
    string(SUBSTRING "${head}" ${start} -1 entry)
    set(entry "{${entry}\"end\": 0}")
    string(JSON command GET "${entry}" command)
    string(JSON directory GET "${entry}" directory)
    # CMake does not quote object paths with spaces on Windows.
    string(REGEX REPLACE " -o [^\"]*\\.(o|obj) -c " " -c " command "${command}")
    set(${out_command} "${command}" PARENT_SCOPE)
    set(${out_directory} "${directory}" PARENT_SCOPE)
    return()
  endforeach()
endfunction()

# Drops the compiler and the flags that only matter for real compilation.
function(_iwyu_filter_flags out)
  set(args "${ARGN}")
  set(result "")
  set(skip_next TRUE)  # the compiler (or a launcher such as ccache)
  foreach(arg IN LISTS args)
    if(skip_next)
      set(skip_next FALSE)
      continue()
    endif()
    string(REPLACE "\\" "/" normalized "${arg}")
    if(normalized STREQUAL COMPILER)
      continue()
    endif()
    if(arg MATCHES "^-(o|MF|MT|MQ)$")
      set(skip_next TRUE)
      continue()
    endif()
    if(arg MATCHES "^-(MD|MMD|MP|MG|MF.+|MT.+|MQ.+)$" AND NOT MSVC_STYLE)
      continue()
    endif()
    if(arg MATCHES "^[-/](showIncludes|WX)$"
        OR arg MATCHES "^-Werror"
        OR arg MATCHES "^--?specs="
        OR arg MATCHES "^-f(analyzer|stack-usage|callgraph-info|dump-|modules-ts|module-mapper=|deps-format=)"
        OR arg MATCHES "^@.*\\.modmap$")
      continue()
    endif()
    set(skip FALSE)
    foreach(regex IN LISTS REMOVE_FLAGS)
      if(arg MATCHES "${regex}")
        set(skip TRUE)
      endif()
    endforeach()
    if(NOT skip)
      list(APPEND result "${arg}")
    endif()
  endforeach()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Line of the first #include: the place where a missing include belongs.
function(_iwyu_first_include_line file out)
  set(${out} 1 PARENT_SCOPE)
  if(EXISTS "${file}")
    file(READ "${file}" text)
    if(text MATCHES "(^|\n)[ \t]*#[ \t]*include")
      string(FIND "${text}" "${CMAKE_MATCH_0}" pos)
      string(SUBSTRING "${text}" 0 ${pos} head)
      string(REGEX REPLACE "[^\n]" "" newlines "${head}")
      string(LENGTH "${newlines}" line)
      if(CMAKE_MATCH_1 STREQUAL "")
        math(EXPR line "${line} + 1")
      else()
        math(EXPR line "${line} + 2")
      endif()
      set(${out} ${line} PARENT_SCOPE)
    endif()
  endif()
endfunction()

# Translates IWYU's report into GCC-style diagnostics. Anything that is not part
# of the report, e.g. compiler errors, is passed through.
function(_iwyu_format output directory out)
  set(result "")
  set(state general)
  string(REPLACE "\r" "" output "${output}")
  string(APPEND output "\n")
  while(NOT output STREQUAL "")
    string(FIND "${output}" "\n" pos)
    string(SUBSTRING "${output}" 0 ${pos} line)
    math(EXPR pos "${pos} + 1")
    string(SUBSTRING "${output}" ${pos} -1 output)

    if(line MATCHES "^(.*) should (add|remove) these lines:$")
      set(state ${CMAKE_MATCH_2})
      get_filename_component(file "${CMAKE_MATCH_1}" ABSOLUTE
        BASE_DIR "${directory}")
      _iwyu_first_include_line("${file}" add_line)
    elseif(line MATCHES "^The full include-list for .*:$")
      set(state list)
    elseif(line STREQUAL "---")
      set(state general)
    elseif(line STREQUAL "" OR state STREQUAL "list"
        OR line MATCHES "^\\(.* has correct #includes/fwd-decls\\)$")
      continue()
    elseif(state STREQUAL "add")
      if(line MATCHES "^(.*[^ ]) +// (.*)$")
        set(what "'${CMAKE_MATCH_1}' (${CMAKE_MATCH_2})")
      else()
        set(what "'${line}'")
      endif()
      string(APPEND result "${file}:${add_line}:1: error: add ${what} [iwyu]\n")
    elseif(state STREQUAL "remove")
      set(line_no 1)
      string(REGEX REPLACE "^- " "" what "${line}")
      if(what MATCHES "^(.*[^ ]) +// lines ([0-9]+)-[0-9]+$")
        set(what "${CMAKE_MATCH_1}")
        set(line_no ${CMAKE_MATCH_2})
      endif()
      string(APPEND result
        "${file}:${line_no}:1: error: remove unused '${what}' [iwyu]\n")
    else()
      string(APPEND result "${line}\n")
    endif()
  endwhile()
  set(${out} "${result}" PARENT_SCOPE)
endfunction()

# Checks SOURCE and writes REPORT: a status line, followed by the diagnostics.
function(_iwyu_check)
  if(SOURCE MATCHES "\\.c$")
    set(lang C)
  else()
    set(lang CXX)
  endif()
  set(COMPILER "${${lang}_COMPILER}")
  _iwyu_find_command(command directory)
  if(command STREQUAL "")
    file(WRITE "${REPORT}" "failed\n${SOURCE}:1:1: error: no compile command "
      "in ${COMPILE_COMMANDS}, is the file compiled by a target? [iwyu]\n")
    return()
  endif()
  _iwyu_toolchain_args(${lang} toolchain_args)
  set(MSVC_STYLE FALSE)
  set(format -fdiagnostics-format=clang)
  if("--driver-mode=cl" IN_LIST toolchain_args)
    set(MSVC_STYLE TRUE)
    set(format /clang:-fdiagnostics-format=clang)
  endif()
  separate_arguments(command NATIVE_COMMAND "${command}")
  _iwyu_filter_flags(flags ${command})
  set(iwyu_flags "")
  foreach(arg IN LISTS IWYU_ARGS)
    list(APPEND iwyu_flags -Xiwyu "${arg}")
  endforeach()
  # Exit code 2 = findings, 1 = the code could not be parsed. -w: compiler
  # warnings are the real compiler's job.
  execute_process(
    COMMAND "${IWYU}" ${toolchain_args} -Xiwyu --error=2 ${iwyu_flags} ${flags}
      -w ${format}
    WORKING_DIRECTORY "${directory}"
    RESULT_VARIABLE result
    OUTPUT_VARIABLE output
    ERROR_VARIABLE output)
  _iwyu_format("${output}" "${directory}" diagnostics)
  if(result STREQUAL "0")
    set(status clean)
  elseif(result STREQUAL "2")
    set(status findings)
  else()
    set(status failed)
    string(APPEND diagnostics
      "${SOURCE}:1:1: error: include-what-you-use failed (${result}) [iwyu]\n")
  endif()
  file(WRITE "${REPORT}" "${status}\n${diagnostics}")
  file(WRITE "${REPORT}.raw" "${output}\n")
endfunction()

set(REPORTS "${FILES}.${MODE}")
set(parameters IWYU FILES COMPILE_COMMANDS C_COMPILER C_INCLUDE_DIRS CXX_COMPILER
  CXX_INCLUDE_DIRS REMOVE_FLAGS IWYU_ARGS REPORTS)
if(DEFINED WORKER)
  foreach(name IN LISTS parameters)
    set(${name} "$ENV{_IWYU_${name}}")
  endforeach()
endif()

# The paths in FILES are relative to the working directory.
file(STRINGS "${FILES}" lines ENCODING UTF-8)
set(sources "")
foreach(line IN LISTS lines)
  get_filename_component(path "${line}" ABSOLUTE)
  list(APPEND sources "${path}")
endforeach()
list(LENGTH sources files)

if(DEFINED WORKER)
  # Checks every JOBS-th file, starting at WORKER.
  set(index ${WORKER})
  while(index LESS files)
    list(GET sources ${index} SOURCE)
    set(REPORT "${REPORTS}/${index}.txt")
    file(RELATIVE_PATH label "${CMAKE_SOURCE_DIR}" "${SOURCE}")
    math(EXPR index "${index} + 1")
    message("[${index}/${files}] IWYU ${label}")
    _iwyu_check()
    math(EXPR index "${index} - 1 + ${JOBS}")
  endwhile()

else()
  file(REMOVE_RECURSE "${REPORTS}")
  if(files EQUAL 0)
    message("IWYU: no C/C++ sources to check")
    return()
  endif()

  # IWYU handles one file per call, so run one worker per CPU core.
  # execute_process() runs several COMMANDs concurrently, as a pipeline. The
  # workers only write to stderr and to their reports, so the pipes stay empty.
  foreach(name IN LISTS parameters)
    set(ENV{_IWYU_${name}} "${${name}}")
  endforeach()
  cmake_host_system_information(RESULT jobs QUERY NUMBER_OF_LOGICAL_CORES)
  if(jobs GREATER files)
    set(jobs ${files})
  endif()
  math(EXPR last "${jobs} - 1")
  set(workers "")
  foreach(worker RANGE ${last})
    list(APPEND workers COMMAND "${CMAKE_COMMAND}" -DWORKER=${worker}
      -DJOBS=${jobs} -P "${CMAKE_CURRENT_LIST_FILE}")
  endforeach()
  execute_process(${workers})

  set(findings 0)
  set(failed 0)
  set(seen "")
  set(index 0)
  file(WRITE "${REPORTS}/findings.txt" "")
  foreach(source IN LISTS sources)
    set(report "${REPORTS}/${index}.txt")
    math(EXPR index "${index} + 1")
    if(EXISTS "${report}")
      file(READ "${report}" text)
    else()
      set(text "failed\n${source}:1:1: error: the check was aborted [iwyu]\n")
    endif()
    string(FIND "${text}" "\n" pos)
    string(SUBSTRING "${text}" 0 ${pos} status)
    math(EXPR pos "${pos} + 1")
    string(SUBSTRING "${text}" ${pos} -1 text)
    if(status STREQUAL "clean")
      continue()
    elseif(status STREQUAL "findings" AND MODE STREQUAL "FIX")
      file(READ "${report}.raw" raw)
      file(APPEND "${REPORTS}/findings.txt" "${raw}")
      continue()
    endif()
    math(EXPR failed "${failed} + 1")
    while(NOT text STREQUAL "")
      string(FIND "${text}" "\n" pos)
      string(SUBSTRING "${text}" 0 ${pos} line)
      math(EXPR pos "${pos} + 1")
      string(SUBSTRING "${text}" ${pos} -1 text)
      if(line MATCHES ": error: .* \\[iwyu\\]$")
        # A header can be reported by several sources.
        string(MD5 key "${line}")
        if(key IN_LIST seen)
          continue()
        endif()
        list(APPEND seen ${key})
        math(EXPR findings "${findings} + 1")
      endif()
      message("${line}")
    endwhile()
  endforeach()

  if(MODE STREQUAL "FIX")
    # --nosafe_headers: also remove from headers, as the check demands it.
    cmake_path(GET COMPILE_COMMANDS PARENT_PATH build_dir)
    set(ENV{PYTHONUTF8} 1)
    execute_process(
      COMMAND "${PYTHON}" "${CMAKE_CURRENT_LIST_DIR}/fix_includes.py"
        --nosafe_headers --nocomments --basedir "${build_dir}"
      INPUT_FILE "${REPORTS}/findings.txt"
      RESULT_VARIABLE result)
    if(NOT result STREQUAL "0")
      message("fix_includes.py failed (${result})")
      math(EXPR failed "${failed} + 1")
    endif()
  endif()
  message("IWYU: ${files} file(s) checked, ${failed} failed, ${findings} error(s)")
  if(failed GREATER 0)
    if(CMAKE_VERSION VERSION_LESS 3.29)
      message(FATAL_ERROR "IWYU failed")
    endif()
    cmake_language(EXIT 1)  # same, without the "CMake Error at ..." noise
  endif()
endif()
