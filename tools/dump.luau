--!strict

-- prints transforms of seeded noise for tools/numpy_check.py to verify

const fft = require("../src/fft")
const new_random = require("../tests/random")

const function emit(kind: string, size: number, data: buffer)
	const values = table.create(buffer.len(data) // 8, "")

	for offset = 0, buffer.len(data) - 8, 8 do
		table.insert(values, string.format("%.17g", buffer.readf64(data, offset)))
	end

	print(`{kind} {size} {table.concat(values, " ")}`)
end

for log2 = 1, 16 do
	const size = 2 ^ log2
	const random = new_random(1000 + log2)
	const plan = fft.new_plan(size)
	const data = fft.complex.create(size)

	for offset = 0, size * 16 - 8, 8 do
		buffer.writef64(data, offset, random())
	end

	fft.forward(plan, data)
	emit("forward", size, data)

	fft.inverse(plan, data)
	emit("round_trip", size, data)

	if size >= 4 then
		const real_plan = fft.real.create_plan(size)
		const samples = fft.real.create_samples(real_plan)
		const bins = fft.real.create_spectrum(real_plan)
		const real_random = new_random(2000 + log2)

		for index = 0, size - 1 do
			buffer.writef64(samples, index * 8, real_random())
		end

		fft.real.forward(real_plan, samples, bins)
		emit("real", size, bins)
	end
end
