// Cool Head for Chrome's load check (tools/measure-load.mjs): the limits it reads from Overhead.swift, and its verdict
// on CPU and memory, each at, just under, and over its limit.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { readLimit, readLimits, overLimits } from '../tools/load-limits.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..');
const MB = 1048576;
const pct = (x) => `${(x * 100).toFixed(2)}%`, mb = (b) => `${Math.round(b / MB)} MB`;

test('the limits come from Overhead.swift: 2% and 8% of one core, and 250 MB of memory', () => {
  assert.deepEqual(readLimits(ROOT), { average: 0.02, minute: 0.08, memory: 250 * MB });
});

test('a missing or unreadable limit is an error, never a default', () => {
  assert.throws(() => readLimit('public static let averageCPU = 0.02\n', 'extensionMemoryMB'), /Could not read extensionMemoryMB/);
  assert.throws(() => readLimit('public static let extensionMemoryMB = 0\n', 'extensionMemoryMB'), /Could not read/);
  assert.equal(readLimit('    public static let extensionMemoryMB = 250\n', 'extensionMemoryMB'), 250);
});

test('a comment that names a limit is never read as the limit', () => {
  const commented = '    // public static let extensionMemoryMB = 999\n    /// was public static let extensionMemoryMB = 400\n';
  assert.throws(() => readLimit(commented, 'extensionMemoryMB'), /Could not read extensionMemoryMB/);
  assert.equal(readLimit(commented + '    public static let extensionMemoryMB = 250\n', 'extensionMemoryMB'), 250);
  assert.throws(() => readLimit('    public static let extensionMemoryMB = 1_000\n', 'extensionMemoryMB'), /Could not read/);
});

test('memory at or over its limit fails the check; a byte under passes', () => {
  const limits = { average: 0.02, minute: 0.08, memory: 250 * MB };
  const calm = { average: 0.001, minute: 0.002 };
  assert.deepEqual(overLimits({ ...calm, peak: 162 * MB }, limits, pct, mb), []);
  assert.deepEqual(overLimits({ ...calm, peak: 250 * MB - 1 }, limits, pct, mb), []);
  assert.deepEqual(overLimits({ ...calm, peak: 250 * MB }, limits, pct, mb), ['memory at its highest 250 MB']);
  assert.deepEqual(overLimits({ ...calm, peak: 400 * MB }, limits, pct, mb), ['memory at its highest 400 MB']);
});

test('CPU is judged as before, and every limit passed is named once', () => {
  const limits = { average: 0.02, minute: 0.08, memory: 250 * MB };
  assert.deepEqual(overLimits({ average: 0.02, minute: 0.08, peak: 0 }, limits, pct, mb), ['CPU on average 2.00%', 'CPU in its busiest minute 8.00%']);
  assert.deepEqual(overLimits({ average: 0.0199, minute: 0.0799, peak: 0 }, limits, pct, mb), []);
  assert.deepEqual(overLimits({ average: 0.03, minute: null, peak: 300 * MB }, limits, pct, mb), ['CPU on average 3.00%', 'memory at its highest 300 MB']);
});
