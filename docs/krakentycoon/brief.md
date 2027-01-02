<!-- Recorded 2027-01-01 from the operator's brief, word for word below the line, less the private launch link.
     Keep the brief as the starting point; add decisions and ideas to "Working notes". -->

# Working notes

- **Where it is:** `games/krakentycoon/`, a studio game since 0.2.0 (2027-01-01, when the operator approved it for this public repository).
  `sim.js` is the rules (pure, chance passed in), `town.js` the streets and truck routes (pure), `map.js` the 3D town, and
  `index.html` the page. Tests: `packages/core/test/krakentycoon-sim.test.ts`.
- **Hal** does not work on it yet.

## Decisions

2027-01-01, operator: public; make price a real trade-off, make retention pay, let season 2 sink you; then the look, starting
with a map with moving trucks, because it felt like a dashboard. All done in 0.2.0:

1. **Price.** Each channel reacts in its own way: door hangers bring bargain hunters, referrals hardly ask. $340 also keeps fewer
   customers, and hurts reviews without quality checks. $225 is a basic wash that costs less to do.
2. **Retention.** Follow-ups add 24 points to the return rate, and kept customers bring the referrals. Each extra campaign on one
   channel reaches fewer people, so ads alone stop scaling.
3. **Season 2.** More overhead and payroll, invoices paid after four weeks, a rival for three weeks in six that undercuts you and
   calls your customers, and winter from week 19.
4. **The town.** Every customer is a house, with a roof coloured by channel; trucks drive to the week's real jobs.
5. **Grime and sound (0.3.0).** Houses get dirtier until the next visit and are washed on screen; every sound is made in `sound.js`.

2027-01-01, operator: each week feels the same, and it is not clear why one works so well over another; payroll belongs in the cost of
the work; add sales tax, insurance, and fuel for efficient and inefficient routes; give crews wages and moods, add weekly dilemmas and
the rival, and a coach who can take you through a season. In four releases, so each can be played:

1. **The books (0.4.0, done).** Crew pay, soap and fuel are the cost of the work. `explain()` splits the change in profit from last week
   into causes that add up to the dollar, luck included. Fuel is the miles on the map; route planning shortens them. Sales tax is held
   for the state and never counts toward the goal. Door hangers land near the customers you have.
2. **Crews (0.5.0, done).** Operator: build mood around pay and overwork. Pay is judged against a going rate that rises with skill.
   Long weeks in a row wear harder each time, so money cannot buy off exhaustion. Nobody quits without a week's warning, and
   applicants are never great, or burning people out would be the best plan (it was, until this was measured).
3. **Dilemmas and the rival, in the town (0.6.0, done).** `dilemmas.js` has the situations; each finds a real customer or person. Costs
   and odds are shown before the choice, and the luck is settled by the week, so reloading does not help. The costs are a line in the
   books and a cause in "why". Customers the rival takes stay on the map as its houses. Real moments from Kraken are welcome here.
4. **The coach (0.7.0, done).** Ruth, in `coach.js`: optional, one idea a week with a guess before the week and the player's own numbers
   after, then only warnings before expensive mistakes. Ruth reads the business and never changes it. Operator: an invented character.

## What the simulation does now (measured 2027-01-01)

An owner who weighs every plan each week by its profit and by what its customers should bring in later, 60 seasons each:

| Owner | Season 1 wins | Season 2 wins |
|---|---|---|
| Free to change price, follow-ups only once customers are due, looks after the crew, takes the first answer to every dilemma | 100% | 88% |
| The same, follow-ups from the start | 100% | 82% |
| The same, shrugs off every dilemma | 100% | 30% |
| The same, never gives a raise | 100% | 53% |
| The same, overtime every week | 100% | 22% |
| Always $340 | 97% | 5% |
| Always $275 | 98% | 30% |
| Never follow-ups | 100% | 10% |
| Opening settings, never changed | 0% | 0% |

The premium plan that wins season 1 with the same settings each week mostly goes broke in season 2. The tests hold these shapes, not
the exact numbers. Before 0.2.0, $340 was always right, $225 never won, follow-ups made no difference, and no good plan went broke.

## Ideas

- Season 1 only looks forgiving. The careful owner compares hundreds of plans a week; a person does not, and the operator was
  stuck under $12,000. Owners who play by rules of thumb (300 seasons): never touching price or fleet wins about 0%, $340 with
  quality checks when overbooked 69%, a second truck by week 10 as well 89%. Judge season 1 by them. The goal stays $15,000.
- 0.8.0, operator: it was not clear why a week is overbooked. Expected bookings are never random (only who says yes on the day
  is), so the plan page now explains them with `whyBusy()`, and says what cuts the slots.

---

# Kraken Tycoon

**Kraken Tycoon is a turn-based business simulation game that teaches players how to build, operate and scale a profitable field service company.**

Inspired by Kraken Services, the game puts players in the owner's seat, balancing customer acquisition, retention, pricing, operational capacity, profitability and cash flow.

The underlying objective is to teach real-world business fundamentals through experimentation, competition against targets and financial consequences.

## 1. Gameplay

Each turn represents one business week. Players make four primary decisions before advancing.

