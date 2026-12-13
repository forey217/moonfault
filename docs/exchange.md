# 从共享故障到请求结果

两台副本依赖同一电源。每台的输入分布参数为 0.1，β 为 0.2。展开后有一个概率为 0.02 的共同冲击和两个概率各为 0.08 的独立冲击。请求不可用的概率是 0.02 + 0.98 × 0.08² = 0.026272。将两台直接当成独立事件会得出 0.01。

```sh
moon update
npm run verify
node scripts/cli.mjs mef-sequences examples/exchange/replicas.xml
node scripts/cli.mjs mef-products examples/exchange/replicas.xml
node scripts/cli.mjs mef-measure examples/exchange/replicas.xml
node scripts/cli.mjs mef-export examples/exchange/replicas.xml | node scripts/cli.mjs mef-sequences -
node scripts/cli.mjs mef-products examples/exchange/replicas.xml | node scripts/cli.mjs report-read -
```

| 0.4.0 接口 | 可以验证的行为 | 边界 |
|---|---|---|
| [共因组](https://open-psa.github.io/mef/mef/meta_logical_layer.html) | 根级 beta-factor、MGL、alpha-factor、phi-factor，按子集展开为共享变量。成员不能同时给独立分布 | 每组 2–6 个成员，展开后总计 ≤64 个基础变量，须给齐因子与可求值分布。重要度和素蕴含项针对展开变量，后缀为成员位掩码 |
| [事件树](https://open-psa.github.io/mef/mef/event_tree_layer.html) | 初因及其 gate、basic-event 或概率参数，按功能事件次序遍历 fork、path、branch、sequence。支持 block、rule、if 及初因和状态谓词 | 最多 1024 条路径。只执行触达的指令，未触达分支不做全量验证。尚无树间链接、动态赋值、任务分期或后果组 |
| 路径计算 | collect-formula 在同一 BDD 上取交集，重复条件不重复乘。collect-expression 用作独立数值权重。给定初因项时将其一同计入 | 未收集数据时返回 null。状态名本身不指定概率，不保证人为输入的路径互斥或完备，不自动按同名终点相加 |
| [报告](https://open-psa.github.io/mef/mef/report_layer.html) | 第 9 章的 sum-of-products 含否定文字，measure 给出顶事件指示变量均值，curve 给出按小时重算的概率。report-read 校验并规范化单个片段 | 只读写片段，无厂商外壳。统计量读入支持区间和连续编号的分位箱，不生成模拟分布。没有执行完整 RNC 校验 |

MoonBit 调用 `import_mef(xml).sequences(Map([]))`、`tree.product_report(5000)`、`tree.measure_report()` 和 `mission_curve(xml, top, [0.0, 24.0])`。JSON 的曲线请求包含 command 为 curve、xml、top 和数值数组 hours，使用单文件并要求概率已给定。模型导出保留原始组和路径，报告独立导出。模型导出再导入不保证 XML 字节相同。

[端到端测试](../tests/exchange.test.mjs)覆盖上述示例、三成员不同模型、初因条件与故障重叠、非法状态及报告。Phi 的每子集因子直接乘以分布，参照 [SCRAM 的 PhiFactorModel](https://github.com/rakhimov/scram/blob/master/src/ccf_group.cc)。新模块采用手算与往返断言，原有 SCRAM 脚本只验证其列出的静态案例。
