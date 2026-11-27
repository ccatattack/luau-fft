--!strict
--!native
--!optimize 2

const readf64, writef64 = buffer.readf64, buffer.writef64
const lshift = bit32.lshift

const complex = {}

function complex.create(length: number): buffer
	return buffer.create(length * 16)
end

function complex.length(data: buffer): number
	return buffer.len(data) // 16
end

function complex.set(data: buffer, index: number, re: number, im: number)
	const offset = lshift(index, 4)

	writef64(data, offset, re)
	writef64(data, offset + 8, im)
end

function complex.get(data: buffer, index: number): (number, number)
	const offset = lshift(index, 4)

	return readf64(data, offset), readf64(data, offset + 8)
end

-- builds complex data from real values, imaginary parts are zero
function complex.from_reals(values: {number}): buffer
	const data = complex.create(#values)

	for index, value in values do
		writef64(data, (index - 1) * 16, value)
	end

	return data
end

return table.freeze(complex)
