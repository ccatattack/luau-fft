#!/usr/bin/env python3
"""cross checks the luau output against numpy for sizes 2^1 to 2^16.

usage: python3 tools/numpy_check.py [path to luau]
"""

import subprocess
import sys
from pathlib import Path

import numpy as np

eps = np.finfo(float).eps
limit = 8  # allowed multiple of eps * log2(size)


def noise(seed, count):
    """the same xorshift32 stream as tests/random.luau"""
    state = seed
    values = np.empty(count)

    for index in range(count):
        state ^= (state << 13) & 0xFFFFFFFF
        state ^= state >> 17
        state ^= (state << 5) & 0xFFFFFFFF
        values[index] = state / 4294967296 - 0.5

    return values


def expected(kind, size):
    log2 = size.bit_length() - 1

    if kind == "real":
        return np.fft.rfft(noise(2000 + log2, size))

    values = noise(1000 + log2, size * 2)
    signal = values[0::2] + 1j * values[1::2]

    return np.fft.fft(signal) if kind == "forward" else signal


def main():
    root = Path(__file__).resolve().parent.parent
    luau = sys.argv[1] if len(sys.argv) > 1 else "luau"
    output = subprocess.run(
        [luau, "tools/dump.luau"], cwd=root, check=True, capture_output=True, text=True
    ).stdout

    worst = {}
    count = 0

    for line in output.splitlines():
        kind, size, *numbers = line.split()
        size = int(size)
        values = np.array(numbers, dtype=float)
        actual = values[0::2] + 1j * values[1::2]
        reference = expected(kind, size)

        error = np.linalg.norm(actual - reference) / np.linalg.norm(reference)
        ratio = error / (eps * max(np.log2(size), 1))
        worst[kind] = max(worst.get(kind, 0), ratio)
        count += 1

    # 16 complex, 16 round trip and 15 real results
    passed = count == 47 and all(ratio <= limit for ratio in worst.values())

    for kind, ratio in worst.items():
        print(f"{kind:<11} worst {ratio:.2f} x eps log2(n)")

    print(f"{'pass' if passed else 'FAIL'}: {count} results compared with numpy {np.__version__}")
    sys.exit(0 if passed else 1)


if __name__ == "__main__":
    main()
