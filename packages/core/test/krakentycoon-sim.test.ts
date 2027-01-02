import { describe, expect, it } from 'vitest';
import { CHANNELS, HANGERS, MANAGERS, RULES, answer, applicants, ask, blocked, customers, forecast, fresh, goingRate, hasWon, hire, invest, matchOffer, setWage, owed, runWeek, unanswered, whyBusy, yours, type State } from '../../../games/krakentycoon/sim.js';
import { LESSONS, farewell, lesson, listen, onInvesting, warning } from '../../../games/krakentycoon/coach.js';
import { DILEMMAS } from '../../../games/krakentycoon/dilemmas.js';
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
    expect(s.cash).toBe(3500 + week.profit + week.taxed);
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
    const homes = s.due.map((d) => placeOf(d.home, d.from === MANAGERS));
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
      expect(week.change).toBe(week.profit + week.taxed - week.credit);
    }
  });

  it('accounts for every dollar over a season', () => {
    const s = fresh(2);
    s.price = 340;
    let n = 1;
    const random = () => ((n = (n * 16807) % 2147483647) / 2147483647);
    invest(s, 'truck');
    while (!s.over) runWeek(s, random);
    expect(s.cash).toBe(8500 + s.log.reduce((a, w) => a + w.profit, 0) - s.invested - owed(s) + s.tax);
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
    expect(invest(s, 'truck')).toBe(true);
    expect(s).toMatchObject({ cash: 400, trucks: 2, invested: 3100 });
    expect(invest(s, 'truck')).toBe(false);
  });
});

