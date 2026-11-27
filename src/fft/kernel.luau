--!strict
--!native
--!optimize 2

-- unchecked hot loops, `bytes` is the length of the region being transformed

const readu32 = buffer.readu32
const readf64, writef64 = buffer.readf64, buffer.writef64

const kernel = {}

function kernel.permute(data: buffer, swaps: buffer)
	for cursor = 0, buffer.len(swaps) - 8, 8 do
		const a = readu32(swaps, cursor)
		const b = readu32(swaps, cursor + 4)

		const ar, ai = readf64(data, a), readf64(data, a + 8)
		const br, bi = readf64(data, b), readf64(data, b + 8)

		writef64(data, a, br)
		writef64(data, a + 8, bi)
		writef64(data, b, ar)
		writef64(data, b + 8, ai)
	end
end

-- first pass when log2(size) is odd
function kernel.radix_2_first(data: buffer, bytes: number)
	for a = 0, bytes - 32, 32 do
		const ar, ai = readf64(data, a), readf64(data, a + 8)
		const br, bi = readf64(data, a + 16), readf64(data, a + 24)

		writef64(data, a, ar + br)
		writef64(data, a + 8, ai + bi)
		writef64(data, a + 16, ar - br)
		writef64(data, a + 24, ai - bi)
	end
end

-- first pass when log2(size) is even
function kernel.radix_4_first(data: buffer, bytes: number)
	for a = 0, bytes - 64, 64 do
		const ar, ai = readf64(data, a), readf64(data, a + 8)
		const br, bi = readf64(data, a + 16), readf64(data, a + 24)
		const cr, ci = readf64(data, a + 32), readf64(data, a + 40)
		const dr, di = readf64(data, a + 48), readf64(data, a + 56)

		const sum_ab_r, sum_ab_i = ar + br, ai + bi
		const dif_ab_r, dif_ab_i = ar - br, ai - bi
		const sum_cd_r, sum_cd_i = cr + dr, ci + di
		const dif_cd_r, dif_cd_i = cr - dr, ci - di

		writef64(data, a, sum_ab_r + sum_cd_r)
		writef64(data, a + 8, sum_ab_i + sum_cd_i)
		writef64(data, a + 16, dif_ab_r + dif_cd_i)
		writef64(data, a + 24, dif_ab_i - dif_cd_r)
		writef64(data, a + 32, sum_ab_r - sum_cd_r)
		writef64(data, a + 40, sum_ab_i - sum_cd_i)
		writef64(data, a + 48, dif_ab_r - dif_cd_i)
		writef64(data, a + 56, dif_ab_i + dif_cd_r)
	end
end

-- merges four transforms of `span` bytes, returns the next twiddle cursor
function kernel.radix_4(data: buffer, twiddles: buffer, cursor: number, span: number, bytes: number): number
	const block = span * 4

	for start = 0, bytes - block, block do
		local twiddle = cursor

		for a = start, start + span - 16, 16 do
			const b = a + span
			const c = b + span
			const d = c + span

			const w1r, w1i = readf64(twiddles, twiddle), readf64(twiddles, twiddle + 8)
			const w2r, w2i = readf64(twiddles, twiddle + 16), readf64(twiddles, twiddle + 24)
			const w3r, w3i = readf64(twiddles, twiddle + 32), readf64(twiddles, twiddle + 40)
			twiddle += 48

			const ar, ai = readf64(data, a), readf64(data, a + 8)
			local br, bi = readf64(data, b), readf64(data, b + 8)
			local cr, ci = readf64(data, c), readf64(data, c + 8)
			local dr, di = readf64(data, d), readf64(data, d + 8)

			br, bi = br * w1r - bi * w1i, br * w1i + bi * w1r
			cr, ci = cr * w2r - ci * w2i, cr * w2i + ci * w2r
			dr, di = dr * w3r - di * w3i, dr * w3i + di * w3r

			const sum_ab_r, sum_ab_i = ar + br, ai + bi
			const dif_ab_r, dif_ab_i = ar - br, ai - bi
			const sum_cd_r, sum_cd_i = cr + dr, ci + di
			const dif_cd_r, dif_cd_i = cr - dr, ci - di

			writef64(data, a, sum_ab_r + sum_cd_r)
			writef64(data, a + 8, sum_ab_i + sum_cd_i)
			writef64(data, b, dif_ab_r + dif_cd_i)
			writef64(data, b + 8, dif_ab_i - dif_cd_r)
			writef64(data, c, sum_ab_r - sum_cd_r)
			writef64(data, c + 8, sum_ab_i - sum_cd_i)
			writef64(data, d, dif_ab_r - dif_cd_i)
			writef64(data, d + 8, dif_ab_i + dif_cd_r)
		end
	end

	return cursor + span // 16 * 48
end

-- multiplies real parts by `re_scale` and imaginary parts by `im_scale`
function kernel.scale(data: buffer, bytes: number, re_scale: number, im_scale: number)
	for offset = 0, bytes - 16, 16 do
		writef64(data, offset, readf64(data, offset) * re_scale)
		writef64(data, offset + 8, readf64(data, offset + 8) * im_scale)
	end
end

return table.freeze(kernel)
