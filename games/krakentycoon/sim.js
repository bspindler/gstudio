// The rules of Kraken Tycoon, and nothing else: no page, no clock, no Math.random. Chance comes in as
// `random`, so a test can play a thousand seasons and get the same answer each time.
//
// A turn is a week. Leads roll for a sale, past customers roll for a return three weeks after each visit, the
// crews do what they have room for, and the money follows.
import { PLACES, TOWN, YARD, lengthOf, placeOf, rounds, route } from './town.js';

export const PRICES = [225, 275, 340];

// Where customers come from. `price` is what each price does to the close rate: bargain hunters answer a door
// hanger, and someone sent by a neighbour hardly asks what it costs.
export const CHANNELS = [
  { id: 'search', name: 'Search ads', cost: 150, leads: 5, close: 0.5, renew: 0.4, price: { 225: 1.45, 275: 1, 340: 0.45 } },
  { id: 'hangers', name: 'Door hangers', cost: 100, leads: 6, close: 0.28, renew: 0.3, price: { 225: 2, 275: 1, 340: 0.25 } },
  { id: 'managers', name: 'Property managers', cost: 200, leads: 3, close: 0.55, renew: 0.66, price: { 225: 1.3, 275: 1, 340: 0.5 } },
  { id: 'referrals', name: 'Referrals', cost: 0, leads: 2, close: 0.65, renew: 0.5, price: { 225: 1.15, 275: 1, 340: 0.82 } },
];
export const REFERRALS = 3;
export const HANGERS = 1;
export const MANAGERS = 2;

export const RULES = {
  // What a job costs to do, on top of a crew's weekly pay. The value job is the basic wash: less time, less soap.
  job: { 225: { pay: 65, soap: 20 }, 275: { pay: 80, soap: 30 }, 340: { pay: 80, soap: 30 } },
  // Fuel and wear, by the miles the trucks really drive. A metre on the map is 0.3 miles.
  miles: { perMetre: 0.3, cost: 1.75 },
  // Planned rounds: each truck keeps to one side of town and drives door to door, which leaves time for one more job.
  routes: { cost: 90, slots: 1 },
  // Sales tax goes on top of every bill. It is never yours: it sits in the bank until the state wants it.
  tax: { rate: 0.08, every: 4 },
  // Season 2's property managers sign contracts: a bigger bill, a bigger job, paid weeks later.
  contract: { extra: 155, pay: 55, soap: 25, paidIn: 4, paidInWithCollections: 2 },
  // Each campaign after the first on one channel reaches fewer new people than the one before.
  campaignFade: 0.8,
  // New leads a week for each customer who is still with you.
  referralsPerCustomer: 0.09,
  // What a price does to the chance a customer comes back.
  renewByPrice: { 225: 0.1, 275: 0, 340: -0.14 },
  // While the rival is in town it takes new work from you, and calls your customers too.
  rival: { close: { 225: 1, 275: 0.75, 340: 0.45 }, poach: { 225: 0, 275: 0.08, 340: 0.2 } },
  care: { cost: 110, renew: 0.24 },
  qa: { cost: 110, renew: 0.06, stars: 0.07 },
  collect: { cost: 90 },
  slots: 12,
  // A premium customer expects premium work: without quality checks the reviews slip.
  premiumStars: -0.045,
  weekStars: 0.025,
  fullStars: -0.04,
  missedStars: -0.018,
  returnWeeks: 3,
  branch: { leads: 3, cost: 180 },
  auto: 0.06,
  training: { soap: 6, slots: 1 },
};

export const SEASONS = {
  1: { name: 'First truck', weeks: 16, cash: 3500, goal: 15000, trucks: 1, office: 120, pay: 430, insurance: 70, ads: [1, 1, 0] },
  2: { name: 'Cash crunch', weeks: 26, cash: 8500, goal: 30000, trucks: 2, office: 140, pay: 710, insurance: 150, ads: [1, 1, 1] },
};
/** What one more crew adds to every week, busy or not. */
export const crewCost = (season) => SEASONS[season].pay + SEASONS[season].insurance;
export const STAR_GOAL = 4.5;