describe('kraken tycoon: the books', () => {
  const season = (s: State, each: (week: ReturnType<typeof runWeek>) => void, seed = 5) => {
    const random = dice(seed);
    while (!s.over) each(runWeek(s, random));
  };

  it('puts crew pay, soap and fuel in the cost of the work, and adds up top to bottom', () => {
    season(Object.assign(fresh(2), { price: 340, qa: true, routes: true }), (w) => {
      expect(w.cogs).toBe(w.pay + w.soap + w.fuel);
      expect(w.gross).toBe(w.sales - w.cogs);
      expect(w.overhead).toBe(w.ads + w.services + w.insurance + w.office + w.repair + w.oneOff);
      expect(w.profit).toBe(w.gross - w.overhead);
    });
  });

  it('pays the crew on a week with no work', () => {
    const s = Object.assign(fresh(1), { ads: [0, 0, 0] });
    expect(runWeek(s, never)).toMatchObject({ sales: 0, pay: 430, soap: 0, fuel: 0, gross: -430 });
  });

  it('holds sales tax for the state, pays it every four weeks, and never counts it as yours', () => {
    const s = fresh(1);
    let held = 0;
    season(s, (w) => {
      held += w.taxed;
      expect(w.taxPaid).toBe(w.week % 4 === 0 ? held : 0);
      held -= w.taxPaid;
      expect(s.tax).toBe(held);
      expect(yours(s)).toBe(s.cash - held);
    });
    expect(hasWon(Object.assign(fresh(1), { cash: 15100, tax: 200 }))).toBe(false);
  });

  it('explains all of the change in profit from one week to the next', () => {
    let last: number | null = null;
    const s = fresh(2);
    season(s, (w) => {
      if (last === null) expect(w.why).toBe(null);
      else expect(w.why!.reduce((a, part) => a + part.amount, 0)).toBeCloseTo(w.profit - last, 6);
      last = w.profit;
      s.price = w.week % 2 ? 340 : 225;
      s.ads = [w.week % 3, 1, 1];
      s.care = w.week % 4 > 1;
      s.routes = w.week % 5 > 2;
    });
  });

  it('names the thing that changed, and calls nothing else a cause', () => {
    const s = fresh(1);
    s.ads = [0, 0, 0];
    runWeek(s, never);
    s.ads = [2, 0, 0];
    s.dilemmas = [];
    const why = runWeek(s, never).why!;
    expect(why.filter((part) => Math.abs(part.amount) > 1).map((part) => part.id).sort()).toEqual(['ads', 'luck']);
  });

  it('says why there are more or fewer bookings than last week, in parts that add up, before the week is run', () => {
    for (const season of [1, 2] as const) for (let seed = 0; seed < 8; seed++) {
      const s = Object.assign(fresh(season, seed), { cash: 50_000 });
      const random = dice(seed);
      expect(whyBusy(s)).toBe(null);
      while (!s.over) {
        Object.assign(s, { price: ([225, 275, 340] as const)[Math.floor(random() * 3)], care: random() < 0.5, ads: [0, 0, 0].map(() => Math.floor(random() * 3)) });
        const why = whyBusy(s);
        const f = forecast(s);
        if (why) {
          expect(why.now).toBeCloseTo(f.back + f.won, 6);
          expect(why.parts.reduce((a, part) => a + part.amount, 0)).toBeCloseTo(why.now - why.before, 6);
        }
        const { likely } = runWeek(s, random);
        if (!s.over) expect(whyBusy(s)!.before).toBeCloseTo(likely, 6);
      }
    }
  });

  it('puts a busy week down to what caused it', () => {
    const s = fresh(1);
    for (let i = 0; i < 3; i++) runWeek(s, always);
    // Week 4: the customers of week 1 are due, and nothing else about the plan has changed.
    expect(whyBusy(s)!.parts[0]!.id).toBe('due');
    const ads = (n: number) => whyBusy({ ...s, ads: [n, 1, 0] })!.parts.find((part) => part.id === 'ads')?.amount ?? 0;
    expect(ads(1)).toBe(0);
    expect(ads(3)).toBeGreaterThan(1);
    expect(whyBusy({ ...s, price: 340 })!.parts.find((part) => part.id === 'price')!.amount).toBeLessThan(-1);
    runWeek(s, never);
    expect(whyBusy(s)!.parts.find((part) => part.id === 'town')!.amount).toBeGreaterThan(0.5); // the spring rush
  });

  it('makes a planned round shorter, worth paying for on a busy week and not on a quiet one', () => {
    const miles = (routes: boolean) => {
      let sum = 0;
      for (let i = 0; i < 20; i++) season(Object.assign(fresh(1), { routes, ads: [1, 1, 1] }), (w) => { sum += w.miles / (w.jobs.length || 1); }, i);
      return sum;
    };
    expect(miles(true)).toBeLessThan(miles(false) * 0.75);
    const gain = (ads: number[]) => {
      const s = Object.assign(fresh(1), { ads });
      return forecast(Object.assign(s, { routes: true })).profit - forecast(Object.assign(s, { routes: false })).profit;
    };
    expect(gain([3, 2, 1])).toBeGreaterThan(0);
    expect(gain([0, 1, 0])).toBeLessThan(0);
  });

  it('forecasts the fuel a week really takes', () => {
    for (const routes of [false, true]) {
      let likely = 0;
      let real = 0;
      for (let i = 0; i < 20; i++) {
        const s = Object.assign(fresh(2), { routes });
        const random = dice(i);
        while (!s.over) {
          likely += forecast(s).fuel;
          real += runWeek(s, random).fuel;
        }
      }
      expect(Math.abs(likely / real - 1), `planned ${routes}`).toBeLessThan(0.15);
    }
  });

  it('sends door hangers to the streets you already work', () => {
    const near = (from: number) => {
      const s = Object.assign(fresh(1), { ads: [0, 0, 0] });
      s.ads[from] = 2;
      const homes = runWeek(s, always).jobs.filter((job) => job.from === from).map((job) => PLACES[placeOf(job.home, false)]!.door);
      return homes.reduce((a, door) => a + lengthOf(route(YARD.door, door)), 0) / homes.length;
    };
    expect(CHANNELS[HANGERS]!.id).toBe('hangers');
    expect(near(HANGERS)).toBeLessThan(near(0));
  });
});

