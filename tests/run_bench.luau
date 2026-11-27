--!strict

-- command line entry: luau --codegen tests/run_bench.luau

const fft = require("../src/fft")
const run_bench = require("./bench")

print(run_bench(fft))
