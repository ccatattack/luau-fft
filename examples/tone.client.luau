--!strict
const replicated_storage = game:GetService("ReplicatedStorage")
const fft = require(replicated_storage.fft)

const sample_rate = 48000
const size = 1024

const plan = fft.real.create_plan(size)
const samples = fft.real.create_samples(plan)
const bins = fft.real.create_spectrum(plan)
const magnitudes = buffer.create((size // 2 + 1) * 8)

for index = 0, size - 1 do
	buffer.writef64(samples, index * 8, math.sin(2 * math.pi * 937.5 * index / sample_rate))
end

fft.real.forward(plan, samples, bins)
fft.spectrum.magnitudes(bins, magnitudes)

print(fft.spectrum.bin_frequency(20, size, sample_rate)) --> 937.5
print(buffer.readf64(magnitudes, 20 * 8)) --> about 512
