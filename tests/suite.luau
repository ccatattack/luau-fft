--!strict

--[[
	test suite shared by the luau cli and roblox studio

	run_suite(fft, options) returns passed: boolean, report: string

	accuracy is the relative l2 error divided by eps * log2(size), because
	fft rounding error is bounded by a multiple of eps * log2(size)
]]

const new_random = require("./random")
const vectors = require("./vectors")

type options = {
	max_log2: number?, -- largest size used by the size sweeps, default 18
	pause: (() -> ())?, -- called between groups, pass task.wait in studio
}

const readf64, writef64 = buffer.readf64, buffer.writef64
const cos, sin, sqrt, pi = math.cos, math.sin, math.sqrt, math.pi
const tau = pi * 2
const eps = 2 ^ -52
const limit = 8 -- allowed multiple of eps * log2(size)

-- complex buffer helpers

const function generate(size: number, fn: (number) -> (number, number)): buffer
	const data = buffer.create(size * 16)

	for index = 0, size - 1 do
		const re, im = fn(index)
		writef64(data, index * 16, re)
		writef64(data, index * 16 + 8, im)
	end

	return data
end

const function at(data: buffer, index: number): (number, number)
	return readf64(data, index * 16), readf64(data, index * 16 + 8)
end

const function clone(data: buffer): buffer
	const copy = buffer.create(buffer.len(data))
	buffer.copy(copy, 0, data)

	return copy
end

const function noise(size: number, seed: number): buffer
	const random = new_random(seed)

	return generate(size, function()
		const re = random()

		return re, random()
	end)
end

