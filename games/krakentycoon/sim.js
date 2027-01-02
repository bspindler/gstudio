// The rules of Kraken Tycoon, and nothing else: no page, no clock, no Math.random. Chance comes in as
// `random`, so a test can play a thousand seasons and get the same answer each time.
//
// A turn is a week. Leads roll for a sale, past customers roll for a return three weeks after each visit, the
// crews do what they have room for, and the money follows.
import { DILEMMAS, dilemma } from './dilemmas.js';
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
  rival: { close: { 225: 1, 275: 0.75, 340: 0.3 }, poach: { 225: 0, 275: 0.08, 340: 0.3 } },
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
  // How hard the week is: jobs more or fewer for each person, and what an hour past normal costs on top.
  hours: { easy: -3, normal: 0, over: 3 },
  overtime: 90,
  hire: { cost: 400, slowWeeks: 3, slow: 3 },
  // When someone walks out, the others wonder whether they should, and their customers notice.
  quit: { mood: -8, stars: -0.06 },
  raise: 40,
  bonus: { cost: 150, mood: 10 },
  // Good people cost more everywhere: what the going rate adds for each point of skill above 2.
  skill: { rate: 0.08, aWeek: 0.08, stars: 0.01, max: 5 },
  // Below `sick` they start calling out; below `leaving` they are looking for other work; at `loyal` a rival cannot have them.
  mood: { start: 70, sick: 40, leaving: 30, loyal: 70, sickOdds: 0.25, leaveOdds: 0.5, sickSlots: 4, grumpyStars: -0.02 },
  // How many weeks in a hundred bring a dilemma, and how many of those bring two; and how long until the same one may return.
  dilemmas: { weeks: 85, two: 25, rest: 5 },
  // Of the customers who leave while the rival is in town, how many go to it.
  taken: 0.6,
  offer: { odds: 0.35, more: 1.12 },
  training: { soap: 6, slots: 1 },
};

export const SEASONS = {
  1: { name: 'First truck', weeks: 16, cash: 3500, goal: 15000, trucks: 1, office: 120, pay: 430, insurance: 70, ads: [1, 1, 0] },
  2: { name: 'Cash crunch', weeks: 26, cash: 8500, goal: 30000, trucks: 2, office: 140, pay: 590, insurance: 110, ads: [1, 1, 1] },
};
/** What one more crew adds to every week, busy or not. */
export const crewCost = (season) => SEASONS[season].pay + SEASONS[season].insurance;
export const STAR_GOAL = 4.5;