export const INVESTMENTS = [
  { id: 'crew', name: 'Hire a crew and truck', cost: 3500 },
  { id: 'training', name: 'Train all crews', cost: 1200 },
  { id: 'auto', name: 'Service Velocity', cost: 1800 },
  { id: 'branch', name: 'Open Seattle', cost: 2400 },
  { id: 'rival', name: 'Take over a local competitor', cost: 5500 },
];
export const MAX_TRUCKS = 5;

const clamp = (x, low, high) => Math.max(low, Math.min(high, x));
const sum = (list) => list.reduce((a, b) => a + b, 0);
const taxOn = (price) => Math.round(price * RULES.tax.rate);

// Each customer has a number, `home`, which the map makes a house. `homes` is where the search for a free one starts.
// `last` is what the week before looked like, kept so that explain() can say what changed.
export function fresh(season) {
  const start = SEASONS[season];
  return {
    v: 3, season, week: 1, cash: start.cash, stars: 4.5, trucks: 1, ads: [...start.ads], price: 275,
    care: false, qa: false, collect: false, routes: false, tax: 0, last: null, training: 0, auto: false, branch: 0, takenOver: false,
    due: [], owed: [], log: [], homes: 0, xp: 0, medals: [], invested: 0, over: false,
    channels: CHANNELS.map(() => ({ spent: 0, leads: 0, won: 0, due: 0, back: 0, gross: 0 })),
  };
}

export const rules = (s) => SEASONS[s.season];
export const owed = (s) => sum(s.owed.map((bill) => bill.amount));
export const total = (s, key) => sum(s.channels.map((c) => c[key]));
/** Customers still with you: each is waiting for their next visit. */
export const customers = (s) => s.due.length;
/** The money in the bank that is really yours: what you hold for the state is not. */
export const yours = (s) => s.cash - s.tax;
export const hasWon = (s) => yours(s) >= rules(s).goal && s.stars >= STAR_GOAL && s.trucks >= rules(s).trucks;

/** What is going on outside the business in a given week. */
export function conditions(season, week) {
  const two = season === 2;
  return {
    winter: two && week >= 19,
    rival: two && week >= 7 && week % 6 < 3,
    rain: week === 3 || (two && week === 15),
    rush: week === 5 || (two && week === 13),
    repair: week === 11 ? 450 : 0,
    referral: week === 7,
  };
}

function leadsFrom(s, i, now) {
  const channel = CHANNELS[i];
  let leads;
  if (i === REFERRALS) {
    leads = channel.leads + (s.stars - 4.5) * 3 + customers(s) * RULES.referralsPerCustomer + s.branch * RULES.branch.leads + (now.referral ? 4 : 0);
  } else {
    const each = channel.leads + (i === 0 && now.rush ? 2 : 0);
    leads = each * (1 - RULES.campaignFade ** s.ads[i]) / (1 - RULES.campaignFade);
  }
  // Nobody has their drive washed in the snow. Managed buildings still need the work.
  if (now.winter && !(s.season === 2 && i === MANAGERS)) leads *= 0.5;
  return Math.max(0, Math.round(leads));
}

/** Miles driven for a week's jobs, by the same rounds the map shows. */
function milesFor(jobs, trucks, planned) {
  const places = jobs.map((job) => PLACES[placeOf(job.home, job.from === MANAGERS)]);
  return RULES.miles.perMetre * sum(rounds(places, trucks, planned).map((stops) => {
    const doors = [YARD.door, ...stops.map((stop) => stop.place.door), YARD.door];
    return sum(doors.slice(1).map((door, i) => lengthOf(route(doors[i], door))));
  }));
}
/** About how far that will be, before anyone knows who says yes. Measured on the town: planned rounds get shorter
 *  per job as they fill up, and unplanned ones never do. */
const likelyMiles = (jobs, trucks, planned) => RULES.miles.perMetre * (planned ? Math.min(45 * jobs, (70 + 13 * trucks) * Math.sqrt(jobs)) : 45 * jobs);

/** The week's income statement, top to bottom. Sales tax is not in it, because it is not income. */
function statement({ sales, pay, soap, fuel, ads, services, insurance, office, repair }) {
  const cogs = pay + soap + fuel;
  const overhead = ads + services + insurance + office + repair;
  return { sales, pay, soap, fuel, cogs, gross: sales - cogs, ads, services, insurance, office, repair, overhead, profit: sales - cogs - overhead };
}

