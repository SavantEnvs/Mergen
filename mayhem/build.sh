#!/usr/bin/env bash
# mayhem/build.sh — build Mergen's fuzz harnesses (sanitized) and its own test runner (normal flags).
# Runs in /mayhem as `mayhem`; offline-safe and re-runnable: the three FetchContent dependencies
# come from /opt/toolchains/deps (see mayhem/Dockerfile), LLVM 18 from apt.
set -euo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH

: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${STANDALONE_FUZZ_MAIN:=/opt/mayhem/StandaloneFuzzTargetMain.c}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
export SANITIZER_FLAGS DEBUG_FLAGS CC CXX LIB_FUZZING_ENGINE STANDALONE_FUZZ_MAIN MAYHEM_JOBS COVERAGE_FLAGS

cd "$SRC"
DEPS=/opt/toolchains/deps
COMMON_CMAKE=(
  -G Ninja
  -DLLVM_DIR=/usr/lib/llvm-18/lib/cmake/llvm
  -DBUILD_WITH_ZYDIS=ON
  -DCMKR_SKIP_GENERATION=ON
  -DFETCHCONTENT_FULLY_DISCONNECTED=ON
  "-DFETCHCONTENT_SOURCE_DIR_LINUX-PE=$DEPS/linux-pe-be6d1f6/src"
  "-DFETCHCONTENT_SOURCE_DIR_MAGIC_ENUM=$DEPS/magic_enum-a413fcc/src"
  "-DFETCHCONTENT_SOURCE_DIR_ZYDIS=$DEPS/zydis-4.1.0/src"
  -DZYDIS_BUILD_TOOLS=OFF -DZYDIS_BUILD_EXAMPLES=OFF
)

# 1) Upstream's test runner (rewrite_microtests: the oracle-vector instruction suite) and the lifter
#    CLI, with the project's normal flags — what mayhem/test.sh runs.
cmake -S . -B build-tests "${COMMON_CMAKE[@]}" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_FLAGS="$COVERAGE_FLAGS" -DCMAKE_CXX_FLAGS="$COVERAGE_FLAGS" \
  -DCMAKE_EXE_LINKER_FLAGS="$COVERAGE_FLAGS"
cmake --build build-tests -j"$MAYHEM_JOBS" --target rewrite_microtests lifter

# 2) The fuzz harnesses: upstream's own lifter sources compiled with ASan+UBSan, SanCov and DWARF 3,
#    harness targets added by mayhem/fuzz_targets.cmake, each linked with mayhem/lsan_off.cc. Zydis (built from deps src by the
#    project's CMake) is instrumented the same way; LLVM itself is the uninstrumented apt library.
cmake -S . -B build-fuzz "${COMMON_CMAKE[@]}" -DCMAKE_BUILD_TYPE=None \
  -DCMAKE_PROJECT_Mergen_INCLUDE="$SRC/mayhem/fuzz_targets.cmake" \
  -DMERGEN_FUZZ_LSAN_OFF="$SRC/mayhem/lsan_off.cc" \
  -DCMAKE_C_FLAGS="-O1 $SANITIZER_FLAGS -fsanitize=fuzzer-no-link $DEBUG_FLAGS" \
  -DCMAKE_CXX_FLAGS="-O1 $SANITIZER_FLAGS -fsanitize=fuzzer-no-link $DEBUG_FLAGS"
cmake --build build-fuzz -j"$MAYHEM_JOBS" --target \
  fuzz_lifter_pe fuzz_lifter_pe-standalone

for t in fuzz_lifter_pe; do
  install -m 0755 "build-fuzz/$t" "$SRC/$t"
  install -m 0755 "build-fuzz/$t-standalone" "$SRC/$t-standalone"
done
