--!strict
--!native
--!optimize 2

const readf64, writef64 = buffer.readf64, buffer.writef64
const sqrt = math.sqrt

const spectrum = {}

-- writes one f64 magnitude per complex bin of data into output
function spectrum.magnitudes(data: buffer, output: buffer)
	const count = buffer.len(data) // 16

	if buffer.len(output) < count * 8 then
		error(`magnitude output needs {count * 8} bytes, got {buffer.len(output)}`, 2)
	end

	for index = 0, count - 1 do
		const re = readf64(data, index * 16)
		const im = readf64(data, index * 16 + 8)

		writef64(output, index * 8, sqrt(re * re + im * im))
	end
end

-- frequency in hz of a zero based bin
function spectrum.bin_frequency(bin: number, size: number, sample_rate: number): number
	return bin * sample_rate / size
end

return table.freeze(spectrum)
