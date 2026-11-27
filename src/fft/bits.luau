--!strict
--!native
--!optimize 2

const band, bor = bit32.band, bit32.bor
const lshift, rshift = bit32.lshift, bit32.rshift
const lrotate, countlz = bit32.lrotate, bit32.countlz

const bits = {}

function bits.is_power_of_two(value: number): boolean
	return value >= 1 and value % 1 == 0 and band(value, value - 1) == 0
end

-- value must be a power of two
function bits.log2(value: number): number
	return 31 - countlz(value)
end

-- reverses the lowest `width` bits of value, width in 1..32
function bits.reverse(value: number, width: number): number
	value = bor(band(rshift(value, 1), 0x55555555), lshift(band(value, 0x55555555), 1))
	value = bor(band(rshift(value, 2), 0x33333333), lshift(band(value, 0x33333333), 2))
	value = bor(band(rshift(value, 4), 0x0f0f0f0f), lshift(band(value, 0x0f0f0f0f), 4))
	value = bor(band(rshift(value, 8), 0x00ff00ff), lshift(band(value, 0x00ff00ff), 8))

	return rshift(lrotate(value, 16), 32 - width)
end

return table.freeze(bits)
