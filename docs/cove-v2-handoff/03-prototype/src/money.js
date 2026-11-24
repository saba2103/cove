// ================= SUBS / LOANS + SAVINGS DATA =================
function seedMoney() {
  const E = (id, name, amt, lender, kind, ends, left, total, due, who, how) => ({ id, name, amt, lender, kind, ends, left, total, due, who, how: how || (kind === 'Card EMI' ? 'card' : name === 'Wedding loan' ? 'you' : 'auto') });
  const emis = [
    E('e1', 'Wedding loan', 25201, 'Cred', 'Bank loan', 'Jul ’29', 34, 48, 25, 'You', 'you'),
    E('e2', 'Moneyview', 13141, 'Moneyview app', 'Bank loan', 'Mar ’27', 5, 18, 3, 'You'),
    E('e3', 'Personal loan', 12350, 'HDFC', 'Bank loan', 'Dec ’27', 14, 36, 1, 'You'),
    E('e4', 'Gold loan', 12019, 'HDFC', 'Bank loan', 'Jan ’28', 15, 24, 7, 'You'),
    E('e5', 'Renovation loan', 12000, 'Bajaj Finance', 'Bank loan', 'Aug ’28', 22, 36, 2, 'You'),
    E('e6', 'Bike loan', 6870, 'Hero FinCorp', 'Bank loan', 'Sep ’27', 11, 24, 10, 'You'),
    E('e7', 'iPhone EMI', 5000, 'Amex card', 'Card EMI', 'Jan ’28', 15, 24, 18, 'You'),
    E('e8', 'Fridge EMI', 4999, 'HDFC card', 'Card EMI', 'Apr ’27', 6, 12, 12, 'You'),
    E('e9', 'Sofa EMI', 4000, 'Pepperfry', 'Merchant EMI', 'Aug ’28', 22, 24, 20, 'You', 'you'),
    E('e10', 'AC instalment', 3974, 'Bajaj Finserv', 'Merchant EMI', 'Dec ’26', 3, 12, 22, 'You', 'you'),
    E('e11', 'TV EMI', 3749, 'HDFC card', 'Card EMI', 'Apr ’27', 6, 12, 12, 'You'),
    E('e12', 'Camera EMI', 3000, 'SBI card', 'Card EMI', 'Sep ’27', 11, 12, 15, 'You'),
    E('e13', 'Watch EMI', 3000, 'Amex card', 'Card EMI', 'Jan ’28', 15, 18, 18, 'You'),
    E('e14', 'Mattress EMI', 2250, 'Amazon Pay Later', 'Merchant EMI', 'Apr ’27', 6, 9, 15, 'You', 'you'),
    E('e15', 'Merchant loan', 1300, 'Paytm', 'Merchant EMI', 'Jan ’27', 4, 24, 22, 'You', 'you'),
    E('e16', 'Earbuds EMI', 1247, 'SBI card', 'Card EMI', 'Apr ’27', 6, 9, 15, 'You'),
    E('e17', 'Education loan', 16511, 'SBI', 'Bank loan', 'May ’28', 20, 60, 7, 'Ancy'),
    E('e18', 'Laptop EMI', 6200, 'ICICI card', 'Card EMI', 'Feb ’27', 5, 12, 8, 'Ancy'),
    E('e19', 'Phone EMI', 2499, 'HDFC card', 'Card EMI', 'Jun ’27', 8, 12, 5, 'Ancy'),
  ];
  const U = (id, name, amt, due, cat, how) => ({ id, name, amt, due, cat, how: how || 'auto', who: 'Both' });
  const subs = [
    U('u11', 'Cult gym', 2999, 9, 'Fitness'), U('u13', 'Netflix', 649, 11, 'Streaming'), U('u15', 'iCloud', 219, 13, 'Cloud'),
    U('u18', 'Spotify', 179, 16, 'Music'), U('u19', 'YouTube Premium', 299, 19, 'Streaming'),
  ];
  // rent and household bills: counted in money left, not on the Subs / Loans page
  const bills = [
    U('u1', 'Rent', 85000, 2, 'Rent', 'you'), U('u2', 'Car parking', 2500, 2, 'Car'), U('u3', 'Lyla & Cabo’s food', 6800, 4, 'Lyla & Cabo'),
    U('u4', 'Home Wi-Fi', 1178, 5, 'Internet', 'you'), U('u5', 'Dog walker', 4000, 6, 'Lyla & Cabo', 'you'), U('u6', 'Milk', 2700, 6, 'Home', 'you'),
    U('u7', 'Newspaper', 450, 6, 'Home', 'you'), U('u8', 'House help', 9000, 7, 'Home', 'you'), U('u9', 'Cook', 7500, 7, 'Home', 'you'),
    U('u10', 'Mobile plans', 1198, 9, 'Phone'), U('u12', 'Water cans', 600, 10, 'Home', 'you'), U('u14', 'Car wash', 900, 12, 'Car', 'you'),
    U('u16', 'Electricity', 5736, 14, 'Home'), U('u17', 'Piped gas', 900, 14, 'Home'), U('u20', 'Laundry', 1500, 20, 'Home', 'you'),
    U('u21', 'Pet daycare', 8000, 20, 'Lyla & Cabo'), U('u22', 'Car insurance', 3600, 22, 'Insurance'),
  ];
  const goals = [
    { id: 'g1', name: 'Emergency fund', target: 300000, saved: 180000, by: 'May 2027', sip: 15000, how: 'Auto', kind: 'Mutual funds', who: 'Both', start: 'Apr 2026' },
    { id: 'g2', name: 'Amma & Appa’s gift', target: 40000, saved: 27500, by: 'Jan 2027', sip: 4000, how: 'By you', kind: 'Gold', who: 'Ancy', start: 'Apr 2026' },
    { id: 'g3', name: 'Goa trip', target: 50000, saved: 0, by: 'Mar 2027', sip: 10000, how: 'Auto', kind: 'Mutual funds', who: 'Both', start: 'Nov 2026', starts: '25 Nov' },
  ];
  const H = (id, name, worth, put, where, extra) => ({ id, name, worth, put, where, extra });
  const holdings = [
    H('h1', 'Mutual funds', 242500, 220000, 'Groww'), H('h2', 'Indian stocks', 110000, 100000, 'Zerodha'), H('h3', 'PPF', 75000, 70000, '7.1% a year', 'rate'),
    H('h4', 'Fixed deposit', 60000, 57000, '7% a year · SBI', 'rate'), H('h5', 'NPS', 56000, 50000, 'Tier 1'), H('h6', 'International stocks', 45000, 48000, 'INDmoney'),
    H('h7', 'Gold', 40000, 34000, 'Digital gold, coins'), H('h8', 'Silver', 12000, 10000, 'Coins'), H('h9', 'Crypto', 8000, 12000, 'CoinDCX'),
  ];
  const history = [
    { month: 'OCTOBER', goal: 'Emergency fund', amt: 10000, line: '2 Oct · One-time · Fixed deposit · Ancy' },
    { month: 'SEPTEMBER', goal: 'Emergency fund', amt: 15000, line: '25 Sep · SIP · Mutual funds · Both' },
    { month: 'SEPTEMBER', goal: 'Amma & Appa’s gift', amt: 4000, line: '25 Sep · SIP · Gold · Ancy' },
    { month: 'SEPTEMBER', goal: 'Emergency fund', amt: 20000, line: '12 Sep · One-time · Fixed deposit · You' },
  ];
  const savDue = [
    { id: 'c1', goal: 'g2', amt: 4000, date: 'Sun 25 Oct', how: 'By you', state: 'by' },
    { id: 'c2', goal: 'g1', amt: 15000, date: 'Sun 25 Oct', how: 'Auto', state: 'auto' },
    { id: 'c3', goal: 'g3', amt: 10000, date: 'Wed 25 Nov', how: 'Auto', state: 'auto' },
  ];
  return { emis, subs, bills, goals, holdings, history, savDue, valuesFrom: '1 Oct' };
}
const activeEmis = () => S.emis.filter(e => !e.closed);
const emiTotal = () => activeEmis().reduce((a, e) => a + e.amt, 0);
const subTotal = () => S.subs.reduce((a, u) => a + (u.yearly ? Math.round(u.amt / 12) : u.amt), 0);
const billTotal = () => S.bills.reduce((a, u) => a + u.amt, 0);
const loanSubTotal = () => emiTotal() + subTotal();
// fixed costs: loans + subs + rent and bills
const monthlyCommit = () => emiTotal() + subTotal() + billTotal();
// ---- pay: what income is for ----
const regularPay = (w) => S.income.filter(i => i.kind === 'Every month' && (!w || i.who === w)).reduce((a, i) => a + i.amt, 0);
const sipTotal = () => S.goals.filter(g => !g.starts).reduce((a, g) => a + g.sip, 0);
function payPlan() {
  const pay = regularPay(), bills = monthlyCommit(), sav = sipTotal(), bud = S.budget || 0, left = pay - bills - sav, free = left - bud;
  const pc = x => pay ? Math.round(x / pay * 100) : 0, pb = pc(bills), ps = pc(sav), pu = pc(bud);
  const loans = emiTotal(), rent = billTotal(), subs = subTotal();
  return { pay, bills, sav, bud, left, free, pb, ps, pu, pf: Math.max(0, 100 - pb - ps - pu), loans, rent, subs, pl: pc(loans), pr: pc(rent), pz: Math.max(0, pb - pc(loans) - pc(rent)) };
}
// ---- money left this month: came in − fixed costs (loans, subs, bills, SIPs) − spends ----
const monthIn = () => S.income.filter(i => !i.pending).reduce((a, i) => a + i.amt, 0);
const committed = () => monthlyCommit() + sipTotal();
const moneyLeft = (extra = 0) => monthIn() - committed() - spentTotal() - extra;
function moneyBar(extra = 0, h = 40) {
  const tin = monthIn(); if (!tin) return '';
  const w = x => Math.max(0, Math.min(100, x / tin * 100)).toFixed(2);
  return `<div style="display:flex;gap:3px;height:${h}px;margin-top:10px"><span style="width:${w(committed())}%">${hatch('var(--graphite)', h, 3)}</span><span style="width:${w(spentTotal())}%">${hatch('var(--mid)', h, 3)}</span>${extra ? `<span style="width:${w(extra)}%">${hatch('var(--burnt)', h, 3)}</span>` : ''}<span class="grow">${hatch('var(--good)', h, 3)}</span></div>`;
}
function moneyLeftBlock() {
  if (!monthIn()) return `<button class="card" style="display:block;width:100%;text-align:left" data-a="sheet|addIncome|kind=Every month"><div class="b6">Add your income</div><div class="meta">See what’s left after bills, loans and savings.</div></button>`;
  const dot = c => `<i style="display:inline-block;width:8px;height:8px;border-radius:2px;background:${c};margin-right:6px"></i>`;
  return `<div class="lab">Money left</div>
  ${heroM(moneyLeft(), moneyLeft() < 0 ? 'lg burnt' : 'lg')}${moneyBar(0, 40)}
  <div class="meta" style="display:flex;gap:14px;margin-top:8px;font-size:13px"><span>${dot('var(--graphite)')}Fixed costs</span><span>${dot('var(--mid)')}Spent</span><span>${dot('var(--good)')}Left</span></div>`;
}
function fairShare() {
  const st = subTotal() + billTotal(), you = activeEmis().filter(e => e.who === 'You').reduce((a, e) => a + e.amt, 0) + Math.ceil(st / 2), ancy = activeEmis().filter(e => e.who === 'Ancy').reduce((a, e) => a + e.amt, 0) + Math.floor(st / 2);
  const pay = regularPay(), ye = regularPay('You'), bills = you + ancy, fairYou = pay ? Math.round(bills * ye / pay) : 0;
  return { you, ancy, bills, pay, ye, ae: pay - ye, fairYou, shift: you - fairYou };
}
const savedNow = () => S.holdings.reduce((a, h) => a + h.worth, 0);
const putIn = () => S.holdings.reduce((a, h) => a + h.put, 0);
const isPaid = x => S.paidExtra.has(x.id) || (x.due <= S.day && !(S.missedEmi && x.id === 'e1'));
const dueLabel = d => `${dowOct(d)} ${d} Oct`;

