// ================= ROUND 2 · WAVE 3: Celebration pages (Ancy, 18 Nov: "one whole page which is celebrated for success") =================
// Shown once, the day it happens. One picture (placeholder for now), one big line, the proof in one sentence, one next step.
// Research: small wins keep people going (Gal and McShane); the next step rides the good mood (goal gradient, fresh start).

const CELE = {
  loanFree: () => {
    const all = 19, monthly = 139310, half = Math.round(monthly / 2), p = projection(0, half, 60);
    return { tab: 'money', when: 'Loan-free · Aug 2029', title: 'You’re loan-free', line: `All ${all} loans paid off. ₹${fmt(monthly)} a month is yours again.`,
      next: ['Give it a job', `Put half, ₹${fmt(half)}, into savings. In five years that’s about ${short(p[60])}.`, 'Save half', 'celeDone|Half goes to savings from September', 'Decide on payday'],
      foot: 'Ancy sees this too.' };
  },
  goal: () => ({ tab: 'money', photo: 'Amma and Appa', when: 'Goal reached · 25 Jan 2027', title: 'The gift is ready',
    line: 'Amma and Appa’s gift: ₹40,000 put in over 10 months.',
    next: ['Bought it?', 'Mark it used. Cove closes the goal and takes ₹40,000 out of Savings.', 'Mark it used', 'celeDone|Goal closed. ₹40,000 used', 'Not yet'],
    foot: 'Ancy’s goal. You both see this.' }),
  fund: () => { const ess = W1.essentials(), t3 = 3 * ess;
    return { tab: 'money', when: 'Emergency fund · 25 May 2027', title: 'Your emergency fund is full',
      line: `₹3,00,000 put away. About a month of rent, bills, EMIs and groceries.`,
      next: ['Go for three months?', `Three months is ${short(t3)} for you two. Keep the same ₹15,000 SIP and Cove moves the goal.`, `Raise it to ${short(t3)}`, `celeDone|Goal raised to ${short(t3)}`, 'Keep ₹3L'],
      foot: 'Ancy sees this too.' }; },
  budget: () => ({ tab: 'money', when: 'Budget held · September', title: 'September stayed inside the budget',
    line: '₹46,180 of ₹50,000. ₹3,820 left over.',
    next: ['Keep what’s left', 'Put the ₹3,820 into Emergency fund before it blends into October.', 'Put it in', 'celeDone|₹3,820 is in Emergency fund', 'Not now'],
    link: ['Read September’s report', 'celeReport'], foot: 'Ancy sees this too.' }),
  bills: () => ({ tab: 'money', when: 'All paid · October', title: 'Every bill is paid',
    line: '22 bills, ₹1,45,907. Nothing more to pay till Mon 2 Nov.',
    next: ['Next up', 'Rent, ₹85,000, on Mon 2 Nov. Cove reminds you on the 31st.', 'See November’s bills', 'celeDone|November’s bills are lined up', ''],
    foot: 'Either of you can see it’s done.' }),
  habit: () => ({ tab: 'time', when: 'Day 66 · Wed 28 Oct', title: 'Morning walk stuck',
    line: '66 days kept. It’s part of your day now.',
    next: ['Start the next one on Monday?', 'Mondays make a good fresh start. One small habit at a time.', 'Start a habit', 'celeHabit', 'Not now'],
    foot: 'Ancy walked 58 of them with you.' }),
};
const CELE_LIST = [['loanFree', 'Loan-free', 'Loans'], ['goal', 'Goal reached', 'Savings'], ['fund', 'Emergency fund full', 'Savings'], ['budget', 'Budget held', 'Spends'], ['bills', 'All bills paid', 'Bills'], ['habit', 'Habit sticks, day 66', 'Habits']];

function celePage(c, id) {
  const [nt, nl, cta, act, sec] = c.next;
  const pic = c.photo ? `<div class="w3-photo">${i2('camera', 26)}<span>Your photo</span><span class="w3-pn">${esc(c.photo)}</span></div>` : illo({ loanFree: 'loan-free', fund: 'fund-full', budget: 'budget-held', bills: 'bills-paid', habit: 'habit-sticks' }[id] || 'loan-free', 200);
  return `${backBar()}<div class="w1-cele">${pic}
    <div class="lab good-ink" style="margin-top:28px">${nums(c.when)}</div>
    <h1 class="h1 w3-t">${esc(c.title)}</h1>
    <div class="meta" style="font-size:16px;margin-top:6px">${nums(c.line)}</div></div>
    <div class="card" style="margin-top:28px"><div class="b6" style="font-size:17px">${esc(nt)}</div><div class="meta" style="margin-top:4px">${nums(nl)}</div>
      <div class="hc-acts"><button class="btn burnt sm" data-a="${act}">${nums(cta)}</button>${sec ? `<button class="btn sm line" data-a="back">${nums(sec)}</button>` : ''}</div></div>
    ${c.link ? linkTo(c.link[0], c.link[1]) : ''}
    <div class="meta" style="text-align:center;margin-top:18px">${nums(c.foot)}</div>`;
}
SCREENS.cele = {
  tab: 'money',
  render(p) { const c = (CELE[p.id] || CELE.loanFree)(); this.tab = c.tab; return celePage(c, p.id in CELE ? p.id : 'loanFree'); },
};
Object.assign(ACT, {
  celeDone: msg => { back(); toast(msg); },
  celeReport: () => { back(); setTimeout(() => sheet('report', { m: 'September' }), 380); },
  celeHabit: () => { S.habStart = 'Mon 26 Oct'; back(); setTimeout(() => { root('habits'); setTimeout(() => sheet('addHabit'), 380); }, 380); },
});
// navTab reads SCREENS[name].tab, so make it follow the page shown
const _navTabW3 = navTab;
navTab = function () { const t = cur(); if (t && t.name === 'cele') { const c = (CELE[t.p.id] || CELE.loanFree)(); return c.tab; } return _navTabW3(); };

// A list of them, for review (side panel: Celebration pages)
SCREENS.celeList = {
  tab: 'home',
  render() {
    return `${backBar()}<h1 class="h1">Celebrations</h1><div class="sub">One whole page, shown once, the day it happens.</div>
    <div class="sec"><div class="rows">${[['loanClosed', 'A loan closes', 'Loans']].concat(CELE_LIST).map(([k, t, w]) => `<button class="row" data-a="${k === 'loanClosed' ? 'go|loanClosed|back=1' : 'go|cele|id=' + k}"><span class="grow"><div class="t">${t}</div><div class="s">${w}</div></span>${chev()}</button>`).join('')}</div></div>`;
  },
};

// The last bill of the month, marked paid → the bills page celebrates
const _markPaidW3 = ACT.markPaid;
ACT.markPaid = id => {
  _markPaidW3(id);
  if (S.monthName === 'October' && bsItems().every(x => isPaid(x))) setTimeout(() => go('cele', { id: 'bills' }), 420);
};
