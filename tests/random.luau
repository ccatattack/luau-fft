--!strict

-- xorshift32, so luau, roblox and python all see identical test signals

const bxor, lshift, rshift = bit32.bxor, bit32.lshift, bit32.rshift

-- returns a generator of values in [-0.5, 0.5)
return function(seed: number): () -> number
	local state = seed

	return function(): number
		state = bxor(state, lshift(state, 13))
		state = bxor(state, rshift(state, 17))
		state = bxor(state, lshift(state, 5))

		return state / 4294967296 - 0.5
	end
end