describe('kraken tycoon: the crew', () => {
  const quiet = (season: 1 | 2 = 1) => Object.assign(fresh(season), { ads: [0, 0, 0] });

  it('leaves a new truck parked until somebody is hired to drive it', () => {
    const s = fresh(1);
    s.cash = 9000;
    const alone = forecast(s).slots;
    invest(s, 'truck');
    expect(forecast(s).slots).toBe(alone);
    const [who] = applicants(s);
    expect(hire(s, who!.id)).toBe(true);
    expect(forecast(s).slots).toBeGreaterThan(alone);
    expect(applicants(s).map((p) => p.id)).not.toContain(who!.id);
    expect(hire(s, applicants(s)[0]!.id)).toBe(false); // no truck for a third
    expect(s.cash).toBe(9000 - 3100 - RULES.hire.cost);
  });

  it('shows the same applicants however often you look, and asks more for the better ones', () => {
    const s = fresh(2, 42);
    expect(applicants(s)).toEqual(applicants(s));
    const [green, , good] = applicants(s);
    expect(good!.skill).toBeGreaterThan(green!.skill);
    expect(good!.wage).toBeGreaterThan(green!.wage);
  });

  it('lets pay rise, and go back only as far as the week began', () => {
    const s = fresh(1);
    setWage(s, 0, 470);
    expect(forecast(s).basePay).toBe(470);
    setWage(s, 0, 300);
    expect(s.crew[0]!.wage).toBe(430);
  });

  it('wears people down with overtime, and rests them with an easy week', () => {
    const after = (hours: State['hours']) => {
      const s = Object.assign(fresh(1), { hours, ads: [8, 8, 8] });
      const week = runWeek(s, always);
      expect(week.jobs.length).toBe(RULES.slots + RULES.hours[hours]);
      return s.crew[0]!.mood;
    };
    expect(after('over')).toBeLessThan(after('normal'));
    expect(after('normal')).toBeLessThan(after('easy'));
  });

  it('makes each long week in a row harder than the one before, whatever the pay', () => {
    const s = Object.assign(fresh(1), { hours: 'over', ads: [8, 8, 8] });
    setWage(s, 0, 900);
    const falls: number[] = [];
    for (let i = 0; i < 4; i++) {
      s.dilemmas = [];
      const before = s.crew[0]!.mood;
      runWeek(s, always);
      falls.push(before - s.crew[0]!.mood);
    }
    expect(falls).toEqual([...falls].sort((a, b) => a - b));
    expect(falls[3]).toBeGreaterThan(falls[0]! + RULES.bonus.mood);
  });

  it('pays extra for every job past a normal week', () => {
    const s = Object.assign(fresh(1), { hours: 'over', ads: [8, 8, 8] });
    expect(runWeek(s, always).pay).toBe(430 + 15 * RULES.job[275].pay + 3 * RULES.overtime);
  });

  it('pays a bonus once, out of crew pay', () => {
    const s = quiet();
    s.crew[0]!.bonus = true;
    expect(runWeek(s, never).pay).toBe(430 + RULES.bonus.cost);
    expect(s.crew[0]).toMatchObject({ bonus: false, mood: RULES.mood.start + 4 + RULES.bonus.mood });
  });

  it('never lets anyone quit without a week of warning, and says why they went', () => {
    for (let seed = 0; seed < 40; seed++) {
      const s = Object.assign(fresh(1, seed), { hours: 'over', ads: [3, 3, 2], cash: 50_000 });
      const random = dice(seed);
      while (!s.over && s.crew.length) {
        // The page has the answers before the trucks go out, and warns after them.
        for (const d of unanswered(s)) answer(s, d, ask(s, d).answers.length - 1);
        const [before] = s.crew.map((p) => p.mood);
        const week = runWeek(s, random);
        if (week.quit.length) {
          expect(before).toBeLessThan(RULES.mood.leaving);
          expect(week.quit[0]!.why).toBe('work');
        }
      }
      expect(s.crew.length, `seed ${seed}`).toBe(0);
    }
  });

  it('costs more to keep somebody as they get better', () => {
    const s = fresh(1);
    expect(goingRate(s, 4)).toBeGreaterThan(goingRate(s, 2));
    runWeek(s, always);
    expect(s.crew[0]!.skill).toBeGreaterThan(2);
    s.crew[0]!.skill = 3.5;
    runWeek(s, always);
    expect(s.crew[0]!.last!.pay).toBeLessThan(0);
  });

  it('lets the rival take someone unless they are happy or you match', () => {
    const offered = (mood: number, match: boolean) => {
      const s = quiet(2);
      Object.assign(s.crew[0]!, { mood, offer: 800 });
      if (match) matchOffer(s, 0);
      return runWeek(s, never).quit;
    };
    expect(offered(50, false)).toEqual([{ name: fresh(2).crew[0]!.name, why: 'rival' }]);
    expect(offered(50, true)).toEqual([]);
    expect(offered(90, false)).toEqual([]);
  });

  it('turns everyone away when there is nobody to send', () => {
    const s = fresh(1);
    s.crew = [];
    const week = runWeek(s, always);
    expect(week).toMatchObject({ sales: 0, pay: 0, fuel: 0 });
    expect(week.lost).toBeGreaterThan(5);
    expect(s.stars).toBeLessThan(4.5);
  });
});