export const INVESTMENTS = [
  { id: 'truck', name: 'Add a truck', cost: 3100 },
  { id: 'training', name: 'Train everyone', cost: 1200 },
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
export function fresh(season, seed = 1) {
  const start = SEASONS[season];
  return {
    v: 6, seed, season, crew: [starter(season, seed)], hours: 'normal', week: 1, cash: start.cash, stars: 4.5, trucks: 1, ads: [...start.ads], price: 275,
    care: false, qa: false, collect: false, routes: false, tax: 0, last: null, training: 0, auto: false, branch: 0, takenOver: false,
    due: [], owed: [], log: [], homes: 0, xp: 0, medals: [], invested: 0, over: false, hired: [],
    extra: { cost: 0, sales: 0, slots: 0 }, premium: 0, serviced: false, dilemmas: [], met: {}, rivals: [], quits: 0,
    coach: { on: false, met: [], guess: null, asked: 0, right: 0 },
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
function milesFor(shares) {
  return RULES.miles.perMetre * sum(shares.map((stops) => {
    const doors = [YARD.door, ...stops.map((stop) => stop.place.door), YARD.door];
    return sum(doors.slice(1).map((door, i) => lengthOf(route(doors[i], door))));
  }));
}
/** About how far that will be, before anyone knows who says yes. Measured on the town: planned rounds get shorter
 *  per job as they fill up, and unplanned ones never do. */
const likelyMiles = (jobs, trucks, planned) => RULES.miles.perMetre * (planned ? Math.min(45 * jobs, (70 + 13 * trucks) * Math.sqrt(jobs)) : 45 * jobs);

/** The week's income statement, top to bottom. Sales tax is not in it, because it is not income. */
function statement({ sales, pay, soap, fuel, ads, services, insurance, office, repair, oneOff }) {
  const cogs = pay + soap + fuel;
  const overhead = ads + services + insurance + office + repair + oneOff;
  return { sales, pay, soap, fuel, cogs, gross: sales - cogs, ads, services, insurance, office, repair, oneOff, overhead, profit: sales - cogs - overhead };
}

/** What this week looks like with the plan as it stands: the page shows it, and runWeek() plays it. */
export function forecast(s) {
  const now = conditions(s.season, s.week);
  if (s.serviced) now.repair = 0;
  const start = rules(s);
  const rooms = without(s.crew.map((p) => roomOf(s, p, now)), s.extra.slots);
  const slots = sum(rooms);
  const normal = Math.max(0, sum(s.crew.map((p) => roomOf(s, p, now, 'normal'))) - s.extra.slots);
  const due = s.due.filter((d) => d.week === s.week);
  const incoming = sum(s.owed.filter((bill) => bill.week === s.week).map((bill) => bill.amount));
  const weekly = {
    ads: sum(s.ads.map((n, i) => n * CHANNELS[i].cost)),
    services: (s.care ? RULES.care.cost : 0) + (s.qa ? RULES.qa.cost : 0) + (s.collect ? RULES.collect.cost : 0) + (s.routes ? RULES.routes.cost * s.crew.length : 0),
    insurance: start.insurance * s.trucks + s.premium,
    office: start.office + s.branch * RULES.branch.cost,
    repair: now.repair,
    oneOff: s.extra.cost,
  };
  const basePay = sum(s.crew.map((p) => p.wage + (p.bonus ? RULES.bonus.cost : 0)));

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
  const work = { sales: s.extra.sales, pay: basePay + Math.max(0, jobs - normal) * RULES.overtime, soap: 0, fuel: likelyMiles(jobs, s.crew.length, s.routes) * RULES.miles.cost };
  let onCredit = 0;
  let taxed = taxOn(s.extra.sales);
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
    ...books, now, sources, slots, rooms, normal, due, incoming, weekly, basePay, back, won, jobs, onCredit, taxed, taxDue,
    cash: s.cash + books.profit - onCredit + incoming + taxed - taxDue,
  };
}

// ---- the people ----
const NAMES = ['Dana', 'Marcus', 'Priya', 'Luis', 'Tess', 'Andre', 'Mei', 'Omar', 'Rosa', 'Cole', 'Nia', 'Viktor', 'June', 'Hector', 'Amara', 'Sam', 'Ingrid', 'Theo', 'Kiri', 'Wade', 'Lena', 'Malik', 'Noor', 'Gus'];
// The same town for the same seed: who applies is settled by the week, so looking twice changes nothing.
const hash = (...xs) => {
  let h = 2166136261;
  for (const x of xs) h = Math.imul(h ^ x, 16777619) ^ (h >>> 13);
  return (h ^ (h >>> 16)) >>> 0;
};
const person = (id, name, skill, wage, mood = RULES.mood.start) => ({ id, name, skill, wage, floor: wage, mood, weeks: 0, bonus: false, out: false, offer: 0, long: 0, last: null });
function starter(season, seed) {
  return { ...person(0, NAMES[hash(seed, 99) % NAMES.length], 2, SEASONS[season].pay), weeks: RULES.hire.slowWeeks };
}
/** What someone this good is paid around town. */
export const goingRate = (s, skill) => Math.round((rules(s).pay * (1 + RULES.skill.rate * (skill - 2))) / 10) * 10;

/** The three people looking for work this week. Nobody great is ever among them: great is something you grow. */
export function applicants(s) {
  const names = NAMES.filter((name) => !s.crew.some((p) => p.name === name));
  const first = hash(s.seed, s.week, 7) % names.length;
  return [0, 1, 2].map((k) => {
    const h = hash(s.seed, s.week, k);
    const skill = [1, 1.5, 2][k] + (h % 5) / 10;
    return person(s.week * 10 + k, names[(first + k * 5) % names.length], skill, goingRate(s, skill) + ((h >>> 4) % 4) * 10);
  }).filter((p) => !s.hired.includes(p.id));
}
export function hire(s, id) {
  const who = applicants(s).find((p) => p.id === id);
  if (!who || s.over || s.crew.length >= s.trucks || s.cash < RULES.hire.cost) return false;
  s.cash -= RULES.hire.cost;
  s.invested += RULES.hire.cost;
  s.crew.push(who);
  s.hired.push(id);
  return true;
}
/** Changes someone's pay. It can go up, and back to where the week began: nobody takes a pay cut. */
export function setWage(s, id, wage) {
  const who = s.crew.find((p) => p.id === id);
  who.wage = Math.max(who.floor, wage);
}
/** Pays what the rival offered. */
export function matchOffer(s, id) {
  const who = s.crew.find((p) => p.id === id);
  who.wage = Math.max(who.wage, who.offer);
}

/** How many jobs someone can do this week. */
function roomOf(s, p, now, hours = s.hours) {
  return Math.max(1, RULES.slots + Math.floor(p.skill) - 2 + s.training * RULES.training.slots + (s.routes ? RULES.routes.slots : 0) + RULES.hours[hours]
    - (now.rain ? 2 : 0) - (p.weeks < RULES.hire.slowWeeks ? RULES.hire.slow : 0) - (p.out ? RULES.mood.sickSlots : 0));
}
/** What a week does to someone's mood: their pay against the going rate, and how full their days were. One long week
 *  is a favor. Each one after it in a row wears harder, and no raise makes up for that. */
function feel(s, p, jobs, normal) {
  const load = jobs / normal;
  return {
    pay: clamp(Math.round((p.wage / goingRate(s, p.skill) - 1) * 45), -8, 4),
    work: load > 1 ? -6 - 5 * p.long : load > 0.85 ? -3 : load > 0.6 ? 2 : 4,
    bonus: p.bonus ? RULES.bonus.mood : 0,
  };
}
/** Who leaves at the end of the week, and why. Anyone who goes was warned about when the week was planned. */
function peopleAfter(s, loads, normals, now, random) {
  const quit = [];
  const { mood, offer, skill } = RULES;
  s.crew = s.crew.filter((p, i) => {
    const felt = feel(s, p, loads[i], normals[i]);
    const warned = p.mood < mood.leaving;
    const offered = p.offer > p.wage;
    p.last = { jobs: loads[i], room: normals[i], ...felt };
    p.mood = clamp(p.mood + felt.pay + felt.work + felt.bonus, 0, 100);
    if (offered && p.mood < mood.loyal) {
      quit.push({ name: p.name, why: 'rival' });
      return false;
    }
    if (warned && p.mood < mood.leaving && random() < mood.leaveOdds) {
      quit.push({ name: p.name, why: felt.pay < felt.work ? 'pay' : 'work' });
      return false;
    }
    if (loads[i]) p.skill = Math.min(skill.max, p.skill + skill.aWeek);
    Object.assign(p, { weeks: p.weeks + 1, long: loads[i] > normals[i] ? p.long + 1 : 0, bonus: false, offer: 0, floor: p.wage, out: p.mood < mood.sick && random() < mood.sickOdds });
    return true;
  });
  for (const p of s.crew) p.mood = Math.max(0, p.mood + quit.length * RULES.quit.mood);
  s.stars = clamp(s.stars + quit.length * RULES.quit.stars, 2, 5);
  const best = s.crew.reduce((a, p) => (!a || p.skill > a.skill ? p : a), null);
  if (now.rival && best && random() < offer.odds) best.offer = Math.round((best.wage * offer.more) / 10) * 10;
  return quit;
}

/** The crew's room with some of it given to something else, taken from whoever has the most. */
function without(rooms, slots) {
  const out = [...rooms];
  for (let n = Math.min(slots, sum(out)); n > 0; n--) out[out.indexOf(Math.max(...out))]--;
  return out;
}

// ---- dilemmas ----
// What dilemmas.js may do to the business, for one dilemma. Its luck is settled by the week, not by trying again.
function lend(s, d) {
  const same = (visit) => visit.home === d.home && visit.from === d.from;
  return {
    lucky: (percent) => hash(s.seed, s.week, d.id.length, d.id.charCodeAt(1)) % 100 < percent,
    person: (id) => s.crew.find((p) => p.id === id),
    jobCost: () => RULES.job[s.price].pay + RULES.job[s.price].soap,
    leave(visit, toRival = false) {
      s.due = s.due.filter((one) => one.home !== visit.home || one.from !== visit.from);
      if (toRival) s.rivals.push({ home: visit.home, from: visit.from });
    },
    newRegulars(count) {
      const taken = takenPlaces(s);
      for (let i = 0; i < count; i++) s.due.push({ from: REFERRALS, home: moveIn(s, HANGERS, taken), week: s.week + RULES.returnWeeks });
    },
    winBack() {
      s.rivals = s.rivals.filter((visit) => !same(visit));
      s.due.push({ from: d.from, home: d.home, week: s.week + RULES.returnWeeks });
    },
    forget() { s.rivals = s.rivals.filter((visit) => !same(visit)); },
  };
}
/** What the page shows for a dilemma: its words, and the answers with what each costs. Once it is answered the words
 *  are kept, because the answer may have changed what they were about. */
export function ask(s, d) {
  if (d.asked) return d.asked;
  const one = dilemma(d.id);
  const lent = lend(s, d);
  return { title: one.title, text: one.text(s, d, lent), answers: one.answers(s, d, lent).map(({ label, what }) => ({ label, what })) };
}
export function answer(s, d, k) {
  if (d.said) return d.said;
  const lent = lend(s, d);
  d.asked = ask(s, d);
  return (d.said = dilemma(d.id).answers(s, d, lent)[k].go(s, d, lent));
}
export const unanswered = (s) => s.dilemmas.filter((d) => !d.said);
function happenings(s) {
  const now = conditions(s.season, s.week);
  const { weeks, two, rest } = RULES.dilemmas;
  const many = hash(s.seed, s.week, 11) % 100 >= weeks ? 0 : hash(s.seed, s.week, 12) % 100 < two ? 2 : 1;
  const out = [];
  const ready = DILEMMAS.filter((one) => !(s.week - s.met[one.id] < rest));
  for (let n = 0; n < many; n++) {
    const can = ready.map((one) => ({ id: one.id, found: one.when(s, now, hash(s.seed, s.week, 13, n)) }))
      // Two at once happen to different people.
      .filter((one) => one.found && !out.some((d) => d.id === one.id || (d.home ?? -1) === one.found.home || (d.who ?? -1) === one.found.who));
    if (!can.length) break;
    const { id, found } = can[hash(s.seed, s.week, 14, n) % can.length];
    s.met[id] = s.week;
    out.push({ id, ...found });
  }
  return out;
}
const takenPlaces = (s) => new Set([...s.due, ...s.rivals].map((d) => placeOf(d.home, d.from === MANAGERS)));

// What explain() needs to play last week's plan again.
const PLAN = ['season', 'week', 'due', 'price', 'ads', 'care', 'qa', 'collect', 'routes', 'trucks', 'training', 'auto', 'branch', 'crew', 'hours', 'extra', 'premium', 'serviced', 'stars'];
const planOf = (s) => ({ ...Object.fromEntries(PLAN.map((key) => [key, s[key]])), ads: [...s.ads], extra: { ...s.extra }, crew: s.crew.map((p) => ({ ...p })), due: s.due.map((d) => ({ ...d })) });

const bare = (plan) => ({ ...plan, owed: [], cash: 0, tax: 0 });
/** Goes from one week's plan to the next a step at a time, and forecasts after each step. */
function steps(before, plan) {
  const mix = bare(before);
  const only = (...keys) => Object.fromEntries(keys.map((key) => [key, plan[key]]));
  return Object.entries({
    regulars: { due: plan.due.map((d) => ({ ...d, week: d.week - plan.week + before.week })) },
    town: only('week', 'due'),
    price: only('price'),
    ads: only('ads'),
    services: only('care', 'qa', 'collect', 'routes'),
    growth: only('trucks', 'training', 'auto', 'branch'),
    crew: only('crew', 'hours'),
    choices: only('extra', 'premium', 'serviced'),
    stars: only('stars'),
  }).map(([id, next]) => ({ id, f: forecast(Object.assign(mix, next)) }));
}
const biggestFirst = (parts) => parts.sort((a, b) => Math.abs(b.amount) - Math.abs(a.amount));

/** Why this week's profit was not last week's: what each step was worth. What the forecast cannot explain is luck.
 *  The parts add up to the whole difference. */
function explain(last, plan, profit, expected) {
  let at = last.expected;
  const parts = steps(last.plan, plan).map(({ id, f }) => {
    const amount = f.profit - at;
    at = f.profit;
    return { id, amount };
  });
  parts.push({ id: 'luck', amount: (profit - expected) - (last.profit - last.expected) });
  return biggestFirst(parts);
}

/** Why the plan expects more or fewer bookings than last week's did; null in the first week. Regulars count twice: as
 *  the ones due back (`due`), and as the referrals they send (`word`). Nothing here is luck: that comes on the day. */
export function whyBusy(s) {
  if (!s.last) return null;
  const first = forecast(bare(s.last.plan));
  let at = first;
  const parts = [];
  for (const { id, f } of steps(s.last.plan, s)) {
    const back = f.back - at.back;
    const won = f.won - at.won;
    if (id === 'regulars') parts.push({ id: 'due', amount: back }, { id: 'word', amount: won });
    else parts.push({ id, amount: back + won });
    at = f;
  }
  return { before: first.back + first.won, now: at.back + at.won, dueBefore: first.due.length, parts: biggestFirst(parts) };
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
  // Whoever got no answer got one anyway.
  for (const d of unanswered(s)) answer(s, d, ask(s, d).answers.length - 1);
  const f = forecast(s);
  const plan = planOf(s);
  const cashBefore = s.cash;
  const taken = takenPlaces(s);
  s.owed = s.owed.filter((bill) => bill.week !== s.week);
  s.due = s.due.filter((d) => d.week !== s.week);
  const back = [];
  const won = [];
  const left = [];
  for (const { from, home } of f.due) {
    s.channels[from].due++;
    if (random() < f.sources[from].renew) back.push({ from, home, again: true });
    else left.push({ from, home, rival: false });
  }
  if (f.now.rival) for (const visit of left.slice(0, Math.round(left.length * RULES.taken))) {
    visit.rival = true;
    s.rivals.push({ from: visit.from, home: visit.home });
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
  const shares = rounds(jobs.map((job) => PLACES[placeOf(job.home, job.from === MANAGERS)]), f.rooms, s.routes);
  const miles = milesFor(shares);
  const work = { sales: s.extra.sales, pay: f.basePay + Math.max(0, jobs.length - f.normal) * RULES.overtime, soap: 0, fuel: Math.round(miles * RULES.miles.cost) };
  const shared = jobs.length ? (work.pay + work.fuel) / jobs.length : 0;
  let credit = 0;
  let taxed = taxOn(s.extra.sales);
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
  const before = s.last && { profit: s.last.profit, price: s.last.plan.price, ads: s.last.ads, dueBack: s.last.dueBack, slots: s.last.slots };
  s.last = { plan, expected: f.profit, profit: books.profit, ads: books.ads, dueBack: f.due.length, slots: f.slots };

  let stars = missed.length * RULES.missedStars;
  if (jobs.length) {
    stars += RULES.weekStars + (s.qa ? RULES.qa.stars : 0) + (jobs.length === f.slots ? RULES.fullStars : 0);
    if (s.price === 340 && !s.qa) stars += RULES.premiumStars;
    // The customer meets the person, not the company.
    for (const p of s.crew) stars += ((p.skill - 2) * RULES.skill.stars + (p.mood < RULES.mood.sick ? RULES.mood.grumpyStars : 0)) / s.crew.length;
  }
  s.stars = clamp(s.stars + stars, 2, 5);

  const on = s.crew.length;
  // Time given to something else was still a day's work.
  const full = s.crew.map((p) => roomOf(s, p, f.now));
  const quit = peopleAfter(s, shares.map((stops, i) => stops.length + full[i] - f.rooms[i]), s.crew.map((p) => roomOf(s, p, f.now, 'normal')), f.now, random);
  s.quits += quit.length;
  const again = jobs.filter((job) => job.again).length;
  const result = {
    ...books, week: s.week, jobs, missed, left, again, won: jobs.length - again, lost: missed.length, dueBack: f.due.length,
    slots: f.slots, likely: f.back + f.won, now: f.now, price: s.price, planned: s.routes, rooms: f.rooms, on, quit, miles, credit, incoming: f.incoming, taxed, taxPaid, why, before,
    cash: s.cash, change: s.cash - cashBefore, stars: s.stars, medals: [],
  };
  s.log.push({ week: s.week, profit: books.profit, sales: books.sales, gross: books.gross, won: result.won, again, lost: result.lost, cash: s.cash });
  s.week++;
  s.extra = { cost: 0, sales: 0, slots: 0 };
  s.over = s.cash < 0 || s.week > rules(s).weeks;
  s.dilemmas = s.over ? [] : happenings(s);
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
  { id: 'fleet', name: 'Fleet boss', how: '2 trucks', earned: (s) => s.trucks >= 2 },
  { id: 'collector', name: 'Cash collector', how: '$2,000 collected in one week of season 2', earned: (s, r) => r.incoming >= 2000 },
  { id: 'loyal', name: 'Loyal following', how: '70% of customers kept, over 20 or more', earned: (s) => total(s, 'due') >= 20 && total(s, 'back') / total(s, 'due') >= 0.7 },
  { id: 'tycoon', name: 'Tycoon', how: 'Win a season', earned: (s) => s.over && hasWon(s) },
];

/** Why an investment cannot be made now, or '' when it can. */
export function blocked(s, id) {
  const { cost } = INVESTMENTS.find((x) => x.id === id);
  if (s.over) return 'Season over';
  if (s.season === 1 && id !== 'truck') return 'Season 2';
  const full = s.trucks >= MAX_TRUCKS;
  if ({ truck: full, training: s.training >= 2, auto: s.auto, branch: s.branch > 0, rival: s.takenOver || full }[id]) return 'Done';
  return s.cash < cost ? 'Not enough cash' : '';
}

export function invest(s, id) {
  if (blocked(s, id)) return false;
  const { cost } = INVESTMENTS.find((x) => x.id === id);
  s.cash -= cost;
  s.invested += cost;
  if (id === 'truck' || id === 'rival') s.trucks++;
  if (id === 'training') s.training++;
  if (id === 'auto') s.auto = true;
  if (id === 'branch') s.branch = 1;
  if (id === 'rival') {
    s.takenOver = true;
    const names = NAMES.filter((name) => !s.crew.some((p) => p.name === name));
    s.crew.push({ ...person(-1, names[hash(s.seed, 5) % names.length], 3, goingRate(s, 3), 50), weeks: RULES.hire.slowWeeks });
    const taken = takenPlaces(s);
    for (let i = 0; i < 12; i++) s.due.push({ from: MANAGERS, home: moveIn(s, MANAGERS, taken), week: s.week + (i % RULES.returnWeeks) });
  }
  return true;
}
