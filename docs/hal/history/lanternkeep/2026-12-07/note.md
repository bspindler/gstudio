# lanternkeep, night of 2026-12-07

## Run run-2026-12-08T06-07-22-339Z

**Lanternkeep: unchanged.** Full plant names on the card tray (HAL-409) were built, wrapping onto two lines in the same moonlit style. The payment tripwire then rejected them on the `.card .price` CSS rule, which holds the in-game gold cost of a plant. That is a false match, and no payment is involved. The night 21 shot-flow check, which has to run before night 22 can return, still hasn't run.

Changes:
- HAL-409 polish(lanternkeep): Show full plant names on the card tray instead of cutting them off: **discarded** (tripwire payment: games/lanternkeep/index.html: payment-shaped line: .card .price { line-height: 1.1; font-weight: 800; color: var(--gold); font-variant-numeric: tabular-nums; display: flex)
