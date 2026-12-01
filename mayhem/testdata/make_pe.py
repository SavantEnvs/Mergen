#!/usr/bin/env python3
"""Regenerate the committed PE fixtures/seeds (not run by build.sh or test.sh).

Each case is a hand-assembled x86-64 snippet wrapped in a minimal PE32+ image (image base
0x140000000, one .text section at RVA 0x1000, code at file offset 0x200, `ret` slack after it).
Writes mayhem/fuzz_lifter_pe/testsuite/<name>.pe and mayhem/testdata/expected.txt.
Usage: python3 mayhem/testdata/make_pe.py   (from the repo root)
"""
import os, struct

CASES = {
    # name: (code bytes, value `lifter <pe> 0x140001000` must return in output.ll)
    "mov_ret": (bytes.fromhex("b801000000c3"), 1),
    "add_imm": (bytes.fromhex("b80500000083c007c3"), 12),
    "rol_carry": (bytes.fromhex("b801000080d1c0c3"), 3),
    "push_pop_shl": (bytes.fromhex("b834120000505a89d0c1e004c3"), 0x12340),
    "imul_imm": (bytes.fromhex("b9070000006bc106c3"), 42),
    "xor_sub_neg": (bytes.fromhex("31c083e80af7d8c3"), 10),
    "cmp_je_taken": (bytes.fromhex("b80500000083f8057406b801000000c3b802000000c3"), 2),
}

def align(v, a):
    return (v + a - 1) & ~(a - 1)

def make_pe(code):
    raw = align(len(code) + 1, 0x200)
    b = bytearray(0x200 + raw)
    def put(fmt, off, v):
        struct.pack_into("<" + fmt, b, off, v)
    put("H", 0, 0x5A4D); put("I", 0x3C, 0x40)
    nt = 0x40; put("I", nt, 0x4550)
    fh = nt + 4
    put("H", fh, 0x8664); put("H", fh + 2, 1); put("H", fh + 16, 240); put("H", fh + 18, 0x22)
    oh = fh + 20
    put("H", oh, 0x20B); put("I", oh + 4, raw); put("I", oh + 16, 0x1000); put("I", oh + 20, 0x1000)
    put("Q", oh + 24, 0x140000000); put("I", oh + 32, 0x1000); put("I", oh + 36, 0x200)
    put("H", oh + 40, 6); put("H", oh + 48, 6)
    put("I", oh + 56, 0x1000 + align(raw, 0x1000)); put("I", oh + 60, 0x200); put("H", oh + 68, 3)
    put("Q", oh + 72, 0x100000); put("Q", oh + 80, 0x1000); put("Q", oh + 88, 0x100000)
    put("Q", oh + 96, 0x1000); put("I", oh + 108, 16)
    sh = oh + 240
    b[sh:sh + 5] = b".text"
    put("I", sh + 8, raw); put("I", sh + 12, 0x1000); put("I", sh + 16, raw); put("I", sh + 20, 0x200)
    put("I", sh + 36, 0x60000020)
    b[0x200:] = b"\xc3" * raw  # `ret` slack after the code
    b[0x200:0x200 + len(code)] = code
    return bytes(b)

if __name__ == "__main__":
    os.makedirs("mayhem/fuzz_lifter_pe/testsuite", exist_ok=True)
    with open("mayhem/testdata/expected.txt", "w") as exp:
        for name, (code, value) in CASES.items():
            open(f"mayhem/fuzz_lifter_pe/testsuite/{name}.pe", "wb").write(make_pe(code))
            exp.write(f"{name} {value}\n")