// ================= SUBS / LOANS =================
SCREENS.loans = {
  tab: 'money', family: 'loans',
  render(p) { return loansPage(p); },
};
// One goal: no loans left (Ancy, 18 Nov). Bank loans, card EMIs and merchant EMIs only.
function loansPage(p = {}) {
  const et = emiTotal(), nL = activeEmis().length;
  const you = activeEmis().filter(e => e.who === 'You'), ancy = activeEmis().filter(e => e.who === 'Ancy');
  const youT = you.reduce((a, e) => a + e.amt, 0), ancyT = ancy.reduce((a, e) => a + e.amt, 0);
  const leftPay = activeEmis().reduce((a, e) => a + e.amt * e.left, 0), allPay = activeEmis().reduce((a, e) => a + e.amt * e.total, 0);
  const last = activeEmis().reduce((m, e) => e.left > m.left ? e : m, activeEmis()[0] || { left: 0, name: '' });
  const list = activeEmis().filter(x => !isPaid(x)).map(e => ({ ...e, type: 'Loan' })).sort((a, b) => a.due - b.due), days = [...new Set(list.map(x => x.due))];
  return `${p.back ? backBar() : ''}<div class="hdr"><h1 class="h1">Loans</h1><div class="hdr-r"><button class="iconbtn burnt" data-a="sheet|addSub|type=Loan" aria-label="Add a loan">${i2('btnplus', 14)}</button></div></div>
  ${S.missedEmi ? `<div class="card" style="margin-bottom:18px"><div class="b6 burnt">${nums('Missed ₹25,201 for Wedding loan')}</div><div class="meta" style="margin-top:4px">Due Sun 25 Oct. Pay it today, then mark it paid.</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="sheet|didPay|e1">Mark it paid</button><button class="b6" data-a="remind">Remind me tonight</button></div></div>` : ''}
  <div class="lab">Loan-free in</div><div class="answer" style="margin-top:4px">${S.emis.find(e => e.id === 'e1').closed ? 'Aug 2028' : 'Aug 2029'}</div>
  ${last.left ? `<div class="meta" style="font-size:15px">${nums(`${esc(last.name)} ends last. ${last.left} EMIs to go.`)}</div>` : ''}
  ${stepChart()}
  <div class="cards2" style="margin-top:14px"><div><div class="lab">Left to pay</div><div class="m" style="font-size:20px;margin-top:4px">${shortK(leftPay)}</div><div class="good meta">✓ ${pct(allPay - leftPay, allPay)}% already paid</div></div><div></div></div>
  ${linkTo('All loans', 'go|emis')}
  <div class="sec"><div class="between"><span class="lab">Every month</span><span class="lab"><span class="m">${nL}</span> running</span></div><div class="sp8"></div>${heroM(et)}
  ${regularPay() ? `<div class="meta" style="margin-top:2px">${nums(pct(et, regularPay()) + '% of your pay.')}</div>` : ''}
  <div class="sp16"></div><div class="lab">Who pays</div><div class="sp8"></div>
  <div class="cards2">${[['You', youT, you.length], ['Ancy', ancyT, ancy.length]].map(([w, a, k]) => `<button class="card" data-a="go|emis" style="text-align:left"><div class="between"><span style="display:flex;gap:8px;align-items:center">${avatar(w)}<b class="b6">${w}</b></span><span class="m gr" style="font-size:13px">${pct(a, et)}%</span></div><div class="m" style="font-size:18px;margin-top:10px">₹${fmt(a)}</div><div class="meta" style="font-size:13px;margin-top:2px">${nums(k + ' loans')}</div></button>`).join('')}</div></div>
  <div class="sec">${sech('Coming up')}
  ${days.length ? days.map(d => { const l = list.filter(x => x.due === d); return `<div class="daylab"><span>${d} Oct${d === S.day + 1 ? ' · <span class="burnt">Tomorrow</span>' : ''}</span><span class="m">${l.length > 1 ? '₹' + fmt(l.reduce((a, x) => a + x.amt, 0)) : ''}</span></div><div class="rows">${l.map(itemRow).join('')}</div>`; }).join('') : `<div class="meta" style="padding:14px 0">Nothing else due in October.</div>`}</div>`;
}
function allItems() {
  return activeEmis().map(e => ({ ...e, type: 'Loan', line: `${e.kind} · ${e.lender}` })).concat(S.subs.filter(u => !u.yearly).map(u => ({ ...u, type: 'Sub', line: `${u.cat} · every month` })));
}
// rent and bills: shown on Home's Due, counted in money left
function billItems() {
  return S.bills.map(u => ({ ...u, type: 'Bill', line: `${u.cat} · every month` }));
}
function comingUp(tab, act) {
  const all = allItems();
  const list = all.filter(x => (tab === 'All' || (tab === 'Loans' ? x.type === 'Loan' : x.type === 'Sub')) && !isPaid(x)).sort((a, b) => a.due - b.due);
  const days = [...new Set(list.map(x => x.due))];
  return `<div class="tabs" style="margin:8px 0 4px">${['All', 'Loans', 'Subs'].map(t => `<button class="tab ${tab === t ? 'on' : ''}" data-a="${act}|${t}">${t}</button>`).join('')}</div>
  ${days.length ? days.map(d => { const l = list.filter(x => x.due === d); return `<div class="daylab"><span>${d} Oct${d === S.day + 1 ? ' · <span class="burnt">Tomorrow</span>' : ''}</span><span class="m">${l.length > 1 ? '₹' + fmt(l.reduce((a, x) => a + x.amt, 0)) : ''}</span></div><div class="rows">${l.map(itemRow).join('')}</div>`; }).join('') : `<div class="meta" style="padding:14px 0">Nothing left in October.</div>`}`;
}
function itemRow(x) {
  const a = x.type === 'Loan' ? `go|emi|${x.id}` : `sheet|subSheet|${x.id}`;
  return `<button class="row" data-a="${a}"><span class="grow"><div class="t">${esc(x.name)}${x.justAdded ? ' <span class="tag">Just added</span>' : ''}</div><div class="s">${x.type === 'Loan' ? `${x.kind} · ${x.lender}` : `${x.cat}${x.how === 'you' ? ' · by you' : ''}`}</div></span><span class="a">${mny(x.amt)}</span></button>`;
}
ACT.subsTab = t => { S.subsTab = t; refresh(); };
ACT.remind = () => toast('Cove reminds you at 9 PM');
function stepChart() {
  const pts = [[0, 139310, 'Now'], [0.19, 102000, '₹1.02L · May ’27'], [0.44, 57700, '₹57.7K · Feb ’28'], [0.69, 25200, '₹25.2K · Sep ’28'], [1, 0, 'Free']];
  const W = 353, H = 150, y = v => 14 + (1 - v / 139310) * (H - 40);
  let d = `M0 ${y(pts[0][1])}`; pts.slice(1).forEach(([x, v]) => { d += ` H${x * W} V${y(v)}`; });
  let s = `<path d="${d} V${H - 26} H0 Z" fill="#DBDBDB" opacity=".7"/><path d="${d}" fill="none" stroke="#5F5F5F" stroke-width="1.5"/>`;
  pts.forEach(([x, v, l], i) => { s += `<circle cx="${x * W}" cy="${y(v)}" r="3" fill="${i === 0 ? '#B3430F' : i === 4 ? '#56933A' : '#5F5F5F'}"/><text x="${Math.min(W - 4, x * W + 6)}" y="${y(v) - 6}" text-anchor="${i === 4 ? 'end' : 'start'}" font-family="Space Mono, ui-monospace, monospace" font-size="10" fill="${i === 4 ? '#56933A' : '#5F5F5F'}">${l}</text>`; });
  ['2027', '2028', '2029'].forEach((t, i) => { s += `<text x="${(0.14 + i * 0.37) * W}" y="${H - 8}" font-family="Space Mono, ui-monospace, monospace" font-size="11" fill="#9A9A96">${t}</text>`; });
  return `<svg viewBox="0 0 ${W} ${H}" width="100%" style="margin-top:12px;overflow:visible" role="img" aria-label="EMIs every month, falling to zero by August 2029">${s}</svg>`;
}
SHEETS.subSheet = {
  render(p) {
    const u = S.subs.concat(S.bills).find(x => x.id === p.id); if (!u) return '';
    const paid = isPaid({ ...u });
    return `<div class="topbar">${i1(S.bills.includes(u) ? 'bill' : 'subscription')}<span class="lab">${u.cat}</span></div><h2 class="title">${esc(u.name)}</h2>
    <div class="line">${nums(`Every month on the ${u.due}${[1, 21, 31].includes(u.due) ? 'st' : [2, 22].includes(u.due) ? 'nd' : [3, 23].includes(u.due) ? 'rd' : 'th'}`)}. ${u.how === 'you' ? 'You pay it, then tick it.' : 'Autopay. Cove marks it paid that day.'}</div>
    <div class="sp16"></div>${bigM(u.amt)}<div class="meta">${nums(`Both · ₹${fmt(u.amt / 2)} each`)}</div>
    <div class="sp16"></div><div class="drow"><span>October</span><span class="v ${paid ? 'good' : ''}">${paid ? `Paid ${u.due} Oct` : `Due ${dueLabel(u.due)}`}</span></div>
    <div class="drow"><span>Remind me</span><span class="v">2 days before ${i2('right', 18)}</span></div>
    <div class="sp20"></div>${paid ? `<button class="btn white" data-a="close">Close</button>` : `<div class="btns"><button class="btn burnt" data-a="markPaid|${u.id}">Mark it paid</button><button class="btn white" data-a="close">Close</button></div>`}`;
  },
};
ACT.markPaid = id => { S.paidExtra.add(id); if (id === 'e1') S.missedEmi = false; closeSheet(true); toast('Marked paid', () => S.paidExtra.delete(id)); };

ACT.allTab = t => { S.allTab = t; refresh(); };
ACT.allPaidMore = () => { S.allPaidMore = true; refresh(); };

