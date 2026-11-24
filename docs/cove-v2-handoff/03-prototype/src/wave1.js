// ================= WAVE 1 (23 Nov): money pages redesigned with the research =================
// Money · Income · Spends · Bills · Loans · Savings · Month report. Kit v2 pictures as heroes, plus the small
// research additions: payday countdown, give it a job, big-spend pause, yearly bills set aside, price change,
// still using it, pick a loan plan, roll closed EMIs, share of pay, loan closed page, savings rate, emergency
// fund sized for you, goal photos, what moved, worth it, seen by both. Who pays / who earns tiles are gone.

const mAhead = k => monthName(k); // 0 = Oct ’26
const W1 = { essentials: () => bsTotal() + emiTotal() + 12000 }; // rent and bills, EMIs, groceries
const pctOfPay = x => regularPay() ? Math.round(x / regularPay() * 100) : 0;
const thinBar = (v, max, mark, color = 'var(--ink)') => `<div class="w1-bar"><i style="width:${Math.min(100, v / max * 100)}%;background:${color}"></i>${mark != null ? `<u style="left:${mark / max * 100}%"></u>` : ''}</div>`;
const optCard = (on, title, line, act) => `<button class="w1-opt ${on ? 'on' : ''}" data-a="${act}"><span class="w1-radio"></span><span class="grow"><div class="b6">${title}</div><div class="meta">${line}</div></span></button>`;
const placeholder = (size, label = 'Illustration') => `<div class="w1-ph" style="width:${size}px;height:${size}px"><span>${label}</span></div>`;

// ---------- loans: plans (no interest; balances are EMI × EMIs left) ----------
function loanPlan({ extra = 0, roll = false } = {}) {
  const L = activeEmis().map(e => ({ id: e.id, name: e.name, amt: e.amt, bal: e.amt * e.left }));
  let m = 0, pool = 0; const closes = [];
  while (L.some(x => x.bal > 0) && m < 120) {
    m++;
    for (const x of L) if (x.bal > 0) x.bal -= Math.min(x.amt, x.bal);
    let free = extra + (roll ? pool : 0);
    for (const x of L.filter(x => x.bal > 0).sort((a, b) => a.bal - b.bal)) { if (free <= 0) break; const t = Math.min(free, x.bal); x.bal -= t; free -= t; }
    for (const x of L) if (x.bal <= 0 && !x.done) { x.done = m; closes.push({ name: x.name, m, amt: x.amt }); if (roll) pool += x.amt; }
  }
  return { months: m, closes };
}
const loanFreeLabel = months => mAhead(months); // loan-free = the month after the last EMI

SCREENS.loans = { tab: 'money', family: 'loans', render(p) { return loansPage(p); } };
function loansPage(p = {}) {
  const et = emiTotal(), nL = activeEmis().length, ls = loanSeries(activeEmis());
  const leftPay = activeEmis().reduce((a, e) => a + e.amt * e.left, 0), allPay = activeEmis().reduce((a, e) => a + e.amt * e.total, 0);
  const last = activeEmis().reduce((m, e) => e.left > m.left ? e : m, activeEmis()[0] || { left: 0, name: '' });
  const list = activeEmis().filter(x => !isPaid(x)).map(e => ({ ...e, type: 'Loan' })).sort((a, b) => a.due - b.due), days = [...new Set(list.map(x => x.due))];
  const base = loanPlan(), rolled = loanPlan({ roll: true }), extra = S.loanExtra || 0, withExtra = loanPlan({ roll: true, extra });
  const share = pctOfPay(et), next = rolled.closes[0];
  const plan = S.loanPlanPick || 'small';
  const paidPct = pct(allPay - leftPay, allPay);
  return `${p.back ? backBar() : ''}<div class="hdr"><h1 class="h1">Loans</h1><div class="hdr-r"><button class="iconbtn burnt" data-a="sheet|addSub|type=Loan" aria-label="Add a loan">${i2('btnplus', 14)}</button></div></div>
  ${S.missedEmi ? `<div class="card" style="margin-bottom:18px"><div class="b6 burnt">${nums('Missed ₹25,201 for Wedding loan')}</div><div class="meta" style="margin-top:4px">Due Sun 25 Oct. Pay it today, then mark it paid.</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="sheet|didPay|e1">Mark it paid</button><button class="b6" data-a="remind">Remind me tonight</button></div></div>` : ''}
  ${loansCard(ls, leftPay, et, paidPct, nL)}
  ${regularPay() ? `<div class="sec">${sech('Share of your pay', nums(share + '%'))}
    <div class="sp8"></div>${thinBar(share, 60, 40, share > 40 ? 'var(--burnt)' : 'var(--ink)')}
    <div class="between m" style="font-size:12px;margin-top:6px;color:var(--graphite)"><span>0%</span><span style="position:relative;left:${40 / 60 * 100 - 50}%">40%</span><span>60%</span></div>
    <div class="meta" style="margin-top:8px">${nums(share <= 30 ? 'Under 40% is calm. You’re well under it.' : share <= 40 ? 'Under 40% is calm. You’re close to it.' : 'Past 40%, lenders get careful. Worth slowing down.')}</div></div>` : ''}
  <div class="sec"><div class="lab">Loan-free in</div><div class="answer" style="margin-top:4px">${S.emis.find(e => e.id === 'e1').closed ? 'Aug 2028' : 'Aug 2029'}</div>
  ${last.left ? `<div class="meta" style="font-size:15px">${nums(`${esc(last.name)} ends last. ${last.left} EMIs to go.`)}</div>` : ''}</div>
  <div class="sec">${sech('Your plan')}
    <div class="stack gap8" style="margin-top:10px">
      ${optCard(plan === 'small', 'Smallest first', next ? nums(`${esc(next.name)} closes first, ${mAhead(next.m - 1)}.`) : 'Quick wins first.', 'loanPlanPick|small')}
      ${optCard(plan === 'cost', 'Costliest first', 'Least interest. Add each loan’s rate to see it.', 'loanPlanPick|cost')}
    </div>
    <div class="w1-roll"><div class="lab">Roll each closed EMI into the next loan</div>
      <div class="between" style="align-items:baseline;margin-top:6px"><span class="m" style="font-size:28px;letter-spacing:-.04em">${loanFreeLabel(rolled.months)}</span><span class="good-ink b6">${nums(`${base.months - rolled.months} months sooner`)}</span></div>
      <div class="meta">${nums(`Loan-free by then, paying the same ${short(et)} a month.`)}</div></div>
    <div class="lab" style="margin-top:18px">Pay a bit more</div>
    <div class="chips" style="margin-top:8px">${[0, 2000, 5000, 10000].map(x => `<button class="chip ${extra === x ? 'on' : ''}" data-a="loanExtra|${x}">${x ? nums('+' + short(x)) : 'No extra'}</button>`).join('')}</div>
    ${extra ? `<div class="meta" style="margin-top:8px">${nums(`+${short(extra)} a month: loan-free ${loanFreeLabel(withExtra.months)}, ${rolled.months - withExtra.months} more months sooner.`)}</div>` : ''}</div>
  <div class="sec">${sech('Coming up')}
  ${days.length ? days.map(d => { const l = list.filter(x => x.due === d); return `<div class="daylab"><span>${d} Oct${d === S.day + 1 ? ' · <span class="burnt">Tomorrow</span>' : ''}</span><span class="m">${l.length > 1 ? '₹' + fmt(l.reduce((a, x) => a + x.amt, 0)) : ''}</span></div><div class="rows">${l.map(itemRow).join('')}</div>`; }).join('') : `<div class="meta" style="padding:14px 0">Nothing else due in October.</div>`}</div>`;
}
// Loans hero as a white card, the same build as the Spent card (Ancy, 23 Nov: "can this be in a card?").
// All loans moved into the card's top row; the "▼ ₹1.39L this month" tag went (it repeated Every month).
const saStat = (l, v) => `<span class="sa-st"><span class="l">${l}</span><span class="v"><b class="m">${v}</b></span></span>`;
function loansCard(ls, leftPay, et, paidPct, nL) {
  return `<div data-fig="Chart v3/Loans left"><div class="sa lc"><div class="sa-top"><span class="sa-title">Left to pay</span><button class="sa-edit" data-a="go|emis">All loans${i2('right', 14)}</button></div>
    <div class="sa-hero"><span class="m sa-big"><i>₹</i>${fmt(leftPay)}</span></div>
    <div class="lc-chart">${payoffLine2(ls, 313, '#fff')}</div>
    <div class="sa-stats">${saStat('Every month', short(et))}${saStat('Paid back', paidPct + '%')}${saStat('Loans', nL + '')}</div></div></div>`;
}
Object.assign(ACT, {
  loanPlanPick: k => { if (k === 'cost') { toast('Add each loan’s interest rate first'); return; } S.loanPlanPick = k; refresh(); },
  loanExtra: x => { S.loanExtra = +x; refresh(); },
});

