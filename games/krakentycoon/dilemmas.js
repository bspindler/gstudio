// The week's dilemmas: things that happen to a service company and have no free answer. Each one is pinned to a real
// customer or a real person. `when` finds who it happens to this week, or says it cannot happen; the answers say what
// they cost before you choose, odds included. The last answer is what happens if nobody decides.
//
// `t` is what the rules lend us: lucky(percent), leave(home, from), newRegulars(count), person(id).

const FAMILIES = ['Alvarez', 'Okafor', 'Lindqvist', 'Brandt', 'Nguyen', 'Castellano', 'Whitfield', 'Haddad', 'Moreau', 'Petrov', 'Sato', 'Delgado', 'Kaplan', 'Osei', 'Fairbanks', 'Rourke'];
export const familyOf = (home) => `the ${FAMILIES[home % FAMILIES.length]} family`;
const cap = (text) => text[0].toUpperCase() + text.slice(1);
const money = (x) => '$' + Math.round(x).toLocaleString('en-US');
const starsBy = (s, by) => { s.stars = Math.max(2, Math.min(5, s.stars + by)); };
const moodBy = (p, by) => { if (p) p.mood = Math.max(0, Math.min(100, p.mood + by)); };
const spend = (s, cost, slots = 0) => { s.extra.cost += cost; s.extra.slots += slots; };
const regular = (s, h, test = () => true) => {
  const list = s.due.filter((d) => d.from !== 2 && test(d));
  return list.length ? { home: list[h % list.length].home, from: list[h % list.length].from } : null;
};
const biggest = (s) => s.owed.filter((bill) => bill.week > s.week + 1).sort((a, b) => b.amount - a.amount)[0];
const LOT = { sales: 1400, soap: 260, slots: 6 };

