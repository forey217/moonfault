# Changelog

## Unreleased

- Evaluate the same MEF model at different mission durations through the MoonBit API, JSON and CLI.
- Convert explicit time and rate units at parameter references and retain symbolic expressions in XML output.
- Compose static MEF models from supplied XML files, diagnose include errors and export a standalone XML document.
- Verify the multi-file pump station through the public MoonBit API, the CLI and a closed-form probability comparison.
- Resolve implicit basic events, list missing probabilities and accept an external JSON probability table in the CLI.
- Evaluate four-argument periodic-test expressions for instantaneous detection and repair. Verify test timing and XML round trips independently.
- Evaluate five-argument periodic-test expressions for exponential repair after instantaneous detection.
- Enumerate signed MEF prime implicants without probability bindings. `mef-primes` also accepts time-dependent and multi-file models without evaluating their probability expressions.

## 0.3.0 — 2026-11-14

- Implement 27 MEF numerical operations, Boolean comparisons and lazy conditional expressions; validate syntax, references and cycles in all branches.
- Evaluate exponential, GLM and shifted Weibull probabilities with explicit arguments and stable small-probability/extreme-input formulas.
- Check arithmetic intermediates and parameter value categories; accept exact integer literals beyond Int32.
- Add independent scalar/time-distribution oracles, public consumer and round-trip examples, and extend SCRAM comparison to exponential probability.
- Retain the full MEF delivery target while documenting remaining mission context, units, random deviates, CCF and event-tree work.

## 0.2.0 — 2026-11-09

- Add complete signed prime families and consensus terms for nonmonotone models.
- Add FV, RAW, RRW and SCRAM DIF with explicit ratio states.
- Add scoped Open-PSA MEF static import/export and XML CLI commands.
- Compare 256 Boolean functions against a truth-table oracle and add an independent SCRAM CI gate.

## 0.1.0 — 2026-11-01

Initial independent MoonFault release. Public MoonBit API, bounded JSON bridge, offline Node CLI, three worked scenarios, independent reference-model tests, workspace consumer and four-backend GitHub CI.
