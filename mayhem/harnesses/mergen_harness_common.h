// Shared glue for the Mergen fuzz harnesses.
#pragma once
#include <cstdint>
#include <cstdlib>
#include <vector>

// Defined in lifter/core/Lifter.cpp: what main() calls with the PE file bytes and the start
// address (`lifter <PE file> <startAddr>`). Runs prepareLifterStageContext + runLifterPipeline.
bool InitFunction_and_LiftInstructions(const uint64_t runtime_address,
                                       std::vector<uint8_t>&& fileData,
                                       const std::vector<uint64_t>& outlineAddresses);

// The pipeline writes output_no_opts.ll / output.ll / output_diagnostics.json (and other
// output_*.ll) into the cwd, overwritten on every input. If the cwd is not writable, LLVM's
// raw_fd_ostream reports a fatal "IO failure on output stream" and exits on EVERY input — so when
// started in an unwritable cwd the process moves into a private scratch directory under /tmp
// (removed at exit). A writable cwd is kept, so libFuzzer's ./crash-* artifacts land where the
// caller expects them.
// MERGEN_MAX_BLOCK_BUDGET bounds how many basic blocks one lift explores; a fixed value set once
// keeps each exec short and the same for every input (overridable from the environment).
#include <cstdio>
#include <ftw.h>
#include <unistd.h>
static char mergen_scratch_dir[] = "/tmp/mergen-fuzz-XXXXXX";
static inline int mergen_rm_entry(const char* p, const struct stat*, int, struct FTW*) {
  return remove(p);
}
static inline void mergen_rm_scratch() {
  if (chdir("/tmp") == 0) nftw(mergen_scratch_dir, mergen_rm_entry, 8, FTW_DEPTH | FTW_PHYS);
}
static inline void mergen_fuzz_init() {
  setenv("MERGEN_MAX_BLOCK_BUDGET", "64", 0);
  if (access(".", W_OK) == 0) return;
  if (mkdtemp(mergen_scratch_dir) && chdir(mergen_scratch_dir) == 0) atexit(mergen_rm_scratch);
}
