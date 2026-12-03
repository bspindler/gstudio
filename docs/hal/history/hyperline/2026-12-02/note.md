# hyperline, night of 2026-12-02

## Run run-2026-12-03T06-00-03-144Z

**Hyperline**: synthwave arcade runner where you read each gap, not tap to a beat.

- **Merged, HAL-381 (0.25.3).** The stagger intro's second spike pair is tied to the first pair's landing.
  - Bites: 83 → 88.
  - Intro kills: 0% → 7%.
  - Fair: 100. Fitness: 95.3 → 96.3.
  - It sharpens the identity rather than sanding it off: you now have to read the gap and jump promptly.
  - The tightest window is 108 ms, under the ~125 ms feel guide, so it needs a phone check.
- **Dropped, HAL-384.** Jump haptics already exist (buzz(10) on every take-off).

Changes:
- HAL-381 fix(hyperline): Stagger Spikes intro: place second pair from the first pair's landing point: **merged** (0.25.3)
- HAL-384 polish(hyperline): A short haptic tick on every jump take-off: **discarded** (implementer blocked: Already implemented: every jump take-off already triggers buzz(10), so the ticket's drop condition applies.)
