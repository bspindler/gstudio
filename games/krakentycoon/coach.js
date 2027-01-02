// Ruth, the coach: one idea a week, a guess before the trucks go out, and what really happened after. Once the ideas
// are taught Ruth only speaks up before an expensive mistake. Ruth reads the business and never changes it.
import { PRICES, RULES, crewCost, forecast, goingRate, yours } from './sim.js';

export const COACH = 'Ruth';
const money = (x) => (x < 0 ? '−$' : '$') + Math.abs(Math.round(x)).toLocaleString('en-US');
const people = (n) => (n === 1 ? '1 customer' : `${n} customers`);
/** Which of the ranges a number falls in: below the first limit, below the second, or past them all. */
const range = (x, ...limits) => { const i = limits.findIndex((limit) => x < limit); return i < 0 ? limits.length : i; };
const withPlan = (s, plan) => forecast({ ...s, ...plan });
const first = (s) => s.crew[0];

// `judge` is given the business before the week, and the week. It answers with the right option and the reason.
export const LESSONS = [
  {
    id: 'slots', season: 1, when: () => true,
    say: (s) => `I'm Ruth. I washed windows for 31 years and sold the company to the people who worked there. Start with this: ${first(s)?.name ?? 'your crew'} gets paid whether the truck is full or empty. Your first job is to fill it.`,
    ask: (s) => `How many of your ${forecast(s).slots} slots will fill this week?`, options: ['Fewer than 4', '4 to 8', 'More than 8'],
    judge: (s, w) => [range(w.jobs.length, 4, 9), w.jobs.length
      ? `You did ${w.jobs.length}. Crew pay came to ${money(w.pay / w.jobs.length)} a job. With a full truck it would be nearer ${money(w.pay / w.jobs.length - (first(s)?.wage ?? 0) * (1 / w.jobs.length - 1 / w.slots))}, for the same work.`
      : 'None at all, and the crew still got paid. That is the whole lesson.'],
  },
  {
    id: 'price', season: 1, when: (s) => s.week >= 2,
    say: () => 'A higher price earns more on each job and wins fewer of them. Tap each price and watch how many say yes, then look at the likely cash at the bottom.',
    ask: () => 'Which price makes the most profit this week?', options: PRICES.map((p) => '$' + p),
    judge: (s) => {
      const profits = PRICES.map((price) => withPlan(s, { price }).profit);
      return [profits.indexOf(Math.max(...profits)), `With the rest of your plan as it was: ${PRICES.map((p, i) => `$${p} makes about ${money(profits[i])}`).join(', ')}. That is one week. The top price also brings fewer people back, so ask again when the truck is full.`];
    },
  },
  {
    // Asked of the standard price, so that the question stays put while the player tries the others.
    id: 'full', season: 1, when: (s) => { const f = withPlan(s, { price: 275 }); return s.week >= 3 && s.crew.length > 0 && f.back + f.won > f.normal + 1; },
    say: (s) => {
      const f = withPlan(s, { price: 275 });
      return `You are full. At $275 about ${Math.round(f.back + f.won)} people want you this week, and you have room for ${f.normal}. That is not luck: it is your ads, your regulars and their neighbors. When you cannot serve everybody, the price decides who you serve.`;
    },
    ask: () => 'Would $340 with quality checks make more profit this week than $275, or less?', options: ['More', 'Less'],
    judge: (s) => {
      const top = withPlan(s, { price: 340, qa: true });
      const usual = withPlan(s, { price: 275 });
      const gain = top.profit - usual.profit;
      const about = (f) => `about ${Math.round(f.back + f.won)} bookings for ${f.slots} slots and ${money(f.profit)} profit`;
      return [gain > 0 ? 0 : 1, `$275 was set for ${about(usual)}. $340 with quality checks was set for ${about(top)}. ${gain > 0
        ? 'Fewer people say yes, and most of those were people you had no room for. Go back to $275 when the truck has room.'
        : 'Too many people say no, and the truck goes out with gaps. $340 needs a longer line than this one, so try it again when you are busier.'}`];
    },
  },
  {
    id: 'ads', season: 1, when: (s) => s.week >= 3 && s.ads.some((n) => n > 0),
    say: () => 'Every new customer has a price too: what you spent on ads, divided by how many said yes. The second campaign on one channel always reaches fewer people than the first.',
    ask: () => 'What will each new customer cost you in ads this week?', options: ['Less than $30', '$30 to $60', 'More than $60'],
    judge: (s, w) => (w.won
      ? [range(w.ads / w.won, 30, 60.01), `${money(w.ads / w.won)} each: ${money(w.ads)} of ads for ${w.won} new. If one comes back, the second visit costs you no ads at all. That is where the money is.`]
      : [2, `You spent ${money(w.ads)} and nobody new got on the truck. It happens. Do not judge a channel on one week.`]),
  },
  {
    id: 'tax', season: 1, when: (s) => s.week >= 4 && s.week % RULES.tax.every === 0,
    say: (s) => `Sales tax is due this week. You have been holding ${money(s.tax)} of it, and it was never yours. I have seen good companies get a truck with that money, and then have no truck and no money.`,
    ask: () => 'Will you end the week with more cash than you have now?', options: ['More', 'Less'],
    judge: (s, w) => [w.change > 0 ? 0 : 1, `Your profit was ${money(w.profit)}, the state took ${money(w.taxPaid)}, this week's share included, and your cash went ${w.change > 0 ? 'up' : 'down'} by ${money(Math.abs(w.change))}. Profit is what you earned. Cash is what you can spend. They are two different numbers.`],
  },
  {
    id: 'regulars', season: 1, when: (s) => s.week >= 5 && forecast(s).due.length >= 2,
    say: (s) => `${people(forecast(s).due.length)} are due back this week. They already know you, and it costs nothing to find them. A phone call brings more of them back: that is Follow-ups, under Keep customers.`,
    ask: (s) => `How many of the ${forecast(s).due.length} will come back?`, options: ['Fewer than half', 'Half to three quarters', 'More than that'],
    judge: (s, w) => [range((w.dueBack - w.left.length) / w.dueBack, 0.5, 0.7501), `${w.dueBack - w.left.length} of ${w.dueBack} said yes${s.care ? ', with follow-ups' : ', and nobody called them'}. Follow-ups move about 1 in 4. With ${w.dueBack} due, that is ${w.dueBack * RULES.care.renew < 1.5 ? 'about 1 more job' : `about ${Math.round(w.dueBack * RULES.care.renew)} more jobs`} for ${money(RULES.care.cost)}.`],
  },
  {
    id: 'crew', season: 1, when: (s) => s.week >= 6 && s.crew.length > 0,
    say: (s) => `Look at ${first(s).name} on the Crew page. People leave over two things: money, and never getting a breather. Both show up in their mood long before they show up in a resignation.`,
    ask: (s) => `How will ${first(s).name} feel after this week?`, options: ['Better', 'About the same', 'Worse'],
    judge: (s, w, after) => {
      const was = first(s);
      const now = after.crew.find((p) => p.id === was.id);
      if (!now) return [2, `${was.name} is gone. I am sorry. Hire soon, and remember what it cost you.`];
      const by = Math.round(now.mood - was.mood);
      const gap = goingRate(after, now.skill) - now.wage;
      return [by > 1 ? 0 : by < -1 ? 2 : 1, `${Math.abs(by) <= 1 ? 'About the same' : `${by > 0 ? 'Up' : 'Down'} ${Math.abs(by)} points`}, after ${now.last.jobs} jobs with room for ${now.last.room}. ${gap >= 20 ? `The going rate has moved ${money(gap)} past what you pay. Good people get more expensive, and they are worth it.` : 'The pay is fair, so it is the hours that decide it.'}`];
    },
  },
  {
    id: 'routes', season: 1, when: (s) => s.week >= 7 && s.crew.length > 0,
    say: () => 'Your truck drives to jobs in the order the phone rang. Watch it cross town twice. Route planning fixes that, but it costs the same in a busy week as in a quiet one.',
    ask: () => 'Would route planning pay for itself this week?', options: ['Yes', 'No'],
    judge: (s) => {
      const on = withPlan(s, { routes: true });
      const off = withPlan(s, { routes: false });
      const gain = on.profit - off.profit;
      return [gain > 0 ? 0 : 1, `It costs ${money(RULES.routes.cost * s.crew.length)}, ${off.fuel - on.fuel > 1 ? `saves about ${money(off.fuel - on.fuel)} of fuel` : 'burns about the same fuel on more jobs'}, and ${on.jobs > off.jobs + 0.1 ? 'makes room for work you would have turned away' : 'this week had no extra work to fill the time it frees'}. All in, ${money(Math.abs(gain))} ${gain > 0 ? 'better' : 'worse'}.`];
    },
  },
  {
    id: 'truck', season: 1, when: (s) => s.week >= 8 && s.week <= 13 && s.trucks === 1 && yours(s) > 4200,
    say: (s) => `You can afford a second truck. Being able to afford it is not a reason to get it. It adds ${money(crewCost(s.season))} to every week, full or empty.`,
    ask: () => 'Is there enough work for a second truck to pay for itself right now?', options: ['Yes', 'Not yet'],
    judge: (s) => {
      const each = s.price - RULES.job[s.price].pay - RULES.job[s.price].soap - 20;
      const need = Math.ceil(crewCost(s.season) / each);
      const f = forecast(s);
      const spare = Math.round(f.back + f.won - f.slots);
      return [spare >= need ? 0 : 1, `At ${money(s.price)} it needs about ${need} more jobs a week to pay for itself. Each one leaves roughly ${money(each)} after job pay, soap and fuel. ${spare > 0 ? `You were set to turn away about ${spare}, so ${spare >= need ? 'the work is there' : 'the work is not quite there yet'}.` : 'You were not turning anybody away yet, so fill the first truck before you get another.'}`];
    },
  },
  {
    id: 'margin', season: 1, when: (s) => s.week >= 9,
    say: () => 'Gross profit is what is left after the cost of doing the work. It has to pay for the ads, the insurance and the office, and for you. If it is thin, being busier only makes you tired.',
    ask: () => 'Out of every $100 of sales this week, how much is left after crew pay, soap and fuel?', options: ['Less than $35', '$35 to $50', 'More than $50'],
    judge: (s, w) => {
      const share = w.sales ? (100 * w.gross) / w.sales : 0;
      return [range(share, 35, 50.01), `${money(share)}. Fuller trucks, tighter routes and a better price all raise it. More ads do not.`];
    },
  },
  {
    id: 'invoices', season: 2, when: (s) => s.ads[2] > 0,
    say: () => 'New season, new trap. Property managers pay four weeks after the job. Your people want their pay on Friday. You can be busy, profitable and broke, all in the same month.',
    ask: () => 'Which will be higher this week: your profit, or the change in your cash?', options: ['Profit', 'Change in cash'],
    judge: (s, w) => [w.profit > w.change ? 0 : 1, `Profit ${money(w.profit)}, cash ${money(w.change)}. ${w.credit ? `${money(w.credit)} of this week's work is a promise until they pay. Collections halves the wait.` : 'No property managers this week, so nothing is waiting to be paid.'}`],
  },
  {
    id: 'rival', season: 2, when: (s) => forecast(s).now.rival,
    say: () => 'There is a red van in town. It undercuts everybody, and hurts you most when you are expensive. Drop your price for a while, or keep your best customers close. It leaves in a few weeks, and then some of them will miss you.',
  },
  {
    id: 'winter', season: 2, when: (s) => s.week >= 16,
    say: () => 'Winter starts in week 19 and halves the work from homes. Payroll does not halve. Put some cash away now, and lean on your regulars and the property managers.',
  },
];

/** This week's idea, or null when Ruth has none. */
export const lesson = (s) => (s.coach.on && !s.over ? LESSONS.find((one) => one.season === s.season && !s.coach.met.includes(one.id) && one.when(s)) ?? null : null);

/** Takes the week's guess before the trucks go out. Call what it gives back with the week, to hear how it went. */
export function listen(s) {
  const one = lesson(s);
  const { guess } = s.coach;
  s.coach.guess = null;
  if (!one) return () => null;
  s.coach.met.push(one.id);
  if (!one.judge) return () => null;
  const before = structuredClone(s);
  return (week) => {
    const [right, why] = one.judge(before, week, s);
    if (guess !== null) {
      s.coach.asked++;
      s.coach.right += +(guess === right);
    }
    return { id: one.id, question: one.ask(before), answer: one.options[right], guess: guess === null ? null : one.options[guess], right: guess === right, why };
  };
}

/** What is about to go expensively wrong with the plan, worst first; null when nothing is. */
export function warning(s) {
  if (!s.coach.on || s.over) return null;
  const f = forecast(s);
  const held = s.tax + f.taxed - f.taxDue;
  const tired = s.crew.find((p) => p.long > 0 || p.mood < 45);
  const going = s.crew.find((p) => (p.offer > p.wage && p.mood < RULES.mood.loyal) || (p.mood < RULES.mood.leaving && !p.bonus && s.hours !== 'easy'));
  const extra = Math.round(f.back + f.won - f.slots);
  if (f.cash < 0) return { id: 'bank', text: 'This plan probably empties the bank, and that ends the company. Cut the ads first. They are the quickest to stop.' };
  if (f.cash < held) return { id: 'tax', text: `After this week you would be spending the state's money: you hold ${money(held)} of sales tax, and would have ${money(f.cash)} in the bank.` };
  if (!s.crew.length) return { id: 'nobody', text: 'Nobody is driving the truck. Every customer who calls this week gets a no. Hire someone first.' };
  if (going) return { id: 'leaving', text: `${going.name} is about to leave, and this plan does nothing about it. Replacing them costs ${money(RULES.hire.cost)}, and three slow weeks.` };
  if (s.hours === 'over' && tired) return { id: 'tired', text: `You are asking ${tired.name} for overtime, and they have nothing left to give. One long week is a favor. This is a habit.` };
  // The lesson about a full truck makes the same point, and better.
  if (extra >= 4 && s.ads.some((n) => n > 0) && lesson(s)?.id !== 'full') return { id: 'room', text: `You are paying for ads to win about ${extra} more jobs than you have room for. They will remember being turned away. Spend less, or charge more.` };
  return null;
}
/** What Ruth thinks of putting `cost` into the business now. */
export function onInvesting(s, cost) {
  if (!s.coach.on) return null;
  const left = yours(s) - cost;
  const f = forecast(s);
  const week = f.basePay + f.overhead;
  return left < 2 * week ? `That leaves you ${money(left)} of your own, and a quiet week costs about ${money(week)}. I would want two of those in the bank first.` : null;
}

/** The last word on a season: how the guesses went, and the one thing to do differently. */
export function farewell(s) {
  const { quits } = s;
  const sum = (key) => s.channels.reduce((a, c) => a + c[key], 0);
  const lost = s.log.reduce((a, w) => a + w.lost, 0);
  const kept = sum('due') ? sum('back') / sum('due') : 1;
  const { asked, right } = s.coach;
  const guesses = asked ? `You called ${right} of ${asked}. ` : '';
  const next = s.cash < 0 ? 'Next time, watch the likely cash before you run the week, and keep two quiet weeks of costs in the bank.'
    : quits ? `Next time, look after your people sooner. ${quits === 1 ? 'Losing one' : `Losing ${quits}`} cost you more than the raise would have.`
      : kept < 0.5 ? `Next time, work on who comes back. Only ${Math.round(100 * kept)}% did, so you kept paying to find new ones.`
        : lost > 1.5 * s.log.length ? `Next time, charge more or grow sooner. You turned away ${lost} jobs.`
          : 'I have nothing to fix. I would have hired you.';
  return guesses + next;
}