describe('kraken tycoon: dilemmas', () => {
  /** A business a few weeks in, with two people, regulars, bills owed and a customer lost to the rival. */
  const busy = () => {
    const s = Object.assign(fresh(2, 3), { cash: 20_000, ads: [2, 2, 2] });
    invest(s, 'truck');
    hire(s, applicants(s)[0]!.id);
    const random = dice(3);
    for (let i = 0; i < 4; i++) runWeek(s, random);
    s.rivals = [{ home: 90, from: 0 }];
    s.dilemmas = [];
    return s;
  };
  const rival = { winter: false, rival: true, rain: false, rush: false, repair: 0, referral: false };
  const meet = (s: State, id: string) => {
    if (id === 'pump') s.week = 9;
    const found = DILEMMAS.find((one) => one.id === id)!.when(s, id === 'poach' ? rival : { ...rival, rival: false }, 5);
    expect(found, id).toBeTruthy();
    const d = { id, ...found };
    s.dilemmas = [d];
    return d;
  };

  it('asks a whole question with at least two answers, every one of which works and is told only once', () => {
    for (const { id } of DILEMMAS) {
      const count = ask(busy(), meet(busy(), id)).answers.length;
      expect(count, id).toBeGreaterThan(1);
      for (let k = 0; k < count; k++) {
        const s = busy();
        const d = meet(s, id);
        const { text, answers } = ask(s, d);
        expect(`${text} ${answers[k]!.label} ${answers[k]!.what}`, id).not.toMatch(/undefined|NaN|null/);
        const said = answer(s, d, k);
        expect(said.length, id).toBeGreaterThan(10);
        const after = JSON.stringify(s);
        expect(answer(s, d, 0)).toBe(said);
        expect(JSON.stringify(s), id).toBe(after);
        expect(unanswered(s)).toEqual([]);
      }
    }
  });

  it('still reads the same after the answer, whatever the answer changed', () => {
    const met = new Set<string>();
    for (const season of [1, 2] as const) for (let seed = 0; seed < 60; seed++) {
      const s = fresh(season, seed);
      const random = dice(seed);
      while (!s.over) {
        for (const d of s.dilemmas) {
          const before = ask(s, d);
          answer(s, d, seed % before.answers.length);
          expect(ask(s, d), d.id).toEqual(before);
          met.add(d.id);
        }
        runWeek(s, random);
      }
    }
    expect(met).toContain('discount'); // its answer pays the very invoice it was about
    expect(met.size).toBeGreaterThan(10);
  });

  it('has no answer that is free of every cost except the one that gives something up', () => {
    // The first answer always costs money or time.
    for (const { id } of DILEMMAS) {
      const s = busy();
      answer(s, meet(s, id), 0);
      expect(s.extra.cost + s.extra.slots, id).toBeGreaterThan(0);
    }
  });

  it('keeps the books right whatever is answered, and puts the cost in the week', () => {
    for (let seed = 0; seed < 30; seed++) {
      const s = Object.assign(fresh(2, seed), { cash: 30_000 });
      const random = dice(seed);
      while (!s.over) {
        for (const d of unanswered(s)) answer(s, d, Math.floor(random() * ask(s, d).answers.length));
        const cost = s.extra.cost;
        const last = s.log.at(-1)?.profit;
        const week = runWeek(s, random);
        expect(week.oneOff).toBe(cost);
        if (last !== undefined) expect(week.why!.reduce((a, part) => a + part.amount, 0)).toBeCloseTo(week.profit - last, 6);
      }
      expect(s.cash).toBe(30_000 + s.log.reduce((a, w) => a + w.profit, 0) - s.invested - owed(s) + s.tax);
    }
  });

  it('brings something most weeks, and never the same thing twice in a row', () => {
    let weeks = 0;
    let some = 0;
    for (let seed = 0; seed < 40; seed++) {
      const s = Object.assign(fresh(2, seed), { cash: 40_000 });
      const random = dice(seed);
      let before: string[] = [];
      while (!s.over) {
        const ids = s.dilemmas.map((d) => d.id);
        expect(ids.filter((id) => before.includes(id))).toEqual([]);
        before = ids;
        lookAfter(s);
        weeks++;
        some += +(ids.length > 0);
        runWeek(s, random);
      }
    }
    expect(some / weeks).toBeGreaterThan(0.65);
    expect(some / weeks).toBeLessThan(0.95);
  });

  it('gives the same luck to the same answer, so that reloading the page does not help', () => {
    const say = () => { const s = busy(); return answer(s, meet(s, 'planter'), 2); };
    expect(say()).toBe(say());
  });

  it('gives a customer to the rival, whose house nobody new moves into, and can win them back', () => {
    const s = busy();
    const d = meet(s, 'poach');
    const before = customers(s);
    answer(s, d, 2);
    expect(customers(s)).toBe(before - 1);
    expect(s.rivals).toContainEqual({ home: d.home, from: d.from });
    const random = dice(8);
    for (let i = 0; i < 2; i++) {
      runWeek(s, random);
      expect(s.due.some((visit) => visit.from !== MANAGERS && placeOf(visit.home, false) === placeOf(d.home!, false))).toBe(false);
    }
    s.rivals = [{ home: d.home!, from: d.from! }];
    answer(s, meet(s, 'winback'), 0);
    expect(s.rivals).toEqual([]);
    expect(s.due).toContainEqual({ from: d.from, home: d.home, week: s.week + RULES.returnWeeks });
  });

  it('spares the pump if it was serviced', () => {
    const s = fresh(1);
    s.week = 11;
    expect(forecast(s).repair).toBe(450);
    s.serviced = true;
    expect(forecast(s).repair).toBe(0);
  });
});

