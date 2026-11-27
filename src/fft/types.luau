--!strict

export type plan = {
	size: number,
	bits: number,
	swaps: buffer, -- u32 pairs of byte offsets for bit reversal
	twiddles: buffer, -- three complex f64 factors per butterfly
}

export type real_plan = {
	size: number,
	half: plan,
	twiddles: buffer, -- one complex f64 factor per bin pair
}

return nil
