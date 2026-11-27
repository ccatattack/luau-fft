--!strict
--!native
--!optimize 2

const types = require("./types")
const kernel = require("./kernel")

const band = bit32.band

const transform = {}

-- transforms the first plan.size elements of data in place, no length check
function transform.run(plan: types.plan, data: buffer)
	const bytes = plan.size * 16
	const twiddles = plan.twiddles
	local span = 64

	kernel.permute(data, plan.swaps)

	if band(plan.bits, 1) == 1 then
		kernel.radix_2_first(data, bytes)
		span = 32
	else
		kernel.radix_4_first(data, bytes)
	end

	local cursor = 0

	while span < bytes do
		cursor = kernel.radix_4(data, twiddles, cursor, span, bytes)
		span *= 4
	end
end

-- inverse as conjugate, forward, conjugate, scaled by 1 / size
function transform.run_inverse(plan: types.plan, data: buffer)
	const bytes = plan.size * 16
	const scale = 1 / plan.size

	kernel.scale(data, bytes, 1, -1)
	transform.run(plan, data)
	kernel.scale(data, bytes, scale, -scale)
end

const function check_length(plan: types.plan, data: buffer)
	if buffer.len(data) ~= plan.size * 16 then
		error(`expected {plan.size * 16} bytes of complex data, got {buffer.len(data)}`, 3)
	end
end

function transform.forward(plan: types.plan, data: buffer)
	check_length(plan, data)
	transform.run(plan, data)
end

function transform.inverse(plan: types.plan, data: buffer)
	check_length(plan, data)
	transform.run_inverse(plan, data)
end

return table.freeze(transform)