export const DILEMMAS = [
  {
    id: 'planter', title: 'The cracked planter', when: (s, now, h) => regular(s, h),
    text: (s, d) => `${cap(familyOf(d.home))} say your hose knocked over a planter and cracked it. Nobody on your side saw it happen.`,
    answers: () => [
      { label: 'Pay for it', what: '$180. They stay, and tell people how you handled it.', go: (s) => { spend(s, 180); starsBy(s, 0.03); return 'The check is in the mail. They told the neighbors you did not even argue.'; } },
      { label: 'Go back and fix it', what: '$60 and the time of 2 jobs. They stay.', go: (s) => { spend(s, 60, 2); return 'New planter, same geraniums. They are happy, and the truck starts late.'; } },
      { label: 'Say it was already cracked', what: 'Free. Half the time they leave, and say so in a review.', go: (s, d, t) => {
        if (t.lucky(50)) return 'They let it go. You may never know who was right.';
        t.leave(d);
        starsBy(s, -0.09);
        return 'They found a photo from last month. No crack. They are gone, and the review has the photo in it.';
      } },
    ],
  },
  {
    id: 'discount', title: 'Pay now, for less', when: (s) => (biggest(s)?.amount > 600 ? {} : null),
    text: (s) => `A property manager owes you ${money(biggest(s).amount)}, due in week ${biggest(s).week}. They will pay today if you knock off 10%.`,
    answers: (s) => [
      { label: 'Take the money now', what: `${money(biggest(s).amount * 0.1)} off the bill, and the rest is in the bank this week.`, go: () => { const bill = biggest(s); spend(s, Math.round(bill.amount * 0.1)); bill.week = s.week; return 'Paid. You gave up a little profit to get cash, which is what banks charge for.'; } },
      { label: 'Ask for all of it now', what: 'Free. 2 in 3 they pay up. Otherwise you lose one of their buildings.', go: (_, d, t) => {
        if (t.lucky(67)) { biggest(s).week = s.week; return 'They grumbled, and paid in full.'; }
        const building = s.due.find((one) => one.from === 2);
        if (building) t.leave(building);
        return 'They will pay when it is due, and one building is going to somebody more patient.';
      } },
      { label: 'Wait for the due date', what: 'Free. The full amount arrives when they agreed to pay it.', go: () => 'You have a deal, and you are sticking to it. Mind the payroll until then.' },
    ],
  },
  {
    id: 'lot', title: 'The church parking lot', when: (s) => (s.crew.length && s.week > 2 ? {} : null),
    text: () => `The church wants its whole parking lot washed before Sunday. It pays ${money(LOT.sales)}, and takes as long as ${LOT.slots} houses.`,
    answers: () => [
      { label: 'Take it, and bump other work', what: `${money(LOT.sales)} less ${money(LOT.soap)} of soap and rental. ${LOT.slots} fewer jobs this week.`, go: (s) => { s.extra.sales += LOT.sales; spend(s, LOT.soap, LOT.slots); return 'The lot has not looked like this since it was poured. The pastor took pictures.'; } },
      { label: 'Ask everyone to work Saturday', what: `${money(LOT.sales)} less ${money(LOT.soap + 480)} of soap, rental and weekend pay. No jobs lost, and everybody is tired.`, go: (s) => { s.extra.sales += LOT.sales; spend(s, LOT.soap + 480); s.crew.forEach((p) => moodBy(p, -14)); return 'It got done. Nobody said much on the drive home.'; } },
      { label: 'Turn it down', what: 'Free. The week stays as planned.', go: () => 'You told them you are full. They asked if you knew anybody.' },
    ],
  },
  {
    id: 'dayoff', title: 'A day off', when: (s, now, h) => (s.crew.length ? { who: s.crew[h % s.crew.length].id } : null),
    text: (s, d, t) => `${t.person(d.who).name}'s kid is in the school play, in the middle of the week. ${t.person(d.who).name} asks for the day.`,
    answers: (s, d, t) => [
      { label: 'Go, and it is paid', what: '3 fewer jobs this week. They will remember it.', go: () => { spend(s, 0, 3); moodBy(t.person(d.who), 16); return `${t.person(d.who).name} came back with a program and a shaky video of a tree with two lines.`; } },
      { label: 'Go, but make the time up', what: 'No jobs lost. A little goodwill, and a longer day later.', go: () => { moodBy(t.person(d.who), 3); return 'Fair enough, they said, and stayed late on Friday.'; } },
      { label: 'Not this week', what: 'Free. They will remember that too.', go: () => { moodBy(t.person(d.who), -16); return `${t.person(d.who).name} nodded, and went to load the truck.`; } },
    ],
  },
  {
    id: 'window', title: 'A broken window', when: (s, now, h) => {
      const who = [...s.crew].sort((a, b) => a.skill - b.skill)[0];
      const at = regular(s, h);
      return who && at && who.skill < 3.5 ? { ...at, who: who.id } : null;
    },
    text: (s, d, t) => `${t.person(d.who).name} held the nozzle too close and put out a window at the home of ${familyOf(d.home)}. It costs $320.`,
    answers: (s, d, t) => [
      { label: 'Pay, and spend a morning teaching', what: '$320 and the time of 3 jobs. They come out of it better at the work.', go: () => { spend(s, 320, 3); const p = t.person(d.who); p.skill = Math.min(5, p.skill + 0.4); moodBy(p, 5); return `${t.person(d.who).name} now knows what 3,000 PSI does at four inches. So does everyone else.`; } },
      { label: 'Claim it on the insurance', what: 'Nothing now. Your insurance costs $30 more every week for the rest of the season.', go: () => { s.premium += 30; return 'Claim approved. So is the new premium.'; } },
      { label: 'Just pay for it', what: '$320.', go: () => { spend(s, 320); return 'The glazier was there by noon. Nobody talked about why it happened.'; } },
    ],
  },
  {
    id: 'review', title: 'One star', when: (s, now, h) => regular(s, h, (d) => d.week !== s.week),
    text: (s, d) => `"Streaks on my driveway. Never again." ${cap(familyOf(d.home))} put it online, where everyone who looks you up will read it.`,
    answers: () => [
      { label: 'Say sorry and wash it again', what: '$40 and the time of 1 job. Most people change the review.', go: (s) => { spend(s, 40, 1); starsBy(s, 0.04); return 'One star became five: "They came back the next day." That one will bring you work.'; } },
      { label: 'Answer back, politely', what: 'Free. Half the time it blows over, and half the time it grows.', go: (s, d, t) => { if (t.lucky(50)) return 'You explained, they calmed down, and the post slid down the page.'; starsBy(s, -0.12); return 'Forty comments by evening. Nobody wins those.'; } },
      { label: 'Leave it there', what: 'Free. Your rating takes the hit.', go: (s) => { starsBy(s, -0.06); return 'It is still the first thing people see.'; } },
    ],
  },
  {
    id: 'street', title: 'The whole street', when: (s, now) => (!now.winter && s.week > 2 ? {} : null),
    text: (s) => `Four neighbors want to be done on the same day, if you take 20% off your ${money(s.price)}. One stop, four driveways.`,
    answers: (s, d, t) => [
      { label: 'Take all four', what: `${money(s.price * 3.2)} for 4 jobs at your usual cost, and 4 new regulars.`, go: () => { s.extra.sales += Math.round(s.price * 3.2); spend(s, 4 * t.jobCost(), 4); t.newRegulars(4); return 'One truck, one hose, one very shiny street. All four want you back.'; } },
      { label: 'Full price or nothing', what: '1 in 3 they agree. Otherwise they find someone else.', go: (_, __, lent) => {
        if (!lent.lucky(33)) return 'They went with a cousin who owns a pressure washer.';
        s.extra.sales += s.price * 4;
        spend(s, 4 * t.jobCost(), 4);
        t.newRegulars(4);
        return 'They talked it over, and decided that they wanted it done well.';
      } },
      { label: 'Too busy', what: 'Free. The week stays as planned.', go: () => 'You said maybe next time.' },
    ],
  },
  {
    id: 'poach', title: 'A red van in the driveway', when: (s, now, h) => (now.rival ? regular(s, h) : null),
    text: (s, d) => `The rival is parked outside ${familyOf(d.home).replace('the ', 'the ')}, one of yours, with a clipboard and a lower price.`,
    answers: () => [
      { label: 'Match the price', what: '$90 off their next wash. They stay.', go: (s) => { spend(s, 90); return 'They stayed. The red van is trying next door.'; } },
      { label: 'Call and ask them to stay', what: 'Free. Your stars decide it: better than even at 4.5.', go: (s, d, t) => { if (t.lucky(55 + (s.stars - 4.5) * 60)) return '"We like your people," they said. That is worth more than a coupon.'; t.leave(d, true); return 'They were nice about it. The van is already unrolling a hose.'; } },
      { label: 'Let them go', what: 'Free. The house becomes the rival\'s.', go: (s, d, t) => { t.leave(d, true); return 'You cannot chase everyone. They have a new sign on the lawn.'; } },
    ],
  },
  {
    id: 'winback', title: 'The rival left a mess', when: (s, now, h) => (!now.rival && s.rivals.length ? { ...s.rivals[h % s.rivals.length] } : null),
    text: (s, d) => `${d.from === 2 ? 'The manager of a building you used to wash' : cap(familyOf(d.home))} went with the rival, and now the siding is streaked and nobody answers the phone. They are calling you.`,
    answers: (s, d, t) => [
      { label: 'Put it right for free', what: '$60 and the time of 2 jobs. They are yours again, and they tell people.', go: () => { spend(s, 60, 2); t.winBack(d); starsBy(s, 0.03); return 'It took all morning. They have already told the street who did it.'; } },
      { label: 'Come back at the usual price', what: 'Free. Half the time they do.', go: (_, __, lent) => { if (lent.lucky(50)) { t.winBack(d); return 'They booked. They did not bring up the other company, and neither did you.'; } t.forget(d); return 'They decided to wash it themselves.'; } },
      { label: 'Not your mess', what: 'Free. They find somebody else.', go: () => { t.forget(d); return 'You made your choice, and they had made theirs.'; } },
    ],
  },
  {
    id: 'pump', title: 'A rattle in the pump', when: (s) => (s.week >= 8 && s.week <= 10 && !s.serviced ? {} : null),
    text: () => 'The mechanic does not like the sound of your main pump. It would probably last a while longer. Probably.',
    answers: () => [
      { label: 'Service it now', what: '$170. It will not break down in the coming weeks.', go: (s) => { spend(s, 170); s.serviced = true; return 'New seals and a new belt. It purrs.'; } },
      { label: 'Run it until it breaks', what: 'Free today. The repair will be $450 when it comes.', go: () => 'It rattled all the way down the street.' },
    ],
  },
  {
    id: 'school', title: 'The school team', when: (s) => (s.week > 3 ? {} : null),
    text: () => 'The school softball team needs shirts, and wants to put your name on the back.',
    answers: () => [
      { label: 'Pay for the shirts', what: '$240. People notice, and your crew is proud of it.', go: (s) => { spend(s, 240); starsBy(s, 0.06); s.crew.forEach((p) => moodBy(p, 5)); return 'They lost 14 to 2 in very good shirts.'; } },
      { label: 'Wash their dugout instead', what: 'The time of 2 jobs. Some people notice.', go: (s) => { spend(s, 0, 2); starsBy(s, 0.03); return 'The coach had forgotten that it was green.'; } },
      { label: 'Not this year', what: 'Free.', go: () => 'The bakery paid for them.' },
    ],
  },
  {
    id: 'feud', title: 'Two people, one radio', when: (s, now, h) => (s.crew.length > 1 ? { who: s.crew[h % s.crew.length].id, other: s.crew[(h + 1) % s.crew.length].id } : null),
    text: (s, d, t) => `${t.person(d.who).name} and ${t.person(d.other).name} are not speaking. It started over the radio, and it is not about the radio.`,
    answers: (s, d, t) => [
      { label: 'Take them both to lunch', what: '$70 and the time of 2 jobs. Both feel better.', go: () => { spend(s, 70, 2); moodBy(t.person(d.who), 7); moodBy(t.person(d.other), 7); return 'It was about who cleans out the truck. It usually is.'; } },
      { label: `Take ${t.person(d.who)?.name}'s side`, what: 'Free. One is pleased, and the other is not.', go: () => { moodBy(t.person(d.who), 7); moodBy(t.person(d.other), -15); return `${t.person(d.other).name} turned the radio off, and has not turned it on since.`; } },
      { label: 'They are adults', what: 'Free. It sours the week for both.', go: () => { moodBy(t.person(d.who), -7); moodBy(t.person(d.other), -7); return 'Nobody has said a word in the yard since Tuesday.'; } },
    ],
  },
  {
    id: 'brakes', title: 'Soft brakes', when: (s, now, h) => (s.crew.length ? { who: s.crew[h % s.crew.length].id } : null),
    text: (s, d, t) => `${t.person(d.who).name} says the truck's brakes feel soft, and would rather not drive it like that.`,
    answers: (s, d, t) => [
      { label: 'Off to the mechanic today', what: '$210 and the time of 3 jobs.', go: () => { spend(s, 210, 3); moodBy(t.person(d.who), 5); return 'The pads were down to the metal. Good call.'; } },
      { label: 'Pay for a night repair', what: '$380. No jobs lost.', go: () => { spend(s, 380); moodBy(t.person(d.who), 5); return 'It was back in the yard before sunrise, and stops like a truck should.'; } },
      { label: 'It can wait', what: 'Free, and not fair to ask. 1 in 2 it costs you $600 and a day, and they will not forget you asked.', go: (_, __, lent) => {
        moodBy(t.person(d.who), -12);
        if (lent.lucky(50)) return 'Nothing happened this time.';
        spend(s, 600, 4);
        moodBy(t.person(d.who), -10);
        return 'It rolled through a stop sign and into a mailbox. Nobody was hurt. Everybody knows that you were told.';
      } },
    ],
  },
  {
    id: 'cancel', title: 'Nobody home', when: (s, now, h) => (s.week > 4 ? regular(s, h) : null),
    text: (s, d) => `The truck drove across town, and ${familyOf(d.home)} had forgotten. It is the second time. The crew lost an hour.`,
    answers: () => [
      { label: 'Let it go', what: 'The time of 1 job. They stay, and feel bad about it.', go: (s) => { spend(s, 0, 1); starsBy(s, 0.02); return 'They left cookies on the truck. The crew did not mind waiting quite so much.'; } },
      { label: 'Charge for the trip', what: 'You keep $75 and lose the time of 1 job. 1 in 3 they leave.', go: (s, d, t) => { spend(s, -75, 1); if (t.lucky(67)) return 'They paid, and put the next one on the fridge.'; t.leave(d); return 'They paid, and that was the last of them.'; } },
    ],
  },
];
export const dilemma = (id) => DILEMMAS.find((one) => one.id === id);
