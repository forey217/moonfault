> **0.4.0** 事件路径、共因失效与报告的交付范围和复现命令见[交换说明](exchange.md)。下文保留早期静态接口或历史计划，不能当作当前全量支持声明。

# JSON and CLI

The MoonBit `run_json` API and compiled JS export accept the same JSON input. Choose exactly one:

- `model`: `{events:[{id,probability}], houses?:[{id,value}], gates:[...], top}`. Gates are `{id,kind,inputs}` (legacy) or `{id,formula}`. A formula is an ID string, a Boolean, or `{kind,args:[...]}`. Operators: and/or/not/xor/iff/imply/nand/nor/vote/atleast/cardinality. Use `threshold` for vote/atleast, `min` and `max` for cardinality.
- `xml`: an Open-PSA MEF document string. Optional `top` selects a qualified gate ID or unique short name. `probabilities` binds explicit probabilities to MEF basic-event IDs. Use the full dotted ID for scoped events.

For the development snapshot, `mission_hours` supplies a finite, nonnegative duration when an XML expression uses `system-mission-time`. A split model supplies `entry` as the relative path of `xml` and `files` as an object keyed by relative paths for the other XML documents. MoonBit callers can use `import_mef_files(entry, sources, mission_hours=100.0)`, where `sources` includes the entry XML as well. The core reads only the supplied strings. It rejects missing files, cycles, absolute paths and paths that escape the source root. Limits are 64 supplied sources, 1,000,000 UTF-16 units across those sources and 20,000 parsed elements combined.

Optional `order`, `overrides`, `forced` are defined in [contract.md](contract.md). `max_prime_implicants` bounds qualitative enumeration (default 5000; old alias `max_cut_sets`). JSON input is limited to 3,000,000 UTF-16 units, XML to 1,000,000.

| Command | Result |
| --- | --- |
| `analyze` (default) | Probability, signed primes, union bound, importance rows, and cut sets for monotone models |
| `probability` | Numeric result without enumerating primes |
| `importance` | Factor rows without enumerating primes |
| `prime_implicants` | Array of conjunctions of `{event,failed}` literals. With XML, this command needs only the model's logic and declarations. |
| `mef_inspect` | XML candidate top gates and missing probability IDs |
| `mef_export` | Normalized XML. For JSON models optional `tree_name` defaults to MoonFault. |

Success is `{ok:true,result:...}`; error is `{ok:false,code,error}`. Ratio values are `{status,value}`. CLI success with `mef-export` emits XML directly. UTF-8 stdin uses `-`. Output paths are created exclusively; exits 0 (computed), 2 (invalid model), 1 (host IO), or 64 (usage).

```sh
node scripts/cli.mjs request.json
node scripts/cli.mjs mef-inspect examples/mef/scoped-switch.xml
node scripts/cli.mjs mef-analyze examples/mef/scoped-switch.xml --top Network.top
node scripts/cli.mjs mef-export examples/mef/scoped-switch.xml --out normalized.xml
node scripts/cli.mjs mef-analyze examples/mef/multi-file/main.xml --mission-hours 100 --include equipment/pump.xml --include common.xml
node scripts/cli.mjs mef-inspect examples/mef/implicit/model.xml
node scripts/cli.mjs mef-analyze examples/mef/implicit/model.xml --probabilities examples/mef/implicit/probabilities.json
node scripts/cli.mjs mef-primes examples/mef/multi-file/main.xml --top Station.trip --include equipment/pump.xml --include common.xml
```

The repeatable `--include` options name files to read relative to the entry file's directory. Within XML, each `include` path is relative to its referring file. Stdin XML supports `--mission-hours`. Use the JSON form above to supply multiple documents through stdin.

`mef-inspect` reports all missing probability IDs in sorted order. For `mef-analyze`, pass a JSON object mapping basic-event IDs to numbers between 0 and 1 with `--probabilities`. Use the IDs exactly as reported, including any scope prefixes. The file path is relative to the shell's working directory. This supplies missing values or overrides declared probabilities for the current run. The source XML stays reusable with other probability tables.

`mef-primes` computes signed prime implicants without supplying a probability table or mission duration. It validates model scope, topology, expression syntax and references. Numerical domain checks occur when the probability expressions are evaluated by `mef-analyze`. MoonBit callers with an imported document can use `MefDocument::prime_implicants(top, order, budget)` without binding probabilities.
