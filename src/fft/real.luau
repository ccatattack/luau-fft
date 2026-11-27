--!strict
--!native
--!optimize 2

--[[
	real signals of length n run through a complex transform of length n / 2
	samples: n f64 values
	spectrum: n / 2 + 1 complex bins (the rest are their conjugates)
]]

const types = require("./types")
const bits = require("./bits")
const plans = require("./plan")
const transform = require("./transform")

const readf64, writef64 = buffer.readf64, buffer.writef64
const cos, sin, tau = math.cos, math.sin, math.pi * 2

const real = {}

function real.create_plan(size: number): types.real_plan
	if not bits.is_power_of_two(size) or size < 4 then
		error(`real fft size must be a power of two of at least 4, got {size}`, 2)
	end

	const quarter = size // 4
	const twiddles = buffer.create((quarter + 1) * 16)

	for index = 0, quarter do
		const angle = -tau * index / size

		writef64(twiddles, index * 16, cos(angle))
		writef64(twiddles, index * 16 + 8, sin(angle))
	end

	return table.freeze({
		size = size,
		half = plans.create(size // 2),
		twiddles = twiddles,
	}) :: any -- freeze marks fields read only, which clashes with the declared type
end

function real.create_samples(plan: types.real_plan): buffer
	return buffer.create(plan.size * 8)
end

function real.create_spectrum(plan: types.real_plan): buffer
	return buffer.create((plan.size // 2 + 1) * 16)
end

const function check_lengths(plan: types.real_plan, samples: buffer, spectrum: buffer)
	if buffer.len(samples) ~= plan.size * 8 then
		error(`expected {plan.size * 8} bytes of samples, got {buffer.len(samples)}`, 3)
	end

	if buffer.len(spectrum) ~= (plan.size // 2 + 1) * 16 then
		error(`expected {(plan.size // 2 + 1) * 16} bytes of spectrum, got {buffer.len(spectrum)}`, 3)
	end
end

-- reads samples, writes spectrum, samples are left untouched
function real.forward(plan: types.real_plan, samples: buffer, spectrum: buffer)
	check_lengths(plan, samples, spectrum)

	const twiddles = plan.twiddles
	const last = plan.size * 8 -- byte offset of the nyquist bin

	-- even samples become real parts, odd samples imaginary parts
	buffer.copy(spectrum, 0, samples)
	transform.run(plan.half, spectrum)

	const dc_r, dc_i = readf64(spectrum, 0), readf64(spectrum, 8)

	writef64(spectrum, 0, dc_r + dc_i)
	writef64(spectrum, 8, 0)
	writef64(spectrum, last, dc_r - dc_i)
	writef64(spectrum, last + 8, 0)

	for a = 16, last // 2, 16 do
		const b = last - a

		const ar, ai = readf64(spectrum, a), readf64(spectrum, a + 8)
		const br, bi = readf64(spectrum, b), readf64(spectrum, b + 8)
		const wr, wi = readf64(twiddles, a), readf64(twiddles, a + 8)

		const even_r, even_i = (ar + br) * 0.5, (ai - bi) * 0.5
		const odd_r, odd_i = (ai + bi) * 0.5, (br - ar) * 0.5
		const tr, ti = odd_r * wr - odd_i * wi, odd_r * wi + odd_i * wr

		writef64(spectrum, a, even_r + tr)
		writef64(spectrum, a + 8, even_i + ti)
		writef64(spectrum, b, even_r - tr)
		writef64(spectrum, b + 8, ti - even_i)
	end
end

-- reads spectrum, writes samples, spectrum is left untouched
function real.inverse(plan: types.real_plan, spectrum: buffer, samples: buffer)
	check_lengths(plan, samples, spectrum)

	const twiddles = plan.twiddles
	const last = plan.size * 8

	const dc, nyquist = readf64(spectrum, 0), readf64(spectrum, last)

	writef64(samples, 0, (dc + nyquist) * 0.5)
	writef64(samples, 8, (dc - nyquist) * 0.5)

	for a = 16, last // 2, 16 do
		const b = last - a

		const ar, ai = readf64(spectrum, a), readf64(spectrum, a + 8)
		const br, bi = readf64(spectrum, b), readf64(spectrum, b + 8)
		const wr, wi = readf64(twiddles, a), readf64(twiddles, a + 8)

		const even_r, even_i = (ar + br) * 0.5, (ai - bi) * 0.5
		const dif_r, dif_i = (ar - br) * 0.5, (ai + bi) * 0.5
		const odd_r, odd_i = dif_r * wr + dif_i * wi, dif_i * wr - dif_r * wi

		writef64(samples, a, even_r - odd_i)
		writef64(samples, a + 8, even_i + odd_r)
		writef64(samples, b, even_r + odd_i)
		writef64(samples, b + 8, odd_r - even_i)
	end

	transform.run_inverse(plan.half, samples)
end

return table.freeze(real)
