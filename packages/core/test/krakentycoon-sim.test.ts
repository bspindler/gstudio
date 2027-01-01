import { describe, expect, it } from 'vitest';
import { RULES, blocked, customers, forecast, fresh, hasWon, invest, owed, runWeek, type State } from '../../../games/krakentycoon/sim.js';
import { PLACES, LINES, TOWN, YARD, grime, lengthOf, placeOf, rounds, route } from '../../../games/krakentycoon/town.js';

const always = () => 0;
const never = () => 0.999;

describe('kraken tycoon: a week', () => {
  it('books every lead when each says yes, and brings them back three weeks later', () => {
    const s = fresh(1);
    const f = forecast(s);
    const week = runWeek(s, always);
    expect(week.won).toBe(f.sources.reduce((n, x) => n + x.leads, 0) - week.lost);
    expect(week.jobs.length).toBeLessThanOrEqual(f.slots);
    expect(s.due.every((d) => d.week === 1 + RULES.returnWeeks)).toBe(true);
    expect(s.cash).toBe(3500 + week.profit);
  });

  it('loses a customer who does not come back, and says which house', () => {
    const s = fresh(1);
    runWeek(s, always);
    const homes = s.due.map((d) => d.home).sort();
    runWeek(s, never);
    runWeek(s, never);
    const week = runWeek(s, never);
    expect(week.left.map((x) => x.home).sort()).toEqual(homes);
    expect(customers(s)).toBe(0);
  });

  it('keeps a returning customer in the same house and never gives one house to two', () => {
    const s = fresh(1);
    for (let i = 0; i < 9; i++) runWeek(s, always);
    const homes = s.due.map((d) => d.home);
    expect(new Set(homes).size).toBe(homes.length);
  });

  it('pays property managers\' bills four weeks on, or two with collections', () => {
    for (const [collect, weeks] of [[false, 4], [true, 2]] as const) {
      const s = fresh(2);
      Object.assign(s, { ads: [0, 0, 1], collect });
      const week = runWeek(s, always);
      expect(week.credit).toBeGreaterThan(0);
      expect(s.owed).toEqual([{ week: 1 + weeks, amount: week.credit }]);
      expect(owed(s)).toBe(week.credit);
      expect(week.change).toBe(week.profit - week.credit);
    }
  });

  it('accounts for every dollar over a season', () => {
    const s = fresh(2);
    s.price = 340;
    let n = 1;
    const random = () => ((n = (n * 16807) % 2147483647) / 2147483647);
    invest(s, 'crew');
    while (!s.over) runWeek(s, random);
    expect(s.cash).toBe(8500 + s.log.reduce((a, w) => a + w.profit, 0) - s.invested - owed(s));
  });

  it('ends at the deadline or when the money runs out', () => {
    const s = fresh(1);
    s.ads = [8, 8, 8];
    while (!s.over) runWeek(s, never);
    expect(s.cash).toBeLessThan(0);
    expect(hasWon(s)).toBe(false);
  });

  it('only invests when it can', () => {
    const s = fresh(1);
    expect(blocked(s, 'auto')).toBe('Season 2');
    expect(invest(s, 'crew')).toBe(true);
    expect(s).toMatchObject({ cash: 0, trucks: 2, invested: 3500 });
    expect(invest(s, 'crew')).toBe(false);
  });
});

describe('kraken tycoon: the town', () => {
  it('has room for a season of customers', () => {
    expect(TOWN.houses.length).toBeGreaterThan(90);
    expect(TOWN.buildings.length).toBe(12);
    expect(PLACES[placeOf(3, true)]!.tall).toBe(true);
    expect(PLACES[placeOf(3, false)]!.tall).toBe(false);
  });

  it('lets a house get dirtier each week until its next visit', () => {
    const weeks = [RULES.returnWeeks, 2, 1, 0].map(grime);
    expect(weeks[0]).toBe(0);
    expect(weeks).toEqual([...weeks].sort((a, b) => a - b));
    expect(grime(0)).toBe(1);
    expect(grime(null)).toBeGreaterThan(0.5);
  });

  it('keeps trucks on the streets, door to door', () => {
    for (let i = 0; i < PLACES.length; i++) {
      const from = PLACES[i]!.door;
      const to = PLACES[(i * 31 + 7) % PLACES.length]!.door;
      const way = route(from, to);
      expect([way[0], way.at(-1)]).toEqual([from, to]);
      way.slice(1).forEach((p, k) => {
        const q = way[k]!;
        expect(p.x === q.x ? LINES.includes(p.x) : p.z === q.z && LINES.includes(p.z)).toBe(true);
      });
      expect(lengthOf(way)).toBeLessThanOrEqual(Math.abs(from.x - to.x) + Math.abs(from.z - to.z) + 10);
    }
  });

  it('gives every job to exactly one truck, and no truck more than its share', () => {
    const places = PLACES.slice(0, 29);
    const out = rounds(places, 3);
    expect(out.flat().map((stop) => stop.job).sort((a, b) => a - b)).toEqual(places.map((_, i) => i));
    expect(Math.max(...out.map((stops) => stops.length))).toBe(10);
    expect(rounds([], 2)).toEqual([[], []]);
    expect(LINES).toContain(YARD.door.z);
  });
});

