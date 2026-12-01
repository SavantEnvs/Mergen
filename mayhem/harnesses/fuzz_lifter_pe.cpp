// Whole-PE target: the input is a PE file, lifted from its entry point, exactly as
// `lifter <file> <image_base + AddressOfEntryPoint>` would.
#include "mergen_harness_common.h"
#include <cstring>

static uint64_t entry_address(const uint8_t* d, size_t n) {
  // The CLI needs a start address; take the one the file itself declares. Headers too short to
  // hold it give address 0, which the lifter's own validation then rejects or reports.
  auto rd = [&](size_t off, size_t len, void* out) {
    if (off > n || len > n - off) return false;
    memcpy(out, d + off, len);
    return true;
  };
  uint32_t lfanew = 0, entry = 0;
  uint16_t magic = 0;
  if (!rd(0x3c, 4, &lfanew)) return 0;
  size_t opt = static_cast<size_t>(lfanew) + 24;
  if (!rd(opt, 2, &magic) || !rd(opt + 16, 4, &entry)) return 0;
  if (magic == 0x20b) {
    uint64_t base = 0;
    if (!rd(opt + 24, 8, &base)) return 0;
    return base + entry;
  }
  uint32_t base32 = 0;
  if (!rd(opt + 28, 4, &base32)) return 0;
  return static_cast<uint64_t>(base32) + entry;
}

extern "C" int LLVMFuzzerInitialize(int*, char***) {
  mergen_fuzz_init();
  return 0;
}

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  std::vector<uint8_t> file(data, data + size);
  uint64_t addr = entry_address(data, size);
  InitFunction_and_LiftInstructions(addr, std::move(file), {});
  return 0;
}