// ---------- Loans: bank loans, card EMIs, merchant EMIs ----------
SCREENS.emis = {
  tab: 'money', family: 'loans',
  render() {
    const list = activeEmis(), tot = emiTotal(), kinds = ['Bank loan', 'Card EMI', 'Merchant EMI'].map(k => [k, list.filter(e => e.kind === k)]);
    const leftPay = list.reduce((a, e) => a + e.amt * e.left, 0);
    const sorted = S.emiSort === 'ends' ? [...list].sort((a, b) => a.left - b.left) : S.emiSort === 'big' ? [...list].sort((a, b) => b.amt - a.amt) : list;
    const row = e => `<button class="row" data-a="go|emi|${e.id}"><span class="grow"><div class="t">${esc(e.name)}${e.justAdded ? ' <span class="tag">Just added</span>' : ''}</div><div class="s">${esc(e.lender)} · ${e.kind}</div></span><span class="a">${mny(e.amt)}<div class="s" style="text-align:right;font-family:var(--f-word);letter-spacing:0">${nums(e.left + ' left')}</div></span></button>`;
    const group = w => { const l = sorted.filter(e => e.who === w); if (!l.length) return ''; const f = S.emiFold[w];
      return `<div class="sec"><button class="sech" style="width:100%" data-a="emiFold|${w}"><span class="t" style="display:flex;gap:8px;align-items:center">${avatar(w, 22)}${w} · <span class="m">${l.length}</span></span><span class="mt">${nums('₹' + fmt(l.reduce((a, e) => a + e.amt, 0)) + ' a month')} ${i2(f ? 'down' : 'up', 16)}</span></button>${f ? '' : `<div class="rows">${l.map(row).join('')}</div>`}</div>`; };
    return `${backBar()}<h1 class="h1">All loans</h1><div class="sp16"></div>
    ${S.justClosed ? `<div class="card" style="margin-bottom:16px;display:flex;gap:12px;align-items:center"><span class="circ done">${i2('check', 16)}</span><span class="grow"><div class="b6 good">${S.justClosed.n} loans closed</div><div class="meta">${nums(`₹${fmt(S.justClosed.monthly)} more stays with you every month from November.`)}</div></span><button class="b6" data-a="undoClose">Undo</button></div>` : ''}
    <div class="between"><span class="lab">Every month</span><span class="lab"><span class="m">${list.length}</span> running</span></div>${heroM(tot)}
    <div class="meta">${nums(`${regularPay() ? pct(emiTotal(), regularPay()) + '% of your pay. ' : ''}Free of them all in Aug 2029. ${shortK(leftPay)} left to pay.`)}</div>
    <div class="sp24"></div>${(() => { const k = kinds.map(([n, l]) => ({ c: l.length, v: l.reduce((a, e) => a + e.amt, 0) }));
      // Loans by kind (Ancy, 23 Nov: "can these be better?"): the stepped hairline graph from Money, biggest kind in front so no label sits on lines
      return stepBars([{ n: 'Bank loans · ' + k[0].c, v: k[0].v, r: 'ink', ln: 'ink' }, { n: 'Card EMIs · ' + k[1].c, v: k[1].v, r: 'graphite', ln: 'graphite', t: 'gr' }, { n: 'Merchant EMIs · ' + k[2].c, v: k[2].v, r: 'mid', ln: 'mid', t: 'gr' }], 353, 'Loans by kind'); })()}
    <div class="sp20"></div><div class="card"><div class="b6">Want more in hand each month?</div><div class="meta" style="margin-top:4px">Pick the loans you could pay off. See what it frees up.</div><div class="sp12"></div><button class="btn burnt sm" data-a="go|closeEarly">Close early</button></div>
    <div class="sp20"></div><div class="chips">${[['who', 'By who'], ['ends', 'Ends first'], ['big', 'Biggest']].map(([k, l]) => `<button class="chip ${S.emiSort === k ? 'inkon' : ''}" data-a="emiSort|${k}">${l}</button>`).join('')}</div>
    ${S.emiSort === 'who' ? group('You') + group('Ancy') : `<div class="sp8"></div><div class="rows">${sorted.map(row).join('')}</div>`}`;
  },
};
Object.assign(ACT, {
  emiSort: k => { S.emiSort = k; refresh(); },
  emiFold: w => { S.emiFold[w] = !S.emiFold[w]; refresh(); },
  undoClose: () => { S.justClosed.ids.forEach(id => { S.emis.find(e => e.id === id).closed = false; }); S.justClosed = null; refresh(); },
});
SCREENS.emi = {
  tab: 'money', family: 'loans',
  render(p) {
    const e = S.emis.find(x => x.id === p.id); if (!e) return backBar();
    const paidN = e.total - e.left + (S.paidExtra.has(e.id) && e.due > S.day ? 1 : 0), leftPay = e.amt * (e.total - paidN);
    const startY = { e1: 'Aug 2025', e7: 'Feb 2026' }[e.id] || 'Aug 2025';
    const nextDay = e.due > S.day ? e.due : e.due, nextM = e.due > S.day && !isPaid(e) ? 'Oct' : 'Nov';
    const nxt = nextM === 'Oct' ? dueLabel(nextDay) : `${['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][(e.due + 6) % 7]} ${e.due} Nov`;
    const inDays = nextM === 'Oct' ? e.due - S.day : 31 - S.day + e.due;
    const how = e.how === 'card' ? `On your ${e.lender.replace(' card', '')} bill, every ${e.due}th. You pay it, then tick it.` : e.how === 'you' ? `On the ${e.due}th. You pay it, then tick it.` : `On the ${e.due}th. Cove marks it paid that day.`;
    const missed = S.missedEmi && e.id === 'e1';
    return `${backBar(`<button class="pillbtn" data-a="toast|Edit opens the same sheet you add with">Edit</button>`)}
    ${missed ? `<div class="card" style="margin-bottom:16px"><div class="b6 burnt">${nums('Missed ₹25,201 for October')}</div><div class="meta" style="margin-top:4px">Was due Sun 25 Oct. Pay it today, then mark it paid.</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="sheet|didPay|e1">Mark it paid</button><button class="b6" data-a="remind">Remind me tonight</button></div></div>` : ''}
    <h1 class="h1">${esc(e.name)}</h1><div class="sub">${esc(e.lender)} · ${e.kind}</div>
    <div class="sp24"></div><div class="between"><span class="lab">Every month</span><span class="lab"><span class="m">${paidN}</span> of <span class="m">${e.total}</span> paid</span></div>${heroM(e.amt)}
    <div class="meta">${how}</div>
    <div class="sp16"></div>${lineBars(71, Math.round(paidN / e.total * 71), 'var(--good)', 'var(--ghost)', 14)}
    <div class="ticks"><span>${startY.toUpperCase()}</span><span>${e.ends.replace('’', '20').toUpperCase()}</span></div>
    <div class="cards2" style="margin-top:16px;border-top:1px solid var(--line);padding-top:12px"><div><div class="lab">Left to pay</div><div class="m" style="font-size:20px;margin-top:4px">₹${fmt(leftPay)}</div></div><div><div class="lab">Paid so far</div><div class="m" style="font-size:20px;margin-top:4px">₹${fmt(paidN * e.amt)}</div></div></div>
    <div class="sec">${sech('Next EMI', 'In ' + inDays + ' days')}<div class="row"><span class="grow"><div class="t">${nxt}</div><div class="s">Reminder 2 days before</div></span></div>
      ${e.how === 'card' ? `<div class="meta">Pay your ${e.lender.replace(' card', '')} bill by then.</div>` : ''}${e.how !== 'auto' && !isPaid(e) ? linkTo('Paid already? Mark it paid', `sheet|didPay|${e.id}`) : ''}</div>
    <div class="sec">${sech('Paid', 'Newest first')}<div class="rows">${[0, 1, 2].map(k => { const mo = ['Oct', 'Sep', 'Aug', 'Jul'][k + (e.due > S.day && !isPaid(e) ? 1 : 0)]; return `<div class="row"><span class="grow"><div class="t n">${e.due} ${mo}</div></span><span class="good b6">Paid</span></div>`; }).join('')}</div></div>
    <div class="sec">${sech('Details', 'Edit anytime')}${[['Lender', e.lender], ['Pays from', e.how === 'card' ? 'Card bill, by you' : e.how === 'you' ? 'Bank ••7781, by you' : 'Bank ••7781, auto-debit'], ['Who pays', e.who], ['Remind me', '2 days before'], [e.how === 'card' ? 'Order number' : 'Loan account', ''], ['Interest rate', e.id === 'e7' ? 'No-cost' : '']].map(([k, v]) => `<div class="drow"><span>${k}</span><span class="v ${v ? '' : 'add'}">${v || 'Add'} ${i2('right', 18)}</span></div>`).join('')}</div>
    <button class="textlink" style="color:var(--graphite)" data-a="go|closeEarly">Close it early</button>`;
  },
};
ACT.toast = m => toast(m);
SHEETS.didPay = {
  render(p) {
    const e = S.emis.find(x => x.id === p.id), paidN = e.total - e.left;
    return `<h2 class="h2" style="margin:4px 0 4px">${nums(`Did you pay ₹${fmt(e.amt)}?`)}</h2><div class="meta">${esc(e.name)} · ${S.missedEmi && e.id === 'e1' ? 'was due Sun 25 Oct' : 'due ' + dueLabel(e.due)}</div>
    <div class="lab flab">Last 6 EMIs</div><div style="display:flex;justify-content:space-between">${['May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct'].map((m, i) => `<div style="text-align:center"><span class="tick ${i < 5 ? 'done' : 'next'}" style="${i === 5 ? 'border-style:dashed;border-color:var(--burnt)' : ''}">${i < 5 ? i2('check', 16) : ''}</span><div class="lab m" style="margin-top:6px;font-size:11px">${m}</div></div>`).join('')}</div>
    <div class="meta" style="margin-top:12px">${nums(`${paidN} of ${e.total} paid. This one makes it ${paidN + 1}.`)}</div>
    <div class="sp20"></div><button class="btn burnt" data-a="markPaid|${e.id}">Yes, I paid it</button><div class="sp8"></div><button class="btn white" data-a="close">Not yet</button>
    <div class="meta" style="margin-top:10px">Not yet keeps it on top and reminds you tonight.</div>`;
  },
};

