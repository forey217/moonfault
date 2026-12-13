import { readFile, writeFile } from 'node:fs/promises';
import { basename, dirname, posix, resolve } from 'node:path';
import { run_json } from '../_build/host/engine.mjs';
const usage = `MoonFault:
  node scripts/cli.mjs <request.json|-> [--out result.json]
  node scripts/cli.mjs mef-analyze <model.xml|-> [--top Tree.Gate] [--mission-hours N] [--probabilities inputs.json] [--out result.json]
  node scripts/cli.mjs mef-primes <model.xml|-> [--top Tree.Gate] [--out result.json]
  node scripts/cli.mjs mef-inspect <model.xml|-> [--mission-hours N] [--out result.json]
  node scripts/cli.mjs mef-export <model.xml|request.json> [--mission-hours N] [--out model.xml]
  node scripts/cli.mjs mef-sequences|mef-products|mef-measure|report-read <file.xml|-> [--out path]
  MEF file commands accept repeated --include <path> relative to the entry file.`;
const argv = process.argv.slice(2);
if (argv.includes('--help')) {
  console.log(usage);
  process.exit(0);
}
const mefCommands = new Map([
  ['mef-sequences','sequences'], ['mef-products','products'], ['mef-measure','measure'], ['report-read','report_read'],
  ['mef-analyze', 'analyze'],
  ['mef-inspect', 'mef_inspect'],
  ['mef-export', 'mef_export'],
  ['mef-primes', 'prime_implicants'],
]);
const command = mefCommands.has(argv[0]) ? argv.shift() : null;
const input = argv.shift();
const options = new Map();
const includes = [];
while (argv.length) {
  const key = argv.shift();
  const value = argv.shift();
  if (command && key === '--include' && value) {
    const file = posix.normalize(value);
    if (includes.length >= 63 || /[\\:#?\x00-\x1f]/u.test(value) || value.startsWith('/') ||
      !value.trim() || file === '..' || file.startsWith('../') || includes.includes(file)) {
      console.error('--include requires a unique relative path inside the entry directory (up to 63 files)');
      process.exit(64);
    }
    includes.push(file);
    continue;
  }
  const allowed = key === '--out' ||
    (key === '--top' && (['mef-analyze','mef-primes','mef-products','mef-measure'].includes(command))) ||
    (key === '--probabilities' && ['mef-analyze','mef-sequences','mef-measure'].includes(command)) ||
    (key === '--mission-hours' && command && command !== 'mef-primes');
  if (!value || options.has(key) || !allowed) {
    console.error(usage); process.exit(64);
  }
  options.set(key, value);
}
if (!input) { console.error(usage); process.exit(64); }
if (input === '-' && includes.length) {
  console.error('--include requires an XML entry file');
  process.exit(64);
}
const missionHoursArg = options.get('--mission-hours');
let missionHours;
if (missionHoursArg !== undefined) {
  missionHours = Number(missionHoursArg);
  if (!/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)(?:e[+-]?\d+)?$/i.test(missionHoursArg) || !Number.isFinite(missionHours) || missionHours < 0) {
    console.error('--mission-hours requires a finite, nonnegative decimal number');
    process.exit(64);
  }
}
try {
  let raw = '';
  if (input === '-') { process.stdin.setEncoding('utf8'); for await (const chunk of process.stdin) raw += chunk; }
  else raw = await readFile(input, 'utf8');
  raw = raw.replace(/^\uFEFF/u, '');
  let request = raw;
  if (command === 'mef-export' && raw.trimStart().startsWith('{')) {
    if (missionHours !== undefined || includes.length) {
      console.error('--mission-hours and --include require MEF XML');
      process.exit(64);
    }
    try { request = JSON.stringify({ ...JSON.parse(raw), command: 'mef_export' }); }
    catch { request = raw; }
  } else if (command) {
    const sources = includes.length ? { entry: basename(input), files: Object.create(null) } : {};
    for (const file of includes) {
      sources.files[file] = (await readFile(resolve(dirname(input), file), 'utf8')).replace(/^\uFEFF/u, '');
    }
    let probabilities;
    if (options.has('--probabilities')) {
      const path = options.get('--probabilities');
      const source = (await readFile(path, 'utf8')).replace(/^\uFEFF/u, '');
      try {
        probabilities = JSON.parse(source);
      } catch (error) {
        console.error(`Invalid probabilities JSON in ${path}: ${error.message}`);
        process.exit(2);
      }
    }
    request = JSON.stringify({
      xml: raw,
      command: mefCommands.get(command),
      top: options.get('--top'),
      mission_hours: missionHours,
      probabilities,
      ...sources,
    });
  }
  const result = JSON.parse(run_json(request));
  const xmlOut = ['mef-export','mef-products','mef-measure','report-read'].includes(command);
  const output = xmlOut && result.ok ? result.result : JSON.stringify(result, null, 2) + '\n';
  if (options.has('--out') && (!xmlOut || result.ok)) await writeFile(options.get('--out'), output, { encoding: 'utf8', flag: 'wx' });
  else if (xmlOut && !result.ok) process.stderr.write(output);
  else process.stdout.write(output);
  if (!result.ok) process.exitCode = 2;
} catch (error) { console.error(error.message); process.exitCode = 1; }
