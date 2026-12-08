// Cool Head's own limits for Cool Head for Chrome's load check (tools/measure-load.mjs), read from
// Sources/CoolHeadCore/Overhead.swift so they're written in one place, and the check's verdict on what it measured.
import fs from 'node:fs';
import path from 'node:path';

// One limit by its name in Overhead.swift ("public static let averageCPU = 0.02"), from a line that declares it, never a
// comment that names it; a missing or unreadable one is an error, never a default.
export function readLimit(source, name) {
  const m = source.match(new RegExp(`^\\s*public static let ${name} = ([0-9.]+)\\s*$`, 'm'));
  const v = m ? Number(m[1]) : NaN;
  if (!Number.isFinite(v) || v <= 0) throw new Error(`Could not read ${name} from Overhead.swift.`);
  return v;
}

// The limits the check judges: CPU on average and in the busiest minute, each a share of one core, and memory at its
// highest, in bytes (the limit is written in MB of 1,048,576 bytes, as Activity Monitor counts them).
export function readLimits(root) {
  const source = fs.readFileSync(path.join(root, 'Sources/CoolHeadCore/Overhead.swift'), 'utf8');
  return {
    average: readLimit(source, 'averageCPU'),
    minute: readLimit(source, 'minuteCPU'),
    memory: readLimit(source, 'extensionMemoryMB') * 1048576,
  };
}

// Each limit the figures are at or over, in words; none when every one is kept. `minute` is null when it was watched
// for under a minute, which the check reports before it judges.
export function overLimits({ average, minute, peak }, limits, pct, mb) {
  return [
    average >= limits.average && `CPU on average ${pct(average)}`,
    minute !== null && minute >= limits.minute && `CPU in its busiest minute ${pct(minute)}`,
    peak >= limits.memory && `memory at its highest ${mb(peak)}`,
  ].filter(Boolean);
}