// ---------- Close early ----------
SCREENS.closeEarly = {
  tab: 'money', family: 'loans',
  render() {
    if (!S.closePick.size && !S._cpInit) { ['e7', 'e9', 'e13'].forEach(i => S.closePick.add(i)); S._cpInit = 1; }
    const pick = activeEmis().filter(e => S.closePick.has(e.id)), m = pick.reduce((a, e) => a + e.amt, 0), now = pick.reduce((a, e) => a + e.amt * e.left, 0);
    const yr = pick.reduce((a, e) => a + e.amt * Math.min(12, e.left), 0);
    const row = e => `<button class="row" data-a="cpick|${e.id}"><span class="box ${S.closePick.has(e.id) ? 'on' : ''}">${S.closePick.has(e.id) ? i2('check', 14) : ''}</span><span class="grow"><div class="t">${esc(e.name)}</div><div class="s">${esc(e.lender)} · ${nums(e.left + ' left · ₹' + fmt(e.amt) + ' a month')}</div></span><span class="a">${mny(e.amt * e.left)}</span></button>`;
    const group = w => { const l = activeEmis().filter(e => e.who === w); return `<div class="sec">${sech(`<span style="display:flex;gap:8px;align-items:center">${avatar(w, 22)}${w} · <span class="m">${l.length}</span></span>`, nums('₹' + fmt(l.reduce((a, e) => a + e.amt, 0)) + ' a month'))}<div class="between lab" style="padding:6px 0"><span>Loan</span><span>Left to pay</span></div><div class="rows">${l.map(row).join('')}</div></div>`; };
    return `${backBar()}<h1 class="h1">Close early</h1><div class="sub">Tick what you could pay off. Cove shows what it frees up.</div>
    <div class="sp24"></div><div class="lab">If you close ${pick.length ? 'these ' + pick.length : 'nothing'}</div>${heroM(m, 'good')}<div class="meta">more in hand every month</div>
    <div class="cards2" style="margin-top:14px"><div><div class="lab">Over the next year</div><div class="m good" style="font-size:20px;margin-top:4px">₹${fmt(yr)}</div></div><div><div class="lab">To close them now</div><div class="m" style="font-size:20px;margin-top:4px">₹${fmt(now)}</div></div></div>
    <div class="meta" style="margin-top:12px">That’s what’s left on them. Your lender’s payoff figure is often a little lower.</div>
    ${group('You')}${group('Ancy')}
    <div class="sp24"></div><button class="btn burnt" data-a="sheet|markClosed" ${pick.length ? '' : 'disabled'}>Mark ${pick.length} as closed</button>
    <div class="meta" style="margin-top:10px;text-align:center">Do this once you’ve paid them off. Cove takes them off your loans.</div>`;
  },
};
ACT.cpick = id => { S.closePick.has(id) ? S.closePick.delete(id) : S.closePick.add(id); refresh(); };
SHEETS.markClosed = {
  render() {
    const pick = activeEmis().filter(e => S.closePick.has(e.id)), now = pick.reduce((a, e) => a + e.amt * e.left, 0), m = pick.reduce((a, e) => a + e.amt, 0);
    return `<div class="lab">Mark as closed</div><div class="sp8"></div>${bigM(now)}<div class="meta" style="margin-top:4px">What you paid to close ${pick.length === 1 ? 'this' : 'these ' + pick.length}. Change it if the final amount was different.</div>
    <div class="sp12"></div><div class="rows">${pick.map(e => `<div class="row"><span class="grow"><div class="t">${esc(e.name)}</div><div class="s">${esc(e.lender)}</div></span><span class="a">${mny(e.amt * e.left)}</span></div>`).join('')}</div>
    <div class="drow"><span>Closed on</span><span class="v">Today, 21 Oct ${i2('right', 18)}</span></div><div class="drow"><span>Paid from</span><span class="v">Bank ••7781 ${i2('right', 18)}</span></div>
    <div class="sp20"></div><div class="btns"><button class="btn burnt" data-a="doClose">Mark closed</button><button class="btn white" data-a="close">Not yet</button></div>
    <div class="meta" style="margin-top:12px">${nums(`From November, ₹${fmt(m)} more stays with you every month.`)}</div>`;
  },
};
ACT.doClose = () => {
  const ids = [...S.closePick].filter(id => !S.emis.find(e => e.id === id).closed), m = ids.reduce((a, id) => a + S.emis.find(e => e.id === id).amt, 0);
  ids.forEach(id => { S.emis.find(e => e.id === id).closed = true; }); S.justClosed = { n: ids.length, monthly: m, ids }; S.closePick = new Set(); S._cpInit = 1;
  closeSheet(true); back(); if (cur().name !== 'emis') go('emis');
};

// ---------- Add a sub or loan ----------
let L = null;
SHEETS.addSub = {
  full: true,
  render(p) {
    if (!L || L._k !== p._k) L = { type: 'Loan', kind: 'Bank loan', name: '', amt: '', cat: 'Streaming', due: 5, repeats: 'Every month', month: 'Mar', how: 'Autopay', from: 'Bank ••7781', who: 'Both', lender: '', tenure: 24, paidN: 0, _k: p._k = p._k || Math.random() };
    const loan = L.type === 'Loan', a = +String(L.amt).replace(/[^\d]/g, '') || 0;
    const left = Math.max(0, L.tenure - L.paidN), endM = new Date(2026, 9 + left, 1).toLocaleString('en-GB', { month: 'short', year: 'numeric' });
    const sw = '';
    const chipsF = (k, opts) => `<div class="chips">${opts.map(o => `<button class="chip ${L[k] === o ? 'on' : ''}" data-a="lset|${k}|${o}">${o}</button>`).join('')}</div>`;
    return `<div class="topbar">${i1(loan ? 'loan' : 'subscription')}${sw}</div>
    <h2 class="title">${loan ? 'New loan' : 'New subscription'}</h2><div class="line">${loan ? 'Add it once. Cove tracks every EMI to the last one.' : 'Add it once. Cove reminds you before it’s due.'}</div>
    <div class="lab flab">Name</div><div class="field"><input id="lname" data-in="lin|name" value="${esc(L.name)}" placeholder="${loan ? 'Car loan' : 'Netflix'}" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">${loan ? 'Every month' : 'Amount'}</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" id="lamt" inputmode="numeric" data-in="lin|amt" value="${esc(L.amt)}" placeholder="0" autocomplete="off"></div>
    ${loan ? `<div class="lab flab">Type</div>${chipsF('kind', ['Bank loan', 'Card EMI', 'Merchant EMI'])}` : `<div class="lab flab">Category</div>${chipsF('cat', ['Streaming', 'Music', 'Cloud', 'Software', 'Fitness', 'Shopping'])}`}
    ${loan ? `<div class="lab flab">Lender</div><div class="field"><input id="llender" data-in="lin|lender" value="${esc(L.lender)}" placeholder="${({ 'Bank loan': 'SBI', 'Card EMI': 'HDFC card', 'Merchant EMI': 'Bajaj Finserv' })[L.kind]}" autocomplete="off">${i2('edit', 18)}</div>` : `<button class="drow" data-a="sheet|howOften"><span>Repeats</span><span class="v">${L.repeats === 'Every year' ? 'Every year · ' + L.month : L.repeats} ${i2('right', 18)}</span></button>`}
    <button class="drow" data-a="sheet|dueDay"><span>Due on</span><span class="v">${L.repeats === 'Every year' && !loan ? '15 ' + L.month : `<span class="m">${L.due}</span>${[1, 21, 31].includes(L.due) ? 'st' : [2, 22].includes(L.due) ? 'nd' : [3, 23].includes(L.due) ? 'rd' : 'th'} of every month`} ${i2('right', 18)}</span></button>
    <div class="lab flab">How it’s paid</div>${chipsF('how', loan ? ['I pay it', 'Auto-debit'] : ['Autopay', 'I pay it'])}
    <div class="lab flab">Paid ${loan ? 'from' : 'with'}</div>${chipsF('from', ['Bank ••7781', 'Card ••4521', 'UPI'])}
    <div class="lab flab">Who pays</div>${chipsF('who', ['You', 'Ancy', 'Both'])}
    ${!loan && L.who === 'Both' && a ? `<div class="meta" style="margin-top:6px">${nums(`₹${fmt(a / 2)} each`)}</div>` : ''}
    ${loan ? `<div class="lab flab">Tenure</div><div class="chips">${[12, 24, 36, 48, 60].map(t => `<button class="chip ${L.tenure === t ? 'on' : ''}" data-a="lset|tenure|${t}"><span class="m">${t}</span> months</button>`).join('')}</div>
      <div class="lab flab">EMIs already paid</div><div class="chips">${[0, 3, 6, 12, 15].map(t => `<button class="chip ${L.paidN === t ? 'on' : ''}" data-a="lset|paidN|${t}"><span class="m">${t}</span></button>`).join('')}</div>
      <div class="cards2" style="margin-top:16px;border-top:1px solid var(--line);padding-top:12px"><div><div class="lab">Last EMI</div><div class="m" style="font-size:20px;margin-top:4px">${endM}</div></div><div><div class="lab">Left to pay</div><div class="m" style="font-size:20px;margin-top:4px">₹${fmt(a * left)}</div></div></div><div class="meta" style="margin-top:6px">${nums(`${L.paidN} paid · ${left} left`)}</div>`
      : `<div class="meta" style="margin-top:14px">${L.repeats === 'Every year' ? nums(`Renews 15 ${L.month}. Put aside ₹${fmt(Math.round(a / 12))} a month and it’s ready.`) : `First due ${L.due > S.day ? dueLabel(L.due) : 'in November'}. Paid early? Mark it paid anytime.`}</div>`}
    <div class="sp24"></div><button class="btn burnt" data-a="lsave">Save ${loan ? 'loan' : 'subscription'}</button>`;
  },
};
Object.assign(ACT, {
  lset: (k, v) => { L[k] = ['tenure', 'paidN', 'due'].includes(k) ? +v : v; if (k === 'type') { L.cat = v === 'Loan' ? 'Car' : 'Streaming'; L.how = v === 'Loan' ? 'Auto-debit' : 'Autopay'; L.who = v === 'Loan' ? 'You' : 'Both'; } resheet(); },
  lin: (v, k) => { L[k] = v; },
  lsave: () => {
    const a = +String(L.amt).replace(/[^\d]/g, ''); if (!a || !L.name.trim()) { toast(!L.name.trim() ? 'Give it a name' : 'Add the amount'); return; }
    if (L.type === 'Loan') {
      const left = L.tenure - L.paidN, end = new Date(2026, 9 + left, 1);
      const e = { id: 'e' + Date.now(), name: L.name.trim(), amt: a, lender: L.lender || 'Bank', kind: L.kind, ends: end.toLocaleString('en-GB', { month: 'short' }) + ' ’' + String(end.getFullYear()).slice(2), left, total: L.tenure, due: L.due, who: L.who === 'Ancy' ? 'Ancy' : 'You', how: L.how === 'Auto-debit' ? 'auto' : 'you', justAdded: true };
      S.emis.push(e); L = null; closeSheet(true); go('emis'); toast(`${esc(e.name)} added to Loans`);
    } else {
      if (L.repeats === 'Every year') { S.subs.push({ id: 'u' + Date.now(), name: L.name.trim(), amt: a, due: 15, month: L.month, yearly: true, cat: L.cat, how: L.how === 'Autopay' ? 'auto' : 'you', who: 'Both', justAdded: true }); L = null; closeSheet(true); S.billTab = 'Subs'; go('bills'); toast(`Saved. Renews 15 ${S.subs[S.subs.length - 1].month}`); return; }
      S.subs.push({ id: 'u' + Date.now(), name: L.name.trim(), amt: a, due: L.due, cat: L.cat, how: L.how === 'Autopay' ? 'auto' : 'you', who: 'Both', justAdded: true });
      L = null; closeSheet(true); if (cur().name !== 'bills') go('bills'); else refresh(); toast('Subscription saved');
    }
  },
});
SHEETS.dueDay = {
  render() {
    const days = []; for (let d = 1; d <= 31; d++) days.push(d);
    return `<h2 class="h2" style="margin:4px 0 14px">Which day of the month?</h2><div style="display:grid;grid-template-columns:repeat(7,1fr);gap:6px">${days.map(d => `<button data-a="lset|due|${d}" class="m" style="height:42px;border-radius:12px;${L.due === d ? 'background:var(--ink);color:#fff' : 'background:var(--paper)'}">${d}</button>`).join('')}</div>
    <div class="meta" style="margin-top:14px">${nums(`Repeats on the ${L.due}${[1, 21, 31].includes(L.due) ? 'st' : [2, 22].includes(L.due) ? 'nd' : [3, 23].includes(L.due) ? 'rd' : 'th'}. Next one is ${L.due > S.day ? dueLabel(L.due) : L.due + ' Nov'}.`)}</div>
    <div class="sp20"></div><button class="btn ink" data-a="close">Done</button>`;
  },
};
SHEETS.howOften = {
  render() {
    return `<h2 class="h2" style="margin:4px 0 14px">How often?</h2><div class="chips">${['Every month', 'Every 3 months', 'Every 6 months', 'Every year'].map(o => `<button class="chip ${L.repeats === o ? 'on' : ''}" data-a="lset|repeats|${o}">${o}</button>`).join('')}</div>
    ${L.repeats === 'Every year' ? `<div class="lab flab">Which month</div><div class="chips">${['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'].map(o => `<button class="chip ${L.month === o ? 'on' : ''}" data-a="lset|month|${o}">${o}</button>`).join('')}</div>` : ''}
    <div class="sp20"></div><button class="btn ink" data-a="close">Done</button>`;
  },
};

