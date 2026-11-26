import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { run_json } from '../_build/host/engine.mjs';

const sample = new URL('../examples/mef/multi-file/', import.meta.url);
const call = request => JSON.parse(run_json(JSON.stringify(request)));
const xml = await readFile(new URL('main.xml', sample), 'utf8');
const files = Object.fromEntries(await Promise.all(
  ['equipment/pump.xml', 'common.xml'].map(async name => [
    name, await readFile(new URL(name, sample), 'utf8'),
  ]),
));
const input = {xml, entry: 'main.xml', files, mission_hours: 100};

test('MEF files resolve nested relative includes once and flatten with the same semantics', () => {
  const info = call({...input, command: 'mef_inspect'});
  assert.deepEqual(info, {ok: true, result: {top_events: ['Station.trip'], missing_probabilities: []}});
  const analyzed = call({...input, command: 'analyze'});
  assert.equal(analyzed.ok, true, JSON.stringify(analyzed));
  assert(Math.abs(analyzed.result.probability - (1 - .98 * Math.exp(-.01))) < 1e-14);
  const flattened = call({...input, command: 'mef_export'});
  assert.equal(flattened.ok, true, JSON.stringify(flattened));
  assert.doesNotMatch(flattened.result, /<include/);
  assert.match(flattened.result, /Pump station mission/);
  assert.match(flattened.result, /Pump failure during the mission/);
  assert.deepEqual(call({xml: flattened.result, mission_hours: 100}), analyzed);
  const atZero = call({xml: flattened.result, mission_hours: 0, command: 'probability'});
  assert.deepEqual(atZero, {ok: true, result: .02});
});

test('invalid file composition returns an actionable diagnostic', () => {
  const imported = (alternateXml, alternateFiles) => call({...input, xml: alternateXml, files: alternateFiles});
  assert.match(imported(xml, {'equipment/pump.xml': files['equipment/pump.xml']}).error, /missing MEF source: common.xml/);
  assert.match(imported(xml, {...files, 'common.xml': '<opsa-mef><include file="./main.xml"/></opsa-mef>'}).error,
    /main.xml -> equipment\/pump.xml -> common.xml -> main.xml/);
  assert.match(imported(xml, {...files, './common.xml': files['common.xml']}).error, /duplicate MEF source/);
  for (const path of ['../outside.xml', 'https://example.com/o.xml', '/outside.xml']) {
    assert.match(imported(xml.replace('equipment/pump.xml', path), files).error, /escapes the source root|invalid relative MEF path/);
  }
  assert.match(imported(xml, {...files, 'common.xml': '<opsa-mef><unknown/></opsa-mef>'}).error,
    /common.xml:\d+ <unknown>/);
  assert.match(imported(xml, {...files, 'common.xml': '<broken/>'}).error, /common.xml:\d+.*expected opsa-mef/);
  const tooMany = Object.fromEntries(Array.from({length: 64}, (_, index) => [`file-${index}.xml`, '<opsa-mef/>']));
  assert.equal(imported(xml, tooMany).code, 'limit');
  const wide = '<opsa-mef>' + '<placeholder/>'.repeat(10000) + '</opsa-mef>';
  const combined = imported('<opsa-mef><include file="a.xml"/><include file="b.xml"/></opsa-mef>',
    {'a.xml': wide, 'b.xml': wide});
  assert.equal(combined.code, 'limit');
  assert.match(combined.error, /20000 elements/);
});

test('CLI accepts explicit include files relative to the model, including from another directory', () => {
  const cli = fileURLToPath(new URL('../scripts/cli.mjs', import.meta.url));
  const entry = fileURLToPath(new URL('main.xml', sample));
  const execution = spawnSync(process.execPath, [cli, 'mef-analyze', entry, '--mission-hours', '100',
    '--include', 'equipment/pump.xml', '--include', 'common.xml'], {
    cwd: fileURLToPath(new URL('..', sample)), encoding: 'utf8', timeout: 30000,
  });
  assert.ifError(execution.error);
  assert.equal(execution.status, 0, execution.stderr || execution.stdout);
  assert.deepEqual(JSON.parse(execution.stdout), call(input));
});

test('qualitative CLI evaluates a multi-file mission model without requesting time or probabilities', () => {
  const cli = fileURLToPath(new URL('../scripts/cli.mjs', import.meta.url));
  const entry = fileURLToPath(new URL('main.xml', sample));
  const execution = spawnSync(process.execPath, [cli, 'mef-primes', entry,
    '--top', 'Station.trip', '--include', 'equipment/pump.xml', '--include', 'common.xml'], {
    encoding: 'utf8', timeout: 30000,
  });
  assert.ifError(execution.error);
  assert.equal(execution.status, 0, execution.stderr || execution.stdout);
  const primes = JSON.parse(execution.stdout);
  assert.deepEqual(primes, {ok: true, result: call(input).result.prime_implicants});

  const structural = {...input, mission_hours: undefined, command: 'prime_implicants'};
  assert.deepEqual(call(structural), primes);
  assert.match(call({...structural, command: 'probability'}).error, /needs mission_hours/);
  const broken = {...files, 'equipment/pump.xml': files['equipment/pump.xml']
    .replace('name="pump-rate"', 'name="missing-rate"')};
  assert.match(call({...structural, files: broken}).error, /unknown or out-of-scope reference missing-rate/);
});