/** What this week looks like with the plan as it stands: the page shows it, and runWeek() plays it. */
export function forecast(s) {
  const now = conditions(s.season, s.week);
  const start = rules(s);
  const slots = s.trucks * (RULES.slots + s.training * RULES.training.slots + (s.routes ? RULES.routes.slots : 0) - (now.rain ? 2 : 0));
  const due = s.due.filter((d) => d.week === s.week);
  const incoming = sum(s.owed.filter((bill) => bill.week === s.week).map((bill) => bill.amount));
  const weekly = {
    ads: sum(s.ads.map((n, i) => n * CHANNELS[i].cost)),
    services: (s.care ? RULES.care.cost : 0) + (s.qa ? RULES.qa.cost : 0) + (s.collect ? RULES.collect.cost : 0) + (s.routes ? RULES.routes.cost * s.trucks : 0),
    insurance: start.insurance * s.trucks,
    office: start.office + s.branch * RULES.branch.cost,
    repair: now.repair,
  };
  const basePay = start.pay * s.trucks;

  const sources = CHANNELS.map((channel, i) => {
    const contract = s.season === 2 && i === MANAGERS;
    const price = s.price + (contract ? RULES.contract.extra : 0);
    const pay = RULES.job[s.price].pay + (contract ? RULES.contract.pay : 0);
    const soap = RULES.job[s.price].soap + (contract ? RULES.contract.soap : 0) - s.training * RULES.training.soap;
    const leads = leadsFrom(s, i, now);
    let close = channel.close * channel.price[s.price] + (s.stars - 4.5) * 0.12 + (s.auto ? RULES.auto : 0);
    // A rival is cheaper than you all over town. The more you charge, the more that costs you.
    if (now.rival) close *= i === REFERRALS ? 0.95 : RULES.rival.close[s.price];
    close = clamp(close, 0.03, 0.95);
    const renew = clamp(
      channel.renew + RULES.renewByPrice[s.price] + (s.care ? RULES.care.renew : 0) + (s.qa ? RULES.qa.renew : 0) + (s.stars - 4.5) * 0.1
        - (now.rival ? RULES.rival.poach[s.price] : 0),
      0.05, 0.95,
    );
    return { name: channel.name, contract, price, pay, soap, leads, close, renew, back: due.filter((d) => d.from === i).length * renew, won: leads * close };
  });

  const back = sum(sources.map((x) => x.back));
  const won = sum(sources.map((x) => x.won));
  const jobs = Math.min(slots, back + won);
  const work = { sales: 0, pay: basePay, soap: 0, fuel: likelyMiles(jobs, s.trucks, s.routes) * RULES.miles.cost };
  let onCredit = 0;
  let taxed = 0;
  for (const x of sources) {
    const done = x.back * Math.min(1, slots / (back || 1)) + x.won * clamp((slots - back) / (won || 1), 0, 1);
    work.sales += done * x.price;
    work.pay += done * x.pay;
    work.soap += done * x.soap;
    taxed += done * taxOn(x.price);
    if (x.contract) onCredit += done * (x.price + taxOn(x.price));
  }
  const taxDue = s.week % RULES.tax.every === 0 ? s.tax + taxed : 0;
  const books = statement({ ...work, ...weekly });
  return {
    ...books, now, sources, slots, due, incoming, weekly, basePay, back, won, jobs, onCredit, taxed, taxDue,
    cash: s.cash + books.profit - onCredit + incoming + taxed - taxDue,
  };
}

// What explain() needs to play last week's plan again.
const PLAN = ['season', 'week', 'due', 'price', 'ads', 'care', 'qa', 'collect', 'routes', 'trucks', 'training', 'auto', 'branch', 'stars'];
const planOf = (s) => ({ ...Object.fromEntries(PLAN.map((key) => [key, s[key]])), ads: [...s.ads], due: s.due.map((d) => ({ ...d })) });

/** Why this week's profit was not last week's: starts from last week, changes one thing at a time to this week's, and
 *  says what each was worth. What the forecast cannot explain is luck. The parts add up to the whole difference. */
