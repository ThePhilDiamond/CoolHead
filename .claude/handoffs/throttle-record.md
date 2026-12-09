# Handoff: recover what Cool Head slowed when its record is lost

Task from the coordinator `local_1d35021b-6c60-449a-a6fb-835d4e75592c`; branch `claude/throttle-record-735d50`. Phil approves before any push.

## Stages

1. Read what exists (done): #211 already saves a record of each program Cool Head slows with its own line (`SlowedRecord`) and sets it back at launch (`Watcher.recoverSlowed`); app tools have their own saved record (`ToolsCooler`). Missing: the front-lift list (memory only), programs that started under a slowed one (found only by walking from a parent that must still be alive), a record written before a slowing, and the scan.
2. Build (done): `SlowedRecord` kinds `lifted` and `child`; `Watcher.inheritedSlow`, `noteInherited`, `pendingSlow`; `SlowedScan`.
3. Checks (`Fixtures+SlowedScan.swift`, 13 new): run, then break each mechanism on purpose.
4. Independent review (ECC swift-reviewer, silent-failure-hunter), then the pre-review note beside the work.

## Not done, on purpose

The panel row for the scan (list, Undo button) waits for Phil's render approval (rule: show a render before a visual change goes into a pull request). The core is `Watcher.slowedBySomething()` and `Watcher.undoSlowedBySomething(_:)`.

## Lifetimes

- `inheritedSlow`: set at a sample when a program under a held one reads slow; read by `setBackWithStarted` and the record; cleared on set back, on the child ending, on a line of its own, and (set back, then cleared) when its root is no longer held. Written to the record on every change.
- `setBackAlone` (front-lifts): same as before, now also written to the record on every change; read back at launch.
- `pendingSlow`: set just before a slowing, cleared when the line is in `cooled` or the slowing was refused.