// The moment a loan closes: a whole page (illustration placeholder for now)
SCREENS.loanClosed = {
  tab: 'money',
  render(p = {}) {
    const rolled = loanPlan({ roll: true }), first = rolled.closes[0] || { name: 'AC instalment', m: 3, amt: 3974 };
    const e = activeEmis().find(x => x.name === first.name) || { total: 12, amt: first.amt };
    const nextT = activeEmis().filter(x => x.name !== first.name).map(x => ({ ...x, bal: x.amt * x.left })).sort((a, b) => a.bal - b.bal)[0];
    const sooner = nextT ? Math.max(1, nextT.left - Math.ceil(nextT.bal / (nextT.amt + first.amt))) : 0;
    const done = S.rolledTo;
    return `${backBar()}<div class="w1-cele">${illo('loan-closed', 200)}
      <div class="lab good-ink" style="margin-top:28px">Loan closed · ${mAhead(first.m - 1)}</div>
      <h1 class="h1" style="margin-top:8px;font-size:34px">${esc(first.name)} is done</h1>
      <div class="meta" style="font-size:16px;margin-top:6px">${nums(`${e.total} of ${e.total} EMIs paid. ₹${fmt(first.amt)} a month is free now.`)}</div></div>
      ${nextT ? `<div class="card" style="margin-top:28px"><div class="b6" style="font-size:17px">${done ? nums(`₹${fmt(first.amt)} now goes to ${esc(nextT.name)}`) : 'Put it on the next loan?'}</div>
        <div class="meta" style="margin-top:4px">${nums(`${esc(nextT.name)} closes ${sooner} ${sooner === 1 ? 'month' : 'months'} sooner. Same money, one loan fewer.`)}</div>
        ${done ? '' : `<div class="hc-acts"><button class="btn burnt sm" data-a="rollTo">${nums(`Put it on ${esc(nextT.name)}`)}</button><button class="btn sm line" data-a="back">Keep it free</button></div>`}</div>` : ''}
      <div class="meta" style="text-align:center;margin-top:18px">${nums(`${activeEmis().length - 1} loans left`)}</div>`;
  },
};
ACT.rollTo = () => { S.rolledTo = true; refresh(); toast('Rolled over. One loan fewer, sooner'); };

// ---------- new loan: share of pay ----------
const _addSubRender = SHEETS.addSub.render;
SHEETS.addSub.render = function (p) {
  const html = _addSubRender.call(this, p);
  if (!L || L.type !== 'Loan' || !regularPay()) return html;
  const a = +String(L.amt).replace(/[^\d]/g, '') || 0; if (!a) return html;
  const now = pctOfPay(emiTotal()), after = pctOfPay(emiTotal() + a);
  const card = `<div class="w1-foir"><div class="between"><span class="lab">Loans, share of your pay</span><span class="m">${now}% → <b class="${after > 40 ? 'burnt' : ''}">${after}%</b></span></div>${thinBar(after, 60, 40, after > 40 ? 'var(--burnt)' : 'var(--ink)')}
    <div class="meta" style="margin-top:6px">${after <= 40 ? nums(`This takes loans to ${after}% of your pay. Calm under 40%.`) : nums(`This takes loans to ${after}% of your pay. Lenders get careful past 40%. Worth a second look.`)}</div></div>`;
  return html.replace('<div class="sp24"></div><button class="btn burnt" data-a="lsave">', card + '<div class="sp24"></div><button class="btn burnt" data-a="lsave">');
};

