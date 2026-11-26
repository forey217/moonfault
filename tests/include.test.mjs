import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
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
});
