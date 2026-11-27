--!strict
--!native
--!optimize 2

const types = require("./types")
const bits = require("./bits")

const writeu32, writef64 = buffer.writeu32, buffer.writef64
const band, lshift = bit32.band, bit32.lshift
const cos, sin, tau = math.cos, math.sin, math.pi * 2

const max_size = bit32.lshift(1, 22)

-- only pairs that actually move are stored, so permuting has no branches
const function build_swaps(size: number, width: number): buffer
	const palindromes = lshift(1, (width + 1) // 2)
	const swaps = buffer.create((size - palindromes) // 2 * 8)
	local cursor = 0

	for index = 0, size - 1 do
		const target = bits.reverse(index, width)

		if target > index then
			writeu32(swaps, cursor, lshift(index, 4))
			writeu32(swaps, cursor + 4, lshift(target, 4))
			cursor += 8
		end
	end

	return swaps
end

-- factors are laid out in the exact order the radix 4 passes read them
const function build_twiddles(size: number, width: number): buffer
	-- length already solved by the twiddle free first pass
	const first_span = if band(width, 1) == 1 then 2 else 4

	local count = 0
	local span = first_span

	while span < size do
		count += span
		span *= 4
	end

	const twiddles = buffer.create(count * 48)
	local cursor = 0
	span = first_span

	while span < size do
		const step = -tau / (span * 4)

		for index = 0, span - 1 do
			const angle = step * index

			writef64(twiddles, cursor, cos(angle * 2))
			writef64(twiddles, cursor + 8, sin(angle * 2))
			writef64(twiddles, cursor + 16, cos(angle))
			writef64(twiddles, cursor + 24, sin(angle))
			writef64(twiddles, cursor + 32, cos(angle * 3))
			writef64(twiddles, cursor + 40, sin(angle * 3))
			cursor += 48
		end

		span *= 4
	end

	return twiddles
end

const plan = {}

-- plans are immutable, create once per size and reuse
function plan.create(size: number): types.plan
	if not bits.is_power_of_two(size) or size < 2 or size > max_size then
		error(`fft size must be a power of two in 2..{max_size}, got {size}`, 2)
	end

	const width = bits.log2(size)

	return table.freeze({
		size = size,
		bits = width,
		swaps = build_swaps(size, width),
		twiddles = build_twiddles(size, width),
	}) :: any -- freeze marks fields read only, which clashes with the declared type
end

return table.freeze(plan)