// ---------- Savings: saved from pay first, then worth growing, emergency fund, goals with photos ----------
SCREENS.savings = {
  tab: 'money', family: 'savings',
  render(p = {}) {
    const sv = savingsSeries(), now = savedNow(), put = putIn(), sip = sipTotal() + (S.payJob ? S.payJob.amt : 0), pay = regularPay(), rate = pctOfPay(sip);
    const ef = S.goals.find(g => g.id === 'g1'), ess = W1.essentials(), target = 3 * ess, have = ef ? ef.saved : 0, months = have / ess;
    const missed = S.missedSaving;
    return `${p.back ? backBar() : ''}<div class="hdr"><div><h1 class="h1">Savings</h1><div class="sub">${S.goals.length} goals</div></div><div class="hdr-r"><button class="iconbtn burnt" data-a="sheet|addSaving" aria-label="Add a saving">${i2('btnplus', 14)}</button></div></div>
    ${missed ? `<div class="card" style="margin-bottom:18px"><div class="b6 burnt">${nums('Missed ₹4,000 for Amma & Appa’s gift')}</div><div class="meta" style="margin-top:4px">Due Sun 25 Oct. Put it in now, or skip this month.</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="sheet|didPut|c1">Put it in</button><button class="b6" data-a="skipSave">Skip this month</button></div></div>` : ''}
    <div class="lab">Saved from pay · ${S.monthName}</div>
    ${heroM(sip, 'md')}
    ${pay ? `<div class="sp8"></div>${thinBar(rate, 20, 10, 'var(--good)')}<div class="between m" style="font-size:12px;margin-top:6px;color:var(--graphite)"><span>0%</span><span>10%</span><span>20%</span></div>
    <div class="meta" style="margin-top:8px">${rate >= 10 ? nums(`${rate}% of your pay. That’s the habit that grows.`) : nums(`${rate}% of your pay. 10% would be ${short(Math.round(pay / 10))} a month.`)}</div>` : ''}
    <div class="sp24"></div>${worthCard(sv, now, put)}
    ${ef ? `<div class="sec">${sech('Emergency fund', 'Sized for you')}
      <div class="sp8"></div><div class="between" style="align-items:baseline"><span class="m" style="font-size:28px;letter-spacing:-.04em">${short(have)}</span><span class="meta">${months < 1 ? nums(`covers ${Math.max(1, Math.round(months * 30 / 7))} weeks`) : nums(`covers ${Math.round(months * 10) / 10} months`)}</span></div>
      <div class="sp8"></div>${thinBar(have, target, ef.target, 'var(--good)')}
      <div class="between m" style="font-size:12px;margin-top:6px;color:var(--graphite)"><span>₹0</span><span>${nums('Goal ' + short(ef.target))}</span><span>${nums('3 months ' + short(target))}</span></div>
      <div class="meta" style="margin-top:10px">${nums(`Three months of rent, bills, EMIs and groceries is ${short(target)} for you two. Your ${short(ef.target)} goal covers about one.`)}</div>
      ${S.efRaised ? '<div class="b6 good-ink" style="margin-top:10px">Goal raised to three months</div>' : `<div class="hc-acts"><button class="btn burnt sm" data-a="efRaise">${nums('Raise the goal to ' + short(target))}</button><button class="btn sm line" data-a="toast|Keeping ₹3L. You can change it anytime">${nums('Keep ' + short(ef.target))}</button></div>`}</div>` : ''}
    <div class="sec"><div class="between"><div class="tabs">${[['goals', 'Goals'], ['port', 'Portfolio']].map(([k, l]) => `<button class="tab ${S.savTab === k ? 'on' : ''}" data-a="savTab|${k}">${l}</button>`).join('')}</div><span class="meta">${S.savTab === 'goals' ? 'By what you put in' : nums(S.holdings.length + ' kinds · worth now')}</span></div><div class="sp16"></div>
    ${S.savTab === 'goals' ? goalsGrid() : portfolio()}</div>
    <div class="sec">${sech('Coming up')}
      <div class="rows">${S.savDue.filter(c => c.state !== 'done').map(c => { const g = S.goals.find(x => x.id === c.goal); return `<button class="row" data-a="${c.state === 'by' || c.state === 'miss' ? 'sheet|didPut|' + c.id : 'go|goal|' + c.goal}"><span class="grow"><div class="t">${nums(`₹${fmt(c.amt)} for ${g ? esc(g.name) : 'savings'}`)}</div><div class="s">${c.date}${g && g.kind ? ' · ' + esc(g.kind) : ''}${c.state === 'auto' ? '' : ' · Put it in, then tick it'}</div></span>${c.state === 'auto' ? '<span class="b6 gr" style="font-size:13px">Auto</span>' : `<span class="circ ${c.state === 'miss' ? 'miss' : ''}"></span>`}</button>`; }).join('')}</div></div>
    <div class="sec">${sech('History', 'Newest first')}${[...new Set(S.history.map(h => h.month))].map(m => { const l = S.history.filter(h => h.month === m); return `<div class="daylab"><span>${m}</span><span class="m">${l.length > 1 ? '₹' + fmt(l.reduce((a, h) => a + h.amt, 0)) : ''}</span></div><div class="rows">${l.map(h => `<div class="row"><span class="grow"><div class="t">${esc(h.goal)}</div><div class="s">${esc(h.line)}</div></span><span class="a">${mny(h.amt)}</span></div>`).join('')}</div>`; }).join('')}</div>`;
  },
};
ACT.efRaise = () => { const g = S.goals.find(x => x.id === 'g1'); const old = g.target; g.target = Math.round(3 * W1.essentials() / 10000) * 10000; S.efRaised = true; refresh(); toast(`Emergency fund goal is ${short(g.target)} now`, () => { g.target = old; S.efRaised = false; }); };
// Worth now as a white card, the same build as the Spent and Loans cards. "Values from 1 Oct" is its link (opens Update
// values), so the separate values card and the "Future you" insight card went.
function worthCard(sv, now, put) {
  return `<div data-fig="Chart v3/Worth growing"><div class="sa lc"><div class="sa-top"><span class="sa-title">Worth now</span><button class="sa-edit" data-a="sheet|updateValues">Values from ${S.valuesFrom}${i2('right', 14)}</button></div>
    <div class="sa-hero"><span class="m sa-big"><i>₹</i>${fmt(now)}</span></div>
    <div class="lc-chart" style="margin-top:12px">${growthFuture(sv, 313, '#fff')}</div>
    <div class="sa-stats">${saStat('Put in', short(put))}<span class="sa-st"><span class="l">Grown</span><span class="v"><b class="m good-ink">${nums('+' + short(now - put) + ' · ' + (Math.round((now - put) / put * 1000) / 10) + '%')}</b></span></span></div></div></div>`;
}
const milestone = p => p >= 100 ? 'Reached' : p >= 75 ? 'Almost there' : p >= 50 ? 'Past halfway' : p >= 25 ? 'A quarter in' : p > 0 ? 'Started' : '';
function goalsGrid() {
  // Ancy, 24 Nov ("few places look very odd"): the % sat inside a ring too small for it, cards had different heights.
  // Now: photo, name (up to two lines), amount, a hairline progress line, then % and the date on one line.
  return `<div class="cards2">${S.goals.map(g => { const p = pct(g.saved, g.target); return `<button class="card w1-goal" style="text-align:left" data-a="go|goal|${g.id}">
    <div class="w1-photo">${i2('image', 18)}<span>Add a photo</span></div>
    <div class="w1-gname b6">${esc(g.name)}</div><div class="meta m">${shk(g.saved)} of ${shk(g.target)}</div>
    ${lineBars(35, Math.round(35 * p / 100), 'var(--good)', 'var(--line)', 12)}
    <div class="between" style="margin-top:6px"><span class="m" style="font-size:13px">${p}%</span><span class="meta" style="font-size:13px">${g.saved ? 'By ' + g.by : 'Starts ' + (g.starts || 'next month')}</span></div></button>`; }).join('')}
    <button class="card" style="background:transparent;border:1.5px dashed var(--ghost);display:grid;place-items:center" data-a="sheet|newGoal"><span style="display:grid;place-items:center;gap:6px">${i2('btnplus', 14)}<span class="b6 gr">New goal</span></span></button></div>`;
}


// ---------- Bills: the month as dots, still using it, price change, yearly bills set aside ----------
const YEARLY = [
  { id: 'y1', name: 'Health insurance', amt: 18000, month: 'Mar', set: 13500 },
  { id: 'y2', name: 'Diwali gifts', amt: 24000, month: 'Oct', set: 2000 },
  { id: 'y3', name: 'Car service', amt: 9000, month: 'Feb', set: 6000 },
];
SCREENS.bills = {
  tab: 'money', family: 'spends',
  render() {
    const t = S.billTab || 'All', every = bsItems(), all = every.filter(x => t === 'All' || (t === 'Bills' ? x.type === 'Bill' : x.type === 'Sub'));
    const counts = { All: every.length, Bills: S.bills.length, Subs: every.length - S.bills.length };
    const toGo = all.filter(x => !isPaid(x)), paid = all.filter(x => isPaid(x));
    const left = toGo.reduce((a, x) => a + x.amt, 0), last = toGo.length ? Math.max(...toGo.map(x => x.due)) : null;
    const gdays = [...new Set(toGo.map(x => x.due))].sort((a, b) => a - b), pdays = [...new Set(paid.map(x => x.due))].sort((a, b) => b - a);
    const day = (d, l, paidDay) => `<div class="daylab"><span>${d} Oct${paidDay ? ' · <span class="good">Paid</span>' : d === S.day + 1 ? ' · <span class="burnt">Tomorrow</span>' : ''}</span><span class="m">${l.length > 1 ? '₹' + fmt(l.reduce((a, x) => a + x.amt, 0)) : ''}</span></div><div class="rows">${l.map(itemRow).join('')}</div>`;
    const one = toGo.length === 1 ? toGo[0] : null, yearly = S.subs.filter(u => u.yearly);
    const yTot = YEARLY.reduce((a, y) => a + Math.round(y.amt / 12), 0);
    const gym = S.subs.find(u => u.id === 'u11');
    return `${backBar(`<button class="iconbtn burnt" data-a="sheet|addBill${t === 'Subs' ? '|type=Subscription' : ''}" aria-label="Add a bill">${i2('btnplus', 14)}</button>`)}<h1 class="h1">Bills</h1><div class="sub">${nums(`₹${fmt(bsTotal())} a month`)}</div>
    <div class="sp12"></div><div class="tabs fit">${['All', 'Bills', 'Subs'].map(k => `<button class="tab ${t === k ? 'on' : ''}" data-a="billTab|${k}">${BILL_TABS[k]} <span class="n">${counts[k]}</span></button>`).join('')}</div>
    <div class="sp20"></div><div class="between"><span class="lab">Left in ${S.monthName}</span><span class="lab">${nums(`${toGo.length} of ${all.length} to go`)}</span></div>${heroM(left)}
    <div class="meta">${one ? `${esc(one.name)} ${one.due === S.day + 1 ? 'tomorrow' : 'on ' + dueLabel(one.due)}, then ${S.monthName} is done.` : last ? `Last one is ${dueLabel(last)}. Then ${S.monthName} is done.` : `${S.monthName} is done.`}</div>
    ${S.scn !== 'dayone' && S.monthName === 'October' ? `<div class="sp16"></div><div data-fig="Chart v2/Bills this month">${billsCal({ items: all.map(x => ({ paid: isPaid(x), amt: x.amt, name: x.name, due: x.due })), today: S.day })}</div>` : ''}
    ${gym && t !== 'Bills' && !S.gymChecked ? `<div class="card" style="margin-top:18px"><div class="b6" style="font-size:17px">Still using Cult gym?</div><div class="meta" style="margin-top:4px">${nums(`₹${fmt(gym.amt)} a month. Last checked in July. One tap, every three months.`)}</div><div class="hc-acts"><button class="btn burnt sm" data-a="gymKeep">Keep it</button><button class="btn sm line" data-a="gymCancel">Cancel it</button></div></div>` : ''}
    ${toGo.length ? `<div class="sec">${sech('Due')}${gdays.map(d => day(d, toGo.filter(x => x.due === d))).join('')}</div>` : ''}
    <div class="sec">${sech(`Paid in ${S.monthName}`, mny(paid.reduce((a, x) => a + x.amt, 0)))}${pdays.slice(0, S.billsMore ? 99 : 3).map(d => day(d, paid.filter(x => x.due === d), true)).join('')}
    ${!S.billsMore && pdays.length > 3 ? `<button class="btn white" style="margin-top:12px" data-a="billsMore">All ${paid.length} paid</button>` : ''}</div>
    ${t !== 'Subs' ? `<div class="sec">${sech('Yearly, set aside monthly', nums(`₹${fmt(yTot)} a month`))}
      <div class="meta" style="margin-top:6px">Cove puts a little aside each month, so the big ones are ready.</div>
      <div class="rows">${YEARLY.map(y => `<div class="row" style="display:block;padding:12px 0"><div class="between"><span class="t">${esc(y.name)}</span><span class="a">${mny(y.amt)}</span></div>
        <div class="between meta" style="margin:4px 0 8px"><span>${nums(`₹${fmt(Math.round(y.amt / 12))} a month`)}</span><span class="${y.set >= y.amt * 0.7 ? 'good-ink' : ''}">Ready by ${y.month}</span></div>${thinBar(y.set, y.amt, null, 'var(--good)')}</div>`).join('')}</div></div>` : ''}
    ${t !== 'Bills' && yearly.length ? `<div class="sec">${sech('Once a year')}<div class="rows">${yearly.map(u => `<div class="row"><span class="grow"><div class="t">${esc(u.name)}${u.justAdded ? ' <span class="tag">Just added</span>' : ''}</div><div class="s">${u.cat} · 15 ${u.month}</div></span><span class="a">${mny(u.amt)}</span></div>`).join('')}</div></div>` : ''}`;
  },
};
Object.assign(ACT, {
  gymKeep: () => { S.gymChecked = true; refresh(); toast('Kept. Cove asks again in January'); },
  gymCancel: () => { S.gymChecked = true; refresh(); toast('Cancel it with Cult, then Cove stops counting it', () => { S.gymChecked = false; }); },
});
const _itemRow = itemRow;
itemRow = function (x) {
  const h = _itemRow(x);
  if (x.id === 'u13') return h.replace('<div class="s">' + x.cat, `<div class="s">${x.cat} · <span class="burnt">${nums('up ₹150 from September')}</span>`);
  return h;
};
const _subSheet = SHEETS.subSheet.render;
SHEETS.subSheet.render = function (p) {
  const h = _subSheet.call(this, p), u = S.subs.concat(S.bills).find(x => x.id === p.id); if (!u) return h;
  const how = `<div class="drow"><span>Paid from</span><span class="v">${u.how === 'you' ? 'You pay it · UPI' : nums('Bank ••7781 · autopay')}</span></div>${u.id === 'u13' ? `<div class="drow"><span>Price</span><span class="v burnt">${nums('Up ₹150 from ₹499')}</span></div>` : ''}`;
  return h.replace('<div class="drow"><span>Remind me</span>', how + '<div class="drow"><span>Remind me</span>') .replace('<div class="sp20"></div>', '<div class="meta" style="margin-top:10px">Either of you can take this over. It’s all here.</div><div class="sp20"></div>');
};