// ================= SAVINGS =================
SCREENS.savings = {
  tab: 'money', family: 'savings',
  render(p = {}) {
    const now = savedNow(), put = putIn(), gain = now - put;
    const you = 332000 + Math.round((put - 601000) / 2), ancy = put - you;
    const missed = S.missedSaving;
    return `${p.back ? backBar() : ''}<div class="hdr"><div><h1 class="h1">Savings</h1><div class="sub">${S.goals.length} goals</div></div><div class="hdr-r"><button class="iconbtn burnt" data-a="sheet|addSaving" aria-label="Add a saving">${i2('btnplus', 14)}</button></div></div>
    ${missed ? `<div class="card" style="margin-bottom:18px"><div class="b6 burnt">${nums('Missed ₹4,000 for Amma & Appa’s gift')}</div><div class="meta" style="margin-top:4px">Due Sun 25 Oct. Put it in now, or skip this month.</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="sheet|didPut|c1">Put it in</button><button class="b6" data-a="skipSave">Skip this month</button></div></div>` : ''}
    <div class="inkrule"></div><div class="between" style="margin-top:10px"><span class="lab">Saved together</span><span></span></div>
    <div class="lab" style="margin-top:10px">Now</div>${heroM(now, 'md')}
    ${lineBars(71, Math.round(put / Math.max(now, 1) * 71), 'var(--kept-soft)', 'var(--good)', 18)}
    <div class="between" style="margin-top:8px"><span class="meta">Invested ${mny(put)}</span><span class="good meta">${nums(`+₹${fmt(gain)} · +${pct(gain, put)}% grew`)}</span></div>
    ${regularPay() ? `<div class="meta" style="margin-top:6px">${nums(`SIPs are ${pct(sipTotal(), regularPay())}% of your pay. 10% would be ₹${fmt(Math.round(regularPay() / 10))} a month.`)}</div>` : ''}
    <div class="sp16"></div><div class="lab">Who put it in</div><div class="sp8"></div>
    <div class="cards2">${[['You', you], ['Ancy', ancy]].map(([w, a]) => `<div class="card"><div class="between"><span style="display:flex;gap:8px;align-items:center">${avatar(w)}<b class="b6">${w}</b></span><span class="m gr" style="font-size:13px">${pct(a, put)}%</span></div><div class="m" style="font-size:20px;margin-top:10px">₹${fmt(a)}</div></div>`).join('')}</div>
    <div class="sp10" style="height:10px"></div><div class="card" style="display:flex;gap:12px;align-items:center"><span class="grow"><div class="b6">Values last updated ${S.valuesFrom}</div><div class="meta">${S.valuesFrom === '1 Oct' ? 'Markets moved since. Takes a minute.' : 'Up to date.'}</div></span>${S.valuesFrom === '1 Oct' ? '<button class="btn burnt sm" data-a="sheet|updateValues">Update</button>' : ''}</div>
    <div class="sec"><div class="between"><div class="tabs">${[['goals', 'Goals'], ['port', 'Portfolio']].map(([k, l]) => `<button class="tab ${S.savTab === k ? 'on' : ''}" data-a="savTab|${k}">${l}</button>`).join('')}</div><span class="meta">${S.savTab === 'goals' ? 'By what you put in' : nums(S.holdings.length + ' kinds · worth now')}</span></div><div class="sp16"></div>
    ${S.savTab === 'goals' ? goalsGrid() : portfolio()}</div>
    <div class="sec">${sech('Coming up', nums(S.savDue.filter(c => c.state !== 'done')[0] ? S.savDue.filter(c => c.state !== 'done')[0].date + ' · ₹' + fmt(S.savDue.filter(c => c.date === S.savDue[0].date && c.state !== 'done').reduce((a, c) => a + c.amt, 0)) : 'All in'))}
      <div class="chips nowrap" style="gap:10px;padding-top:8px;padding-bottom:4px">${S.savDue.map(c => { const g = S.goals.find(x => x.id === c.goal), hd = (S.savDue.find(x => x.state !== 'done') || {}).date; return `<button class="card" style="min-width:200px;text-align:left;flex:none" data-a="${c.state === 'by' || c.state === 'miss' ? 'sheet|didPut|' + c.id : g ? 'go|goal|' + c.goal : 'toast|' + esc(c.label || 'Saving')}"><div class="between"><span class="m" style="font-size:19px">₹${fmt(c.amt)}</span>${c.state === 'auto' ? '' : `<span class="circ ${c.state === 'done' ? 'done' : c.state === 'miss' ? 'miss' : ''}">${c.state === 'done' ? i2('check', 14) : ''}</span>`}</div><div class="b6" style="margin-top:8px">${esc(g ? g.name : c.label)}</div><div class="meta">${c.state === 'done' ? '<span class="good">Done</span>' + (c.date === hd ? '' : ' · ' + c.date) : c.state === 'miss' ? '<span class="burnt">Missed</span>' + (c.date === hd ? '' : ' · ' + c.date) : (c.date === hd ? '' : c.date + ' · ') + c.how}</div></button>`; }).join('')}</div></div>
    <div class="sec">${sech('History', 'Newest first')}${[...new Set(S.history.map(h => h.month))].map(m => { const l = S.history.filter(h => h.month === m); return `<div class="daylab"><span>${m}</span><span class="m">₹${fmt(l.reduce((a, h) => a + h.amt, 0))}</span></div><div class="rows">${l.map(h => `<div class="row"><span class="grow"><div class="t">${esc(h.goal)}</div><div class="s">${esc(h.line)}</div></span><span class="a">${mny(h.amt)}</span></div>`).join('')}</div>`; }).join('')}</div>`;
  },
};
ACT.savTab = k => { S.savTab = k; refresh(); };
ACT.skipSave = () => { S.missedSaving = false; const c = S.savDue.find(x => x.id === 'c1'); c.state = 'by'; c.date = 'Wed 25 Nov'; toast('Skipped October. Goal moves to Feb 2027', () => { S.missedSaving = true; c.state = 'miss'; c.date = 'Sun 25 Oct'; }); refresh(); };
function goalsGrid() {
  return `<div class="cards2">${S.goals.map(g => { const p = pct(g.saved, g.target); return `<button class="card" style="text-align:left" data-a="go|goal|${g.id}">${ring(p)}<div class="sp12"></div><div class="b6">${esc(g.name)}</div><div class="meta">${shk(g.saved)} of ${shk(g.target)}</div><div class="good meta">${g.saved ? 'Done by ' + g.by : 'Starts ' + (g.starts || 'next month')}</div></button>`; }).join('')}
  <button class="card" style="background:transparent;border:1.5px dashed var(--ghost);display:grid;place-items:center;min-height:200px" data-a="sheet|newGoal"><span style="display:grid;place-items:center;gap:6px">${i2('btnplus', 14)}<span class="b6 gr">New goal</span></span></button></div>`;
}
function portfolio() {
  return `<div class="rows">${S.holdings.slice().sort((a, b) => b.worth - a.worth).map(h => { const g = h.worth - h.put; return `<button class="row" data-a="go|holding|${h.id}"><span class="grow"><div class="t">${h.name}</div><div class="s">${nums('Put in ₹' + fmt(h.put))} · ${h.where}</div></span><span><div class="a">${mny(h.worth)}</div><div class="as ${g >= 0 ? 'good' : 'burnt'}">${nums(`${g >= 0 ? '+' : '−'}₹${fmt(g)} · ${g >= 0 ? '+' : '−'}${Math.abs(pct(g, h.put))}%`)}</div></span></button>`; }).join('')}</div>`;
}
SCREENS.goal = {
  tab: 'money', family: 'savings',
  render(p) {
    const g = S.goals.find(x => x.id === p.id), pc = pct(g.saved, g.target), left = g.target - g.saved, months = g.sip ? Math.ceil(left / g.sip) : 0;
    const due = S.savDue.find(c => c.goal === g.id);
    const ms = g.id === 'g2' ? ['MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC', 'JAN'] : g.id === 'g1' ? ['NOV', 'DEC', 'JAN', 'FEB', 'MAR', 'APR', 'MAY'] : ['NOV', 'DEC', 'JAN', 'FEB', 'MAR'];
    const doneN = g.id === 'g2' ? 5 + (due && due.state === 'done' ? 1 : 0) : 0;
    const reached = g.saved >= g.target;
    return `${backBar(`<button class="pillbtn" data-a="toast|Edit opens the goal sheet">Edit</button>`)}
    <h1 class="h1">${esc(g.name)}</h1><div class="sub">${g.kind} SIP</div>
    ${reached ? `<div class="card" style="margin-top:16px"><div class="b6">Bought the gift?</div><div class="meta">${nums(`Mark it used. Cove closes the goal and takes ₹${fmt(g.target)} out of Savings.`)}</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="toast|Goal closed. Well done, both of you">Mark it used</button><button class="b6" data-a="back">Keep it saved</button></div></div>` : ''}
    <div class="sp24"></div><div class="between"><span class="lab">Put in so far</span><span class="lab"><span class="m">${pc}%</span> there</span></div>${heroM(g.saved)}
    <div class="meta">${nums(`Of ₹${fmt(g.target)}.${g.saved ? '' : ' First one on ' + (g.starts || '25 Nov') + '.'}`)}</div>
    <div class="sp16"></div>${lineBars(40, Math.round(pc / 100 * 40), 'var(--good)', 'var(--ghost)', 28)}
    <div class="ticks"><span>${g.start.toUpperCase()}</span><span>${g.by.toUpperCase()}</span></div>
    <div class="cards2" style="margin-top:16px;border-top:1px solid var(--line);padding-top:12px"><div><div class="lab">Left to put in</div><div class="m" style="font-size:20px;margin-top:4px">₹${fmt(left)}</div><div class="meta">${nums(months + ' more months')}</div></div><div><div class="lab">Every month</div><div class="m" style="font-size:20px;margin-top:4px">₹${fmt(g.sip)}</div><div class="meta">On the 25th, ${g.how === 'Auto' ? 'auto' : 'by you'}</div></div></div>
    ${due ? `<div class="sec">${sech('Next', due.date === 'Sun 25 Oct' ? 'In 4 days' : 'In 35 days')}<div class="row"><span class="grow"><div class="t">${due.date}</div><div class="s">${due.how === 'Auto' ? 'Cove marks it saved' : 'Reminder that morning'}</div></span>${due.state === 'done' ? '<span class="good b6">Put in</span>' : ''}</div>${due.how === 'By you' && due.state !== 'done' ? linkTo('Put it in already? Tick it', 'sheet|didPut|' + due.id) : ''}</div>` : ''}
    ${g.id === 'g2' ? `<div class="sec">${sech('Month by month', nums(`${doneN} of ${ms.length} in`))}<div style="display:flex;justify-content:space-between;margin-top:8px">${ms.map((m, i) => `<div style="text-align:center"><span class="tick ${i < doneN ? 'done' : i === doneN ? 'next' : ''}">${i < doneN ? i2('check', 16) : ''}</span><div class="m" style="font-size:10px;margin-top:6px;color:${i === doneN ? 'var(--ink)' : 'var(--mid)'}">${m}</div></div>`).join('')}</div><div class="meta" style="margin-top:12px">${nums('Put in ₹5,000 a month and it’s done by Dec.')}</div></div>` : ''}
    <div class="sec">${sech('Details', 'Edit anytime')}${[['Goal', '₹' + fmt(g.target)], ['Category', g.kind], ['Held with', ''], ['Paid from', 'Bank ••7781, ' + (g.how === 'Auto' ? 'auto' : 'by you')], ['Who puts in', g.who === 'Both' ? 'Both of you' : g.who], ['Remind me', 'On the day, 9 AM']].map(([k, v]) => `<div class="drow"><span>${k}</span><span class="v ${v ? '' : 'add'}">${v ? nums(v) : 'Add'} ${i2('right', 18)}</span></div>`).join('')}</div>
    ${linkTo('Used the money? Close the goal', 'toast|Cove asks before closing it')}`;
  },
};
SCREENS.holding = {
  tab: 'money', family: 'savings',
  render(p) {
    const h = S.holdings.find(x => x.id === p.id), g = h.worth - h.put;
    const funds = h.id === 'h1' ? [['You', 'Liquid fund', 78750, 75000, 'your half'], ['You', 'Large cap fund', 61000, 50000, 'One-time'], ['Ancy', 'Liquid fund', 78750, 75000, 'her half'], ['Ancy', 'Flexi cap fund', 24000, 20000, 'One-time']] : null;
    const grp = w => { const l = funds.filter(f => f[0] === w); return `<div class="sec">${sech(`<span style="display:flex;gap:8px;align-items:center">${avatar(w, 22)}${w} · <span class="m">${l.length}</span></span>`, nums('₹' + fmt(l.reduce((a, f) => a + f[2], 0)) + ' now'))}<div class="rows">${l.map(f => `<div class="row"><span class="grow"><div class="t">${f[1]}</div><div class="s">${nums('Put in ₹' + fmt(f[3]))} · ${f[4]}</div></span><span><div class="a">${mny(f[2])}</div><div class="as good">${nums(`+₹${fmt(f[2] - f[3])} · +${pct(f[2] - f[3], f[3])}%`)}</div></span></div>`).join('')}</div></div>`; };
    return `${backBar()}<h1 class="h1">${h.name}</h1>
    <div class="sp24"></div><div class="lab">Worth now</div>${heroM(h.worth, 'md')}
    <div class="between"><span class="meta">Put in ${mny(h.put)}</span><span class="${g >= 0 ? 'good' : 'burnt'} meta">${nums(`${g >= 0 ? '+' : '−'}₹${fmt(g)} · ${g >= 0 ? '+' : '−'}${Math.abs(pct(g, h.put))}% ${g >= 0 ? 'grew' : 'down, for now'}`)}</span></div>
    ${h.extra === 'rate' ? '' : `<div class="sp16"></div><div class="card" style="display:flex;gap:12px;align-items:center"><span class="grow"><div class="b6">Values from ${S.valuesFrom}</div><div class="meta">Markets moved since. Update to see today’s worth.</div></span><button class="btn burnt sm" data-a="sheet|updateValues">Update</button></div>`}
    ${funds ? `<div class="sec">${sech('Coming up', '2 SIPs')}<div class="rows"><div class="row"><span class="grow"><div class="t">Liquid fund</div><div class="s">Sun 25 Oct · Emergency fund · Auto</div></span><span class="a">${mny(15000)}</span></div><div class="row"><span class="grow"><div class="t">Nifty 50 index fund</div><div class="s">Wed 25 Nov · Goa trip · first one</div></span><span class="a">${mny(10000)}</span></div></div></div>
    <div class="sec">${sech('History', 'Newest first')}${[['September', 'Liquid fund', 15000, '25 Sep · SIP · Emergency fund · Both'], ['August', 'Liquid fund', 15000, '25 Aug · SIP · Emergency fund · Both'], ['July', 'Liquid fund', 15000, '25 Jul · SIP · Emergency fund · Both'], ['July', 'Flexi cap fund', 20000, '9 Jul · One-time · Ancy']].map(([m, n, a, l]) => `<div class="row"><span class="grow"><div class="t">${n}</div><div class="s">${l}</div></span><span class="a">${mny(a)}</span></div>`).join('')}</div>`
      : `<div class="sec">${sech('Details', 'Edit anytime')}<div class="drow"><span>Held with</span><span class="v">${h.where}</span></div><div class="drow"><span>Who put it in</span><span class="v">Both of you</span></div></div>`}`;
  },
};
SHEETS.didPut = {
  render(p) {
    const c = S.savDue.find(x => x.id === p.id), g = S.goals.find(x => x.id === c.goal);
    return `<h2 class="h2" style="margin:4px 0 4px">${nums(`Did you put in ₹${fmt(c.amt)}?`)}</h2><div class="meta">${esc(g.name)} · ${c.state === 'miss' ? 'was due ' + c.date : 'due ' + c.date}</div>
    <div class="lab flab">This goal so far</div><div style="display:flex;justify-content:space-between">${['May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct'].map((m, i) => `<div style="text-align:center"><span class="tick ${i < 5 ? 'done' : 'next'}">${i < 5 ? i2('check', 16) : ''}</span><div class="lab m" style="margin-top:6px;font-size:11px">${m}</div></div>`).join('')}</div>
    <div class="meta" style="margin-top:12px">5 of 5 so far. Done by ${g.by} if you keep going.</div>
    <div class="sp20"></div><button class="btn burnt" data-a="putIn|${c.id}">Yes, I put it in</button><div class="sp8"></div><div class="btns"><button class="btn white" data-a="close">Not yet</button><button class="btn white" data-a="skipSave">Skip this month</button></div>
    <div class="meta" style="margin-top:10px">${nums('Not yet reminds you tomorrow. Skipping moves the goal to Feb 2027.')}</div>`;
  },
};
ACT.putIn = id => { const c = S.savDue.find(x => x.id === id), g = S.goals.find(x => x.id === c.goal); c.state = 'done'; g.saved += c.amt; S.missedSaving = false; const h = S.holdings.find(x => x.name === g.kind); if (h) { h.worth += c.amt; h.put += c.amt; } S.history.unshift({ month: 'OCTOBER', goal: g.name, amt: c.amt, line: `${S.day} Oct · SIP · ${g.kind} · ${g.who}` }); closeSheet(true); toast(`₹${fmt(c.amt)} counted toward ${esc(g.name)}`); };
SHEETS.updateValues = {
  full: true,
  render() {
    const live = S.holdings.filter(h => h.extra !== 'rate');
    return `<div class="topbar">${i1('portfolio')}</div><h2 class="title">What’s it worth today?</h2><div class="line">Type what your apps show. Skip any you don’t know.</div><div class="sp12"></div>
    ${live.map(h => `<label class="drow"><span><div class="b6">${h.name}</div><div class="meta">${h.where} · was ${shortK(h.worth)}</div></span><span style="display:flex;align-items:center;gap:2px"><span class="m gr">₹</span><input class="m" inputmode="numeric" data-in="uv|${h.id}" placeholder="${fmt(h.worth)}" style="width:110px;text-align:right;border:0;background:transparent;outline:none;font-size:16px"></span></label>`).join('')}
    <div class="meta" style="margin-top:12px">PPF and the fixed deposit grow on their own. Cove works them out from the rate.</div>
    <div class="drow"><span>Remind me</span><span class="v">1st of every month ${i2('right', 18)}</span></div>
    <div class="sp24"></div><button class="btn burnt" data-a="uvSave">Save values</button>`;
  },
};
Object.assign(ACT, {
  uv: (v, id) => { S._uv = S._uv || {}; S._uv[id] = +String(v).replace(/[^\d]/g, ''); },
  uvSave: () => { const before = savedNow(); Object.entries(S._uv || {}).forEach(([id, v]) => { if (v) S.holdings.find(h => h.id === id).worth = v; }); S._uv = null; S.valuesFrom = S.day + ' Oct'; closeSheet(true); const d = savedNow() - before; toast(d ? `Savings ${d > 0 ? 'up' : 'down'} ₹${fmt(d)} since 1 Oct` : 'Values saved'); },
});
let SV = null;
SHEETS.addSaving = {
  full: true,
  render(p) {
    if (!SV || SV._k !== p._k) SV = { kind: p.kind || 'SIP', name: p.name || '', cat: 'Mutual funds', where: '', amt: p.amt || '', how: 'Auto-debit', goal: p.goal || 'No goal', who: 'Both', _k: p._k = p._k || Math.random() };
    const sip = SV.kind === 'SIP', a = +String(SV.amt).replace(/[^\d]/g, '') || 0;
    const g = S.goals.find(x => x.name === SV.goal);
    return `<div class="topbar">${i1(sip ? 'sip' : 'savings')}<div class="seg sm" style="width:180px">${['SIP', 'One-time'].map(k => `<button class="${SV.kind === k ? 'on' : ''}" data-a="svset|kind|${k}">${k}</button>`).join('')}</div></div>
    <h2 class="title">${sip ? 'New SIP' : 'One-time saving'}</h2><div class="line">${sip ? 'Add it once. Cove counts every instalment.' : 'Log money you put away. Cove adds it to the total.'}</div>
    ${sip ? `<button class="link" data-a="step|bringIn|s=1">Already investing? Bring it all in ${i2('arrow', 14)}</button>` : ''}
    <div class="lab flab">Category</div><div class="chips">${['Mutual funds', 'Indian stocks', 'Gold', 'Fixed deposit', 'PPF', 'NPS', 'Crypto'].map(c => `<button class="chip ${SV.cat === c ? 'on' : ''}" data-a="svset|cat|${c}">${c}</button>`).join('')}<button class="chip dash">+ New</button></div>
    <div class="lab flab">${sip ? 'Every month' : 'Amount'}</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" id="svamt" inputmode="numeric" data-in="svin|amt" value="${esc(SV.amt)}" placeholder="0" autocomplete="off"></div>
    ${sip ? `<div class="drow"><span>Due on</span><span class="v">25th of every month ${i2('right', 18)}</span></div><div class="lab flab">How it goes in</div><div class="chips">${['By you', 'Auto-debit'].map(c => `<button class="chip ${SV.how === c ? 'on' : ''}" data-a="svset|how|${c}">${c}</button>`).join('')}</div>` : `<div class="drow"><span>On</span><span class="v">Today, 21 Oct ${i2('right', 18)}</span></div>`}
    <div class="lab flab">Who puts in</div><div class="chips">${['You', 'Ancy', 'Both'].map(c => `<button class="chip ${SV.who === c ? 'on' : ''}" data-a="svset|who|${c}">${c}</button>`).join('')}</div>
    ${SV.who === 'Both' && a ? `<div class="meta" style="margin-top:6px">${nums(`₹${fmt(a / 2)} each`)}</div>` : ''}
    <div class="lab flab">Goal · optional</div><div class="chips">${['No goal', ...S.goals.map(x => x.name)].map(c => `<button class="chip ${SV.goal === c ? 'on' : ''}" data-a="svset|goal|${esc(c)}">${esc(c)}</button>`).join('')}<button class="chip dash" data-a="step|newGoal">+ New goal</button></div>
    <div class="meta" style="margin-top:10px">${g && a ? (sip ? nums(`${esc(g.name)} done ${Math.ceil((g.target - g.saved) / (g.sip + a))} months sooner.`) : nums(`${esc(g.name)} gets ₹${fmt(a)} closer.`)) : g ? '' : 'Counts in Savings. Pick a goal to count it there too.'}</div>
    <div class="lab flab">Optional</div><button class="drow" data-a="toast|${sip ? 'Add the fund name if you have more than one SIP' : 'Add a note, like Diwali bonus'}"><span>${sip ? 'Fund name' : 'Note'}</span><span class="v add">Add ${i2('right', 18)}</span></button>
    <div class="sp24"></div><button class="btn burnt" data-a="svsave">Save ${sip ? 'SIP' : 'saving'}</button>`;
  },
};
Object.assign(ACT, {
  svset: (k, v) => { SV[k] = v; resheet(); },
  svin: (v, k) => { SV[k] = v; },
  svsave: () => {
    const a = +String(SV.amt).replace(/[^\d]/g, ''); if (!a) { toast('Add the amount'); return; }
    const g = S.goals.find(x => x.name === SV.goal);
    if (SV.kind === 'One-time') { if (g) g.saved += a; const h = S.holdings.find(x => x.name === SV.cat); if (h) { h.worth += a; h.put += a; } S.history.unshift({ month: 'OCTOBER', goal: g ? g.name : SV.cat, amt: a, line: `${S.day} Oct · One-time · ${SV.cat} · ${SV.who}` }); }
    else { S.savDue.push({ id: 'c' + Date.now(), goal: g ? g.id : null, label: SV.cat, amt: a, date: 'Wed 25 Nov', how: SV.how === 'Auto-debit' ? 'Auto' : 'By you', state: SV.how === 'Auto-debit' ? 'auto' : 'by' }); if (g) g.sip += a; }
    SV = null; closeSheet(true); if (cur().name !== 'savings') root('savings'); toast('Saved');
  },
});
let NG = null;
SHEETS.newGoal = {
  full: true,
  render(p) {
    if (!NG || NG._k !== p._k) NG = { name: '', amt: '', by: 'Dec 2027', who: 'Both', _k: p._k = p._k || Math.random() };
    const a = +String(NG.amt).replace(/[^\d]/g, '') || 0, months = { 'Jun 2027': 8, 'Dec 2027': 14, 'Jun 2028': 20, 'No date': 0 }[NG.by], per = months ? Math.ceil(a / months) : 0;
    return `<div class="topbar">${i1('goal')}</div><h2 class="title">New goal</h2><div class="line">Name it and set the amount. Cove works out the rest.</div>
    <div class="lab flab">Name</div><div class="field"><input id="ngname" data-in="ngin|name" value="${esc(NG.name)}" placeholder="Europe trip" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">How much</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" id="ngamt" inputmode="numeric" data-in="ngin|amt" value="${esc(NG.amt)}" placeholder="3,00,000" autocomplete="off"></div>
    <div class="lab flab">By when</div><div class="chips">${['Jun 2027', 'Dec 2027', 'Jun 2028', 'No date'].map(c => `<button class="chip ${NG.by === c ? 'on' : ''}" data-a="ngset|by|${c}">${c}</button>`).join('')}</div>
    <div class="lab flab">Who puts in</div><div class="chips">${['You', 'Ancy', 'Both'].map(c => `<button class="chip ${NG.who === c ? 'on' : ''}" data-a="ngset|who|${c}">${c === 'Both' ? 'Both of you' : c}</button>`).join('')}</div>
    <div class="sp16"></div><div class="card" id="ngcalc">${months ? `<div class="lab">Put in every month${NG.who === 'Both' ? ' · each' : ''}</div><div style="display:flex;gap:16px;align-items:baseline;margin-top:6px"><span class="m" style="font-size:24px">₹${fmt(per)}</span>${NG.who === 'Both' ? `<span class="m gr">₹${fmt(per / 2)} each</span>` : ''}</div><div class="meta" style="margin-top:4px">${nums(`${months} months, from November. Done by ${NG.by}.`)}</div>` : '<div class="meta">No date? Leave it, and Cove just counts what goes in.</div>'}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="ngsave">Save goal</button>`;
  },
};
Object.assign(ACT, {
  ngset: (k, v) => { NG[k] = v; resheet(); },
  ngin: (v, k) => { NG[k] = v; if (k === 'amt') { const s = sheets[sheets.length - 1]; const tmp = document.createElement('div'); tmp.innerHTML = SHEETS.newGoal.render(s.p); s.body.querySelector('#ngcalc').innerHTML = tmp.querySelector('#ngcalc').innerHTML; } },
  ngsave: () => { const a = +String(NG.amt).replace(/[^\d]/g, ''); if (!a || !NG.name.trim()) { toast(!NG.name.trim() ? 'Give it a name' : 'Add how much'); return; } const months = { 'Jun 2027': 8, 'Dec 2027': 14, 'Jun 2028': 20, 'No date': 0 }[NG.by]; S.goals.push({ id: 'g' + Date.now(), name: NG.name.trim(), target: a, saved: 0, by: NG.by === 'No date' ? 'no set date' : NG.by, sip: months ? Math.ceil(a / months) : 0, how: 'Auto', kind: 'Mutual funds', who: NG.who, start: 'Nov 2026', starts: '25 Nov' }); NG = null; closeSheet(true); S.savTab = 'goals'; if (cur().name !== 'savings') root('savings'); else refresh(); toast('Goal saved'); },
});
SHEETS.bringIn = {
  full: true,
  render(p) {
    S._bi = S._bi || new Set(['Mutual funds', 'Indian stocks', 'Gold', 'Crypto']);
    const s = +(p.s || 1);
    if (s === 1) return `<div class="topbar">${i1('portfolio')}<span class="stepper">1 of 3</span></div><h2 class="title">What do you already have?</h2><div class="line">Pick all that apply. You’ll add each one next, in a minute.</div>
      <div class="lab flab">You have</div><div class="chips">${['Mutual funds', 'Indian stocks', 'International stocks', 'Silver', 'Gold', 'Fixed deposit', 'PPF', 'NPS', 'Crypto'].map(c => `<button class="chip ${S._bi.has(c) ? 'on' : ''}" data-a="biToggle|${c}">${c}</button>`).join('')}</div>
      <div class="meta" style="margin-top:16px">Cove never connects to your apps. You type what they show, once. Then Cove keeps count.</div>
      <div class="sp24"></div><button class="btn burnt" data-a="step|bringIn|s=2" ${S._bi.size ? '' : 'disabled'}>Next · ${S._bi.size} to add</button>`;
    if (s === 2) return `<div class="topbar"><button class="back" data-a="step|bringIn|s=1">${i2('left', 18)} Back</button><span class="stepper">2 of 3</span></div><h2 class="title">${[...S._bi][0]}</h2><div class="line">1 of ${S._bi.size}. Add them as one, or one by one.</div>
      <div class="lab flab">Held with</div><div class="field"><input value="Groww" id="bihw" autocomplete="off">${i2('edit', 18)}</div>
      <div class="lab flab">Put in so far</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" inputmode="numeric" value="1,20,000" id="biput" autocomplete="off"></div>
      <div class="lab flab">Worth today</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" inputmode="numeric" value="1,04,000" id="biworth" autocomplete="off"></div>
      <div class="meta burnt" style="margin-top:8px">${nums('−₹16,000 · −13%')} <span class="gr">Cove works this out</span></div><div class="meta" style="margin-top:4px">Down for now. That’s normal for markets. Cove tracks it from today.</div>
      <div class="lab flab">Still putting in?</div><div class="chips"><button class="chip">No, stopped</button><button class="chip on">Yes, an SIP</button></div>
      <div class="drow"><span>Every month</span><span class="v">${nums('₹5,000 · 5th, auto-debit')}</span></div>
      <div class="sp24"></div><button class="btn burnt" data-a="step|bringIn|s=3">Next · ${[...S._bi][1] || 'Done'}</button>`;
    return `<div class="topbar">${i1('portfolio')}<span class="stepper">3 of 3</span></div><h2 class="title">Here’s where you stand</h2><div class="line">${nums('You’ve put away ₹3,20,000. That’s the part that’s yours to grow.')}</div>
      <div class="sp16"></div><div class="lab">Now</div>${heroM(285000)}
      <div class="between"><span class="meta">You put in ${mny(320000)}</span><span class="burnt meta">${nums('−₹35,000 · −11%')}</span></div><div class="meta" style="margin-top:6px">${nums('Markets are down right now. You keep putting in ₹14,000 a month, and Cove shows the climb from today.')}</div>
      <div class="sp12"></div><div class="rows">${[['Mutual funds', 104000, 120000, 'Groww'], ['Indian stocks', 92000, 100000, 'Zerodha'], ['Gold', 61000, 56000, 'Digital gold'], ['Crypto', 28000, 44000, 'CoinDCX']].filter(r => S._bi.has(r[0])).map(([n, w, put, wh]) => `<div class="row"><span class="grow"><div class="t">${n}</div><div class="s">${nums('Put in ₹' + fmt(put))} · ${wh}</div></span><span><div class="a">${mny(w)}</div><div class="as ${w >= put ? 'good' : 'burnt'}">${nums(`${w >= put ? '+' : '−'}₹${fmt(w - put)}`)}</div></span></div>`).join('')}</div>
      <div class="sp24"></div><button class="btn burnt" data-a="biDone">Done · go to Savings</button>`;
  },
};
ACT.biToggle = c => { S._bi.has(c) ? S._bi.delete(c) : S._bi.add(c); resheet(); };
ACT.biDone = () => { closeSheet(true); S._bi = null; root('savings'); toast('Brought in. Cove keeps count from today'); };

