--!strict

--[[
	fast fourier transform

	complex data: interleaved f64 pairs (re, im), 16 bytes per element
	real data: packed f64 values, 8 bytes per element
	all indices and frequency bins are zero based

	const plan = fft.new_plan(1024)
	const data = fft.complex.create(1024)
	fft.complex.set(data, 0, 1, 0)
	fft.forward(plan, data)
	fft.inverse(plan, data)
]]

const types = require("@self/types")
const complex = require("@self/complex")
const plan = require("@self/plan")
const transform = require("@self/transform")
const real = require("@self/real")
const spectrum = require("@self/spectrum")

export type plan = types.plan
export type real_plan = types.real_plan

return table.freeze({
	new_plan = plan.create,
	forward = transform.forward,
	inverse = transform.inverse,

	complex = complex,
	real = real,
	spectrum = spectrum,
})