// ---------- Spends: the dial is the hero; a small pause on big spends ----------
// Spends hero, from Ancy's reference (23 Nov: "the details need to match and be better"): a white card. SPENT IN
// OCTOBER with Edit budget on the right; the spend big with the budget after it; a shallow arc: the month, from the
// 1st (a small dot) to the day the money runs out (a burnt dot), solid with a soft shadow; past it in burnt when the
// budget ran out; today a big dot with a tick above; the days left dashed just outside; a dotted track with end dots
// and a few faint ticks before the month starts. Then Left · Your pace · Keep to.
function spendArc(st) {
  const W = 353, c = 273, sg = 56, R = (c * c / 4 + sg * sg) / (2 * sg), apexY = 158, cx = W / 2, cy = apexY + R, th = Math.asin(c / 2 / R), dim = S.daysInMonth;
  const P = (t, r) => { const f = -th + 2 * th * t; return [cx + r * Math.sin(f), cy - r * Math.cos(f)]; };
  const arc = (t0, t1, r) => { let d = ''; for (let i = 0; i <= 48; i++) { const [x, y] = P(t0 + (t1 - t0) * i / 48, r); d += (i ? ' L' : 'M') + x.toFixed(1) + ' ' + y.toFixed(1); } return d; };
  const t = d => (d - 1) / (dim - 1), now = t(S.day), over = st.tot > S.budget, outDay = over ? (st.ranOut || 27) : st.runsOut, end = outDay ? t(outDay) : 1;
  const dot = (tt, r, d, fill, ring) => { const [x, y] = P(tt, r); return `<circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="${d / 2}" fill="${fill}"${ring ? ' stroke="var(--paper)" stroke-width="2.5"' : ''}/>`; };
  const radial = (tt, r1, r2, col, w = 1.5) => { const [a1, b1] = P(tt, r1), [a2, b2] = P(tt, r2); return `<line x1="${a1.toFixed(1)}" y1="${b1.toFixed(1)}" x2="${a2.toFixed(1)}" y2="${b2.toFixed(1)}" stroke="${col}" stroke-width="${w}" stroke-linecap="round"/>`; };
  let svg = `<defs><filter id="saSh" x="-10%" y="-20%" width="120%" height="160%"><feDropShadow dx="0" dy="6" stdDeviation="5" flood-color="#000" flood-opacity=".14"/></filter></defs>
    <path d="${arc(-0.08, 1.08, R + 20)}" fill="none" stroke="var(--line)" stroke-width="1.2" stroke-linecap="round" stroke-dasharray="0.01 4.5"/>${dot(-0.08, R + 20, 6, 'var(--ghost)')}${dot(1.08, R + 20, 6, 'var(--ghost)')}
    ${[[-0.06, 'var(--line)'], [-0.045, 'var(--line)'], [-0.03, 'var(--ghost)'], [-0.015, 'var(--mid)']].map(([tt, col]) => radial(tt, R + 2, R + 11, col)).join('')}
    <path d="${arc(0, end, R)}" fill="none" stroke="var(--ink)" stroke-width="2.5" stroke-linecap="round" filter="url(#saSh)"/>
    ${over ? `<path d="${arc(end, now, R)}" fill="none" stroke="var(--burnt)" stroke-width="2.5" stroke-linecap="round"/>` : ''}
    ${dot(0, R, 7, 'var(--ink)')}${outDay ? dot(end, R, 7, 'var(--burnt)') : dot(1, R, 7, 'var(--ink)')}
    <path d="${arc(now + 0.012, 1.08, R + 11)}" fill="none" stroke="var(--mid)" stroke-width="1.5" stroke-dasharray="4 5"/>
    ${radial(now, R + 6, R + 17, 'var(--ink)')}${dot(now, R, 13, 'var(--ink)', 1)}`;
  const [tx, ty] = P(now, R), [sx, sy] = P(0, R), [ex, ey] = P(end, R), pc = v => (v / W * 100).toFixed(1) + '%';
  let labs = `<span class="sa-l" style="left:${pc(sx - 4)};top:${(sy + 12).toFixed(0)}px">${nums('1')} ${S.monthShort}</span>`;
  labs += `<span class="sa-today" style="left:${pc(over ? Math.min(W - 30, tx + 6) : tx)};top:${(ty + 14).toFixed(0)}px">Today</span>`;
  // End label in two lines, anchored to its dot (Ancy, 23 Nov: one line ran into the dashed days-left arc)
  labs += outDay ? `<span class="sa-out${over ? ' l' : ''}" style="left:${pc(over ? ex - 6 : ex)};top:${(ey + (over ? 10 : 12)).toFixed(0)}px">${over ? 'Ran out' : 'Runs out'}<br>${nums(outDay + '')} ${S.monthShort}</span>`
    : `<span class="sa-ok l" style="left:${pc(ex + 6)};top:${(ey + 12).toFixed(0)}px">Lasts till<br>${nums(dim + '')} ${S.monthShort}</span>`;
  const dLeft = Math.max(1, dim - S.day), left = S.budget - st.tot, perDay = st.tot / Math.max(1, S.day);
  const stat = (l, v, unit) => `<span class="sa-st"><span class="l">${l}</span><span class="v">${v}${unit ? `<small>${unit}</small>` : ''}</span></span>`;
  const stats = over ? stat('Over by', `<b class="m burnt">${short(-left)}</b>`) + stat('Your pace', `<b class="m">${short(perDay)}</b>`, 'a day') + stat(`Till 1 ${new Date(2026, 10, 1).toLocaleString('en', { month: 'short' })}`, 'Hold big spends')
    : stat('Left', `<b class="m">${short(left)}</b>`) + stat('Your pace', `<b class="m">${short(perDay)}</b>`, 'a day') + stat('Keep to', `<b class="m">${short(Math.floor(left / dLeft))}</b>`, 'a day');
  return `<div class="sa"><div class="sa-top"><span class="sa-title">Spent in ${S.monthName}</span><span class="sa-edit">${i2('edit', 14)}Edit budget</span></div>
    <div class="sa-hero"><span class="m sa-big"><i>₹</i>${fmt(st.tot)}</span><span class="m sa-of">/₹${fmt(S.budget)}</span></div><span class="sa-note">Day-to-day spends. Bills and EMIs not included.</span>
    <div class="sa-arc"><svg viewBox="0 0 ${W} 250" width="100%" height="250">${svg}</svg>${labs}</div><div class="sa-stats">${stats}</div></div>`;
}
function spendHero(st) {
  if (!S.budget) return `<div class="sp8"></div>${heroM(st.tot, 'xl')}${budgetField(st)}`;
  return `<div data-fig="Chart v3/Spent arc"><button class="w1-dial" data-a="sheet|budget" aria-label="Change the budget">${spendArc(st)}</button></div>`;
}
const _spendsRender = SCREENS.spends.render;
SCREENS.spends.render = function (p = {}) {
  if (S.scn === 'dayone') return _spendsRender.call(this, p);
  const st = stats();
  let h = _spendsRender.call(this, p);
  // swap the old hero (number, budget field) for the dial; drop the alert block the insight now covers
  const a = h.indexOf('<div class="between"><span class="lab">Day '), b = h.indexOf('<div class="sp24"></div><div class="lab">Who spent</div>');
  if (a > 0 && b > a) h = h.slice(0, a) + `<div class="sp8"></div>${spendHero(st)}` + h.slice(b);
  const al = alertBlock(st); if (al) h = h.replace(al, '');
  return h;
};
const _spendWarning = spendWarning;
spendWarning = function (a) {
  const w = _spendWarning(a);
  if (w.txt && w.cls.includes('burnt')) return w;
  const allow = dailyAllow(); if (!allow || a < 3 * allow) return w;
  return { cls: 'b6 w1-pause', txt: `That’s ${Math.round(a / allow)} days of budget. Worth it? Then go ahead.` };
};