| Decision | Gameplay mechanic | Business lesson |
|---|---|---|
| Customer acquisition | Allocate marketing budgets | CAC and channel efficiency |
| Pricing | Set service prices | Price elasticity and gross margin |
| Customer retention | Purchase optional programs | Churn and lifetime value |
| Operations | Review demand and capacity | Utilization and profitability |

Once the player advances the week, the simulation calculates actual bookings, renewals, revenue, expenses, reputation changes and cash flow using probabilistic outcomes.

## 2. Campaigns

| | Season 1 — First Truck | Season 2 — Cash Crunch |
|---|---:|---:|
| Starting capital | $3,500 | $8,500 |
| Duration | 16 weeks | 26 weeks |
| Cash objective | $15,000 | $30,000 |
| Reputation objective | 4.5 stars | 4.5 stars |
| Minimum fleet | 1 truck | 2 trucks |
| Difficulty | Beginner | Advanced |
| Commercial payment delays | No | Yes |
| Competitor pressure | No | Yes |
| Winter slowdown | No | Yes |
| Acquisitions | No | Yes |

Both campaigns end immediately if the company runs out of cash.

## 3. Economic Simulation

### Customer acquisition

Four acquisition channels have different costs, conversion probabilities and retention characteristics.

| Channel | Campaign cost | Base close rate | Base renewal rate |
|---|---:|---:|---:|
| Search advertising | $150 | 49% | 48% |
| Door hangers | $100 | 28% | 36% |
| Property managers | $200 | 58% | 76% |
| Organic referrals | Free | 65% | 62% |

Reputation, pricing, market conditions and technology investments influence performance.

### Customer retention

Customers become eligible for repeat service every three game weeks.

Players can invest in optional recurring programs.

| Investment | Weekly cost | Benefit |
|---|---:|---|
| Customer follow-ups | $85 | +22 percentage points renewal |
| Quality assurance | $110 | +8 percentage points renewal and improved reputation |
| Collections | $90 | Reduces new commercial invoice payment terms from four weeks to two |

### Pricing and profitability

Players choose between three residential pricing strategies.

| Strategy | Revenue per job | Base direct cost | Gross margin |
|---|---:|---:|---:|
| Value | $225 | $130 | 42.2% |
| Standard | $275 | $130 | 52.7% |
| Premium | $340 | $130 | 61.8% |

Higher prices improve gross profit per completed job while reducing conversion and renewal probabilities.

## 4. Expansion and Capital Allocation

Players can reinvest accumulated cash into business growth.

| Investment | Cost | Effect |
|---|---:|---|
| Additional truck and crew | $3,500 | 12 additional weekly job slots and $500 weekly overhead |
| Employee training | $1,200 | Increased productivity and reduced direct costs |
| Service Velocity | $1,800 | Automated quoting and improved conversion |
| Seattle expansion | $2,400 | Additional organic leads and regional overhead |
| Competitor acquisition | $5,500 | Additional crew and 12 commercial renewal opportunities |

## 5. Financial Intelligence

The game includes an integrated financial reporting system covering:

- Revenue and operating profit
- Cash balances and cash-flow forecasting
- Accounts receivable
- Customer acquisition cost (CAC)
- Realized gross-profit lifetime value (LTV)
- Customer renewal rates
- Marketing channel performance
- Missed bookings
- Weekly financial history
- Capital expenditures

An interactive **Lifetime Value Lab** allows players to experiment with retention probabilities and understand how repeat business changes customer economics.

## 6. Gamification

- Experience points
- Eight achievement medals
- Reputation scoring
- Seasonal victory conditions
- Bankruptcy conditions
- Weather disruptions
- Equipment failures
- Competitive pricing pressure
- Seasonal demand fluctuations
- Weekly performance feedback
- Visual fleet expansion

## 7. Technical Architecture

The current implementation is a lightweight, self-contained browser game.

| Component | Implementation |
|---|---|
| Frontend | HTML5, CSS3, vanilla JavaScript |
| Graphics | Procedural SVG |
| Simulation | Client-side JavaScript |
| Persistence | Browser localStorage |
| Backend | None |
| Database | None |
| Dependencies | None |
| Hosting | Private ChatGPT Site |
| Version control | Git |

**Repository:** `~/src/games/krakentycoon`

**Entry point:** `dist/index.html`


## 8. Current Development Status

**Playable MVP — two implemented campaigns.**

The economic simulation is functional, with fictional and compressed business assumptions. The current presentation is primarily a management dashboard with game mechanics.

Major opportunities for further development include:

- Interactive territory maps and animated service vehicles
- Individual employees with skills, compensation and morale
- Multiple service lines and equipment requirements
- Persistent AI competitors
- Dynamic customer populations
- Debt, credit facilities and financing
- More sophisticated financial statements
- Multiplayer and leaderboards
- Cloud-based player accounts
- Guided tutorials and structured business education

## 9. Long-Term Vision

Kraken Tycoon could evolve into a **business education platform disguised as a service industry tycoon game**.

The player starts as an owner-operator with a single truck and eventually becomes the CEO of a multinational service organization, progressing through marketing, hiring, financial management, delegation, acquisitions and corporate strategy.

The ultimate measure of success is whether someone who plays Kraken Tycoon becomes measurably better at running a real service business.