// ================= BILLS (Ancy, 18 Nov: rent, cook, Wi-Fi and Netflix are spending that repeats; they live in Spends. One name, Bills; inside: Monthly bills and Subscriptions) =================
const BILL_TABS = { All: 'All', Bills: 'Monthly bills', Subs: 'Subscriptions' };
const bsItems = () => billItems().concat(S.subs.filter(u => !u.yearly).map(u => ({ ...u, type: 'Sub' })));
const bsTotal = () => billTotal() + subTotal();
function billsSection() {
  const all = bsItems(); if (!all.length) return '';
  const toGo = all.filter(x => !isPaid(x)).sort((a, b) => a.due - b.due), paidN = all.length - toGo.length;
  const tot = all.reduce((a, x) => a + x.amt, 0), left = toGo.reduce((a, x) => a + x.amt, 0), n = 71, filled = Math.round(n * (tot - left) / tot);
  const nx = toGo[0];
  return `<div class="sec">${sech('Bills')}
    <div class="m" style="font-size:24px;margin-top:6px">₹${fmt(tot)}<span class="meta" style="font-family:var(--f-word);font-size:14px"> a month</span></div>
    <div class="between meta" style="margin-top:6px"><span>${nums(`${paidN} of ${all.length} paid`)}</span><span>${left ? nums(`₹${fmt(left)} to go`) : '<span class="good">All paid</span>'}</span></div>
    ${nx ? `<div class="rows" style="margin-top:6px"><button class="row" data-a="sheet|subSheet|${nx.id}"><span class="grow"><div class="t">${esc(nx.name)}</div><div class="s">${nx.due === S.day + 1 ? '<span class="burnt">Tomorrow</span>' : dueLabel(nx.due)} · ${nx.cat}</div></span><span class="a">${mny(nx.amt)}</span></button></div>` : ''}
    ${linkTo('All bills', 'go|bills')}</div>`;
}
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
    return `${backBar(`<button class="iconbtn burnt" data-a="sheet|addBill${t === 'Subs' ? '|type=Subscription' : ''}" aria-label="Add a bill">${i2('btnplus', 14)}</button>`)}<h1 class="h1">Bills</h1><div class="sub">${nums(`₹${fmt(bsTotal())} a month`)}</div>
    <div class="sp12"></div><div class="tabs fit">${['All', 'Bills', 'Subs'].map(k => `<button class="tab ${t === k ? 'on' : ''}" data-a="billTab|${k}">${BILL_TABS[k]} <span class="n">${counts[k]}</span></button>`).join('')}</div>
    <div class="sp20"></div><div class="between"><span class="lab">Left in ${S.monthName}</span><span class="lab">${nums(`${toGo.length} of ${all.length} to go`)}</span></div>${heroM(left)}
    <div class="meta">${one ? `${esc(one.name)} ${one.due === S.day + 1 ? 'tomorrow' : 'on ' + dueLabel(one.due)}, then ${S.monthName} is done.` : last ? `Last one is ${dueLabel(last)}. Then ${S.monthName} is done.` : `${S.monthName} is done.`}</div>
    ${toGo.length ? `<div class="sec">${sech('Due')}${gdays.map(d => day(d, toGo.filter(x => x.due === d))).join('')}</div>` : ''}
    <div class="sec">${sech(`Paid in ${S.monthName}`, mny(paid.reduce((a, x) => a + x.amt, 0)))}${pdays.slice(0, S.billsMore ? 99 : 3).map(d => day(d, paid.filter(x => x.due === d), true)).join('')}
    ${!S.billsMore && pdays.length > 3 ? `<button class="btn white" style="margin-top:12px" data-a="billsMore">All ${paid.length} paid</button>` : ''}</div>
    ${t !== 'Bills' && yearly.length ? `<div class="sec">${sech('Once a year')}<div class="rows">${yearly.map(u => `<div class="row"><span class="grow"><div class="t">${esc(u.name)}${u.justAdded ? ' <span class="tag">Just added</span>' : ''}</div><div class="s">${u.cat} · 15 ${u.month}</div></span><span class="a">${mny(u.amt)}</span></div>`).join('')}</div></div>` : ''}`;
  },
};
ACT.billsMore = () => { S.billsMore = true; refresh(); };
ACT.billTab = t => { S.billTab = t; refresh(); };
SHEETS.addBill = {
  full: true,
  render(p) {
    if (!L || L._k !== p._k) L = { type: p.type === 'Subscription' ? 'Subscription' : 'Bill', name: '', amt: '', cat: p.type === 'Subscription' ? 'Streaming' : 'Rent', due: 5, repeats: 'Every month', month: 'Mar', how: p.type === 'Subscription' ? 'Autopay' : 'I pay it', from: 'Bank ••7781', who: 'Both', _k: p._k = p._k || Math.random() };
    const sub = L.type === 'Subscription', a = +String(L.amt).replace(/[^\d]/g, '') || 0, yearly = sub && L.repeats === 'Every year';
    const chipsF = (k, opts) => `<div class="chips">${opts.map(o => `<button class="chip ${L[k] === o ? 'on' : ''}" data-a="lset|${k}|${o}">${o}</button>`).join('')}</div>`;
    const sw = `<div class="seg sm" style="width:246px">${['Bill', 'Subscription'].map(k => `<button class="${L.type === k ? 'on' : ''}" data-a="btype|${k}">${k === 'Bill' ? 'Monthly bill' : k}</button>`).join('')}</div>`;
    return `<div class="topbar">${i1(sub ? 'subscription' : 'bill')}${sw}</div>
    <h2 class="title">${sub ? 'New subscription' : 'New monthly bill'}</h2><div class="line">Add it once. Cove reminds you before it’s due.</div>
    <div class="lab flab">Name</div><div class="field"><input id="lname" data-in="lin|name" value="${esc(L.name)}" placeholder="${sub ? 'Netflix' : 'Rent'}" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">${sub ? 'Amount' : 'Every month'}</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" id="lamt" inputmode="numeric" data-in="lin|amt" value="${esc(L.amt)}" placeholder="0" autocomplete="off"></div>
    <div class="lab flab">Category</div>${chipsF('cat', sub ? ['Streaming', 'Music', 'Cloud', 'Software', 'Shopping', 'Fitness'] : ['Rent', 'Home', 'Internet', 'Phone', 'Car', 'Insurance', 'Lyla & Cabo'])}
    ${sub ? `<button class="drow" data-a="sheet|howOften"><span>Repeats</span><span class="v">${yearly ? 'Every year · ' + L.month : L.repeats} ${i2('right', 18)}</span></button>` : ''}
    <button class="drow" data-a="sheet|dueDay"><span>Due on</span><span class="v">${yearly ? '15 ' + L.month : `<span class="m">${L.due}</span>${[1, 21, 31].includes(L.due) ? 'st' : [2, 22].includes(L.due) ? 'nd' : [3, 23].includes(L.due) ? 'rd' : 'th'} of every month`} ${i2('right', 18)}</span></button>
    <div class="lab flab">How it’s paid</div>${chipsF('how', ['I pay it', 'Autopay'])}
    <div class="lab flab">Paid with</div>${chipsF('from', ['Bank ••7781', 'Card ••4521', 'UPI'])}
    <div class="lab flab">Who pays</div>${chipsF('who', ['You', 'Ancy', 'Both'])}
    ${L.who === 'Both' && a ? `<div class="meta" style="margin-top:6px">${nums(`₹${fmt(a / 2)} each`)}</div>` : ''}
    <div class="meta" style="margin-top:14px">${yearly ? nums(`Renews 15 ${L.month}. Put aside ₹${fmt(Math.round(a / 12))} a month and it’s ready.`) : `First due ${L.due > S.day ? dueLabel(L.due) : 'in November'}. Paid early? Mark it paid anytime.`}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="bsave">Save ${sub ? 'subscription' : 'bill'}</button>`;
  },
};
ACT.btype = v => { L.type = v; L.cat = v === 'Subscription' ? 'Streaming' : 'Rent'; L.how = v === 'Subscription' ? 'Autopay' : 'I pay it'; resheet(); };
ACT.bsave = () => {
  const a = +String(L.amt).replace(/[^\d]/g, ''); if (!a || !L.name.trim()) { toast(!L.name.trim() ? 'Give it a name' : 'Add the amount'); return; }
  const how = L.how === 'Autopay' ? 'auto' : 'you', sub = L.type === 'Subscription';
  if (sub && L.repeats === 'Every year') S.subs.push({ id: 'u' + Date.now(), name: L.name.trim(), amt: a, due: 15, month: L.month, yearly: true, cat: L.cat, how, who: L.who, justAdded: true });
  else (sub ? S.subs : S.bills).push({ id: (sub ? 'u' : 'b') + Date.now(), name: L.name.trim(), amt: a, due: L.due, cat: L.cat, how, who: L.who, justAdded: true });
  L = null; S.billTab = sub ? 'Subs' : 'Bills'; closeSheet(true); if (cur().name !== 'bills') go('bills'); else refresh(); toast(sub ? 'Subscription saved' : 'Bill saved');
};