// ---------- Money: payday countdown, a picture in every column, the money date ----------
// Where the income went (Ancy, 23 Nov): lives inside the Income button ("the first part talks about expenses, the
// second about how the whole income divides"). Style of her budget reference (old Spends 10:1615) after her own pass:
// stepped bars anchored to the right edge, 42px apart (her Bills spacing); each rule runs the running total of the
// income; each bar's 1px hairlines (every 5px) show only where the bar in front doesn't, 8px gap. On each rule the
// amount sits at its left end and the name at the right. Front to back: Bills (Ancy's blue-grey #6C8F96, amount #396D77), Loans (mid),
// Other (ink; groceries and every other spend, everything except dues), Saved (green), Left (burnt).
function incomeSplit(tin, other, W = 325) {
  if (!tin) return '';
  const b = bsTotal(), l = emiTotal(), s = sipTotal(), left = Math.max(0, tin - b - l - other - s);
  return stepBars([{ n: 'Bills', v: b, r: 'bills-r', ln: 'bills-r', t: 'bills-t' }, { n: 'Loans', v: l, r: 'mid', ln: 'mid', t: 'gr' }, { n: 'Others', v: other, r: 'ink', ln: 'ink' }, { n: 'Saved', v: s, r: 'good', ln: 'good', t: 'good-ink' }, { n: 'Left', v: left, r: 'burnt', ln: 'burnt', t: 'burnt' }], W, 'Where the income went');
}
// The stepped hairline graph (Money and Income use the same one). bars run front to back; the last one is the whole.
function stepBars(all, W, title) {
  const bars = all.filter((x, i) => x.v > 0 || i === all.length - 1);
  const step = 42, GAP = 8, B = 40 + (bars.length - 1) * step, tot = bars.reduce((a, x) => a + x.v, 0) || 1;
  let acc = 0, prev = 0, svg = '', labs = '';
  bars.forEach((x, i) => {
    acc += x.v; const len = i === bars.length - 1 ? W : Math.round(acc / tot * W), ry = B - 18 - i * step, x0 = W - len, showTo = i === 0 ? W - 4 : W - prev - GAP - 1;
    let g = `<rect x="${x0}" y="${ry}" width="${len}" height="1" fill="var(--${x.r})"/>`;
    for (let lx = x0; lx <= showTo; lx += 5) g += `<rect x="${lx}" y="${ry + 6}" width="1" height="${B - ry - 6}"/>`;
    svg += `<g fill="var(--${x.ln})">${g}</g>`;
    const val = short(x.v), need = Math.ceil(val.length * 8.4 + 4 + x.n.length * 6.8), rowX = W - Math.max(len, need);
    labs += `<b class="mx-sp m ${x.t || ''}" style="left:${(rowX / W * 100).toFixed(2)}%;top:${ry - 21}px">${val}</b><span class="mx-sl" style="right:0;top:${ry - 17}px">${x.n}</span>`;
    prev = len;
  });
  return `<span class="mx-split" role="img" aria-label="${title}: ${bars.map(x => `${x.n} ${short(x.v)}`).join(', ')}" style="height:${B}px"><svg viewBox="0 0 ${W} ${B}" preserveAspectRatio="none" width="100%" height="${B}" shape-rendering="crispEdges">${svg}</svg>${labs}</span>`;
}

// Income is the first hero (Ancy, 23 Nov: "income as the first hero section without any background"): a light rule
// over each column, INCOME with a chevron (the whole block opens Income), the amount big, where it comes from, and on
// the right PAYDAY IN with the days under it, right-aligned (Ancy's Figma; the ruler went). Under it, where the whole income goes.
// Payday (Ancy, 24 Nov): one person's next pay, named. Same day for both: plain "Payday in". No fixed salary
// (freelance, business): the expected date of the next money the user told us about. No date yet: ask for one.
function paydayInfo() {
  const until = d => d === S.day ? 0 : d > S.day ? d - S.day : S.daysInMonth - S.day + d, dd = t => t === 0 ? 'Today' : `${t} <small>day${t === 1 ? '' : 's'}</small>`;
  const sals = S.income.filter(i => i.kind === 'Every month');
  if (sals.length) { const n = sals.map(i => ({ who: i.who, t: until(i.day) })).sort((a, b) => a.t - b.t), f = n[0];
    return [n.every(x => x.t === f.t) && new Set(n.map(x => x.who)).size > 1 ? 'Payday in' : f.who === 'You' ? 'Your pay in' : `${f.who}’s pay in`, dd(f.t)]; }
  const exp = S.income.filter(i => i.pending && i.day >= S.day).sort((a, b) => a.day - b.day)[0];
  return exp ? ['Expected in', dd(exp.day - S.day)] : ['Next money', '<small>Add a date</small>'];
}
function incomeHero(tin, toPay, other) {
  const big = tin ? '₹' + fmt(tin) : '';
  const [pdLab, pay] = paydayInfo();
  return `<button class="mx-ih" data-a="go|income|back=1" aria-label="Income ${tin ? big : ''}, open income"><span class="mx-iht">
    <span class="mx-main"><span class="mx-lab">${i2('money', 14)}Income<span class="mx-go">${i2('right', 12)}</span></span>${tin ? `<span class="mx-big m"><i>₹</i>${big.replace(/^₹/, '')}</span>` : '<span class="mx-big">Add income</span>'}<span class="mx-bs">${S.income.length ? incomeLine() : 'Your pay plans the month'}</span></span>
    <span class="mx-pd"><span class="mx-cl">${pdLab}</span><b class="m">${pay}</b></span></span>
    ${incomeSplit(tin, other, 353)}</button>`;
}

