> **0.4.0** 事件路径、共因失效与报告的交付范围和复现命令见[交换说明](exchange.md)。下文保留早期静态接口或历史计划，不能当作当前全量支持声明。

# Verification

MoonBit `0.10.15+943464bfa`, Moon `0.1.20261012` and Node.js 24. The workspace contains 27 MoonBit tests, including three published-package consumer tests. CI checks JS, Wasm GC, Wasm and Linux native. The 28 Node test groups include 240 seeded coherent DAGs and all 256 three-variable Boolean functions. The signed reference examines 6,912 ternary cubes for sufficiency and deletion minimality and compares 768 risk rows against complete assignment summation. It also checks consensus terms, bit 63, zero denominators, negative importance, resource budgets and MEF validity and round trips.

`npm run verify` regenerates the reports. `python3 scripts/scram_compare.py` invokes the independent SCRAM executable installed in Linux CI. It validates MoonFault's XML output and compares top probability, signed products, Birnbaum, FV (SCRAM CIF), DIF, RAW and RRW. CI uploads the actual SCRAM XML and `scram-interop.json`. Decimal comparisons allow SCRAM's XML output rounding; the exhaustive signed oracle uses 1e-12 tolerance.

Tests demonstrate the declared static analysis and explicit-expression profile. They do not certify all MEF models or real-world input data.

The single-component exponential fixture has Q>0 and Q0=0. MoonFault reports infinite RRW, while SCRAM 0.16.2 leaves a zero sentinel ([reference implementation](https://github.com/rakhimov/scram/blob/0.16.2/src/importance_analysis.cc)). The comparison asserts both behaviors and records a `boundaryDifferences` entry; it does not claim those values are equal. All finite importance values, probabilities and prime families are compared normally. Failure artifacts are retained for diagnosis.

The 0.3.0 implementation adds 98 numerical-operation comparisons, 211 lifetime-function comparisons, conditional/invalid-branch checks and a worked lifetime scenario. Reports distinguish scalar conversion policy from full unit/type conformance. The SCRAM suite now includes the explicit-time exponential model. Remaining MEF layers must acquire their own positive, negative, round-trip and semantic reference cases before the project can claim full implementation; see [the acceptance plan](mef-roadmap.md). Historical four-backend and SCRAM evidence belongs to code commit `6b140a89e0112ff22f6ccc43271193a2318abc8e` ([CI](https://github.com/forey217/moonfault/actions/runs/42634840257)).

The development cases compare the multi-file pump station with the closed form `1 - 0.98 * exp(-0.0001 * hours)`, check the CLI from a different working directory, and reimport the flattened XML at 100 and zero hours. Regression cases cover missing files, cycles, repeated includes, source and element limits, and invalid units. Run `node --test tests/include.test.mjs tests/expressions.test.mjs` after `npm run build`. The SCRAM comparison continues to cover the earlier static intersection.

`periodic-test-oracle.json` records 324 comparisons against a separately enumerated test schedule. The suite also checks XML round trips, invalid parameters and missions with a large time offset. The CLI regression supplies the two missing probabilities in the emergency-stop example and checks the result against their product. Run the full suite and regenerate evidence with `npm run verify`.

`periodic-repair-oracle.json` records 864 comparisons against a separate three-state process. The oracle advances working, failed and repairing states using Poisson-weighted transition steps and transfers undetected failures to repair at each test. The qualitative CLI regression compares the primes of a split XML model with the primes from its full numerical analysis.
