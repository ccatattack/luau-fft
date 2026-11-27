# luau-fft

a fast fourier transform for roblox luau, built on `buffer` and `bit32`, with exported types.

- complex forward and inverse, in place
- real signal forward and inverse, with no per call allocations
- radix 4 passes, precomputed twiddles and bit reversal
- sizes are powers of two, 2 to 4,194,304 (real transforms start at 4)

## install

**rojo:** `rojo serve` with the included `default.project.json`.

**by hand:** create a `ModuleScript` named `fft` in `ReplicatedStorage` from `src/fft/init.luau`, then add the other files in `src/fft` as `ModuleScript` children with the same names.

## use

```luau
const replicated_storage = game:GetService("ReplicatedStorage")
const fft = require(replicated_storage.fft)

const size = 1024
const plan = fft.real.create_plan(size)
const samples = fft.real.create_samples(plan)
const bins = fft.real.create_spectrum(plan)
const magnitudes = buffer.create((size // 2 + 1) * 8)

for index = 0, size - 1 do
	buffer.writef64(samples, index * 8, math.sin(2 * math.pi * 937.5 * index / 48000))
end

fft.real.forward(plan, samples, bins)
fft.spectrum.magnitudes(bins, magnitudes)

print(buffer.readf64(magnitudes, 20 * 8)) --> about 512, bin 20 is 937.5 hz
```

## api

| function | does |
|---|---|
| `fft.new_plan(size)` | builds a reusable plan for complex transforms |
| `fft.forward(plan, data)` | forward transform in place, unscaled |
| `fft.inverse(plan, data)` | inverse transform in place, scaled by 1 / size |
| `fft.complex.create(length)` | zeroed complex buffer |
| `fft.complex.set(data, index, re, im)` | writes one element |
| `fft.complex.get(data, index)` | returns `re, im` |
| `fft.complex.length(data)` | element count |
| `fft.complex.from_reals(values)` | complex buffer from a number array |
| `fft.real.create_plan(size)` | plan for real signals |
| `fft.real.create_samples(plan)` | buffer of `size` f64 values |
| `fft.real.create_spectrum(plan)` | buffer of `size / 2 + 1` complex bins |
| `fft.real.forward(plan, samples, bins)` | samples to bins, samples unchanged |
| `fft.real.inverse(plan, bins, samples)` | bins to samples, bins unchanged |
| `fft.spectrum.magnitudes(data, output)` | one f64 magnitude per complex bin |
| `fft.spectrum.bin_frequency(bin, size, sample_rate)` | frequency in hz |

complex data is interleaved `re, im` f64 pairs. indices and bins are zero based. the real inverse ignores the imaginary parts of the first and last bins.

a `nan` or infinity anywhere in the input makes the output non finite.

## layout

```
src/fft/
  init.luau       public api
  types.luau      exported types
  bits.luau       power of two check, log2, bit reversal
  complex.luau    complex buffer helpers
  plan.luau       swaps and twiddle factors
  kernel.luau     hot loops
  transform.luau  complex forward and inverse
  real.luau       real signal transforms
  spectrum.luau   magnitudes and bin frequency
examples/         a client script that finds a tone
tests/            shared test suite and benchmark
tools/            numpy reference generator and cross check
```

## tests

with the [luau cli](https://github.com/luau-lang/luau/releases):

```sh
luau --codegen tests/run.luau        # full suite, sizes up to 2^22
luau --codegen tests/run_bench.luau  # timings
python3 tools/numpy_check.py luau    # compare with numpy up to 2^16
```

in roblox studio, with `tests` synced to `ReplicatedStorage.fft_tests`, run in the command bar:

```luau
const storage = game:GetService("ReplicatedStorage")
const passed, report = require(storage.fft_tests.suite)(require(storage.fft), {pause = task.wait})
print(report)
```

the studio default stops at 2^18, pass `max_log2` to change it.

### what is covered

| group | checks |
|---|---|
| references | naive dft, numpy vectors, small known vectors |
| analytic pairs | impulses, tones, constant, alternating, cosine, ramp, geometric series |
| randomized properties | linearity, time shift, frequency shift (after ergün's checker, as used by fftw) |
| identities | parseval, inner product, convolution theorem, double transform, conjugation |
| every size | round trips, real against complex, inputs left unchanged |
| edge cases | bad sizes and lengths, zero, extreme magnitudes, nan, infinity |

accuracy is the relative l2 error divided by `eps * log2(size)`, with a limit of 8. this follows the way fft rounding error grows ([fftw accuracy notes](https://www.fftw.org/accuracy/comments.html)). the limit itself is a practical regression threshold, not a proven bound. the worst value seen was about 1.

## speed

milliseconds per forward transform, measured in studio's command context on one machine:

| size | complex | real |
|---|---|---|
| 256 | 0.0028 | 0.0019 |
| 1,024 | 0.014 | 0.0085 |
| 4,096 | 0.069 | 0.039 |
| 16,384 | 0.31 | 0.19 |
| 65,536 | 1.48 | 0.82 |

these use native code generation. roblox documents it for [server scripts](https://create.roblox.com/docs/en-us/luau/native-code-gen), so expect client scripts to be several times slower.