describe('kraken tycoon: the coach', () => {
  const taught = (season: 1 | 2, seed: number, each: (s: State) => void = () => {}) => {
    const s = Object.assign(fresh(season, seed), { cash: season === 1 ? 3500 : 12_000 });
    s.coach.on = true;
    const random = dice(seed);
    const heard = [];
    while (!s.over) {
      for (const d of unanswered(s)) answer(s, d, 0);
      lookAfter(s);
      each(s);
      const hear = listen(s);
      heard.push(hear(runWeek(s, random)));
    }
    return { s, heard };
  };

  it('teaches every idea over a season, one a week at most, and judges each guess by what happened', () => {
    for (const season of [1, 2] as const) {
      const met = new Set<string>();
      for (let seed = 0; seed < 25; seed++) {
        const { s, heard } = taught(season, seed, (now) => {
          const one = lesson(now);
          if (!one) return;
          expect(`${one.say(now)} ${one.ask?.(now)}`.replace('undefined', one.ask ? 'undefined' : ''), one.id).not.toMatch(/undefined|NaN/);
          if (one.options) now.coach.guess = 0;
        });
        for (const h of heard) if (h) {
          expect(h.answer).toBeTruthy();
          expect(h.why).not.toMatch(/undefined|NaN|Infinity/);
          expect(h.right).toBe(h.guess === h.answer);
        }
        expect(new Set(s.coach.met).size).toBe(s.coach.met.length);
        expect(s.coach.right).toBeLessThanOrEqual(s.coach.asked);
        expect(farewell(s)).not.toMatch(/undefined|NaN/);
        s.coach.met.forEach((id) => met.add(id));
      }
      expect([...met].sort()).toEqual(LESSONS.filter((one) => one.season === season).map((one) => one.id).sort());
    }
  });

  it('asks questions with more than one possible answer', () => {
    const right = new Map<string, Set<string>>();
    for (let seed = 0; seed < 60; seed++) {
      const random = dice(seed + 500);
      const { heard } = taught(1, seed, (s) => { s.price = ([225, 275, 340] as const)[Math.floor(random() * 3)]!; s.ads = [1, 2, 0].map((n) => n + Math.floor(random() * 2)); s.care = random() < 0.5; });
      for (const h of heard) if (h) right.set(h.id, (right.get(h.id) ?? new Set()).add(h.answer));
    }
    for (const [question, answers] of right) expect(answers.size, question).toBeGreaterThan(1);
  });

  it('changes nothing in the business: the same season with and without', () => {
    const cash = (on: boolean) => {
      const s = fresh(1, 4);
      s.coach.on = on;
      const random = dice(4);
      while (!s.over) { warning(s); const hear = listen(s); hear(runWeek(s, random)); }
      return [s.cash, s.stars, s.week];
    };
    expect(cash(true)).toEqual(cash(false));
  });

  it('says nothing when it is turned off', () => {
    const s = Object.assign(fresh(1), { cash: 100, ads: [8, 8, 8] });
    expect([warning(s), lesson(s), onInvesting(s, 3000), listen(s)(runWeek(s, never))]).toEqual([null, null, null, null]);
  });

  it('warns before the expensive mistakes, and leaves a sound plan alone', () => {
    const say = (change: Partial<State>, person: Partial<State['crew'][number]> = {}) => {
      const s = Object.assign(fresh(1), change);
      s.coach.on = true;
      Object.assign(s.crew[0] ?? {}, person);
      return warning(s)?.text ?? null;
    };
    expect(say({})).toBe(null);
    expect(say({ cash: 100, ads: [8, 8, 8] })).toMatch(/empties the bank/);
    expect(say({ cash: 1500, tax: 2000 })).toMatch(/state's money/);
    expect(say({ crew: [] })).toMatch(/Nobody is driving/);
    expect(say({}, { mood: 20 })).toMatch(/about to leave/);
    expect(say({}, { mood: 20, bonus: true })).toBe(null);
    expect(say({ hours: 'over' }, { long: 2 })).toMatch(/overtime/);
    expect(say({ ads: [5, 5, 3], price: 225 })).toMatch(/more jobs than you have room for/);
  });

  it('asks about the top price the first time the truck is overbooked, and keeps asking while you try the prices', () => {
    const s = fresh(1);
    Object.assign(s.coach, { on: true, met: ['slots', 'price'] });
    Object.assign(s, { week: 4, ads: [1, 1, 0] });
    expect(lesson(s)?.id).not.toBe('full');
    s.ads = [3, 3, 2];
    for (const price of [225, 275, 340] as const) expect(lesson({ ...s, price })?.id).toBe('full');
    expect(warning(s)).toBe(null); // one voice at a time
    const one = lesson(s)!;
    const [right] = one.judge!(s, runWeek(structuredClone(s), dice(1)), s);
    const better = forecast({ ...s, price: 340, qa: true }).profit > forecast({ ...s, price: 275 }).profit;
    expect(one.options![right]).toBe(better ? 'More' : 'Less');
  });

  it('rarely interrupts an owner who is careful', () => {
    let weeks = 0;
    let warned = 0;
    for (let seed = 0; seed < 12; seed++) {
      const s = fresh(1, seed);
      s.coach.on = true;
      const random = dice(seed);
      const owner = careful();
      while (!s.over) { owner(s); weeks++; warned += +(warning(s) !== null); runWeek(s, random); }
    }
    expect(warned / weeks).toBeLessThan(0.2);
  });

  it('speaks up about a truck that leaves nothing in the bank', () => {
    const s = fresh(1);
    s.coach.on = true;
    expect(onInvesting(s, 3100)).toMatch(/two of those/);
    expect(onInvesting(Object.assign(s, { cash: 9000 }), 3100)).toBe(null);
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
    const out = rounds(places, [12, 12, 12]);
    expect(out.flat().map((stop) => stop.job).sort((a, b) => a - b)).toEqual(places.map((_, i) => i));
    expect(Math.max(...out.map((stops) => stops.length))).toBe(10);
    expect(rounds([], [12, 12])).toEqual([[], []]);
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

/** Keeps every truck driven, pays the going rate, matches the rival, and spares people who are worn out. */
function lookAfter(s: State, o: { raises?: boolean; hours?: State['hours'] } = {}) {
  while (s.crew.length < s.trucks && hire(s, applicants(s).at(-1)?.id ?? -1)) { /* the best there is */ }
  if (o.raises !== false) for (const p of s.crew) {
    if (p.offer && p.mood < 75) matchOffer(s, p.id);
    if (p.mood < 55) setWage(s, p.id, Math.max(p.wage, goingRate(s, p.skill) + RULES.raise));
    p.bonus = p.mood < 40;
  }
  s.hours = 'normal';
  const f = forecast(s);
  const low = Math.min(...s.crew.map((p) => p.mood));
  s.hours = o.hours ?? (low < 35 ? 'easy' : f.back + f.won > f.slots * 1.1 && low > 60 ? 'over' : 'normal');
}

/** Weighs every plan each week by this week's profit and what its customers should bring in later. */
function careful(o: { prices?: State['price'][]; care?: boolean[]; early?: boolean; crew?: Parameters<typeof lookAfter>[1]; say?: (s: State, d: State['dilemmas'][number]) => number } = {}): Owner {
  return (s) => {
    const two = s.season === 2;
    const weeksLeft = (two ? 26 : 16) - s.week;
    for (const d of unanswered(s)) answer(s, d, o.say?.(s, d) ?? 0);
    lookAfter(s, o.crew);
    let best = -Infinity;
    let pick: Partial<State> = {};
    for (const price of o.prices ?? [225, 275, 340]) for (const care of o.care ?? [false, true]) for (const qa of [false, true]) for (const routes of [false, true])
      for (const a of [0, 1, 2]) for (const b of [0, 1, 2]) for (const c of [0, 1, 2]) {
        const plan = { price, care, qa, routes, collect: two && (s.owed.length > 0 || c > 0), ads: [a, b, c] };
        Object.assign(s, plan);
        const f = forecast(s);
        let value = f.profit - Math.max(0, f.back + f.won - f.slots) * 60 - Math.max(0, 400 + s.tax - f.cash) * 3;
        for (const x of f.sources) {
          let later = 0;
          for (let i = 1; i <= Math.floor(weeksLeft / 3); i++) later += x.renew ** i;
          value += (x.back + x.won) * Math.min(1, f.slots / (f.back + f.won || 1)) * later * (x.price - x.pay - x.soap - 20) * 0.75;
        }
        if (qa && s.stars < 4.7) value += 150;
        if (!qa && price === 340 && s.stars < 4.6) value -= 200;
        if (value > best) [best, pick] = [value, plan];
      }
    Object.assign(s, pick);
    if (!o.early && s.week <= 3) s.care = false; // nobody is due back yet
    const f = forecast(s);
    const mine = s.cash - s.tax; // the state's money is not for trucks
    const busy = f.back + f.won > f.slots * (two ? 1.05 : 0.9);
    const needed = two && s.trucks < 2 && weeksLeft < 6;
    if ((needed || (busy && weeksLeft >= 7)) && s.trucks < (two && mine > 12000 ? 3 : 2) && mine >= 3500 + (two ? 3500 : 600)) invest(s, 'truck');
    if (two && weeksLeft > 10 && mine > 5300) invest(s, 'auto');
    if (two && weeksLeft > 10 && mine > 4700 && s.trucks > 1) invest(s, 'training');
  };
}

function play(season: 1 | 2, owner: Owner, seasons = 60) {
  const out = { won: 0, broke: 0, cash: 0, weeksAt: { 225: 0, 275: 0, 340: 0 }, weeks: 0, quits: 0 };
  for (let i = 0; i < seasons; i++) {
    const s = fresh(season, i);
    const random = dice(i * 7919 + season);
    while (!s.over) {
      owner(s);
      out.weeksAt[s.price]++;
      out.weeks++;
      out.quits += runWeek(s, random).quit.length / seasons;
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

  it('lets a person with a few good habits win season 1, and not one who never touches the price or the fleet', () => {
    // Plays by rules of thumb, not by weighing every plan: this is what the first season should be judged by.
    const person = (o: { top?: boolean; truck?: boolean }): Owner => (s) => {
      for (const d of unanswered(s)) answer(s, d, 0);
      if (s.crew.length < s.trucks) hire(s, applicants(s).at(-1)?.id ?? -1);
      for (const p of s.crew) if (p.mood < 55) setWage(s, p.id, Math.max(p.wage, goingRate(s, p.skill) + RULES.raise));
      Object.assign(s, { price: 275, ads: [1, 1, 1], care: s.due.filter((d) => d.week === s.week).length >= 3 });
      let f = forecast(s);
      s.routes = f.back + f.won >= 9;
      f = forecast(s);
      const full = f.back + f.won > f.slots;
      if (o.top && full) s.price = 340;
      s.qa = s.price === 340 || (!!o.top && s.stars < 4.55);
      f = forecast(s);
      if (o.truck && s.week <= 10 && s.trucks < 2 && f.back + f.won > f.slots && yours(s) >= 5000) invest(s, 'truck');
    };
    expect(play(1, person({}), 150).won).toBeLessThan(0.1);
    const top = play(1, person({ top: true }), 150).won;
    expect(top).toBeGreaterThan(0.5);
    expect(play(1, person({ top: true, truck: true }), 150).won).toBeGreaterThan(top);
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

  it('makes people worth looking after: never a raise, or overtime every week, costs the season', () => {
    const good = play(2, careful());
    for (const crew of [{ raises: false }, { hours: 'over' }] as const) {
      const bad = play(2, careful({ crew }));
      expect(good.cash, JSON.stringify(crew)).toBeGreaterThan(bad.cash * 1.1);
      expect(good.quits, JSON.stringify(crew)).toBeLessThan(bad.quits);
    }
  }, 30_000);

  it('makes the dilemmas matter: shrugging every one of them off costs the season', () => {
    const shrugs = play(2, careful({ say: (s, d) => ask(s, d).answers.length - 1 }));
    for (const say of [() => 0, () => 1]) expect(play(2, careful({ say })).won).toBeGreaterThan(shrugs.won + 0.15);
  }, 30_000);

  it('lets season 2 sink a plan that won season 1, and a careful owner get through', () => {
    const premium: Owner = (s) => {
      for (const d of unanswered(s)) answer(s, d, 0);
      Object.assign(s, { price: 340, care: true, qa: true, collect: s.season === 2, ads: [2, 2, 1] });
      if (s.trucks < 2 && s.cash >= 5000) invest(s, 'truck');
      lookAfter(s);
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
