#!/bin/bash
# Builds include-what-you-use with embedded Clang headers (Git Bash).
#
#   build.sh <work dir> 0.23|0.27
#
# Expected in <work dir>; see "Rebuilding the EXEs" in AGENTS.md:
#   llvm/        official LLVM 23.1.7 archive (also the compiler for both versions)
#   llvm19/      official LLVM 19.1.7 archive, only for 0.23
#   crt/         python getcrt.py <work dir>/crt 17
#   zlib/ zstd/  sources, tags v1.3.1 and v1.5.7
#   iwyu-0.23/   IWYU sources at that tag, with ../dist/embedded-headers-0.23.patch
#   iwyu-0.27/   same for 0.27
# Result: <work dir>/b-iwyu-<version>/bin/include-what-you-use.exe
set -e
S=$(cygpath -m "$(realpath "${1:?work dir}")")
HERE=$(cygpath -m "$(dirname "$(realpath "$0")")")
case "${2:?version}" in
  0.23) LLVM=$S/llvm19; MAJOR=19 ;;
  0.27) LLVM=$S/llvm; MAJOR=23 ;;
  *) echo "unknown version $2"; exit 1 ;;
esac
C=$(ls -d "$S"/crt/VC/Tools/MSVC/*); K="C:/Program Files (x86)/Windows Kits/10"; V=10.0.22621.0
export INCLUDE="$C/include;$K/Include/$V/ucrt;$K/Include/$V/um;$K/Include/$V/shared"
export LIB="$C/lib/x64;$K/Lib/$V/ucrt/x64;$K/Lib/$V/um/x64"
B=$S/llvm/bin
P=$S/deps
T=(-GNinja -DCMAKE_BUILD_TYPE=Release
  -DCMAKE_C_COMPILER=$B/clang-cl.exe -DCMAKE_CXX_COMPILER=$B/clang-cl.exe
  -DCMAKE_LINKER=$B/lld-link.exe -DCMAKE_AR=$B/llvm-lib.exe
  -DCMAKE_MT=$B/llvm-mt.exe -DCMAKE_RC_COMPILER=$B/llvm-rc.exe
  -DCMAKE_MSVC_RUNTIME_LIBRARY=MultiThreaded -DCMAKE_POLICY_DEFAULT_CMP0091=NEW)
mkdir -p $P/lib

cmake -S $S/zlib -B $S/b-zlib "${T[@]}" -DCMAKE_INSTALL_PREFIX=$P -DZLIB_BUILD_EXAMPLES=OFF
cmake --build $S/b-zlib --target zlibstatic
cp $S/b-zlib/zlibstatic.lib $P/lib/

cmake -S $S/zstd/build/cmake -B $S/b-zstd "${T[@]}" -DZSTD_BUILD_PROGRAMS=OFF \
  -DZSTD_BUILD_SHARED=OFF -DZSTD_BUILD_TESTS=OFF -DZSTD_USE_STATIC_RUNTIME=ON
cmake --build $S/b-zstd --target libzstd_static
cp $S/b-zstd/lib/zstd_static.lib $P/lib/

cmake -S $S/iwyu-$2 -B $S/b-iwyu-$2 "${T[@]}" -DCMAKE_PREFIX_PATH=$LLVM \
  -DCMAKE_MODULE_PATH=$HERE/cmake-mods -DDEPS_PREFIX=$P \
  -DIWYU_RESOURCE_RELATIVE_TO=iwyu -DIWYU_EMBED_HEADERS_DIR=$LLVM/lib/clang/$MAJOR/include
cmake --build $S/b-iwyu-$2 -j 3
