--!strict
--!optimize 2

-- run_bench(fft) returns a table of average forward times

return function(fft: any): string
	const lines = {"size      complex ms     real ms"}

	for _,size in {256,1024,4096,16384,65536} do
		const plan = fft.new_plan(size)
		const real_plan = fft.real.create_plan(size)
		const data = fft.complex.create(size)
		const samples = fft.real.create_samples(real_plan)
		const bins = fft.real.create_spectrum(real_plan)
		const runs = 2 ^ 22 // size

		local start = os.clock()

		for _ = 1, runs do
			fft.forward(plan, data)
		end

		const complex_ms = (os.clock() - start) / runs * 1000
		start = os.clock()

		for _ = 1, runs do
			fft.real.forward(real_plan, samples, bins)
		end

		const real_ms = (os.clock() - start) / runs * 1000
		table.insert(lines, string.format("%-8d %11.4f %11.4f", size, complex_ms, real_ms))
	end

	return table.concat(lines, "\n")
end