const function from_list(values: {number}): buffer
	const data = buffer.create(#values * 8)

	for index, value in values do
		writef64(data, (index - 1) * 8, value)
	end

	return data
end

-- unit phasor for e^(2 pi i * k / n), k is reduced first to keep angles accurate
const function phasor(k: number, n: number): (number, number)
	const angle = tau * (k % n) / n

	return cos(angle), sin(angle)
end

-- relative l2 error over the first `bytes` bytes of f64 values
const function distance(actual: buffer, expected: buffer, bytes: number?): number
	local difference, reference = 0, 0

	for offset = 0, (bytes or buffer.len(expected)) - 8, 8 do
		const want = readf64(expected, offset)
		const delta = readf64(actual, offset) - want
		difference += delta * delta
		reference += want * want
	end

	return if reference == 0 then sqrt(difference) else sqrt(difference / reference)
end

-- reference o(n^2) discrete fourier transform
const function dft(data: buffer, size: number): buffer
	return generate(size, function(k)
		local sum_r, sum_i = 0, 0

		for n = 0, size - 1 do
			const re, im = at(data, n)
			const c, s = phasor(-k * n, size)
			sum_r += re * c - im * s
			sum_i += re * s + im * c
		end

		return sum_r, sum_i
	end)
end

return function(fft: any, options: options?): (boolean, string)
	const max_log2 = if options and options.max_log2 then options.max_log2 else 18
	const order: {string} = {}
	const results: {[string]: {checks: number, failures: number, worst: number, note: string}} = {}
	const plans: {[number]: any} = {}

	const function entry(name: string)
		local result = results[name]

		if not result then
			result = {checks = 0, failures = 0, worst = -1, note = ""}
			results[name] = result
			table.insert(order, name)
		end

		return result
	end

	const function expect(name: string, condition: boolean, note: string?)
		const result = entry(name)
		result.checks += 1

		if not condition then
			result.failures += 1
			result.note = note or result.note
		end
	end

	const function close(name: string, size: number, error_value: number)
		const ratio = error_value / (eps * math.max(math.log(size, 2), 1))
		const result = entry(name)
		result.worst = math.max(result.worst, ratio)
		-- written so that a nan ratio fails
		expect(name, ratio <= limit, `size {size}: {ratio} x eps log2(n)`)
	end

	const function plan_for(size: number): any
		plans[size] = plans[size] or fft.new_plan(size)

		return plans[size]
	end

	const function forward(data: buffer): buffer
		const out = clone(data)
		fft.forward(plan_for(buffer.len(data) // 16), out)

		return out
	end

	const function inverse(data: buffer): buffer
		const out = clone(data)
		fft.inverse(plan_for(buffer.len(data) // 16), out)

		return out
	end

	const function pause()
		if options and options.pause then
			options.pause()
		end
	end

	-- 1. independent references

	for _,vector in vectors do
		const size = vector.size
		close("numpy complex vectors", size, distance(forward(from_list(vector.input)), from_list(vector.output)))

		const plan = fft.real.create_plan(size)
		const samples = buffer.create(size * 8)
		const bins = fft.real.create_spectrum(plan)

		for index = 0, size - 1 do
			writef64(samples, index * 8, vector.input[index * 2 + 1])
		end

		fft.real.forward(plan, samples, bins)
		close("numpy real vectors", size, distance(bins, from_list(vector.real_output)))
	end

	for log2 = 1, math.min(max_log2, 10) do
		const size = 2 ^ log2
		const input = noise(size, 100 + log2)
		close("naive dft", size, distance(forward(input), dft(input, size)))
	end

	pause()

	-- published small vectors
	const small = from_list({1,0,2,0,3,0,4,0})
	close("known vectors", 4, distance(forward(small), from_list({10,0,-2,2,-2,0,-2,-2})))

	const step = from_list({1,0,1,0,1,0,1,0,0,0,0,0,0,0,0,0})
	const root = sqrt(2)
	close("known vectors", 8, distance(forward(step), from_list({
		4,0,
		1,-(1 + root),
		0,0,
		1,-(root - 1),
		0,0,
		1,root - 1,
		0,0,
		1,1 + root,
	})))

	-- 2. analytic pairs

	for log2 = 1, math.min(max_log2, 16) do
		const size = 2 ^ log2

		for _,position in {0, 1 % size, size // 4, size // 2, size - 1} do
			const impulse = generate(size, function(n)
				return if n == position then 1 else 0, 0
			end)

			close("shifted impulse", size, distance(forward(impulse), generate(size, function(k)
				return phasor(-k * position, size)
			end)))

			const tone = generate(size, function(n)
				return phasor(position * n, size)
			end)

			close("complex tone", size, distance(forward(tone), generate(size, function(k)
				return if k == position then size else 0, 0
			end)))
		end

		const constant = generate(size, function()
			return 2.5, -1.5
		end)

		close("constant", size, distance(forward(constant), generate(size, function(k)
			if k == 0 then
				return 2.5 * size, -1.5 * size
			end

			return 0, 0
		end)))

		const alternating = generate(size, function(n)
			return if n % 2 == 0 then 1 else -1, 0
		end)

		close("alternating", size, distance(forward(alternating), generate(size, function(k)
			return if k == size // 2 then size else 0, 0
		end)))

		if size >= 8 then
			const frequency, phase = 3, 0.7
			const wave = generate(size, function(n)
				return cos(tau * (frequency * n % size) / size + phase), 0
			end)

			close("cosine with phase", size, distance(forward(wave), generate(size, function(k)
				if k == frequency then
					return size / 2 * cos(phase), size / 2 * sin(phase)
				elseif k == size - frequency then
					return size / 2 * cos(phase), -size / 2 * sin(phase)
				end

				return 0, 0
			end)))
		end

		const ramp = generate(size, function(n)
			return n, 0
		end)

		close("ramp closed form", size, distance(forward(ramp), generate(size, function(k)
			if k == 0 then
				return size * (size - 1) / 2, 0
			end

			-- cot is odd around size / 2, evaluate on the accurate side
			const near = math.min(k, size - k)
			const cot = cos(pi * near / size) / sin(pi * near / size)

			return -size / 2, size / 2 * (if k == near then cot else -cot)
		end)))

		const ratio = 0.9
		const geometric = generate(size, function(n)
			return ratio ^ n, 0
		end)

		close("geometric series", size, distance(forward(geometric), generate(size, function(k)
			const c, s = phasor(-k, size)
			const bottom_r, bottom_i = 1 - ratio * c, -ratio * s
			const scale = (1 - ratio ^ size) / (bottom_r * bottom_r + bottom_i * bottom_i)

			return bottom_r * scale, -bottom_i * scale
		end)))

		pause()
	end

	-- 3. properties (ergun style randomized checks and classic identities)

	for log2 = 1, math.min(max_log2, 12) do
		const size = 2 ^ log2
		const a, b = noise(size, 200 + log2), noise(size, 300 + log2)
		const spectrum_a, spectrum_b = forward(a), forward(b)
		const alpha, beta = 1.75, -0.4

		const function mix(x: buffer, y: buffer): buffer
			return generate(size, function(n)
				const xr, xi = at(x, n)
				const yr, yi = at(y, n)

				return alpha * xr + beta * yr, alpha * xi + beta * yi
			end)
		end

		close("linearity", size, distance(forward(mix(a, b)), mix(spectrum_a, spectrum_b)))

		const function rotate(data: buffer, index: number, turns: number): (number, number)
			const re, im = at(data, index)
			const c, s = phasor(turns, size)

			return re * c - im * s, re * s + im * c
		end

		const shifted = generate(size, function(n)
			return at(a, (n + 1) % size)
		end)

		close("time shift", size, distance(forward(shifted), generate(size, function(k)
			return rotate(spectrum_a, k, k)
		end)))

		const bin = size // 3
		const modulated = generate(size, function(n)
			return rotate(a, n, bin * n)
		end)

		close("frequency shift", size, distance(forward(modulated), generate(size, function(k)
			return at(spectrum_a, (k - bin) % size)
		end)))

		local energy, spectral_energy = 0, 0
		local inner_r, inner_i, spectral_r, spectral_i = 0, 0, 0, 0

		for n = 0, size - 1 do
			const ar, ai = at(a, n)
			const br, bi = at(b, n)
			const xr, xi = at(spectrum_a, n)
			const yr, yi = at(spectrum_b, n)
			energy += ar * ar + ai * ai
			spectral_energy += (xr * xr + xi * xi) / size
			inner_r += ar * br + ai * bi
			inner_i += ai * br - ar * bi
			spectral_r += (xr * yr + xi * yi) / size
			spectral_i += (xi * yr - xr * yi) / size
		end

		close("parseval", size, math.abs(spectral_energy - energy) / energy)

		const inner_error = sqrt((spectral_r - inner_r) ^ 2 + (spectral_i - inner_i) ^ 2)
		close("inner product", size, inner_error / energy)

		close("double transform reverses", size, distance(forward(spectrum_a), generate(size, function(n)
			const re, im = at(a, (-n) % size)

			return re * size, im * size
		end)))

		const conjugated = generate(size, function(n)
			const re, im = at(a, n)

			return re, -im
		end)

		close("conjugation", size, distance(forward(conjugated), generate(size, function(k)
			const re, im = at(spectrum_a, (-k) % size)

			return re, -im
		end)))

		if size <= 512 then
			const convolution = generate(size, function(n)
				local sum_r, sum_i = 0, 0

				for m = 0, size - 1 do
					const ar, ai = at(a, m)
					const br, bi = at(b, (n - m) % size)
					sum_r += ar * br - ai * bi
					sum_i += ar * bi + ai * br
				end

				return sum_r, sum_i
			end)

			const product = generate(size, function(k)
				const xr, xi = at(spectrum_a, k)
				const yr, yi = at(spectrum_b, k)

				return xr * yr - xi * yi, xr * yi + xi * yr
			end)

			close("convolution theorem", size, distance(inverse(product), convolution))
		end

		pause()
	end

	-- 4. every size: round trips and real against complex

	for log2 = 1, max_log2 do
		const size = 2 ^ log2
		const input = noise(size, 400 + log2)
		const output = forward(input)
		close("complex round trip", size, distance(inverse(output), input))
		close("inverse then forward", size, distance(forward(inverse(input)), input))

		if size >= 4 then
			const plan = fft.real.create_plan(size)
			const samples = fft.real.create_samples(plan)
			const random = new_random(500 + log2)

			for index = 0, size - 1 do
				writef64(samples, index * 8, random())
			end

			const original = clone(samples)
			const bins = fft.real.create_spectrum(plan)
			fft.real.forward(plan, samples, bins)
			expect("real forward keeps input", buffer.tostring(samples) == buffer.tostring(original))

			const full = forward(generate(size, function(n)
				return readf64(samples, n * 8), 0
			end))

			close("real matches complex", size, distance(bins, full, buffer.len(bins)))

			const _,dc_imag = at(bins, 0)
			const _,nyquist_imag = at(bins, size // 2)
			expect("real dc and nyquist are real", dc_imag == 0 and nyquist_imag == 0)

			const kept = clone(bins)
			const restored = fft.real.create_samples(plan)
			fft.real.inverse(plan, bins, restored)
			expect("real inverse keeps input", buffer.tostring(bins) == buffer.tostring(kept))
			close("real round trip", size, distance(restored, samples))

			-- imaginary parts of dc and nyquist have no real signal, they are ignored
			writef64(bins, 8, 123)
			writef64(bins, size // 2 * 16 + 8, -456)
			const ignored = fft.real.create_samples(plan)
			fft.real.inverse(plan, bins, ignored)
			expect("real inverse ignores dc and nyquist imag", buffer.tostring(ignored) == buffer.tostring(restored))
		end

		pause()
	end

	-- 5. edge cases

	const size = 64
	const base = noise(size, 7)
	const base_spectrum = forward(base)

	expect("zero input stays zero", buffer.tostring(forward(buffer.create(size * 16))) == buffer.tostring(buffer.create(size * 16)))
	expect("repeat calls are identical", buffer.tostring(forward(base)) == buffer.tostring(base_spectrum))

	forward(noise(8, 1))
	forward(noise(1024, 2))
	expect("plans do not interfere", buffer.tostring(forward(base)) == buffer.tostring(base_spectrum))

	for _,scale in {2 ^ 990, 2 ^ -990} do
		const scaled = forward(generate(size, function(n)
			const re, im = at(base, n)

			return re * scale, im * scale
		end))

		close("extreme magnitudes", size, distance(generate(size, function(k)
			const re, im = at(scaled, k)

			return re / scale, im / scale
		end), base_spectrum))
	end

	const poisoned = clone(base)
	writef64(poisoned, 5 * 16, 0 / 0)
	const nan_output = forward(poisoned)
	local every_bin_nan = true

	for k = 0, size - 1 do
		const re, im = at(nan_output, k)
		every_bin_nan = every_bin_nan and (re ~= re or im ~= im)
	end

	expect("nan reaches every bin", every_bin_nan)

	writef64(poisoned, 5 * 16, math.huge)
	-- inf * 0 inside a twiddle product gives nan, so only non finiteness is guaranteed
	const re, im = at(forward(poisoned), 0)
	expect("infinity gives non finite output", not (math.abs(re) < math.huge and math.abs(im) < math.huge))

	for _,bad in {-8, 0, 1, 3, 6, 12, 1000, 2.5, 2 ^ 23, 0 / 0, math.huge} do
		expect("rejects bad sizes", not pcall(fft.new_plan, bad), `accepted {bad}`)
	end

	for _,bad in {0, 1, 2, 6, 100} do
		expect("rejects bad real sizes", not pcall(fft.real.create_plan, bad), `accepted {bad}`)
	end

	const plan = fft.new_plan(8)
	const real_plan = fft.real.create_plan(8)

	for _,bytes in {0, 64, 127, 129, 256} do
		expect("rejects wrong lengths", not pcall(fft.forward, plan, buffer.create(bytes)))
		expect("rejects wrong lengths", not pcall(fft.inverse, plan, buffer.create(bytes)))
	end

	expect("rejects wrong lengths", not pcall(fft.real.forward, real_plan, buffer.create(56), buffer.create(80)))
	expect("rejects wrong lengths", not pcall(fft.real.forward, real_plan, buffer.create(64), buffer.create(64)))
	expect("rejects wrong lengths", not pcall(fft.real.inverse, real_plan, buffer.create(64), buffer.create(64)))
	expect("rejects wrong lengths", not pcall(fft.spectrum.magnitudes, buffer.create(64), buffer.create(24)))

	-- 6. helpers

	const helper = fft.complex.from_reals({3,-4})
	fft.complex.set(helper, 1, 3, 4)
	const magnitudes = buffer.create(16)
	fft.spectrum.magnitudes(helper, magnitudes)
	const got_r, got_i = fft.complex.get(helper, 1)

	expect("complex helpers", fft.complex.length(helper) == 2 and got_r == 3 and got_i == 4)
	expect("magnitudes", readf64(magnitudes, 0) == 3 and readf64(magnitudes, 8) == 5)
	expect("bin frequency", fft.spectrum.bin_frequency(20, 1024, 48000) == 937.5)

	-- report

	const lines = {}
	local checks, failures = 0, 0

	for _,name in order do
		const result = results[name]
		const status = if result.failures == 0 then "pass" else "FAIL"
		const worst = if result.worst >= 0 then string.format("  worst %.2f", result.worst) else ""
		const note = if result.note ~= "" then `  ({result.note})` else ""
		checks += result.checks
		failures += result.failures
		table.insert(lines, string.format("%s  %-42s %4d checks%s%s", status, name, result.checks, worst, note))
	end

	table.insert(lines, `{checks - failures}/{checks} checks passed, sizes up to 2^{max_log2}, limit {limit} x eps log2(n)`)

	return failures == 0, table.concat(lines, "\n")
end