SCREENS.money = {
  tab: 'money', family: 'money',
  // Money, expenses first (Ancy, 23 Nov: "money left is of no use, if I had extra I'd have invested it; prioritise
  // the expenses"; style from her Strava-like reference: no boxes, light rules over each number, small mono caps
  // labels, one big number, stacked stats on the right, a row of three under it).
  render() {
    const tin = monthIn(), exp = expensesTotal(), st = stats(), bs = bsItems().slice().sort((a, b) => a.due - b.due), due = bs.filter(x => !isPaid(x));
    const head = `<div class="hdr"><h1 class="h1">Money</h1><div class="hdr-r"><button class="pillbtn" data-a="sheet|monthPick">${S.monthName} ${i2('down', 14)}</button></div></div>`;
    const date = S.scn === 'monthend' && !S.reportSeen ? `<div class="card hcard"><div class="b6 hc-t">Money date: October is in</div><div class="meta">Ten minutes on the 1st, both of you. One look back, one decision.</div><div class="hc-acts"><button class="btn burnt sm" data-a="homeReport">Open the report</button><button class="btn sm line" data-a="homeLater">Later</button></div></div><div class="sp16"></div>` : '';
    if (!tin && !exp) return head + `<div class="sp24"></div><button class="card" style="display:block;width:100%;text-align:left" data-a="sheet|addIncome|kind=Every month"><div class="b6">Add your income</div><div class="meta">Then add bills, loans and spends to see the month.</div></button>`;
    const k = v => v >= 1e5 ? short(v) : v >= 1e3 ? '₹' + (v / 1e3).toFixed(1).replace(/\.0$/, '') + 'K' : '₹' + fmt(v);
    const side = (id, pct, lab, from, c) => `<button class="mx-side" data-a="go|${id}|back=1" aria-label="${lab}, ${pct}% of expenses"><i class="mx-sh" style="left:${from}%;width:${pct}%;background:var(--${c})"></i><span class="mx-sv"><span class="m">${pct}%</span></span><span class="mx-lab">${lab}</span></button>`;
    const toPay = S.day === 1 ? 'Today' : nums(`${S.daysInMonth - S.day + 1} days`);
    // status blocks: one fact each that the totals above don't say
    // Copy (Ancy, 23 Nov: "Spend budget" with what's left read as if the budget was ₹11.6K): every label now reads
    // into its number. Budget left ₹11.6K · of ₹50K · runs out 27 Oct. Bills left ₹3.6K. Saved so far ₹6.49L.
    const spendB = !st.b ? ['Spend budget', 'None', 'Set one to see your pace', ''] : st.over ? ['Over budget', k(st.tot - st.b), `of ${k(st.b)} · hold big spends`, 'burnt'] : ['Budget left', k(st.left), st.runsOut ? `of ${k(st.b)} · <span class="burnt">runs out ${st.runsOut} ${S.monthShort}</span>` : `of ${k(st.b)} · <span class="good-ink">lasts the month</span>`, ''];
    const nb = due[0], nx = bs[0];
    const tom = d => d === S.day ? 'today' : d === S.day + 1 ? 'tomorrow' : `${d} ${S.monthShort}`;
    const billB = due.length ? ['Bills left', k(due.reduce((a, x) => a + x.amt, 0)), `${nb.name}, ${tom(nb.due)}${due.length > 1 ? ` + ${due.length - 1} more` : ''}`, ''] : ['Bills left', 'All paid', `Next: ${nx.name}, ${nx.due} ${new Date(2026, 10, 1).toLocaleString('en', { month: 'short' })}`, 'good'];
    const es = activeEmis(), maxLeft = es.length ? Math.max(...es.map(e => e.left)) : 0, end = new Date(2026, 9 + maxLeft, 1);
    const loanB = es.length ? ['Loan-free in', `${end.toLocaleString('en', { month: 'short' })} ${end.getFullYear()}`, `${k(es.reduce((a, e) => a + e.amt * e.left, 0))} left of ${k(es.reduce((a, e) => a + e.amt * e.total, 0))}`, ''] : ['Loans', 'None', 'Loan-free', 'good'];
    const saveB = ['Saved so far', k(savedNow()), sipTotal() ? `+${k(sipTotal())} this month` : 'Saved and invested', 'up'];
    const block = (id, ic, [lab, v, sub, tone]) => `<button class="mx-blk" data-a="go|${id}|back=1" aria-label="${lab}, open ${id}"><span class="mx-bt">${i1(ic, 40)}<span class="mx-go">${i2('right', 16)}</span></span><span class="mx-lab">${lab}</span><span class="mx-bv m ${tone === 'burnt' ? 'burnt' : ''}">${v}${tone === 'up' ? UP.replace('class="sv-up"', 'class="mx-up"') : ''}</span><span class="mx-bs ${tone === 'warn' || tone === 'burnt' ? 'burnt' : tone === 'good' || (tone === 'up' && /^\+/.test(sub)) ? 'good-ink' : ''}">${nums(sub)}</span></button>`;
    return head + date + `<div class="mx">
      ${incomeHero(tin, toPay, st.tot)}
      <div class="mx-hero"><div class="mx-main"><span class="mx-lab">${i2('wallet', 14)}Expenses</span><span class="mx-big m"><i>₹</i>${fmt(exp).replace(/^₹/, '')}</span></div>
        <div class="mx-col">${(() => { const sh = shares([bsTotal(), emiTotal(), st.tot]); return side('bills', sh[0], 'Bills', 0, 'bills-t') + side('loans', sh[1], 'Loans', sh[0], 'graphite') + side('spends', sh[2], 'Other', sh[0] + sh[1], 'ink'); })()}</div></div>
      <div class="mx-grid">${block('spends', 'budget', spendB)}${block('bills', 'bill', billB)}${block('loans', 'loan', loanB)}${block('savings', 'savings', saveB)}</div></div>`;
  },
};

