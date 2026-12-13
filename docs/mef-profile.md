> **0.4.0** 事件路径、共因失效与报告的交付范围和复现命令见[交换说明](exchange.md)。下文保留早期静态接口或历史计划，不能当作当前全量支持声明。

# Open-PSA MEF 2.0 static profile

This document describes the repository's static MEF profile. The published **0.3.0** package covers single-file analysis with explicit scalar expressions. The development snapshot adds the mission-time, unit and include behavior below. Full MEF 2.0 remains the target of the [implementation and acceptance plan](mef-roadmap.md).

Sources: [Fault Tree Layer](https://open-psa.github.io/mef/mef/fault_tree_layer.html) and [Stochastic Layer](https://open-psa.github.io/mef/mef/stochastic_layer.html). MoonFault covers static Boolean model exchange, with fixed probabilities evaluated from explicit scalar expressions.

| Construct | Behavior |
| --- | --- |
| `opsa-mef`, `define-fault-tree`, `define-component`, `model-data` | Multiple trees, nested components, public/private roles, global declarations and explicit top selection |
| `define-gate`, `define-basic-event`, `define-house-event` | Forward references; house default false; explicit probability required before numerical analysis |
| Typed and untyped event references | Local scope, full dotted path, unique public short name; typed mismatch rejected |
| Implicit basic events | Undeclared, unqualified basic-event and generic event references share one public ID per name. Inspection lists the missing probabilities. Analysis requires an explicit probability for each missing ID. |
| Boolean formulae | Pass-through, constant, and/or/not/xor/iff/nand/nor/imply/atleast/cardinality |
| Static expressions | float, exact binary64 int, bool, parameters, 27 numerical operations, Boolean/conditional expressions, exponential, GLM, Weibull and four- and five-argument periodic-test. See [expression contract](expressions.md). |
| Qualitative analysis | Computes signed prime implicants for the selected top gate. The JSON and CLI routes validate expression structure and references without evaluating the probabilities. See [JSON and CLI](json-api.md). |
| `system-mission-time`, parameter units | One caller-provided duration and compatible time/rate reference conversions in the development snapshot. See [expression contract](expressions.md). |
| Root-level `include` | Caller-supplied XML documents, with declarations resolved together and normalized export flattened to one document. See [JSON and CLI](json-api.md). |
| Labels and attributes | Retained when re-emitting the normalized document |

Identifiers are case-sensitive Unicode NCName-style names with dots reserved for scope. Duplicate declarations and public names are rejected. Unreferenced defined gates are listed as candidate tops; choose one explicitly if there are several. The normalized export retains scope, metadata and semantic operands; it does not retain comments, XML declaration/DOCTYPE bytes or formatting. The typed `export_mef` writes a flat model with the selected top and reachable gates and will wrap a basic/house top in a pass-through gate.

A bare opsa-mef DOCTYPE is accepted. DTD subsets, external identifiers and custom entities are prohibited. XML has no file/network resolver. Parsing uses [Milky2018/xml@0.5.0](https://mooncakes.io/docs/Milky2018/xml@0.5.0), Apache-2.0; the MEF mapping and validation are MoonFault code.

Each include loads a complete `opsa-mef` document. Relative paths resolve from the referring document and repeated references to a normalized path are loaded once. Declarations and model-data blocks share a namespace. Flattened XML retains the entry root name and metadata, plus declaration and block metadata. Root names and metadata of included documents describe their original files and are omitted when producing the single root.

Unresolved qualified references and unresolved typed gate and house-event references are errors. Nested include elements, event trees, dynamic gates, mission phases, automatic dimensional analysis, eleven-argument periodic tests, random deviates, CCF groups, substitutions and external programs remain outside this profile. The interoperability report identifies the cases checked against SCRAM.
