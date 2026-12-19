# lanternkeep, night of 2026-12-18

## Run run-2026-12-19T06-00-05-853Z

**Lanternkeep:** calm, moonlit garden defence where lanterns and plants hold the night.

- **Merged:** HAL-439 (0.11.6) makes Night Watch's deep nights compound harder from the 24th night. Watch went from 89.58 to 100, fitness from 96.53 to 100, and inBand and noSpikes stay at 100. The numbered nights and the game's calm pace are unchanged.
- **Dropped:** HAL-440 would have lined up the locked cards' Night labels. It tripped the payment tripwire on the `.card.locked .price` class, which holds the unlock label, not a cost. Tonight's shot does show 'Thornbriar' on one line, so the HAL-436 name fix holds.

Changes:
- HAL-439 tuning(lanternkeep): Night Watch late waves start pressing harder from wave 24, not 30: **merged** (0.11.6)
- HAL-440 polish(lanternkeep): Locked plant cards keep their Night label on one shared baseline: **discarded** (tripwire payment: games/lanternkeep/index.html: payment-shaped line: .card.locked .price { color: var(--muted); font-weight: 600; font-size: 11.5px; margin-top: auto; })