// ---------- Income: give every rupee a job; no more who earns, who pays ----------
const _payPlan = payPlan;
payPlan = function () { const P = _payPlan(); if (S.payJob && P.pay) { P.sav += S.payJob.amt; P.free -= S.payJob.amt; P.left = P.pay - P.bills - P.sav; P.ps = Math.round(P.sav / P.pay * 100); P.pf = Math.max(0, 100 - P.pb - P.ps - P.pu); } return P; };
SCREENS.income = {
  tab: 'money', family: 'income',
  // Income (Ancy, 23 Nov: "review the income page fully"), in the Money page's language: the month's income as the
  // hero with payday on the right, where it came from, then where a month's pay goes as the same stepped graph, and
  // one nudge for the part with no job yet. Main number in full, everything else in K and L.
  render(p = {}) {
    const inc = S.income, P = payPlan(), tin = monthIn();
    const head = `${p.back ? backBar() : ''}<div class="hdr"><h1 class="h1">Income</h1><button class="iconbtn burnt" data-a="sheet|howPaid" aria-label="Add income">${i2('btnplus', 14)}</button></div>`;
    if (!inc.length) return head + `<div class="sp24"></div><div class="card"><div class="b6">Add your income</div><div class="meta" style="margin-top:4px">See what’s left after bills, loans and savings.</div><div class="sp12"></div><button class="btn burnt sm" data-a="sheet|howPaid">Add income</button></div>`;
    const [pdLab, toPay] = paydayInfo();
    // Came in vs On the way (Ancy, 24 Nov): expected money sits in its own list and doesn't count till it lands.
    const row = i => `<button class="row" data-a="${i.kind === 'Every month' ? 'sheet|editSalary|' + i.id : 'sheet|editOneTime|' + i.id}"><span class="grow"><div class="t">${esc(i.name)} · ${i.who}</div><div class="s">${[`${i.pending ? 'Expected ' : ''}${i.day} ${S.monthShort}`, i.kind === 'One-time' ? i.cat : i.from, i.pending ? '' : i.kind].filter(Boolean).map(esc).join(' · ')}</div></span><span class="a ${i.pending ? 'mid' : ''}">${mny(i.amt)}</span></button>`;
    const got = inc.filter(i => !i.pending), way = inc.filter(i => i.pending).sort((a, b) => a.day - b.day);
    const hero = `<div class="mx-ih"><span class="mx-iht"><span class="mx-main"><span class="mx-lab">This month</span><span class="mx-big m"><i>₹</i>${fmt(tin)}</span><span class="mx-bs">${incomeLine()}</span></span>
        <span class="mx-pd"><span class="mx-cl">${pdLab}</span><b class="m">${toPay}</b></span></span></div>`;
    const secs = (got.length ? `<div class="ip-sec"><div class="ip-h"><span class="mx-cl">Where it came from</span></div><div class="rows">${got.map(row).join('')}</div></div>` : '')
      + (way.length ? `<div class="ip-sec"><div class="ip-h"><span class="mx-cl">On the way</span><b class="m">₹${fmt(way.reduce((a, i) => a + i.amt, 0))}<small>not counted yet</small></b></div><div class="rows">${way.map(row).join('')}</div></div>` : '');
    if (!P.pay) return head + `<div class="mx ip">${hero}${secs}
      <div class="meta ip-nudge">No fixed salary, so Cove plans from money that has landed. Tell it when the next payment should come.</div>
      <div class="hc-acts"><button class="btn burnt sm" data-a="sheet|addIncome|kind=One-time|pending=1">Add expected money</button></div></div>`;
    const free = Math.max(0, P.free);
    return head + `
    ${S.scn === 'monthend' && !S.payJob ? `<div class="sp8"></div><div class="card hcard"><div class="b6 hc-t">${nums(`Payday. ${short(P.pay)} is in`)}</div><div class="meta">Give it a job before it blends in. Savings go first.</div><div class="hc-acts"><button class="btn burnt sm" data-a="sheet|payday">Give it a job</button></div></div>` : ''}
    <div class="mx ip">
      ${hero}
      ${secs}
      <div class="ip-sec"><div class="ip-h"><span class="mx-cl">Where the pay goes</span><b class="m">${short(P.pay)}<small>salaries a month</small></b></div>
        ${stepBars([{ n: 'Bills', v: P.rent + P.subs, r: 'bills-r', ln: 'bills-r', t: 'bills-t' }, { n: 'Loans', v: P.loans, r: 'mid', ln: 'mid', t: 'gr' }, { n: 'Spend budget', v: P.bud, r: 'ink', ln: 'ink' }, { n: 'Savings', v: P.sav, r: 'good', ln: 'good', t: 'good-ink' }, { n: 'No job yet', v: free, r: 'burnt', ln: 'burnt', t: 'burnt' }], 353, 'Where the pay goes')}</div>
      ${free > 0 ? `<div class="meta ip-nudge">Give it a job before it blends into the month. Savings first.</div><div class="hc-acts"><button class="btn burnt sm" data-a="sheet|payday">Give it a job</button><button class="btn sm line" data-a="sheet|budget">Change budget</button></div>` : '<div class="b6 good-ink ip-nudge">Every rupee has a job.</div>'}
    </div>`;
  },
};
// A one-time income opens its own sheet: change it, or delete it with Undo (Ancy, 23 Nov: "think like a user").
SHEETS.editOneTime = {
  full: true,
  render(p) {
    const i = S.income.find(x => x.id === p.id); if (!i) return '';
    if (!S._one || S._one.id !== i.id) S._one = { id: i.id, amt: fmt(i.amt) };
    return `<div class="topbar">${i1('income')}<span class="lab">${i.who} · ${i.day} ${S.monthShort}</span></div>
    <h2 class="title">${esc(i.name)}</h2><div class="line">${esc(i.cat || 'One-time')}${i.from && i.from !== i.cat ? ' from ' + esc(i.from) : ''}. ${i.pending ? 'Tap It came in once it lands.' : 'Change it, or delete it if it didn’t come in.'}</div>
    <div class="lab flab">Amount</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" inputmode="numeric" data-in="oneAmt" value="${S._one.amt}" autocomplete="off"></div>
    <div class="drow"><span>${i.pending ? 'Expected on' : 'Came in on'}</span><span class="v">${i.day} ${S.monthShort} ${i2('right', 18)}</span></div>
    <div class="lab flab">Goes into</div><div class="chips"><button class="chip on">${esc(i.into || 'Bank ••7781')}</button><button class="chip dash">+ Add account</button></div>
    <div class="sp24"></div>${i.pending ? `<button class="btn burnt" data-a="oneLanded|${i.id}">It came in</button><div class="sp8"></div>` : ''}<button class="btn ${i.pending ? 'white' : 'burnt'}" data-a="oneSave|${i.id}">Save changes</button>
    <button class="textlink burnt" data-a="oneDel|${i.id}">Delete this income</button>`;
  },
};
Object.assign(ACT, {
  oneAmt: v => { S._one.amt = v; },
  oneSave: id => { const i = S.income.find(x => x.id === id), n = +String(S._one.amt).replace(/[^\d]/g, ''); const was = i.amt; if (n) i.amt = n; S._one = null; closeSheet(true); refresh(); toast(n && n !== was ? nums(`Now ${short(n)}`) : 'No change', n && n !== was ? () => { i.amt = was; refresh(); } : null); },
  oneLanded: id => { const i = S.income.find(x => x.id === id); i.pending = false; i.day = S.day; S._one = null; closeSheet(true); refresh(); toast(nums(`₹${fmt(i.amt)} is in`), () => { i.pending = true; refresh(); }); },
  oneDel: id => { const idx = S.income.findIndex(x => x.id === id), i = S.income[idx]; S.income.splice(idx, 1); S._one = null; closeSheet(true); refresh(); toast(`${i.name} deleted`, () => { S.income.splice(idx, 0, i); refresh(); }); },
});
const PJ = { to: 'g1', amt: 50000 };
SHEETS.payday = {
  full: true,
  render() {
    const P = _payPlan(), free = Math.max(0, P.free), g = S.goals.find(x => x.id === PJ.to), amt = Math.min(PJ.amt, free);
    const freePct = shares([P.loans, P.rent + P.subs, P.sav, P.bud, free])[4];
    const rows = [['Savings', P.sav, 'SIPs on the 25th'], ['Loans', P.loans, nums(activeEmis().length + ' EMIs')], ['Bills', P.rent + P.subs, nums(bsItems().length + ' bills')], ['Spend budget', P.bud, nums(`${short(dailyAllow())} a day`)]];
    const reach = g ? Math.ceil(Math.max(0, g.target - g.saved) / (g.sip + amt)) : 0;
    return `<div class="topbar">${i1('income')}<span class="lab">Payday · 1 Nov</span></div>
    <h2 class="title">Give it a job</h2><div class="line">${nums(`${short(P.pay)} came in. Savings go first, then the rest.`)}</div>
    <div class="sp16"></div><div class="rows">${rows.map(([l, v, s], i) => `<div class="row"><span class="m gr" style="width:26px">0${i + 1}</span><span class="grow"><div class="t">${l}</div><div class="s">${s}</div></span><span class="a">${mny(v)}</span></div>`).join('')}</div>
    <div class="sp16"></div><div class="between"><span class="lab">No job yet</span><span class="lab">${nums(freePct + '% of pay')}</span></div>${heroM(free, 'md')}
    <div class="pj-bar" role="img" aria-label="${short(amt)} gets a job, ${short(free - amt)} stays"><i class="g" style="width:${(amt / (free || 1) * 100).toFixed(1)}%"></i><i class="s"></i></div>
    <div class="pj-lab"><span>${nums(short(amt)).replace('class="m"', 'class="m good-ink"')} to ${PJ.to === 'loans' ? 'loans' : esc(g ? g.name : '')}</span><span>${free - amt > 0 ? `${nums(short(free - amt))} stays as a buffer` : 'Nothing left unplanned'}</span></div>
    <div class="lab flab">Give some of it to</div><div class="chips">${S.goals.map(x => `<button class="chip ${PJ.to === x.id ? 'on' : ''}" data-a="pjTo|${x.id}">${esc(x.name)}</button>`).join('')}<button class="chip ${PJ.to === 'loans' ? 'on' : ''}" data-a="pjTo|loans">Pay loans faster</button></div>
    <div class="lab flab">How much, every month</div><div class="chips">${[25000, 50000, 100000].map(x => `<button class="chip ${PJ.amt === x ? 'on' : ''}" data-a="pjAmt|${x}">${nums(short(x))}</button>`).join('')}</div>
    <div class="meta" style="margin-top:12px">${PJ.to === 'loans' ? nums(`${short(amt)} more on loans: loan-free ${loanFreeLabel(loanPlan({ roll: true, extra: amt }).months)}.`) : g ? nums(`${esc(g.name)} is done in about ${reach} ${reach === 1 ? 'month' : 'months'}.`) : ''}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="pjSave">${nums(`Give ${short(amt)} a job`)}</button><button class="textlink" data-a="close">Not now</button>`;
  },
};
Object.assign(ACT, {
  pjTo: k => { PJ.to = k; resheet(); }, pjAmt: x => { PJ.amt = +x; resheet(); },
  pjSave: () => { const g = S.goals.find(x => x.id === PJ.to); S.payJob = { to: PJ.to, amt: PJ.amt }; if (g) g.sip += PJ.amt; closeSheet(true); refresh(); toast(nums(`${short(PJ.amt)} a month goes to ${g ? g.name : 'loans'} from the 1st`), () => { if (g) g.sip -= PJ.amt; S.payJob = null; }); },
});
// a raise: save half of it (Save More Tomorrow)
const _editSalary = SHEETS.editSalary.render;
SHEETS.editSalary.render = function (p) { return _editSalary.call(this, p).replace('<div class="drow"><span>Comes in on</span>', '<div id="raise"></div><div class="drow"><span>Comes in on</span>'); };
const raiseCard = (i, n) => n > i.amt ? `<div class="card w1-raise"><div class="b6">${nums(`Your pay goes up ${short(n - i.amt)}`)}</div><div class="meta" style="margin-top:2px">${nums(`Put half, ${short(Math.round((n - i.amt) / 2))}, into a SIP from 1 Nov? You won’t miss what you never had.`)}</div>
  <button class="w1-switch ${S._raiseSave !== false ? 'on' : ''}" data-a="raiseToggle"><i></i><span>${S._raiseSave !== false ? 'Yes, save half' : 'Not this time'}</span></button></div>` : '';