// What the game teaches, measured by playing it. Each owner below plays whole seasons by one rule.
const dice = (seed: number) => () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
type Owner = (s: State) => void;

/** Weighs every plan each week by this week's profit and what its customers should bring in later. */
function careful(o: { prices?: State['price'][]; care?: boolean[]; early?: boolean } = {}): Owner {
  return (s) => {
    const two = s.season === 2;
    const weeksLeft = (two ? 26 : 16) - s.week;
    let best = -Infinity;
    let pick: Partial<State> = {};
    for (const price of o.prices ?? [225, 275, 340]) for (const care of o.care ?? [false, true]) for (const qa of [false, true])
      for (const a of [0, 1, 2]) for (const b of [0, 1, 2]) for (const c of [0, 1, 2]) {
        const plan = { price, care, qa, collect: two && (s.owed.length > 0 || c > 0), ads: [a, b, c] };
        Object.assign(s, plan);
        const f = forecast(s);
        let value = f.profit - Math.max(0, f.back + f.won - f.slots) * 60 - Math.max(0, 400 - f.cash) * 3;
        for (const x of f.sources) {
          let later = 0;
          for (let i = 1; i <= Math.floor(weeksLeft / 3); i++) later += x.renew ** i;
          value += (x.back + x.won) * Math.min(1, f.slots / (f.back + f.won || 1)) * later * (x.price - x.direct) * 0.75;
        }
        if (qa && s.stars < 4.7) value += 150;
        if (!qa && price === 340 && s.stars < 4.6) value -= 200;
        if (value > best) [best, pick] = [value, plan];
      }
    Object.assign(s, pick);
    if (!o.early && s.week <= 3) s.care = false; // nobody is due back yet
    const f = forecast(s);
    const busy = f.back + f.won > f.slots * (two ? 1.05 : 0.9);
    const needed = two && s.trucks < 2 && weeksLeft < 6;
    if ((needed || (busy && weeksLeft >= 7)) && s.trucks < (two && s.cash > 12000 ? 3 : 2) && s.cash >= 3500 + (two ? 3500 : 600)) invest(s, 'crew');
    if (two && weeksLeft > 10 && s.cash > 5300) invest(s, 'auto');
    if (two && weeksLeft > 10 && s.cash > 4700 && s.trucks > 1) invest(s, 'training');
  };
}

function play(season: 1 | 2, owner: Owner, seasons = 60) {
  const out = { won: 0, broke: 0, cash: 0, weeksAt: { 225: 0, 275: 0, 340: 0 }, weeks: 0 };
  for (let i = 0; i < seasons; i++) {
    const s = fresh(season);
    const random = dice(i * 7919 + season);
    while (!s.over) {
      owner(s);
      out.weeksAt[s.price]++;
      out.weeks++;
      runWeek(s, random);
    }
    out.won += +hasWon(s) / seasons;
    out.broke += +(s.cash < 0) / seasons;
    out.cash += s.cash / seasons;
  }
  return out;
}

describe('kraken tycoon: what it teaches', () => {
  it('asks for decisions: the opening plan, left alone, wins neither season', () => {
    for (const season of [1, 2] as const) expect(play(season, () => {}).won).toBeLessThan(0.05);
  });

  it('makes price a trade-off: changing it with the week beats any one price, and every price has its weeks', () => {
    for (const season of [1, 2] as const) {
      const free = play(season, careful());
      for (const price of [225, 275, 340] as const) {
        expect(free.cash, `season ${season}, always $${price}`).toBeGreaterThan(play(season, careful({ prices: [price] })).cash * 1.1);
        expect(free.weeksAt[price] / free.weeks, `season ${season}, weeks at $${price}`).toBeGreaterThan(0.1);
      }
    }
  }, 30_000);

  it('makes retention pay, once there is somebody to keep', () => {
    for (const season of [1, 2] as const) {
      const follows = play(season, careful());
      const never = play(season, careful({ care: [false] }));
      expect(follows.cash).toBeGreaterThan(never.cash * 1.25);
      // Paying for follow-ups from the first week is money for nothing.
      expect(follows.cash).toBeGreaterThan(play(season, careful({ early: true })).cash);
    }
  }, 30_000);

  it('lets season 2 sink a plan that won season 1, and a careful owner get through', () => {
    const premium: Owner = (s) => {
      Object.assign(s, { price: 340, care: true, qa: true, collect: s.season === 2, ads: [2, 2, 1] });
      if (s.trucks < 2 && s.cash >= 5000) invest(s, 'crew');
    };
    expect(play(1, premium).won).toBeGreaterThan(0.8);
    const again = play(2, premium);
    expect(again.won).toBeLessThan(0.2);
    expect(again.broke).toBeGreaterThan(0.5);
    const owner = play(2, careful());
    expect(owner.won).toBeGreaterThan(0.7);
    expect(owner.broke).toBeLessThan(0.1);
  }, 30_000);
});
