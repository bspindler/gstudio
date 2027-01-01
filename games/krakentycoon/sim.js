// The rules of Kraken Tycoon, and nothing else: no page, no clock, no Math.random. Chance comes in as
// `random`, so a test can play a thousand seasons and get the same answer each time.
//
// A turn is a week. Leads roll for a sale, past customers roll for a return three weeks after each visit, the
// crews do what they have room for, and the money follows.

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
export const MANAGERS = 2;

export const RULES = {
  // What a job costs to do. The value job is the basic wash: less time, less soap.
  direct: { 225: 105, 275: 130, 340: 130 },
  // Season 2's property managers sign contracts: a bigger bill, a bigger job, paid weeks later.
  contract: { extra: 155, direct: 210, paidIn: 4, paidInWithCollections: 2 },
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
  training: { direct: 6, slots: 1 },
};

export const SEASONS = {
  1: { name: 'First truck', weeks: 16, cash: 3500, goal: 15000, trucks: 1, overhead: 620, crew: 500, ads: [1, 1, 0] },
  2: { name: 'Cash crunch', weeks: 26, cash: 8500, goal: 30000, trucks: 2, overhead: 860, crew: 720, ads: [1, 1, 1] },
};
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

// `homes` counts the customers so far. Each has a number of their own, `home`, which the map makes a house.
export function fresh(season) {
  const start = SEASONS[season];
  return {
    v: 2, season, week: 1, cash: start.cash, stars: 4.5, trucks: 1, ads: [...start.ads], price: 275,
    care: false, qa: false, collect: false, training: 0, auto: false, branch: 0, takenOver: false,
    due: [], owed: [], log: [], homes: 0, xp: 0, medals: [], invested: 0, over: false,
    channels: CHANNELS.map(() => ({ spent: 0, leads: 0, won: 0, due: 0, back: 0, gross: 0 })),
  };
}

export const rules = (s) => SEASONS[s.season];
export const owed = (s) => sum(s.owed.map((bill) => bill.amount));
export const total = (s, key) => sum(s.channels.map((c) => c[key]));
/** Customers still with you: each is waiting for their next visit. */
export const customers = (s) => s.due.length;
export const hasWon = (s) => s.cash >= rules(s).goal && s.stars >= STAR_GOAL && s.trucks >= rules(s).trucks;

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

/** What this week looks like with the plan as it stands: the page shows it, and runWeek() plays it. */
export function forecast(s) {
  const now = conditions(s.season, s.week);
  const { overhead, crew } = rules(s);
  const slots = s.trucks * (RULES.slots + s.training * RULES.training.slots - (now.rain ? 2 : 0));
  const due = s.due.filter((d) => d.week === s.week);
  const incoming = sum(s.owed.filter((bill) => bill.week === s.week).map((bill) => bill.amount));
  const ads = sum(s.ads.map((n, i) => n * CHANNELS[i].cost));
  const services = (s.care ? RULES.care.cost : 0) + (s.qa ? RULES.qa.cost : 0) + (s.collect ? RULES.collect.cost : 0);
  const fixed = overhead + (s.trucks - 1) * crew + s.branch * RULES.branch.cost + now.repair;

  const sources = CHANNELS.map((channel, i) => {
    const contract = s.season === 2 && i === MANAGERS;
    const price = s.price + (contract ? RULES.contract.extra : 0);
    const direct = (contract ? RULES.contract.direct - RULES.direct[275] : 0) + RULES.direct[s.price] - s.training * RULES.training.direct;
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
    return { name: channel.name, contract, price, direct, leads, close, renew, back: due.filter((d) => d.from === i).length * renew, won: leads * close };
  });

  const back = sum(sources.map((x) => x.back));
  const won = sum(sources.map((x) => x.won));
  let profit = -fixed - services - ads;
  let onCredit = 0;
  for (const x of sources) {
    const jobs = x.back * Math.min(1, slots / (back || 1)) + x.won * clamp((slots - back) / (won || 1), 0, 1);
    profit += jobs * (x.price - x.direct);
    if (x.contract) onCredit += jobs * x.price;
  }
  return {
    now, sources, slots, due, incoming, ads, services, fixed, back, won, onCredit, profit,
    jobs: Math.min(slots, back + won), cash: s.cash + profit - onCredit + incoming,
  };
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
  const cashBefore = s.cash;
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
    for (let n = 0; n < x.leads; n++) if (random() < x.close) won.push({ from: i, home: s.homes++, again: false });
  });
  // Past customers are booked first.
  const booked = [...shuffle(back, random), ...shuffle(won, random)];
  const jobs = booked.slice(0, f.slots);
  const missed = booked.slice(f.slots);
  let sales = 0;
  let direct = 0;
  let credit = 0;
  for (const job of jobs) {
    const x = f.sources[job.from];
    const c = s.channels[job.from];
    c[job.again ? 'back' : 'won']++;
    c.gross += x.price - x.direct;
    job.price = x.price;
    sales += x.price;
    direct += x.direct;
    if (x.contract) credit += x.price;
    s.due.push({ from: job.from, home: job.home, week: s.week + RULES.returnWeeks });
  }
  if (credit) {
    const { paidIn, paidInWithCollections } = RULES.contract;
    s.owed.push({ week: s.week + (s.collect ? paidInWithCollections : paidIn), amount: credit });
  }
  const profit = sales - direct - f.fixed - f.services - f.ads;
  s.cash += profit - credit + f.incoming;

  let stars = -missed.length * -RULES.missedStars;
  if (jobs.length) {
    stars += RULES.weekStars + (s.qa ? RULES.qa.stars : 0) + (jobs.length === f.slots ? RULES.fullStars : 0);
    if (s.price === 340 && !s.qa) stars += RULES.premiumStars;
  }
  s.stars = clamp(s.stars + stars, 2, 5);

  const again = jobs.filter((job) => job.again).length;
  const result = {
    week: s.week, jobs, missed, left, again, won: jobs.length - again, lost: missed.length, dueBack: f.due.length,
    sales, direct, credit, ads: f.ads, fixed: f.fixed, services: f.services, incoming: f.incoming, profit,
    cash: s.cash, change: s.cash - cashBefore, stars: s.stars, medals: [],
  };
  s.log.push({ week: s.week, profit, sales, won: result.won, again, lost: result.lost, cash: s.cash });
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
    for (let i = 0; i < 12; i++) s.due.push({ from: MANAGERS, home: s.homes++, week: s.week + (i % RULES.returnWeeks) });
  }
  return true;
}
