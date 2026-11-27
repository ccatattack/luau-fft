--!strict

-- command line entry: luau tests/run.luau

const fft = require("../src/fft")
const run_suite = require("./suite")

const passed, report = run_suite(fft, {max_log2 = 22})
print(report)

if not passed then
	error("tests failed")
end