function explain(last, plan, profit, expected) {
  const parts = [];
  const mix = { ...last.plan, owed: [], cash: 0, tax: 0 };
  let at = last.expected;
  const change = (id, next) => {
    Object.assign(mix, next);
    const then = forecast(mix).profit;
    parts.push({ id, amount: then - at });
    at = then;
  };
  const only = (...keys) => Object.fromEntries(keys.map((key) => [key, plan[key]]));
  change('regulars', { due: plan.due.map((d) => ({ ...d, week: d.week - plan.week + last.plan.week })) });
  change('town', only('week', 'due'));
  change('price', only('price'));
  change('ads', only('ads'));
  change('services', only('care', 'qa', 'collect', 'routes'));
  change('growth', only('trucks', 'training', 'auto', 'branch'));
  change('stars', only('stars'));
  parts.push({ id: 'luck', amount: (profit - expected) - (last.profit - last.expected) });
  return parts.sort((a, b) => Math.abs(b.amount) - Math.abs(a.amount));
}

/** A free home for a new customer. Door hangers go to the streets you already work; anyone else can live anywhere. */
function moveIn(s, from, taken) {
  const managed = from === MANAGERS;
  const count = (managed ? TOWN.buildings : TOWN.houses).length;
  const free = (home) => !taken.has(placeOf(home, managed));
  let home = -1;
  if (from === HANGERS) {
    const doors = taken.size ? [...taken].map((i) => PLACES[i].door) : [YARD.door];
    let near = Infinity;
    for (let i = 0; i < count; i++) {
      if (!free(i)) continue;
      const far = Math.min(...doors.map((door) => lengthOf(route(door, PLACES[i].door))));
      if (far < near) [near, home] = [far, i];
    }
  } else {
    for (let n = 0; n < count && home < 0; n++) {
      const i = s.homes++ % count;
      if (free(i)) home = i;
    }
  }
  // A full town: two customers share a building, or a street corner.
  if (home < 0) home = s.homes++ % count;
  taken.add(placeOf(home, managed));
  return home;
}

function shuffle(list, random) {
  for (let i = list.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [list[i], list[j]] = [list[j], list[i]];
  }
  return list;
}

/** Plays the week on `s` and returns what happened: each job, each booking turned away, and the money. */
export function runWeek(s, random) {
  const f = forecast(s);
  const plan = planOf(s);
  const cashBefore = s.cash;
  const taken = new Set(s.due.map((d) => placeOf(d.home, d.from === MANAGERS)));
  s.owed = s.owed.filter((bill) => bill.week !== s.week);
  s.due = s.due.filter((d) => d.week !== s.week);
  const back = [];
  const won = [];
  const left = [];
  for (const { from, home } of f.due) {
    s.channels[from].due++;
    if (random() < f.sources[from].renew) back.push({ from, home, again: true });
    else left.push({ from, home });
  }
  f.sources.forEach((x, i) => {
    s.channels[i].spent += (s.ads[i] ?? 0) * CHANNELS[i].cost;
    s.channels[i].leads += x.leads;
    for (let n = 0; n < x.leads; n++) if (random() < x.close) won.push({ from: i, home: moveIn(s, i, taken), again: false });
  });
  // Past customers are booked first.
  const booked = [...shuffle(back, random), ...shuffle(won, random)];
  const jobs = booked.slice(0, f.slots);
  const missed = booked.slice(f.slots);
  const miles = milesFor(jobs, s.trucks, s.routes);
  const work = { sales: 0, pay: f.basePay, soap: 0, fuel: Math.round(miles * RULES.miles.cost) };
  const shared = jobs.length ? (work.pay + work.fuel) / jobs.length : 0;
  let credit = 0;
  let taxed = 0;
  for (const job of jobs) {
    const x = f.sources[job.from];
    const c = s.channels[job.from];
    c[job.again ? 'back' : 'won']++;
    // Each job carries its share of the crews' weekly pay and the fuel.
    c.gross += x.price - x.pay - x.soap - shared;
    job.price = x.price;
    work.sales += x.price;
    work.pay += x.pay;
    work.soap += x.soap;
    taxed += taxOn(x.price);
    if (x.contract) credit += x.price + taxOn(x.price);
    s.due.push({ from: job.from, home: job.home, week: s.week + RULES.returnWeeks });
  }
  if (credit) {
    const { paidIn, paidInWithCollections } = RULES.contract;
    s.owed.push({ week: s.week + (s.collect ? paidInWithCollections : paidIn), amount: credit });
  }
  const books = statement({ ...work, ...f.weekly });
  // The state wants its share of every bill, paid yet or not.
  s.tax += taxed;
  const taxPaid = s.week % RULES.tax.every === 0 ? s.tax : 0;
  s.tax -= taxPaid;
  s.cash += books.profit - credit + f.incoming + taxed - taxPaid;
  const why = s.last && explain(s.last, plan, books.profit, f.profit);
  const before = s.last && { profit: s.last.profit, price: s.last.plan.price, ads: s.last.ads, dueBack: s.last.dueBack };
  s.last = { plan, expected: f.profit, profit: books.profit, ads: books.ads, dueBack: f.due.length };

  let stars = missed.length * RULES.missedStars;
  if (jobs.length) {
    stars += RULES.weekStars + (s.qa ? RULES.qa.stars : 0) + (jobs.length === f.slots ? RULES.fullStars : 0);
    if (s.price === 340 && !s.qa) stars += RULES.premiumStars;
  }
  s.stars = clamp(s.stars + stars, 2, 5);

  const again = jobs.filter((job) => job.again).length;
  const result = {
    ...books, week: s.week, jobs, missed, left, again, won: jobs.length - again, lost: missed.length, dueBack: f.due.length,
    slots: f.slots, likely: f.back + f.won, now: f.now, price: s.price, planned: s.routes, miles, credit, incoming: f.incoming, taxed, taxPaid, why, before,
    cash: s.cash, change: s.cash - cashBefore, stars: s.stars, medals: [],
  };
  s.log.push({ week: s.week, profit: books.profit, sales: books.sales, gross: books.gross, won: result.won, again, lost: result.lost, cash: s.cash });
  s.week++;
  s.over = s.cash < 0 || s.week > rules(s).weeks;
  s.xp += 3 * (jobs.length + again);
  for (const medal of MEDALS) {
    if (s.medals.includes(medal.id) || !medal.earned(s, result)) continue;
    s.medals.push(medal.id);
    result.medals.push(medal.id);
    s.xp += 100;
  }
  return result;
}