// ================= MONEY (Ancy, 18 Nov: one page for the whole month, the way into every money page) =================
function moneyLeftRow(a) {
  if (!monthIn()) return '';
  return `<button style="display:block;width:100%;text-align:left;padding:12px 0" data-a="${a}"><div class="between"><span class="t b6" style="font-size:17px">Money left</span><span style="display:flex;gap:4px;align-items:center"><span class="a">${mny(moneyLeft())}</span>${chev()}</span></div></button>`;
}
// Whole-number shares that add up to 100
function shares(vals) { const t = vals.reduce((a, v) => a + v, 0) || 1, raw = vals.map(v => v / t * 100), fl = raw.map(Math.floor); let r = 100 - fl.reduce((a, v) => a + v, 0); raw.map((v, i) => [v - fl[i], i]).sort((a, b) => b[0] - a[0]).forEach(([, i]) => { if (r > 0) { fl[i]++; r--; } }); return fl; }
// Expenses = spends + bills + loan EMIs. Income = expenses + saved + money left.
const expensesTotal = () => spentTotal() + bsTotal() + emiTotal();
SCREENS.money = {
  tab: 'money', family: 'money',
  render() {
    const tin = monthIn(), exp = expensesTotal(), sav = sipTotal(), left = moneyLeft(), st = stats();
    const bs = bsItems(), due = bs.filter(x => !isPaid(x)), tomorrow = due.filter(x => x.due === S.day + 1).length;
    const [pE, pS, pL] = shares([exp, sav, Math.max(0, left)]);
    const col = (id, ic, name, amt, fact) => `<button class="gcol" data-a="go|${id}|back=1">${i1(ic, 32)}<div class="t">${name}</div><div class="m">${amt}</div><div class="s">${nums(fact)}</div></button>`;
    const key = (c, l, p) => `<span><i style="display:inline-block;width:8px;height:8px;border-radius:2px;background:${c};margin-right:6px"></i>${l} <span class="m">${p}%</span></span>`;
    return `<div class="hdr"><div><h1 class="h1">Money</h1><div class="sub">${S.monthName}</div></div></div>
    ${tin ? `<div class="lab">Money left</div>${heroM(left, left < 0 ? 'burnt' : '')}
      <div class="bar" style="margin-top:14px"><i style="width:${pE}%;background:var(--graphite)"></i><i style="width:${pS}%;background:var(--mid)"></i><i style="flex:1;background:${left < 0 ? 'var(--burnt)' : 'var(--good)'}"></i></div>
      <div class="meta" style="display:flex;justify-content:space-between;margin-top:8px;font-size:13px">${key('var(--graphite)', 'Expenses', pE)}${key('var(--mid)', 'Saved', pS)}${key(left < 0 ? 'var(--burnt)' : 'var(--good)', 'Left', pL)}</div>
      <div class="rows" style="margin-top:10px"><button class="row" data-a="go|income|back=1"><span class="grow"><div class="t">Income</div><div class="s">${incomeLine()}</div></span><span class="a">${mny(tin)}</span>${chev()}</button></div>`
      : `<button class="card" style="display:block;width:100%;text-align:left" data-a="sheet|addIncome|kind=Every month"><div class="b6">Add your income</div><div class="meta">See what’s left after bills, loans and savings.</div></button>`}
    <div class="sp20"></div>
    <div class="gocard"><div class="between" style="align-items:baseline"><span class="b6" style="font-size:17px">Expenses</span><span class="m" style="font-size:20px">₹${fmt(exp)}</span></div>
      <div class="gcols">
        ${col('spends', 'spend', 'Spends', '₹' + fmt(st.tot), st.b ? `Budget ₹${fmt(st.b)}` : 'No budget yet')}
        ${col('bills', 'bill', 'Bills', '₹' + fmt(bsTotal()), !due.length ? 'All paid' : tomorrow ? `${tomorrow} due tomorrow` : `${due.length} to pay`)}
        ${col('loans', 'loan', 'Loans', '₹' + fmt(emiTotal()), `Loan-free ${S.emis.find(e => e.id === 'e1').closed ? 'Aug ’28' : 'Aug ’29'}`)}
      </div></div>
    <div class="sp12"></div>
    <button class="mtile wide" data-a="go|savings|back=1">${i1('savings', 40)}<span class="grow"><div class="t">Savings</div><div class="m big">₹${fmt(savedNow())}</div><div class="s">${nums(`Saved so far · ${S.goals.length} goals`)}</div></span><span class="gr">${i2('right', 18)}</span></button>`;
  },
};
