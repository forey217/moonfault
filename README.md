# MoonFault

MoonBit 原生静态故障树分析与 Open-PSA MEF 交换库。多个分支引用同一个事件时使用同一个随机变量，避免把共享电源等共同原因误算成独立故障。

最新发布版为 `forey217/moonfault@0.3.0`。开发分支已支持任务时长、时间和失效率单位换算、根级多文件导入、隐式基础事件、无概率数据的定性分析和两种简化的周期检测。项目的最终交付目标涵盖完整 MEF 2.0 结构、语义及结果交换。当前实现范围见[静态 MEF 支持表](docs/mef-profile.md)，待交付事项见[实现与验收计划](docs/mef-roadmap.md)。

- 定量分析：ROBDD 顶事件概率、状态干预、Birnbaum、Fussell–Vesely（风险下降定义）、RAW、RRW 和单列的 SCRAM DIF。零分母与浮点溢出有明确状态。
- 定性分析：支持 AND、OR、NOT、XOR、IFF、蕴含、NAND/NOR、投票和基数门。完整素蕴含项保留事件正常与故障两种文字，并包含不直接出现在 BDD 路径上的共识项。单调模型继续提供普通最小割集。
- 表达式包括 27 种数学运算、布尔比较和惰性条件分支。单时间点概率函数包含 exponential、GLM、Weibull 以及四参数和五参数周期检测。[表达式说明](docs/expressions.md)
- 模型交换：读写 Open-PSA MEF 2.0 的静态布尔档，处理房屋事件、组件作用域、全路径引用与静态概率表达式。

安装 MoonBit 和 Node.js 24 后，在仓库运行：

```sh
moon update
npm run verify
node scripts/cli.mjs mef-analyze examples/mef/shared-power.xml
node scripts/cli.mjs mef-analyze examples/mef/multi-file/main.xml --mission-hours 100 --include equipment/pump.xml --include common.xml
node scripts/cli.mjs mef-export examples/mef/multi-file/main.xml --mission-hours 100 --include equipment/pump.xml --include common.xml --out station.xml
node scripts/cli.mjs mef-analyze station.xml --mission-hours 100
node scripts/cli.mjs mef-inspect examples/mef/implicit/model.xml
node scripts/cli.mjs mef-analyze examples/mef/implicit/model.xml --probabilities examples/mef/implicit/probabilities.json
node scripts/cli.mjs mef-primes examples/mef/implicit/model.xml
node scripts/cli.mjs mef-analyze examples/mef/periodic-repair.xml
```

`npm run verify` 将验证结果和示例导出的 XML 写入 `_build/reports/`。Windows 可用 `powershell -File scripts/verify.ps1` 测试 JS、Wasm GC 和 Wasm。GitHub CI 另跑 Linux native 和独立 SCRAM 对照。

## 可复核场景

1. [共享电源](examples/mef/shared-power.xml)：顶事件概率 0.02245，最小割集为 {power} 和 {server_a, server_b}；电源 RRW 为 8.98。可比较更换电源与更换单台服务器的模型影响。
2. [条件切换](examples/mef/consensus.xml)：概率 0.34。除正负模式分支外，找到 {left, right} 共识项；模式事件的 Birnbaum 为 −0.3，RAW 小于 1。展示普通割集无法表达的负文字。
3. [任务时长与工作条件](examples/mef/lifetime.xml)：显式时长 100、工作条件 2，结合指数失效、可修复组件及 Weibull 磨损，顶事件概率约 0.046716445696；XML 往返保持公式与结果。
4. [组件模型交换](examples/mef/scoped-switch.xml)：两个组件分别声明同名私有事件，靠作用域区分。计算概率 0.0882；导出再读保持结果和元数据。
5. 多文件泵站模型使用跨文件声明和按年失效率。任务长度为 100 小时时，顶事件概率约 0.02975116。导出的单文件保留时长表达式，可以按其他时长重新计算。[泵站入口模型](examples/mef/multi-file/main.xml)
6. 阀门在第 12、36、60 小时接受瞬时检测。第 66 小时的不可用概率在瞬时修复时约为 0.02955447，按每小时 0.2 的速率修复时约为 0.06121696。[瞬时修复模型](examples/mef/periodic-test.xml) · [有限速率修复模型](examples/mef/periodic-repair.xml)
7. 紧急停机模型从独立 JSON 文件读取两项基础事件概率。两项均失效的概率为 0.0006。[紧急停机模型](examples/mef/implicit/model.xml) · [概率表](examples/mef/implicit/probabilities.json)

## 安装与范围

`moon add forey217/moonfault@0.3.0`，在 `moon.pkg` 导入 `forey217/moonfault`。见[独立消费者](examples/consumer/consumer.mbt)、[分析契约](docs/contract.md)、[MEF 范围](docs/mef-profile.md)、[JSON 与 CLI](docs/json-api.md)、[验证说明](docs/verification.md)。

当前分析以单个时间点、独立基础事件和静态 Boolean DAG 为范围。事件树、任务阶段、完整的表达式量纲检查、随机采样、十一参数周期检测、共因失效组和替换规则仍在计划中。概率使用 binary64，“精确”指未用罕见事件截断或抽样。

分析代码采用 [MIT 许可证](LICENSE)。XML 解析复用 Apache-2.0 的 [Milky2018/xml](https://mooncakes.io/docs/Milky2018/xml@0.5.0)。

2026-11-16 的整合申报书记录了报名时的功能基线和最终交付范围。[原申报书](docs/submission.md)
