// ================= SPENDS =================
const spentTotal = () => S.spends.reduce((a, s) => a + s.amt, 0);
const dailyAllow = () => S.budget ? Math.round(S.budget / S.daysInMonth) : 0;
const monthOffset = () => ({ October: 3, November: 6, June: 0 }[S.monthName] ?? 3);
const dayName = d => { const names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']; return names[(monthOffset() + d - 1) % 7]; };
const dLabel = d => `${dayName(d)} ${d} ${S.monthShort}`;
function sumBy(list, key) { const o = {}; list.forEach(s => { o[s[key]] = (o[s[key]] || 0) + s.amt; }); return o; }
function cntBy(list, key) { const o = {}; list.forEach(s => { o[s[key]] = (o[s[key]] || 0) + 1; }); return o; }
function stats() {
  const tot = spentTotal(), b = S.budget, dim = S.daysInMonth, day = S.day;
  const pace = day ? Math.round(tot / day) : 0, left = b - tot;
  const proj = pace * dim;
  let runsOut = null, ranOut = null;
  if (b && tot >= b) { let c = 0; for (let d = 1; d <= dim; d++) { c += S.spends.filter(s => s.day === d).reduce((a, s) => a + s.amt, 0); if (c >= b) { ranOut = d; break; } } }
  else if (b && proj > b && pace) runsOut = Math.min(dim, Math.floor(b / pace));
  const keepTo = left > 0 && dim > day ? Math.floor(left / (dim - day)) : 0;
  return { tot, b, pace, left, runsOut, ranOut, keepTo, allow: dailyAllow(), over: b && tot > b };
}
const todaySpends = () => S.spends.filter(s => s.day === S.day);
const catSpent = c => S.spends.filter(s => s.cat === c).reduce((a, s) => a + s.amt, 0);
function catRows() {
  const by = sumBy(S.spends, 'cat'), n = cntBy(S.spends, 'cat'), tot = spentTotal();
  return Object.keys(by).sort((a, b) => by[b] - by[a]).map(c => ({ c, amt: by[c], n: n[c], b: S.catBudgets[c] || 0, share: pct(by[c], tot) }));
}

// ---------- Spends page ----------
SCREENS.spends = {
  tab: 'money', family: 'spends',
  render(p = {}) {
    if (S.scn === 'dayone') return (p.back ? backBar() : '') + dayOne();
    const st = stats(), you = S.spends.filter(s => s.who === 'You').reduce((a, s) => a + s.amt, 0), ancy = st.tot - you;
    const inc = S.income.reduce((a, i) => a + i.amt, 0);
    return `${p.back ? backBar() : ''}
    <div class="hdr"><h1 class="h1">Spends</h1><div class="hdr-r"><button class="pillbtn" data-a="sheet|monthPick">${S.monthName} ${i2('down', 14)}</button><button class="iconbtn" data-a="go|search" aria-label="Search spends">${i2('search', 22)}</button></div></div>
    <div class="between"><span class="lab">Day ${S.day}/${S.daysInMonth}</span>${st.pace > st.allow && st.tot ? `<span class="lab burnt">Pace ↑ <span class="m">₹${fmt(st.pace)}</span>/day</span>` : `<span class="lab">₹${fmt(st.allow)} a day</span>`}</div>
    <div class="sp8"></div>${heroM(st.tot, 'xl')}
    ${budgetField(st)}
    <div class="sp24"></div><div class="lab">Who spent</div><div class="sp8"></div>
    <div class="cards2">${['You', 'Ancy'].map(w => { const a = w === 'You' ? you : ancy; return `<div class="card" style="text-align:left"><div class="between"><span style="display:flex;gap:8px;align-items:center">${avatar(w)}<b class="b6">${w}</b></span><span class="m gr" style="font-size:13px">${pct(a, st.tot)}%</span></div><div class="sp12"></div><div class="m" style="font-size:20px">₹${fmt(a)}</div></div>`; }).join('')}</div>
    ${alertBlock(st)}
    <div class="sec">
      <div class="between"><div class="tabs">${[['cat', 'Categories'], ['daily', 'Daily'], ['list', 'All']].map(([k, l]) => `<button class="tab ${S.spTab === k ? 'on' : ''}" data-a="spTab|${k}">${l}</button>`).join('')}</div>
      <span class="meta" style="white-space:nowrap">${S.spTab === 'cat' ? catRows().length + ' categories' : S.spTab === 'daily' ? 'Budget ' + nums('₹' + fmt(st.allow)) : nums(S.spends.length + ' spends')}</span></div>
      <div class="sp12"></div>
      ${S.spTab === 'cat' ? catTab() : S.spTab === 'daily' ? dailyTab(st) : listTab()}
    </div>
    ${biggest(st)}
    ${billsSection()}
    ${S.scn === 'monthend' ? `<div class="sec">${sech('October report', 'Ready')}<button class="row" data-a="sheet|report|m=October"><span style="width:40px">${i1('report', 40)}</span><span class="grow"><div class="t">How October went</div><div class="s">${nums('₹52,340 spent · ₹2,340 over budget')}</div></span>${chev()}</button></div>` : ''}`;
  },
};
function incomeLine() { const sal = S.income.filter(i => i.kind === 'Every month').length, one = S.income.filter(i => i.kind !== 'Every month' && !i.pending).length, way = S.income.filter(i => i.pending).length; return [sal ? `${sal} salar${sal === 1 ? 'y' : 'ies'}` : '', one ? `${one} freelance job${one > 1 ? 's' : ''}` : '', way ? `${way} on the way` : ''].filter(Boolean).join(' · ') || 'Nothing in yet'; }
function budgetField(st) {
  if (!st.b) return `<div class="sp12"></div><button class="card" data-a="sheet|budget" style="width:100%;text-align:left"><div class="between"><span class="b6">Set a monthly budget</span>${i2('right', 18)}</div><div class="meta">Cove works out a daily amount and warns you before it runs out.</div></button>`;
  const left = st.left, leftShare = Math.max(0, Math.min(1, left / st.b));
  const n = 64, nLeft = Math.round(n * leftShare);
  const leftW = Math.max(0.3, leftShare);
  const lc = left < 0 ? 'var(--burnt)' : 'var(--graphite)';
  return `<div class="sp12"></div><button style="display:block;width:100%" data-a="sheet|budget" aria-label="Edit budget">
    <div class="between" style="align-items:flex-end"><span class="lab">Budget</span><span class="m" style="font-size:22px">${shortK(st.b)}</span></div>
    <div style="height:1px;background:var(--mid);margin-top:4px"></div>
    <div style="display:flex;gap:4px;align-items:flex-end;margin-top:6px;height:100px">
      <div style="width:${Math.max(36, leftShare * 100)}%;flex:none">
        <div class="between" style="align-items:flex-end"><span class="lab">Left</span><span class="m ${left < 0 ? 'burnt' : 'good'}" style="font-size:22px">${left < 0 ? '−' + shortK(-left) : shortK(left, true)}</span></div>
        <div style="height:1px;background:${lc};margin:4px 0 6px"></div>
        ${hatch(lc, 40)}
      </div>
      <div class="grow" style="align-self:stretch">${hatch('var(--line)', 100)}</div>
    </div></button>`;
}
function alertBlock(st) {
  if (!st.b || !st.tot) return '';
  if (!st.runsOut && !st.ranOut && st.tot < st.b * S.warnAt / 100) return '';
  const days = []; for (let d = 22; d <= 31; d++) days.push(d);
  const cut = st.ranOut || st.runsOut || 99;
  const strip = `<div style="display:flex;justify-content:space-between;margin-top:20px">${days.map(d => `<div style="width:30px;text-align:center;position:relative">${hatch(d < cut ? 'var(--ink)' : d === cut ? 'var(--burnt)' : 'var(--line)', 20, 4, 1, 'width:29px;margin-left:0.5px')}${d === cut ? '<i style="position:absolute;right:-4px;top:-4px;width:2px;height:28px;background:var(--burnt);display:block"></i>' : ''}<div class="m" style="font-size:12px;color:${d === cut ? 'var(--burnt)' : 'var(--mid)'};margin-top:8px">${d}</div></div>`).join('')}</div>`;
  if (S.monthName !== 'October') return '';
  if (st.ranOut) return `<div class="sec"><div class="lab burnt">Budget overrun</div><div class="sp8"></div><div class="row2" style="align-items:flex-end"><div><div class="lab">Over by</div><div class="answer burnt">₹${fmt(-st.left)}</div></div><div class="meta" style="max-width:170px;text-align:right">Ran out on ${st.ranOut} Oct. Hold big spends till 1 Nov.</div></div>${strip}</div>`;
  return `<div class="sec"><div class="lab burnt">${st.runsOut ? 'Budget overrun' : 'Heads up'}</div><div class="sp8"></div><div class="row2" style="align-items:flex-end"><div><div class="lab">Runs out on</div><div class="answer">${st.runsOut ? st.runsOut + ' Oct' : '—'}</div></div><div class="meta" style="max-width:170px;text-align:right">Keep to ${mny(st.keepTo)} a day to last till ${S.daysInMonth} Oct</div></div>${strip}</div>`;
}
function catTab() {
  const rows = catRows(), tot = spentTotal();
  if (!rows.length) return `<div class="meta" style="padding:12px 0">No spends yet this month.</div>`;
  return `<div class="bar" style="height:10px">${rows.map(r => `<i style="width:${r.amt / tot * 100}%;background:${CATC[r.c]}"></i>`).join('')}</div><div class="sp8"></div>
  <div class="rows">${rows.map(r => {
    const over = r.b && r.amt > r.b;
    // Budget in the meta (left of it, or over it in burnt); the right column is always the share, so every row reads the same way
    const bud = !r.b ? '' : over ? ` · <span class="burnt">${nums('₹' + fmt(r.amt - r.b))} over</span> ${nums('₹' + fmt(r.b))}` : ` · ${nums('₹' + fmt(r.b - r.amt))} left of ${nums('₹' + fmt(r.b))}`;
    return `<button class="row" data-a="go|spCat|${r.c}"><span class="sw" style="background:${CATC[r.c]}"></span><span class="grow"><div class="t">${r.c}</div><div class="s">${nums(`${r.n} spend${r.n > 1 ? 's' : ''}`)}${bud}</div></span><span><div class="a">${mny(r.amt)}</div><div class="as"><span class="m">${r.share}%</span></div></span></button>`;
  }).join('')}</div>`;
}
function dailyTab(st) {
  const off = monthOffset(), cells = []; const allow = st.allow || 1;
  for (let i = 0; i < off; i++) cells.push('<div></div>');
  for (let d = 1; d <= S.daysInMonth; d++) {
    const t = S.spends.filter(s => s.day === d).reduce((a, s) => a + s.amt, 0);
    const fut = d > S.day;
    const col = fut ? 'var(--line)' : t > allow ? 'var(--over)' : 'var(--under)';
    cells.push(`<button data-a="${fut ? '' : 'sheet|daySheet|d=' + d}" style="aspect-ratio:.82;border-radius:9px;border:1.5px solid ${col};background:${fut ? 'transparent' : 'var(--paper)'};padding:4px 4px 4px 5px;display:flex;flex-direction:column;justify-content:space-between;text-align:left;min-width:0;overflow:hidden;${d === S.day ? 'box-shadow:0 0 0 1.5px var(--ink) inset;' : ''}"><span class="m" style="font-size:12px;color:var(--graphite)">${d}</span>${fut ? '' : `<span class="m" style="font-size:12px">${t ? shortK(t) : '₹0'}</span>`}</button>`);
  }
  return `<div class="week" style="margin-bottom:6px">${'MTWTFSS'.split('').map(x => `<div class="wd">${x}</div>`).join('')}</div>
  <div style="display:grid;grid-template-columns:repeat(7,minmax(0,1fr));gap:5px">${cells.join('')}</div>
  <div class="sp12"></div><div style="display:flex;gap:14px" class="meta"><span style="display:flex;gap:6px;align-items:center"><i class="dot" style="border:1.5px solid var(--under)"></i>Under ${mny(allow)}</span><span style="display:flex;gap:6px;align-items:center"><i class="dot" style="border:1.5px solid var(--over)"></i>Over</span><span>Tap a day</span></div>`;
}
function spendRow(s) {
  return `<button class="row" data-a="go|spend|${s.id}"><span class="sw" style="background:${CATC[s.cat]}"></span><span class="grow"><div class="t n ell">${esc(s.name)}</div><div class="s">${s.cat} · ${s.who === 'You' ? 'You' : 'Ancy'} · ${esc(s.pay)}</div></span><span class="a">${mny(s.amt)}</span></button>`;
}
function listTab() {
  const days = [...new Set(S.spends.map(s => s.day))].sort((a, b) => b - a);
  let shown = 0; const lim = S.spAll ? 999 : 14; let out = '';
  for (const d of days) {
    if (shown >= lim) break;
    const list = S.spends.filter(s => s.day === d).reverse();
    out += `<div class="daylab"><span>${d} ${S.monthShort}${d === S.day ? ' · <span class="burnt">Today</span>' : ''}</span><span class="m">₹${fmt(list.reduce((a, s) => a + s.amt, 0))}</span></div>`;
    out += `<div class="rows">${list.map(spendRow).join('')}</div>`; shown += list.length;
  }
  if (!S.spAll && S.spends.length > shown) out += `<button class="btn white" style="margin-top:12px" data-a="spAll">All ${S.spends.length} spends</button>`;
  return out || `<div class="meta" style="padding:12px 0">No spends yet.</div>`;
}
function biggest(st) {
  if (S.spends.length < 3) return '';
  const top3 = [...S.spends].sort((a, b) => b.amt - a.amt).slice(0, 3), share = pct(top3.reduce((a, s) => a + s.amt, 0), st.tot);
  return `<div class="sec">${sech('Biggest spends', `${share}% of all spends`)}<div class="rows">${top3.map((s, i) => `<button class="row" data-a="go|spend|${s.id}"><span class="m gr" style="width:22px">0${i + 1}</span><span class="grow"><div class="t n">${esc(s.name)}</div><div class="s" style="display:flex;gap:6px;align-items:center"><i class="dot" style="background:${CATC[s.cat]};width:8px;height:8px;border-radius:2px"></i>${s.cat} · ${s.day} ${S.monthShort} · ${s.who}</div></span><span class="a">${mny(s.amt)}</span></button>`).join('')}</div>${linkTo('See all', 'spTab|list')}</div>`;
}
Object.assign(ACT, {
  spTab: k => { S.spTab = k; if (cur().name !== 'spends') { back(); } refresh(); if (k === 'list') setTimeout(() => { const el = cur().el.querySelector('.tabs'); if (el) cur().el.scrollTo({ top: el.offsetTop - 80, behavior: 'smooth' }); }, 50); },
  spAll: () => { S.spAll = true; refresh(); },
});

// ---------- Day one ----------
function dayOne() {
  const done = S.dayOneDone || {};
  const steps = [
    ['income', 'Add your income', 'Salary or freelance. Cove plans around it.', 'sheet|howPaid', '01'],
    ['budget', 'Set a monthly budget', 'Cove turns it into a daily amount.', 'sheet|budget', '02'],
    ['spend', 'Add your first spend', 'How much, who paid. Done.', 'sheet|addSpend', '03'],
  ];
  return `<div class="hdr"><h1 class="h1">Spends</h1><div class="hdr-r"><span class="pillbtn">June ${i2('down', 14)}</span></div></div>
  <div class="d1-ill">${typeof illo === 'function' ? illo('spends') : ''}</div><div class="lab">Day 1/30 · Mon 1 Jun</div><div class="sp12"></div>${heroM(spentTotal())}
  <div class="sub" style="font-size:15px">${S.spends.length ? 'Your first spend is in. Cove keeps count for both of you.' : 'Nothing spent yet. Three steps and Cove keeps count for both of you.'}</div>
  <div class="sp32"></div><div class="lab">Start here</div><div class="sp12"></div>
  <div class="stack gap10">${steps.map(([k, t, m, a, n]) => `<button class="card" data-a="${a}" style="display:flex;gap:14px;align-items:center;text-align:left;${done[k] ? 'opacity:.55' : ''}">${i1(k === 'budget' ? 'budget' : k === 'spend' ? 'spend' : 'income')}<span class="grow"><div class="b6" style="font-size:16px">${t}</div><div class="meta" style="margin-top:3px">${done[k] ? '<span class="good b6">Done</span>' : m}</div></span><span class="m mid" style="font-size:13px">${n}</span></button>`).join('')}</div>
  <div class="sp20"></div><div class="meta mid">You add everything yourself. Cove never reads your bank, SMS or email.</div>
  ${S.spends.length ? `<div class="sec">${sech('Spends', nums(S.spends.length + ' so far'))}<div class="rows">${S.spends.slice().reverse().map(spendRow).join('')}</div></div>` : ''}`;
}

// ---------- Category page ----------
SCREENS.spCat = {
  tab: 'money', family: 'spends',
  render(p) {
    const c = p.id, list = S.spends.filter(s => s.cat === c), amt = list.reduce((a, s) => a + s.amt, 0), b = S.catBudgets[c] || 0;
    const left = S.daysInMonth - S.day, sep = SEED.sepCats[c] || 0, diff = amt - sep;
    const g = w => list.filter(s => s.who === w);
    const fold = S.catFold || {};
    const grp = w => { const l = g(w); if (!l.length) return ''; const t = l.reduce((a, s) => a + s.amt, 0);
      return `<div class="sec"><button class="sech" style="width:100%" data-a="catFold|${w}"><span class="t" style="display:flex;gap:8px;align-items:center">${avatar(w, 22)}${w} · <span class="m">${l.length}</span></span><span class="mt">${mny(t)} ${i2(fold[w] ? 'down' : 'up', 16)}</span></button>
      ${fold[w] ? '' : `<div class="rows">${l.slice().reverse().map(s => `<button class="row" data-a="go|spend|${s.id}"><span class="grow"><div class="t n">${esc(s.name)}</div><div class="s">${dLabel(s.day)} · ${esc(s.pay)}</div></span><span class="a">${mny(s.amt)}</span></button>`).join('')}</div>`}</div>`; };
    return `${backBar()}
    <h1 class="h1">${c}</h1><div class="sub">${nums(list.length + ' spend' + (list.length === 1 ? '' : 's'))}</div>
    <div class="sp24"></div><div class="lab">Spent in ${S.monthName}</div><div class="sp4"></div>${heroM(amt)}
    ${b ? `<div class="between" style="margin-top:4px"><span class="meta">Budget</span><span class="m">₹${fmt(b)}</span></div>
      <div class="sp8"></div><div class="bar">${amt > b ? `<i style="width:${b / amt * 100}%;background:var(--mid)"></i><i style="flex:1;background:var(--burnt)"></i>` : `<i style="width:${amt / b * 100}%;background:var(--mid)"></i><i style="flex:1;background:var(--line)"></i>`}</div>
      <div class="sp8"></div><div class="b6 ${amt > b ? 'burnt' : 'good'}">${nums(amt > b ? `₹${fmt(amt - b)} over budget` : `₹${fmt(b - amt)} left`)} <span class="meta">· ${left} days to go</span></div>`
      : `<button class="link" data-a="sheet|budget">Set a budget for ${c} ${i2('arrow', 14)}</button>`}
    ${sep ? `<div class="sp20"></div><div class="card"><div class="b6">${nums(`₹${fmt(Math.abs(diff))} ${diff > 0 ? 'more' : 'less'} than September`)}</div><div class="meta" style="margin-top:4px">${diff > 0 && b && amt > b ? 'Raise the budget, or keep the rest of ' + S.monthName + ' light.' : 'You’re on a lighter month here.'}</div>${b ? `<div class="sp12"></div><button class="pillbtn mist" data-a="sheet|budget">Edit budget</button>` : ''}</div>` : ''}
    ${grp('You')}${grp('Ancy')}`;
  },
};
ACT.catFold = w => { S.catFold = S.catFold || {}; S.catFold[w] = !S.catFold[w]; refresh(); };

// ---------- Spend page ----------
SCREENS.spend = {
  tab: 'money', family: 'spends',
  render(p) {
    const s = S.spends.find(x => x.id === p.id);
    if (!s) return `${backBar()}<h1 class="h1">Deleted</h1><div class="sub">This spend is gone.</div>`;
    const b = S.catBudgets[s.cat], cs = catSpent(s.cat);
    return `${backBar(`<button class="pillbtn" data-a="sheet|addSpend|edit=${s.id}">Edit</button>`)}
    <h1 class="h1">${esc(s.name)}</h1>
    <div class="sp24"></div><div class="lab">Spent</div>${heroM(s.amt)}
    ${b && cs > b ? `<div class="burnt b6">${nums(`${s.cat} is ₹${fmt(cs - b)} over its ${S.monthName} budget.`)}</div>` : ''}
    <div class="sec">${sech('Details', 'Edit anytime')}
      ${[['Category', s.cat], ['Paid with', s.pay], ['Who paid', s.who], ['For', s.for || 'Both of you'], ['When', `${dLabel(s.day)}, ${s.time}`], ['Note', s.note || ''], ['Bill photo', '']].map(([k, v]) => `<button class="drow" data-a="sheet|addSpend|edit=${s.id}"><span>${k}</span><span class="v ${v ? '' : 'add'}">${v ? esc(v) : 'Add'} ${i2('right', 18)}</span></button>`).join('')}
    </div>
    <button class="textlink burnt" style="margin-top:12px" data-a="sheet|delSpend|${s.id}">Delete this spend</button>`;
  },
};
SHEETS.delSpend = {
  render(p) {
    const s = S.spends.find(x => x.id === p.id); if (!s) return '';
    const b = S.catBudgets[s.cat], cs = catSpent(s.cat), after = cs - s.amt;
    return `<div class="lab">Delete this spend?</div><div class="sp8"></div>${bigM(s.amt)}
    <div class="meta" style="margin-top:6px">${esc(s.name)} · ${dLabel(s.day)} · by ${s.who === 'You' ? 'you' : 'Ancy'}. It comes off ${S.monthName} and ${s.cat}, for both of you.</div>
    <div class="sp24"></div><div class="btns"><button class="btn burnt" data-a="delSpend|${s.id}">Delete</button><button class="btn white" data-a="close">Keep it</button></div>
    ${b ? `<div class="meta" style="margin-top:14px">${nums(`${s.cat} drops to ₹${fmt(after)}${cs > b && after <= b ? `, back under its ₹${fmt(b)} budget` : ''}.`)}</div>` : ''}`;
  },
};
ACT.delSpend = id => {
  const i = S.spends.findIndex(s => s.id === id); const s = S.spends[i];
  S.spends.splice(i, 1); closeSheet(); back();
  toast(`Deleted ${esc(s.name)}`, () => { S.spends.splice(i, 0, s); });
};

// ---------- Search & filter ----------
function searchResults() {
  const q = S.search.trim().toLowerCase(), f = S.filt;
  return S.spends.filter(s => (!q || (s.name + ' ' + s.note + ' ' + s.cat).toLowerCase().includes(q))
    && (f.who === 'Everyone' || s.who === f.who) && (f.cat === 'All' || s.cat === f.cat) && (f.pay === 'Any' || s.pay === f.pay));
}
SCREENS.search = {
  tab: 'money', family: 'spends',
  render() {
    const r = searchResults(), tot = r.reduce((a, s) => a + s.amt, 0), f = S.filt;
    const whoLine = r.length && r.every(s => s.who === r[0].who) ? ` · all by ${r[0].who === 'You' ? 'you' : 'Ancy'}` : '';
    const days = [...new Set(r.map(s => s.day))].sort((a, b) => b - a);
    return `<div style="display:flex;gap:8px;align-items:center;margin:-6px 0 14px"><button class="iconbtn" data-a="back" aria-label="Back">${i2('left')}</button>
      <label class="grow" style="display:flex;align-items:center;gap:8px;background:var(--paper);border-radius:22px;height:44px;padding:0 14px">${i2('search', 22)}<input id="q" data-in="q" value="${esc(S.search)}" placeholder="Search spends" autocomplete="off" style="border:0;outline:none;flex:1;min-width:0;background:transparent;font-size:16px"></label>
      ${S.search ? '<button class="meta b6" data-a="qClear">Clear</button>' : ''}</div>
    <div class="chips nowrap">${[['who', f.who], ['cat', f.cat === 'All' ? 'All categories' : f.cat], ['pay', f.pay === 'Any' ? 'Any account' : f.pay], ['month', f.month]].map(([k, v]) => `<button class="chip ${['Everyone', 'All categories', 'Any account', 'October'].includes(v) ? '' : 'on'}" data-a="sheet|filter">${esc(v)} ${i2('down', 14)}</button>`).join('')}</div>
    <div class="sp12"></div><div class="meta" id="qsum">${nums(`${r.length} spend${r.length === 1 ? '' : 's'} · ₹${fmt(tot)}${whoLine}`)}</div>
    <div id="qres">${days.map(d => { const l = r.filter(s => s.day === d); return `<div class="daylab"><span>${d} ${S.monthShort}</span><span class="m">${l.length > 1 ? '₹' + fmt(l.reduce((a, s) => a + s.amt, 0)) : ''}</span></div><div class="rows">${l.map(spendRow).join('')}</div>`; }).join('')}</div>
    ${S.search.toLowerCase().includes('auto') ? `<div class="sec">${sech('Earlier', '“auto” in past months')}<div class="drow"><span>September</span><span class="v">${nums('5 spends · ₹1,040')}</span></div><div class="drow"><span>August</span><span class="v">${nums('6 spends · ₹1,310')}</span></div></div>` : ''}`;
  },
  after(el) { const q = el.querySelector('#q'); if (q && !S.search) setTimeout(() => q.focus(), 380); },
};
Object.assign(ACT, {
  q: v => { S.search = v; const el = cur().el; const tmp = document.createElement('div'); tmp.innerHTML = SCREENS.search.render(); el.querySelector('#qres').innerHTML = tmp.querySelector('#qres').innerHTML; el.querySelector('#qsum').innerHTML = tmp.querySelector('#qsum').innerHTML; },
  qClear: () => { S.search = ''; refresh(); },
});
SHEETS.filter = {
  render() {
    const f = S.filt, n = searchResults().length;
    const g = (k, label, opts) => `<div class="lab flab">${label}</div><div class="chips">${opts.map(o => `<button class="chip ${f[k] === o ? 'on' : ''}" data-a="filt|${k}|${o}">${o}</button>`).join('')}</div>`;
    return `<h2 class="h2" style="margin:4px 0 6px">Filter spends</h2>
    ${g('who', 'Who', ['Everyone', 'You', 'Ancy'])}${g('cat', 'Category', ['All', ...CATS])}${g('pay', 'Paid with', ['Any', 'UPI', 'Cash', 'HDFC Regalia', 'Cred', 'Amazon Pay ICICI', 'Bank ••7781'])}${g('month', 'Month', ['October', 'September', 'August'])}
    <div class="sp24"></div><div class="btns"><button class="btn burnt" data-a="close">Show ${n} spend${n === 1 ? '' : 's'}</button><button class="btn white" data-a="filtClear">Clear all</button></div>`;
  },
};
Object.assign(ACT, {
  filt: (k, v) => { S.filt[k] = v; resheet(); refreshEl(cur()); },
  filtClear: () => { S.filt = { who: 'Everyone', cat: 'All', pay: 'Any', month: 'October' }; resheet(); refreshEl(cur()); },
});

// ---------- Add / edit a spend ----------
function draftNew(p) {
  if (p.edit) { const s = S.spends.find(x => x.id === p.edit); return { ...s, amtStr: String(s.amt), editing: s.id }; }
  if (p.again !== undefined) return { name: 'Namdhari’s', cat: 'Groceries', who: 'Both', pay: 'UPI', amtStr: '', last: 842, day: S.day, time: 'Now', note: 'Namdhari’s', again: true };
  return { amtStr: '', cat: p.cat || 'Groceries', who: 'Both', pay: 'UPI', day: S.day, time: 'Now', note: '', name: '' };
}
let D = null; // the spend being added
function amtNum() { return Math.round(parseFloat(D.amtStr || '0') || 0); }
function spendWarning(a) {
  if (!a) return { cls: 'meta', txt: '' };
  const base = spentTotal() - (D.editing ? (S.spends.find(s => s.id === D.editing) || {}).amt || 0 : 0);
  const after = base + a, b = S.budget;
  if (b && after > b && base <= b) return { cls: 'burnt b6', txt: `This takes ${S.monthName} ₹${fmt(after - b)} over budget.` };
  const cb = S.catBudgets[D.cat], cs = catSpent(D.cat) - (D.editing && (S.spends.find(s => s.id === D.editing) || {}).cat === D.cat ? (S.spends.find(s => s.id === D.editing) || {}).amt : 0);
  if (cb && cs + a > cb && cs <= cb) return { cls: 'burnt b6', txt: `This takes ${D.cat} ₹${fmt(cs + a - cb)} over its ₹${fmt(cb)} budget.` };
  if (b && after > b) return { cls: 'burnt', txt: `${S.monthName} is ₹${fmt(after - b)} over budget after this.` };
  const todayLeft = dailyAllow() - todaySpends().reduce((x, s) => x + s.amt, 0) - a;
  if (b && todayLeft < 0) return { cls: 'meta', txt: `Over today’s ₹${fmt(dailyAllow())}.` };
  return { cls: 'meta', txt: '' };
}
const keypad = () => `<div class="keypad">${['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', 'del'].map(k => `<button data-a="key|${k}" aria-label="${k === 'del' ? 'Delete' : k}">${k === 'del' ? i2('backspace') : k}</button>`).join('')}</div>`;
SHEETS.addSpend = {
  full: true,
  render(p) {
    if (!D || String(p.fresh) !== D._p) { D = draftNew(p); D._p = p.fresh = String(Math.random()).slice(2); }
    const a = amtNum(), w = spendWarning(a);
    return `<div class="topbar">${i1('spend')}<span class="stepper">${D.editing ? 'Edit' : D.again ? 'Add again' : 'New spend · 1/2'}</span></div>
    <h2 class="title sm">${D.again ? esc(D.name) : 'How much?'}</h2>${D.again ? `<div class="line">${D.cat} · both of you · ${esc(D.pay)}</div>` : ''}
    <div class="sp12"></div><div class="amount" id="amt"><span class="r">₹</span>${D.amtStr ? fmt(Math.floor(+D.amtStr)) + (D.amtStr.includes('.') ? '.' + (D.amtStr.split('.')[1] || '') : '') : '<span class="mid">0</span>'}<span class="caret"></span></div>
    <div class="${w.cls}" id="warn" style="min-height:20px">${nums((D.again && D.last ? `Last time ₹${fmt(D.last)}. ` : '') + w.txt)}</div>
    ${monthIn() && !D.editing ? `<div class="between meta" style="margin-top:12px"><span>Money left</span><span class="m">${a ? `₹${fmt(moneyLeft())} → <span class="ink">₹${fmt(moneyLeft(a))}</span>` : '₹' + fmt(moneyLeft())}</span></div>` : ''}
    ${D.again ? '' : `<div class="sp16"></div><div class="chips nowrap">${CATS.map(c => `<button class="chip ${D.cat === c ? 'on' : ''}" data-a="dcat|${c}"><i class="dot" style="background:${CATC[c]};width:8px;height:8px;border-radius:2px"></i>${c}</button>`).join('')}</div>`}
    <div class="sp16"></div>${keypad()}<div class="sp12"></div>
    <button class="btn burnt" data-a="${D.again ? 'saveSpend' : 'step|addSpend2'}" ${a ? '' : 'disabled'}>${D.again ? 'Save spend' : 'Next'}</button>`;
  },
  keys(e) { if (/^[0-9.]$/.test(e.key)) ACT.key(e.key); else if (e.key === 'Backspace') ACT.key('del'); else if (e.key === 'Enter' && amtNum()) { if (D.again) ACT.saveSpend(); else sheetSwap('addSpend2'); } },
};
ACT.key = k => {
  let s = D.amtStr;
  if (k === 'del') s = s.slice(0, -1); else if (k === '.') { if (!s.includes('.')) s = (s || '0') + '.'; } else { if (s.replace('.', '').length < 8 && !(s.includes('.') && s.split('.')[1].length >= 2)) s = (s === '0' ? '' : s) + k; }
  D.amtStr = s; resheet();
};
ACT.dcat = c => { D.cat = c; resheet(); };
SHEETS.addSpend2 = {
  full: true,
  render() {
    const a = amtNum();
    const recent = [...new Set(S.spends.filter(s => s.cat === D.cat).map(s => s.name))].slice(-4).reverse();
    return `<div class="topbar"><button class="back" data-a="step|addSpend|fresh=${D._p}">${i2('left', 18)} 1/2</button><span class="stepper">${D.editing ? 'Edit' : 'New spend · 2/2'}</span></div>
    <h2 class="title sm">${nums('₹' + fmt(a))} on ${D.cat}</h2>
    <div class="lab flab">Whose</div><div class="chips">${['You', 'Ancy', 'Both'].map(w => `<button class="chip ${D.who === w ? 'on' : ''}" data-a="dset|who|${w}">${w}</button>`).join('')}</div>
    <div class="meta" style="margin-top:8px">${D.who === 'Both' ? nums(`Split evenly, ₹${fmt(a / 2)} each.`) : `Counts as ${D.who === 'You' ? 'yours' : 'Ancy’s'}.`}</div>
    <div class="lab flab">Paid with</div><div class="chips">${['UPI', 'Cash', 'HDFC Regalia', 'Card ••4521', 'Bank transfer'].map(w => `<button class="chip ${D.pay === w ? 'on' : ''}" data-a="dset|pay|${w}">${w}</button>`).join('')}</div>
    <div class="sp12"></div>
    <button class="drow" data-a="sheet|whenPick"><span>When</span><span class="v">${D.day === S.day ? 'Today' : dLabel(D.day)}, ${D.time === 'Now' ? '6:30 PM' : D.time} ${i2('right', 18)}</span></button>
    <div class="lab flab">Note</div>
    <div class="field"><input id="note" data-in="dnote" value="${esc(D.note)}" placeholder="Where, or what for" autocomplete="off"></div>
    ${recent.length ? `<div class="sp8"></div><div class="chips">${recent.map(r => `<button class="chip fill" data-a="dset|note|${esc(r)}">${esc(r)}</button>`).join('')}</div>` : ''}
    <div class="sp24"></div><button class="btn burnt" data-a="saveSpend">${D.editing ? 'Save changes' : 'Save spend'}</button>`;
  },
};
Object.assign(ACT, {
  dset: (k, v) => { D[k] = v; resheet(); },
  dnote: v => { D.note = v; },
  saveSpend: () => {
    const a = amtNum(); if (!a) return;
    const name = (D.note || '').trim() || D.name || D.cat;
    if (D.editing) {
      const s = S.spends.find(x => x.id === D.editing); Object.assign(s, { amt: a, cat: D.cat, who: D.who === 'Both' ? s.who : D.who, pay: D.pay, note: D.note, name: D.name || name, day: D.day });
      closeSheet(true); toast('Saved changes'); D = null; return;
    }
    const s = { id: 'n' + Date.now(), day: D.day, name, cat: D.cat, amt: a, who: D.who === 'Both' ? 'You' : D.who, pay: D.pay, time: D.time === 'Now' ? '6:30 PM' : D.time, note: D.note && D.note !== name ? D.note : '', for: D.who === 'Both' ? 'Both of you' : D.who };
    S.spends.push(s); if (S.dayOneDone) S.dayOneDone.spend = true;
    closeSheet(true); D = null;
    if (!['spends', 'spCat'].includes(cur().name) && S.scn !== 'dayone') { S.spTab = 'list'; root('spends'); } else { S.spTab = S.scn === 'dayone' ? S.spTab : 'list'; refresh(); }
    const st = stats();
    toast(st.b && st.tot > st.b ? `Saved. ${S.monthName} is ₹${fmt(st.tot - st.b)} over.` : monthIn() ? `Saved. ₹${fmt(moneyLeft())} left this month` : `Saved ₹${fmt(a)} on ${s.cat}`, () => { S.spends = S.spends.filter(x => x !== s); });
  },
});
SHEETS.whenPick = {
  render() {
    const days = []; for (let d = Math.max(1, S.day - 6); d <= S.day; d++) days.push(d);
    return `<h2 class="h2" style="margin:4px 0 14px">When was it?</h2>
    <div class="week">${days.map(d => `<button data-a="dset|day|${d}" style="text-align:center"><div class="wd">${dayName(d)[0]}</div><div class="wn ${D.day === d ? 'today sel' : ''}">${d}</div></button>`).join('')}</div>
    <div class="lab flab">Time</div><div class="chips">${['Now', '9:00 AM', '1:30 PM', '5:00 PM', '9:30 PM'].map(t => `<button class="chip ${D.time === t ? 'on' : ''}" data-a="dset|time|${t}">${t}</button>`).join('')}</div>
    <div class="sp24"></div><button class="btn ink" data-a="close">Done</button>`;
  },
};

// ---------- Day sheet ----------
SHEETS.daySheet = {
  render(p) {
    const d = +p.d, l = S.spends.filter(s => s.day === d), t = l.reduce((a, s) => a + s.amt, 0), al = dailyAllow();
    const topS = [...l].sort((a, b) => b.amt - a.amt)[0];
    return `<div class="lab">${dLabel(d).toUpperCase()}${d === S.day ? ' · Today' : ''}</div><div class="sp8"></div>${bigM(t)}
    <div class="${t > al ? 'burnt' : 'good'}" style="margin-top:4px;font-size:15px">${nums(t > al ? `₹${fmt(t - al)} over the day’s ₹${fmt(al)}.` : `₹${fmt(al - t)} under the day’s ₹${fmt(al)}.`)} ${t > al && topS ? `<span class="gr">Mostly ${esc(topS.name.split(',')[0].split(' for ')[0])}.</span>` : ''}</div>
    <div class="sp12"></div><div class="rows">${l.map(s => `<button class="row" data-a="openSpend|${s.id}"><span class="grow"><div class="t n">${esc(s.name)} · ${s.who}</div></span><span class="a">${mny(s.amt)}</span></button>`).join('') || '<div class="meta" style="padding:12px 0">Nothing that day.</div>'}</div>
    <div class="sp20"></div><div class="btns"><button class="btn burnt" data-a="step|addSpend">Add a spend</button><button class="btn white" data-a="close">Close</button></div>
    <div class="meta" style="margin-top:12px">Tap a spend to see or change it.</div>`;
  },
};
ACT.openSpend = id => { closeSheet(); setTimeout(() => go('spend', { id }), 120); };

// ---------- Month picker & reports ----------
SHEETS.monthPick = {
  render() {
    const st = stats();
    const rows = [[S.monthName, S.scn === 'monthend' ? 'Now · day 1' : st.ranOut ? `Now · ran out ${st.ranOut} Oct` : st.runsOut ? `Now · runs out ${st.runsOut} Oct` : 'Now', st.tot, 'burnt', 'now']];
    if (S.scn === 'monthend') rows.push(['October', '₹2,340 over budget', 52340, 'burnt', 'October']);
    if (S.scn !== 'dayone') SEED.past.forEach(m => { const d = m.total - 50000; rows.push([m.name, d > 0 ? `₹${fmt(d)} over budget` : `₹${fmt(-d)} under budget`, m.total, d > 0 ? 'burnt' : 'good', m.name]); });
    return `<div class="lab">Pick a month</div><div class="sp8"></div><div class="rows">${rows.map(([n, m, t, c, k]) => `<button class="row" data-a="${k === 'now' ? 'close' : 'step|report|m=' + k}"><span class="grow"><div class="t">${n}</div><div class="s ${c} b6">${nums(m)}</div></span><span class="a">${mny(t)}</span>${k === 'now' ? '' : chev()}</button>`).join('')}</div>
    <div class="meta" style="margin-top:14px">Every month keeps its report. Tap one to open it.</div>`;
  },
};
function monthData(name) {
  if (name === 'October') {
    const all = S.octFull || SEED.spends.concat(SEED.lateOct), tot = all.reduce((a, s) => a + s.amt, 0);
    const cats = sumBy(all, 'cat'), you = all.filter(s => s.who === 'You');
    const big = [...all].sort((a, b) => b.amt - a.amt).slice(0, 3).map(s => [s.name, s.amt, s.cat, s.day + ' Oct', s.who]);
    return { name: 'October', short: 'Oct', days: 31, total: tot, you: you.reduce((a, s) => a + s.amt, 0), ancy: tot - you.reduce((a, s) => a + s.amt, 0), youN: you.length, ancyN: all.length - you.length, cats, biggest: big, income: 550000, count: all.length, catN: cntBy(all, 'cat'), stamp: '1 NOV 2026', prev: 46180, prevName: 'September' };
  }
  const i = SEED.past.findIndex(m => m.name === name), m = SEED.past[i], prev = SEED.past[i + 1];
  const stamp = { September: '1 OCT 2026', August: '1 SEP 2026', July: '1 AUG 2026', June: '1 JUL 2026' }[name];
  return { ...m, count: m.youN + m.ancyN, stamp, prev: prev ? prev.total : null, prevName: prev ? prev.name : null };
}
SHEETS.report = {
  full: true,
  render(p) {
    const m = monthData(p.m), b = 50000, over = m.total - b, out = SEED.outFixed + m.total, kept = m.income - out;
    const cats = Object.entries(m.cats).sort((a, b) => b[1] - a[1]), [tc, ta] = cats[0];
    const budgets = Object.entries(SEED.catBudgets).map(([c, cb]) => ({ c, cb, sp: m.cats[c] || 0 }));
    const overs = budgets.filter(x => x.sp > x.cb).sort((a, b) => (b.sp - b.cb) - (a.sp - a.cb));
    const held = budgets.filter(x => x.sp <= x.cb).sort((a, b) => (a.cb - a.sp) - (b.cb - b.sp)).slice(0, 3);
    const W = 351;
    const bud = x => { const o = x.sp > x.cb; const w1 = o ? Math.round(W * x.cb / x.sp) : Math.round(W * x.sp / x.cb);
      return `<div style="padding:12px 0;border-bottom:1px solid var(--line)"><div class="between"><span class="b6">${x.c}</span><span class="m ${o ? 'burnt' : 'good'}">${o ? '₹' + fmt(x.sp - x.cb) + ' over' : '₹' + fmt(x.cb - x.sp) + ' left'}</span></div><div class="bar" style="height:8px;margin:8px 0 6px"><i style="width:${w1 / W * 100}%;background:var(--mid)"></i><i style="flex:1;background:${o ? 'var(--burnt)' : 'var(--good)'}"></i></div><div class="meta">${nums(`₹${fmt(x.sp)} of ₹${fmt(x.cb)}`)}</div></div>`; };
    return `<div class="topbar">${i1('report')}<span class="lab m" style="letter-spacing:.04em">${m.stamp}</span></div>
    <h2 class="title">${m.name} report</h2>
    <div class="sp24"></div><div class="between"><span class="lab">Spent in ${m.name}</span><span class="lab">Budget <span class="m">₹50,000</span></span></div><div class="sp8"></div>${heroM(m.total)}
    <div class="b6 ${over > 0 ? 'burnt' : 'good'}">${nums(over > 0 ? `₹${fmt(over)} over budget` : `₹${fmt(-over)} under budget`)}</div>
    ${m.prev ? `<div class="meta">${nums(`₹${fmt(Math.abs(m.total - m.prev))} ${m.total > m.prev ? 'more' : 'less'} than ${m.prevName}`)}</div>` : ''}
    <div class="sp16"></div><div class="bar">${over > 0 ? `<i style="width:${b / m.total * 100}%;background:var(--mid)"></i><i style="flex:1;background:var(--burnt)"></i>` : `<i style="width:${m.total / b * 100}%;background:var(--mid)"></i><i style="flex:1;background:var(--good)"></i>`}</div>
    <button class="sec" style="display:block;width:100%;text-align:left" data-a="openIncome">${sech('Income and expenses')}
      <div class="row2" style="padding:10px 0 2px"><span class="b6">Income</span>${mny(m.income)}</div><div class="meta">${m.name === 'October' ? '2 salaries · 1 freelance job' : '2 salaries'}</div>
      <div class="row2" style="padding:12px 0 2px"><span class="b6">Expenses</span>${mny(out - 19000)}</div><div class="meta">Spends, bills and loans</div>
      <div class="row2" style="padding:12px 0 2px"><span class="b6">Saved</span>${mny(19000)}</div>
      ${(() => { const [e, sv, l] = shares([out - 19000, 19000, kept]); return `<div class="sp12"></div><div class="bar"><i style="width:${e}%;background:var(--graphite)"></i><i style="width:${sv}%;background:var(--mid)"></i><i style="flex:1;background:var(--good)"></i></div>
      <div class="meta" style="display:flex;justify-content:space-between;margin-top:8px;font-size:13px"><span>Expenses <span class="m">${e}%</span></span><span>Saved <span class="m">${sv}%</span></span><span class="good">Left <span class="m">₹${fmt(kept)} · ${l}%</span></span></div>`; })()}</button>
    <div class="sec">${sech('Who spent')}<div class="bar" style="margin:10px 0 14px"><i style="width:${m.you / m.total * 100}%;background:var(--graphite)"></i><i style="flex:1;background:var(--mid)"></i></div>
      <div class="cards2">${[['You', m.you, m.youN], ['Ancy', m.ancy, m.ancyN]].map(([w, a, n]) => `<div><div style="display:flex;gap:8px;align-items:center">${avatar(w, 22)}<b class="b6">${w}</b><i class="dot" style="background:${w === 'You' ? 'var(--graphite)' : 'var(--mid)'};width:8px;height:8px;border-radius:2px"></i></div><div class="m" style="font-size:24px;margin-top:8px">₹${fmt(a)}</div><div class="meta">${nums(`${pct(a, m.total)}% · ${n} spends`)}</div></div>`).join('')}</div></div>
    <div class="sec">${sech('Where it went', cats.length + ' categories')}<div class="lab" style="margin-top:8px">Most went to</div>
      <div class="between" style="margin-top:6px"><span style="display:flex;gap:10px;align-items:center"><span class="sw" style="width:14px;height:14px;background:${CATC[tc]}"></span><span class="h2">${tc}</span></span><span class="big">${'₹' + fmt(ta)}</span></div>
      <div class="meta">${nums(`${pct(ta, m.total)}%`)}${m.catN ? nums(` · ${m.catN[tc]} spends`) : ''}${tc === 'Groceries' ? ' · Namdhari’s and Blinkit most' : ''}</div>
      <div class="lab" style="margin:18px 0 4px">Then</div>
      ${cats.slice(1).map(([c, a]) => `<div style="padding:8px 0"><div class="between"><span style="font-size:15px;font-weight:500">${c}</span><span class="m" style="font-size:15px">₹${fmt(a)}</span></div><div style="height:6px;margin-top:6px;width:${a / ta * 100}%;background:${CATC[c]};border-radius:2px"></div></div>`).join('')}</div>
    <div class="sec">${sech('Biggest spends', `${pct(m.biggest.reduce((a, x) => a + x[1], 0), m.total)}% of all spends`)}${m.biggest.map((x, i) => `<div class="row"><span class="m gr" style="width:22px">0${i + 1}</span><span class="grow"><div class="t n">${esc(x[0])}</div><div class="s" style="display:flex;gap:6px;align-items:center"><i class="dot" style="background:${CATC[x[2]]};width:8px;height:8px;border-radius:2px"></i>${x[2]} · ${x[3]} · ${x[4]}</div></span><span class="a">${mny(x[1])}</span></div>`).join('')}</div>
    <div class="sec">${overs.length ? sech('Over budget', overs.length + ' categor' + (overs.length > 1 ? 'ies' : 'y')) + overs.map(bud).join('') : sech('Budgets', 'All 5 held') + held.map(bud).join('')}</div>
    <div class="sp24"></div><div class="card">${over > 0 && overs.length ? `<div class="lab">For ${m.name === 'October' ? 'November' : 'the next month'}</div><div class="b6" style="margin-top:8px">${overs[0].c} was ${overs[0].sp > overs[0].cb * 1.8 ? 'nearly twice' : 'over'} its budget.</div><div class="meta" style="margin-top:4px">${nums(`Cove suggests ₹${fmt(Math.ceil(overs[0].sp * 0.76 / 500) * 500)} for it in ${m.name === 'October' ? 'November' : 'the next month'}. Everything else can stay as it is.`)}</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="reportBudget">Set ${m.name === 'October' ? 'November' : 'the'} budget</button><button class="b6" data-a="close">Keep it as is</button></div>`
      : `<div class="lab">From ${m.name}</div><div class="b6" style="margin-top:8px;font-size:16px">${nums(`₹${fmt(Math.max(0, -over))} left over.`)}</div><div class="meta" style="margin-top:4px">Put it into Emergency fund before it blends into the next month.</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="reportSave|${-over}">Put it in</button><button class="b6" data-a="close">Not now</button></div>`}</div>`;
  },
};
Object.assign(ACT, {
  reportBudget: () => { S.catBudgets['Eating out'] = 6000; closeSheet(true); toast('Eating out gets ₹6,000 in November'); },
  reportSave: amt => { closeSheet(true); const g = S.goals.find(x => x.id === 'g1'); g.saved += +amt; S.history.unshift({ month: 'NOVEMBER', goal: 'Emergency fund', amt: +amt, line: '1 Nov · One-time · Leftover · Both' }); toast(`₹${fmt(+amt)} went to Emergency fund`); },
  openIncome: () => { closeSheet(true); setTimeout(() => go('income', { back: 1 }), 150); },
});

// ---------- Budget ----------
SHEETS.budget = {
  full: true,
  render() {
    const b = S.budget, cat = Object.values(S.catBudgets).reduce((a, x) => a + (+x || 0), 0), allow = b ? Math.round(b / S.daysInMonth) : 0;
    const regular = S.income.filter(i => i.kind === 'Every month').reduce((a, i) => a + i.amt, 0);
    return `<div class="topbar">${i1('budget')}</div><h2 class="title">${S.monthName} budget</h2><div class="line">Set it once. Cove warns you before it runs out.</div>
    <div class="lab flab">Monthly budget</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" id="bmain" inputmode="numeric" data-in="bset|main" value="${(S._bDraft ?? b) ? fmt(S._bDraft ?? b) : ''}" placeholder="50,000" autocomplete="off"></div>
    <div class="drow"><span>Repeats</span><span class="v">Every month</span></div><div class="meta" style="margin-top:6px">Starts on the 1st. Leftover doesn’t carry over.</div>
    <div class="lab flab">Warn me at</div><div class="chips">${[70, 80, 90].map(x => `<button class="chip ${S.warnAt === x ? 'on' : ''}" data-a="bwarn|${x}"><span class="m">${x}%</span> spent</button>`).join('')}</div>
    <div class="sp16"></div><div class="cards2"><div class="card"><div class="lab">To stay on budget</div><div class="m" style="font-size:22px;margin-top:6px" id="ballow">₹${fmt(allow)}</div><div class="meta">a day in ${S.monthName}</div></div><div class="card"><div class="lab">By category</div><div class="m" style="font-size:22px;margin-top:6px" id="bcat">₹${fmt(cat)}</div><div class="meta" id="bfree">${b ? nums(`₹${fmt(Math.max(0, b - cat))} free for the rest`) : '&nbsp;'}</div></div></div>
    ${regular ? (() => { const P = payPlan(), cur = S._bDraft ?? b, opts = [10, 15, 20].map(x => Math.round(P.pay * x / 100 / 5000) * 5000);
      return `<div class="lab flab" style="margin-top:22px">From your pay</div><div class="meta">${nums(`₹${fmt(P.left)} is left after bills, loans and savings. Pick a budget. Save the rest.`)}</div>
      <div class="rows">${opts.map(o => `<button class="row" data-a="bpick|${o}"><span class="circ ${cur === o ? 'done' : ''}" style="${cur === o ? '' : 'border-color:var(--ghost)'}">${cur === o ? i2('check', 14) : ''}</span><span class="grow"><div class="t">${nums('₹' + fmt(o))}</div><div class="s">${nums(`₹${fmt(P.left - o)} a month left to save`)}</div></span><span class="as">${nums(pct(o, P.pay) + '% of pay')}</span></button>`).join('')}</div>`; })() : ''}
    <div class="lab flab" style="margin-top:22px">Budget per category · optional</div>
    ${CATS.map(c => `<label class="drow"><span style="display:flex;gap:10px;align-items:center"><span class="sw" style="background:${CATC[c]}"></span>${c}</span><span style="display:flex;align-items:center;gap:2px"><span class="m gr">₹</span><input class="m" inputmode="numeric" data-in="bset|${c}" value="${S.catBudgets[c] ? fmt(S.catBudgets[c]) : ''}" placeholder="Add" style="width:90px;text-align:right;border:0;background:transparent;outline:none;font-size:15px"></span></label>`).join('')}
    <div class="sp24"></div><button class="btn burnt" data-a="bsave">Save budget</button>`;
  },
};
Object.assign(ACT, {
  bset: (v, k) => { const n = +String(v).replace(/[^\d]/g, ''); if (k === 'main') S._bDraft = n; else { S._cDraft = S._cDraft || { ...S.catBudgets }; if (n) S._cDraft[k] = n; else delete S._cDraft[k]; }
    const b = S._bDraft ?? S.budget, cat = Object.values(S._cDraft || S.catBudgets).reduce((a, x) => a + x, 0);
    const body = sheets[sheets.length - 1].body; body.querySelector('#ballow').textContent = '₹' + fmt(b ? Math.round(b / S.daysInMonth) : 0); body.querySelector('#bcat').textContent = '₹' + fmt(cat); body.querySelector('#bfree').innerHTML = b ? nums(`₹${fmt(Math.max(0, b - cat))} free for the rest`) : ''; },
  bwarn: x => { S.warnAt = +x; resheet(); },
  bpick: v => { S._bDraft = +v; resheet(); },
  bsave: () => { if (S._bDraft !== undefined) S.budget = S._bDraft; if (S._cDraft) S.catBudgets = S._cDraft; delete S._bDraft; delete S._cDraft; if (S.dayOneDone && S.budget) S.dayOneDone.budget = true; closeSheet(true); toast(S.budget ? `Budget set: ₹${fmt(S.budget)} a month` : 'Budget cleared'); },
});

// ---------- Income ----------
SCREENS.income = {
  tab: 'money', family: 'income',
  render(p) {
    const inc = S.income, sal = inc.filter(i => i.kind === 'Every month'), P = payPlan(), F = fairShare();
    const head = `${p.back ? backBar() : ''}<div class="hdr"><div><h1 class="h1">Income</h1><div class="sub">${inc.length ? incomeLine() : 'Nothing added yet'}</div></div><button class="iconbtn burnt" data-a="sheet|addIncome|kind=Every month" aria-label="Add income">${i2('btnplus', 14)}</button></div>`;
    if (!P.pay) return head + `<div class="sp24"></div><div class="card"><div class="b6">Add your pay</div><div class="meta" style="margin-top:4px">See what’s left after bills, loans and savings.</div><div class="sp12"></div><button class="btn burnt sm" data-a="sheet|addIncome|kind=Every month">Add income</button></div>`;
    const seg = [['Loans', P.loans, P.pl, 'var(--ink)'], ['Bills', P.rent + P.subs, P.pr + P.pz, 'var(--graphite)'], ['Savings', P.sav, P.ps, 'var(--good)'], ['Spending budget', P.bud, P.pu, 'var(--mid)'], ['No plan yet', Math.max(0, P.free), P.pf, 'hatch']];
    const youPct = pct(F.you, F.bills), earnPct = pct(F.ye, F.pay);
    const split = (lab, a, b) => `<div style="display:grid;grid-template-columns:52px 1fr;gap:10px;align-items:center;margin-top:12px"><span class="meta">${lab}</span><div><div style="display:flex;gap:3px;height:14px"><span style="width:${a}%">${hatch('var(--graphite)', 14, 3)}</span><span class="grow">${hatch('var(--mid)', 14, 3)}</span></div><div class="between m" style="font-size:13px;margin-top:4px"><span>${a}%</span><span class="gr">${100 - a}%</span></div></div></div>`;
    return head + `
    <div class="sp16"></div><div>${sech('This month')}<div class="rows">${inc.map(i => `<button class="row" data-a="${i.kind === 'Every month' ? 'sheet|editSalary|' + i.id : ''}"><span class="grow"><div class="t">${esc(i.name)} · ${i.who}</div><div class="s">${i.day} ${S.monthShort}${i.from ? ' · ' + esc(i.from) : ''} · ${i.kind}</div></span><span class="a">${mny(i.amt)}</span></button>`).join('')}</div></div>
    <div class="sec">${sech('Where your pay goes', nums('₹' + fmt(P.pay) + ' a month'))}
      <div class="bar" style="margin:10px 0 6px">${seg.map(([l, a, pc, c]) => pc ? `<i style="width:${pc}%;${c === 'hatch' ? 'background:repeating-linear-gradient(90deg,var(--mid) 0 1px,transparent 1px 3px)' : 'background:' + c}"></i>` : '').join('')}</div>
      <div class="rows">${seg.map(([l, a, pc, c]) => `<div class="row"><span class="sw" style="${c === 'hatch' ? 'background:repeating-linear-gradient(90deg,var(--mid) 0 1px,transparent 1px 3px)' : 'background:' + c}"></span><span class="grow t n">${l}</span><span class="a">${mny(a)}</span><span class="m gr" style="width:40px;text-align:right;font-size:14px">${pc}%</span></div>`).join('')}</div>
      ${P.free > 0 ? `<div style="display:flex;gap:16px;align-items:center;margin-top:14px"><button class="btn burnt sm" data-a="step|addSaving|kind=SIP">Save the rest</button><button class="b6" data-a="sheet|budget">Change budget</button></div>` : ''}</div>
    <div class="sec">${sech('Who earns, who pays')}
      <div class="meta" style="display:flex;gap:14px;margin-top:4px;font-size:13px"><span style="display:flex;gap:6px;align-items:center">${avatar('You', 18)}You</span><span style="display:flex;gap:6px;align-items:center">${avatar('Ancy', 18)}Ancy</span></div>
      ${split('Earns', earnPct, 100 - earnPct)}${split('Pays', youPct, 100 - youPct)}
      ${F.shift ? linkTo('Split bills by pay', 'toast|Cove asks Ancy first. Nothing changes till you both agree') : ''}</div>
`;
  },
};
let ID = null;
// Expected dates for money with no fixed payday: quick picks inside this month.
const expOpts = () => { const m = S.daysInMonth, o = [['In a week', Math.min(S.day + 7, m)], ['In 2 weeks', Math.min(S.day + 14, m)], ['Month end', m]]; return o.filter((x, i) => o.findIndex(y => y[1] === x[1]) === i && x[1] > S.day).concat(S.day >= m ? [['Today', m]] : []); };
// First question for income (Ancy, 24 Nov): salaried people get the salary form, everyone else (freelance,
// business, gigs) gets One-time with Expected on, so they can tell Cove when the next money should land.
SHEETS.howPaid = {
  render() {
    return `<div class="lab">Income</div><h2 class="h2" style="margin-top:6px">How do you get paid?</h2><div class="meta">Cove plans the month around it.</div><div class="sp16"></div>
    <div class="rows"><button class="row" data-a="howPaid|salary"><span class="grow"><div class="t">Fixed salary</div><div class="s">Same amount, same day, every month</div></span>${chev()}</button>
    <button class="row" data-a="howPaid|varies"><span class="grow"><div class="t">It varies</div><div class="s">Freelance, business or gigs</div></span>${chev()}</button></div>`;
  },
};
ACT.howPaid = k => { ID = null; sheetSwap('addIncome', k === 'salary' ? { kind: 'Every month' } : { kind: 'One-time', pending: '1' }); };
SHEETS.addIncome = {
  full: true,
  render(p) {
    if (!ID || ID._k !== p._k) ID = { kind: p.kind || 'Every month', name: p.kind === 'One-time' ? '' : 'Salary', cat: p.kind === 'One-time' ? 'Freelance' : 'Salary', from: '', amt: '', who: 'You', marked: 'Auto, on the day', into: 'Bank ••7781', pending: p.pending ? '1' : '', expect: p.pending ? expOpts()[0][1] : '', _k: p._k = p._k || Math.random() };
    const m = ID.kind === 'Every month';
    return `<div class="topbar">${i1('income')}<div class="seg sm" style="width:200px">${['Every month', 'One-time'].map(k => `<button class="${ID.kind === k ? 'on' : ''}" data-a="iset|kind|${k}">${k}</button>`).join('')}</div></div>
    <h2 class="title">${m ? 'New income' : 'One-time income'}</h2><div class="line">${m ? 'Add it once. Cove does the rest.' : 'Freelance, a bonus or rent. Add it when it comes in, or when you expect it.'}</div>
    <div class="lab flab">Name</div><div class="field"><input id="iname" data-in="iin|name" value="${esc(ID.name)}" placeholder="${m ? 'Salary' : 'Logo for Ria’s café'}" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">Category</div><div class="chips">${['Salary', 'Freelance', 'Rent received', 'Bonus', 'Interest', 'Gift'].map(c => `<button class="chip ${ID.cat === c ? 'on' : ''}" data-a="iset|cat|${c}">${c}</button>`).join('')}<button class="chip dash">+ New</button></div>
    <div class="lab flab">From</div><div class="field"><input id="ifrom" data-in="iin|from" value="${esc(ID.from)}" placeholder="${m ? 'Studio Nine' : 'Who paid you'}" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">${m ? 'Every month' : 'Amount'}</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" id="iamt" inputmode="numeric" data-in="iin|amt" value="${esc(ID.amt)}" placeholder="0" autocomplete="off"></div>
    ${m ? `<div class="drow"><span>Comes in on</span><span class="v">1st of every month ${i2('right', 18)}</span></div><div class="lab flab">How it’s marked</div><div class="chips">${['Auto, on the day', 'I’ll tick it'].map(c => `<button class="chip ${ID.marked === c ? 'on' : ''}" data-a="iset|marked|${c}">${c}</button>`).join('')}</div>` : `<div class="lab flab">Status</div><div class="chips">${['Came in', 'Expected'].map(c => `<button class="chip ${(ID.pending ? 'Expected' : 'Came in') === c ? 'on' : ''}" data-a="iset|pending|${c === 'Expected' ? 1 : ''}">${c}</button>`).join('')}</div>
    ${ID.pending ? `<div class="lab flab">Expected on</div><div class="chips">${expOpts().map(([l, d]) => `<button class="chip ${+ID.expect === d ? 'on' : ''}" data-a="iset|expect|${d}">${nums(`${l} · ${d} ${S.monthShort}`)}</button>`).join('')}</div><div class="meta" style="margin-top:6px">It counts once it lands. Till then, Money shows the date.</div>` : `<div class="drow"><span>On</span><span class="v">Today, 21 Oct ${i2('right', 18)}</span></div>`}`}
    <div class="lab flab">Goes into</div><div class="chips">${['Bank ••7781', 'Bank ••2290'].map(c => `<button class="chip ${ID.into === c ? 'on' : ''}" data-a="iset|into|${c}">${c}</button>`).join('')}<button class="chip dash">+ Add account</button></div>
    <div class="lab flab">Whose</div><div class="chips">${['You', 'Ancy'].map(c => `<button class="chip ${ID.who === c ? 'on' : ''}" data-a="iset|who|${c}">${c}</button>`).join('')}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="isave">Save income</button>`;
  },
};
Object.assign(ACT, {
  iset: (k, v) => { ID[k] = v; if (k === 'pending' && v && !ID.expect) ID.expect = expOpts()[0][1]; if (k === 'kind') { ID.cat = v === 'One-time' ? 'Freelance' : 'Salary'; if (v === 'Every month' && !ID.name) ID.name = 'Salary'; } resheet(); },
  iin: (v, k) => { ID[k] = v; },
  isave: () => {
    const amt = +String(ID.amt).replace(/[^\d]/g, ''); if (!amt) { toast('Add the amount first'); return; }
    S.income.push({ id: 'i' + Date.now(), name: ID.name || ID.cat, who: ID.who, amt, kind: ID.kind, from: ID.from, into: ID.into, day: ID.kind === 'One-time' && ID.pending ? +ID.expect : ID.kind === 'One-time' ? S.day : 1, cat: ID.cat, pending: ID.kind === 'One-time' && !!ID.pending });
    if (S.dayOneDone) S.dayOneDone.income = true; ID = null; closeSheet(true); toast(`Saved ₹${fmt(amt)} income`);
  },
});
SHEETS.editSalary = {
  full: true,
  render(p) {
    const i = S.income.find(x => x.id === p.id); if (!i) return '';
    if (!S._sal || S._sal.id !== i.id) S._sal = { id: i.id, amt: fmt(i.amt) };
    return `<div class="topbar">${i1('income')}<span class="lab">${i.who}${i.from ? ' · ' + esc(i.from) : ''}</span></div>
    <h2 class="title">Edit salary</h2><div class="line">A raise or a new job? Change it here.</div>
    <div class="lab flab">Name</div><div class="field"><input value="${esc(i.name)}" id="sname" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">From</div><div class="field"><input value="${esc(i.from || '')}" id="sfrom" placeholder="Employer" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">Every month</div><div class="field"><span class="m" style="font-size:22px">₹</span><input class="m" id="samt" inputmode="numeric" data-in="salAmt" value="${S._sal.amt}" autocomplete="off"></div>
    <div class="drow"><span>Comes in on</span><span class="v">1st of every month ${i2('right', 18)}</span></div>
    <div class="drow"><span>New amount from</span><span class="v">Sun 1 Nov · next payday ${i2('right', 18)}</span></div>
    <div class="drow"><span>Goes into</span><span class="v">${esc(i.into)} ${i2('right', 18)}</span></div>
    <div class="meta" style="margin-top:10px">${nums(`October stays ${short(i.amt)}. Past months keep their income.`)}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="salSave|${i.id}">Save changes</button>
    <button class="textlink burnt" data-a="salStop|${i.id}">Stop this salary</button>`;
  },
};
Object.assign(ACT, {
  salAmt: v => { S._sal.amt = v; },
  salSave: id => { const i = S.income.find(x => x.id === id); const n = +String(S._sal.amt).replace(/[^\d]/g, ''); i.nextAmt = n; S._sal = null; closeSheet(true); toast(n !== i.amt ? `From 1 Nov: ₹${fmt(n)} a month` : 'No change'); },
  salStop: id => { const idx = S.income.findIndex(x => x.id === id), i = S.income[idx]; S.income.splice(idx, 1); S._sal = null; closeSheet(true); toast('Salary stopped from November', () => S.income.splice(idx, 0, i)); },
});