export const MEDALS = [
  { id: 'first', name: 'First sale', how: 'Win a customer', earned: (s) => total(s, 'won') > 0 },
  { id: 'returns', name: 'Ten returns', how: '10 repeat jobs', earned: (s) => total(s, 'back') >= 10 },
  { id: 'four', name: 'Four figures', how: '$1,000 profit in a week', earned: (s, r) => r.profit >= 1000 },
  { id: 'legend', name: 'Local legend', how: '4.9 stars', earned: (s) => s.stars >= 4.9 },
  { id: 'fleet', name: 'Fleet boss', how: '2 crews', earned: (s) => s.trucks >= 2 },
  { id: 'collector', name: 'Cash collector', how: '$2,000 collected in one week of season 2', earned: (s, r) => r.incoming >= 2000 },
  { id: 'loyal', name: 'Loyal following', how: '70% of customers kept, over 20 or more', earned: (s) => total(s, 'due') >= 20 && total(s, 'back') / total(s, 'due') >= 0.7 },
  { id: 'tycoon', name: 'Tycoon', how: 'Win a season', earned: (s) => s.over && hasWon(s) },
];

/** Why an investment cannot be made now, or '' when it can. */
export function blocked(s, id) {
  const { cost } = INVESTMENTS.find((x) => x.id === id);
  if (s.over) return 'Season over';
  if (s.season === 1 && id !== 'crew') return 'Season 2';
  const full = s.trucks >= MAX_TRUCKS;
  if ({ crew: full, training: s.training >= 2, auto: s.auto, branch: s.branch > 0, rival: s.takenOver || full }[id]) return 'Done';
  return s.cash < cost ? 'Not enough cash' : '';
}

export function invest(s, id) {
  if (blocked(s, id)) return false;
  const { cost } = INVESTMENTS.find((x) => x.id === id);
  s.cash -= cost;
  s.invested += cost;
  if (id === 'crew' || id === 'rival') s.trucks++;
  if (id === 'training') s.training++;
  if (id === 'auto') s.auto = true;
  if (id === 'branch') s.branch = 1;
  if (id === 'rival') {
    s.takenOver = true;
    const taken = new Set(s.due.map((d) => placeOf(d.home, d.from === MANAGERS)));
    for (let i = 0; i < 12; i++) s.due.push({ from: MANAGERS, home: moveIn(s, MANAGERS, taken), week: s.week + (i % RULES.returnWeeks) });
  }
  return true;
}
