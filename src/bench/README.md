# Compile-time execution

Build from the repository root with `zig build -Doptimize=Debug`. Eligible calls use the IR interpreter by default. Use `--comptime-ast` for the original evaluator. To compare execution modes, run

```sh
zig-out/bin/ccshl --emit-c --profile src/bench/count.in >/dev/null
python3 src/bench/comptime.py --runs 5
```

The benchmark checks that eligible calls ran through the IR interpreter. It uses `wait4` to measure peak process
RSS, which may include the launcher's memory. Frame bytes count the storage
reserved for all prepared programs, excluding code and compiler data.

## Reading the results

The nibble test uses typed functions, byte arrays and explicit loops. It checks
the encoded bytes and round trip at four sizes. The AST baseline stops at 256
bytes to limit evaluator allocations. The other test counts to one million.
Compile time includes parsing, evaluation and C generation. Preparation includes
the isolated lowering pass and instruction generation. Execution includes
frame setup and result copying. The evaluator step count excludes the scratch
lowerer and the instructions executed inside a prepared program.

## Scope

The first eligible call lowers the body in a temporary compiler state. A program
is reused within that compilation while its argument types, result type and
captured bindings still match. Direct calls are inlined into one byte frame.
The interpreter accepts by-value machine integers, booleans and fixed byte
arrays. It limits inlining to 32 levels, 65,536 IR nodes and a 16 MiB frame.

If a checked operation fails, the evaluator retries the
original call for source diagnostics. Macros, inferred results, recursion,
external writes and unsupported signatures stay on the evaluator. In particular,
`range |> each` still incurs macro and trait evaluation.