ACT.salAmt = v => { if (!S._sal) return; S._sal.amt = v; const i = S.income.find(x => x.id === S._sal.id), n = +String(v).replace(/[^\d]/g, ''); const el = document.getElementById('raise'); if (el && i) el.innerHTML = raiseCard(i, n); };
ACT.raiseToggle = () => { S._raiseSave = S._raiseSave === false; ACT.salAmt(S._sal.amt); };
const _salSave = ACT.salSave;
ACT.salSave = id => { const i = S.income.find(x => x.id === id), n = +String(S._sal.amt).replace(/[^\d]/g, ''); const half = n > i.amt && S._raiseSave !== false ? Math.round((n - i.amt) / 2) : 0; _salSave(id); if (half) setTimeout(() => toast(nums(`From 1 Nov: ${short(n)} a month · ${short(half)} goes to a SIP`)), 60); S._raiseSave = undefined; };
const _salAfter = SHEETS.editSalary.after;
SHEETS.editSalary.after = function (el, p) { if (_salAfter) _salAfter.call(this, el, p); const i = S.income.find(x => x.id === p.id); if (i && S._sal) { const r = el.querySelector('#raise'); if (r) r.innerHTML = raiseCard(i, +String(S._sal.amt).replace(/[^\d]/g, '')); } };

// ---------- Month report: what moved, worth it, seen by both ----------
const _report = SHEETS.report.render;
SHEETS.report.render = function (p) {
  let h = _report.call(this, p); const m = monthData(p.m), oct = m.name === 'October';
  const moved = `<div class="sec">${sech('What moved')}<div class="w1-moved">
    <div><div class="lab">Loans left</div><div class="m v">${oct ? '₹23.3L' : '₹24.7L'}</div>${deltaTag('₹1.39L', 'down', true)}</div>
    <div><div class="lab">Saved</div><div class="m v">${oct ? '₹6.49L' : '₹6.01L'}</div>${deltaTag(oct ? '₹47,500' : '₹31,000', 'up', true)}</div>
    <div><div class="lab">Spent</div><div class="m v">${short(m.total)}</div>${m.total > 50000 ? deltaTag(nums('₹' + fmt(m.total - 50000) + ' over'), 'up', false) : deltaTag(nums('₹' + fmt(50000 - m.total) + ' under'), 'down', true)}</div></div></div>`;
  const i = h.indexOf('<button class="sec" style="display:block;width:100%;text-align:left" data-a="openIncome">'); if (i > 0) h = h.slice(0, i) + moved + h.slice(i);
  // worth it? on the biggest three
  const bi = h.indexOf('Biggest spends'), bs = h.lastIndexOf('<div class="sec">', bi), be = h.indexOf('<div class="sec">', bi);
  if (bi > 0 && bs > 0 && be > bs) {
    const W = S.worth || (S.worth = {});
    const sec = `<div class="sec">${sech('Biggest spends', 'Worth it?')}${m.biggest.map((x, k) => `<div class="row" style="display:block;padding:12px 0"><div class="between"><span class="t n" style="display:flex;gap:10px"><span class="m gr">0${k + 1}</span>${esc(x[0])}</span><span class="a">${mny(x[1])}</span></div>
      <div class="w1-worth">${['Worth it', 'Not really'].map(o => `<button class="chip ${W[m.name + k] === o ? 'on' : ''}" data-a="worthIt|${m.name}|${k}|${o}">${o}</button>`).join('')}</div></div>`).join('')}
      <div class="meta" style="margin-top:8px">Next month’s budget idea uses your answers.</div></div>`;
    h = h.slice(0, bs) + sec + h.slice(be);
  }
  const seen = S.seen || (S.seen = { You: false, Ancy: false });
  h += `<div class="sec">${sech('Money date', 'Ten minutes, both of you')}<div class="w1-seen">${['You', 'Ancy'].map(w => `<span>${avatar(w, 26)}<b>${w}</b><span class="${seen[w] ? 'good-ink' : 'gr'}">${seen[w] ? 'Seen' : w === 'Ancy' ? 'Not yet' : ''}</span></span>`).join('')}</div>
    ${seen.You ? '<div class="meta" style="margin-top:8px">Cove nudges Ancy tonight. Next money date: 1 Dec.</div>' : '<button class="btn white" style="margin-top:12px" data-a="seenIt">Mark as seen</button>'}</div><div class="sp24"></div>`;
  return h;
};
Object.assign(ACT, {
  worthIt: (m, k, o) => { S.worth[m + k] = S.worth[m + k] === o ? null : o; resheet(); },
  seenIt: () => { S.seen.You = true; resheet(); toast('Seen. Ancy gets a nudge tonight'); },
});

// ---------- Keep the picked category chip in view after a re-render ----------
function chipIntoView() {
  const on = document.querySelector('.sw-wrap:last-of-type .chips.nowrap .chip.on'); if (!on) return;
  const row = on.parentElement, r = row.getBoundingClientRect(), c = on.getBoundingClientRect();
  if (c.right > r.right - 8 || c.left < r.left) row.scrollLeft += c.left - r.left - 24;
}
const _dcat = ACT.dcat;
ACT.dcat = c => { _dcat(c); requestAnimationFrame(chipIntoView); };
