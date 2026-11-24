// ================= ROUND 2 · WAVE 2: Time and More, from the research (23 Nov) =================
// Time: its own look (next plan + the day as a line), Routines with one owner each, Time bought.
// Habits: one miss is fine, 66 days till it sticks, fresh starts. More: Mood, Documents, Accounts and cards, Profile.

// ---------- icons ----------
const sw = 'stroke="currentColor" stroke-width="1.5"', rl = 'stroke-linecap="round" stroke-linejoin="round"';
Object.assign(I2, {
  folder: [24, `<path d="M3.5 7.5C3.5 6.4 4.4 5.5 5.5 5.5H9.6L11.6 7.5H18.5C19.6 7.5 20.5 8.4 20.5 9.5V17.5C20.5 18.6 19.6 19.5 18.5 19.5H5.5C4.4 19.5 3.5 18.6 3.5 17.5V7.5Z" ${sw} ${rl}/>`],
  lock: [24, `<rect x="5.5" y="10.5" width="13" height="9.5" rx="2" ${sw}/><path d="M8.5 10.5V8C8.5 6.07 10.07 4.5 12 4.5C13.93 4.5 15.5 6.07 15.5 8V10.5" ${sw} ${rl}/>`],
  doc: [24, `<path d="M6.5 3.5H13.5L18.5 8.5V19C18.5 19.83 17.83 20.5 17 20.5H6.5C5.67 20.5 5 19.83 5 19V5C5 4.17 5.67 3.5 6.5 3.5Z" ${sw} ${rl}/><path d="M13.5 3.5V8.5H18.5M8.5 12.5H15M8.5 16H13" ${sw} ${rl}/>`],
  bank: [24, `<path d="M3.5 9L12 4L20.5 9H3.5Z" ${sw} ${rl}/><path d="M6 11.5V17M10 11.5V17M14 11.5V17M18 11.5V17M3.5 20H20.5" ${sw} ${rl}/>`],
  user: [24, `<circle cx="12" cy="8.5" r="3.5" ${sw}/><path d="M5 19.5C5.8 16.4 8.6 14.5 12 14.5C15.4 14.5 18.2 16.4 19 19.5" ${sw} ${rl}/>`],
  shield: [24, `<path d="M12 3.5L19 6.5V11.5C19 15.6 16.1 19.1 12 20.5C7.9 19.1 5 15.6 5 11.5V6.5L12 3.5Z" ${sw} ${rl}/>`],
  tag: [24, `<path d="M3.5 11.6V4.5C3.5 3.95 3.95 3.5 4.5 3.5H11.6L20.1 12C20.5 12.4 20.5 13 20.1 13.4L13.4 20.1C13 20.5 12.4 20.5 12 20.1L3.5 11.6Z" ${sw} ${rl}/><circle cx="8" cy="8" r="1.5" fill="currentColor"/>`],
  download: [24, `<path d="M12 4V14.5M7.5 10L12 14.5L16.5 10M4.5 19.5H19.5" ${sw} ${rl}/>`],
  smile: [24, `<circle cx="12" cy="12" r="8.5" ${sw}/><path d="M8.5 13.5C9.5 15.2 14.5 15.2 15.5 13.5" ${sw} ${rl}/><circle cx="9" cy="9.8" r="1" fill="currentColor"/><circle cx="15" cy="9.8" r="1" fill="currentColor"/>`],
  camera: [24, `<path d="M4 8.5C4 7.67 4.67 7 5.5 7H8L9.5 5H14.5L16 7H18.5C19.33 7 20 7.67 20 8.5V17.5C20 18.33 19.33 19 18.5 19H5.5C4.67 19 4 18.33 4 17.5V8.5Z" ${sw} ${rl}/><circle cx="12" cy="12.8" r="3.2" ${sw}/>`],
  handover: [24, `<path d="M7 7.5H18.5M15.5 4.5L18.5 7.5L15.5 10.5M17 16.5H5.5M8.5 13.5L5.5 16.5L8.5 19.5" ${sw} ${rl}/>`],
});
I1.document = '<svg width="48" height="48" viewBox="0 0 48 48" fill="none"><g stroke="#9A9A96" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M13 6H28L37 15V40C37 41.1 36.1 42 35 42H13C11.9 42 11 41.1 11 40V8C11 6.9 11.9 6 13 6Z"/><path d="M17 24H31"/><path d="M17 30H31"/><path d="M17 36H25"/></g><path d="M28 6L37 15H30C28.9 15 28 14.1 28 13V6Z" fill="#B3430F"/></svg>';

// ---------- data ----------
function seedW2() {
  const R = (id, name, rep, time, mins, who, done, grp) => ({ id, name, rep, time, mins, who, done: !!done, grp });
  return {
    routines: [ // Routines = household jobs. One owner each, from noticing to done (Fair Play). Together = done side by side.
      R('r0c', 'Coffee together', 'Every day', '6:00 AM', 30, 'Both', 1, 'day'),
      R('r0b', 'Lyla and Cabo’s breakfast', 'Every day', '7:00 AM', 15, 'You', 1, 'day'),
      R('r0w', 'Water the plants', 'Mon, Wed, Fri', '7:30 AM', 20, 'Ancy', 1, 'day'),
      R('r1', 'Lyla and Cabo’s dinner', 'Every day', '6:35 PM', 20, 'Ancy', 0, 'day'),
      R('r2', 'Dinner', 'Every day', '8:00 PM', 45, 'Both', 0, 'day'),
      R('r3', 'Evening walk, Lyla and Cabo', 'Every day', '9:00 PM', 30, 'You', 0, 'day'),
      R('r5', 'Lights out', 'Every day', '10:30 PM', 30, 'Both', 0, 'day'),
      R('rw1', 'Change the bedsheets', 'Saturdays', '10:00 AM', 30, 'Ancy', 0, 'week'),
      R('rw2', 'Plan the week’s meals', 'Sundays', '6:00 PM', 20, 'You', 0, 'week'),
      R('rm1', 'Book the gas cylinder', 'On the 1st', '', 5, 'Ancy', 0, 'month'),
      R('rm2', 'Service the water purifier', 'On the 15th', '', 15, 'You', 0, 'month'),
    ],
    rtFilter: 'All', habStart: 'Mon 26 Oct',
    // Documents: folders are yours to rename and reorder. Each paper says who sees it.
    folders: ['IDs', 'Insurance', 'Education', 'Medical', 'Work', 'Home', 'Vehicle', 'Warranties'],
    docs: [
      { id: 'd1', name: 'Ancy’s passport', f: 'IDs', who: 'Ancy', sees: 'Both', ends: '4 Mar 2027', soon: 'Renew it now', due: 134 },
      { id: 'd2', name: 'Your passport', f: 'IDs', who: 'You', sees: 'Both', ends: '18 Jan 2031' },
      { id: 'd3', name: 'PAN cards, both', f: 'IDs', who: 'Both', sees: 'Both' },
      { id: 'd4', name: 'Driving licence', f: 'IDs', who: 'You', sees: 'You', ends: '9 Aug 2034' },
      { id: 'd5', name: 'Car insurance', f: 'Insurance', who: 'Both', sees: 'Both', ends: '22 Nov 2026', soon: 'Renews', due: 32, by: 'ACKO', pages: 3, added: '2 Dec 2025' },
      { id: 'd6', name: 'Health insurance, family', f: 'Insurance', who: 'Both', sees: 'Both', ends: '14 Mar 2027' },
      { id: 'd7', name: 'Term life cover', f: 'Insurance', who: 'You', sees: 'You', ends: 'Jun 2051' },
      { id: 'd8', name: 'Degree certificates', f: 'Education', who: 'Both', sees: 'Both' },
      { id: 'd9', name: 'Ancy’s design course', f: 'Education', who: 'Ancy', sees: 'Ancy' },
      { id: 'd10', name: 'Lyla’s vaccination card', f: 'Medical', who: 'Both', sees: 'Both' },
      { id: 'd11', name: 'Cabo’s vaccination card', f: 'Medical', who: 'Both', sees: 'Both' },
      { id: 'd12', name: 'Ancy’s prescriptions', f: 'Medical', who: 'Ancy', sees: 'Ancy' },
      { id: 'd13', name: 'Offer letter, Studio Nine', f: 'Work', who: 'You', sees: 'You' },
      { id: 'd14', name: 'Rent agreement', f: 'Home', who: 'Both', sees: 'Both', ends: '31 Mar 2027' },
      { id: 'd15', name: 'Society parking pass', f: 'Home', who: 'Both', sees: 'Both' },
      { id: 'd16', name: 'Car registration', f: 'Vehicle', who: 'Both', sees: 'Both' },
      { id: 'd17', name: 'Bike papers', f: 'Vehicle', who: 'You', sees: 'Both' },
      { id: 'd18', name: 'Fridge warranty', f: 'Warranties', who: 'Both', sees: 'Both', ends: '14 Dec 2026', soon: 'Ends', due: 54 },
      { id: 'd19', name: 'TV warranty', f: 'Warranties', who: 'Both', sees: 'Both', ends: 'Apr 2028' },
    ],
    // Accounts and cards, small: cards with a statement, accounts with auto-debits. Nickname and last 4 only.
    cards: [
      { id: 'k1', name: 'HDFC Regalia', who: 'You', stmt: 12, pay: 2, spendKey: 'HDFC Regalia', emis: ['e8', 'e11'], lastStmt: 26872, lastN: 11, checked: false },
      { id: 'k2', name: 'Amex', who: 'You', stmt: 18, pay: 7, emis: ['e7', 'e13'] },
      { id: 'k3', name: 'SBI card', who: 'You', stmt: 15, pay: 4, emis: ['e12', 'e16'] },
      { id: 'k4', name: 'Amazon Pay ICICI', who: 'Ancy', stmt: 8, pay: 26, spendKey: 'Amazon Pay ICICI', emis: ['e18'] },
      { id: 'k5', name: 'HDFC Millennia', who: 'Ancy', stmt: 5, pay: 25, emis: ['e19'] },
      { id: 'k6', name: 'IndusInd', who: 'Ancy', stmt: 20, pay: 9, spendKey: 'IndusInd', emis: [] },
    ],
  };
}
const _freshW2 = freshState;
freshState = function (scn) { const st = _freshW2(scn); Object.assign(st, seedW2(scn)); if (scn === 'dayone') { st.routines = []; st.docs = []; } return st; };

// ---------- shared bits ----------
const meBtn = () => `<button data-a="go|profile" aria-label="Profile and settings">${avatar('You', 30)}</button>`;
const ownerWord = w => w === 'Both' ? 'Together' : w === 'You' ? 'Yours' : 'Ancy’s';
const minsTxt = m => m >= 60 ? `${Math.floor(m / 60)}h${m % 60 ? ' ' + (m % 60) : ''}` : `${m} min`;
const todayRoutines = () => S.routines.filter(r => r.grp === 'day' && (r.rep === 'Every day' || /Wed/.test(r.rep)));
// Time bought (Whillans): what the cook and house help hand back to you both, each month.
const TB = { u9: 22, u8: 18 };
const tbTotal = () => (S.bills || []).filter(b => TB[b.id]).reduce((a, b) => [a[0] + b.amt, a[1] + TB[b.id]], [0, 0]);

// Hairline ticks as one SVG (one path per colour): bottoms aligned, spread across the width.
const CSSV = { 'var(--ghost)': '#BEBEBB', 'var(--mid)': '#9A9A96', 'var(--burnt)': '#B3430F', 'var(--ink)': '#111111', 'var(--graphite)': '#5F5F5F', 'var(--good)': '#56933A', 'var(--line)': '#D0D0CD' };
function svgTicks(list, H, W = 353, lw = 1.5) {
  const n = list.length, g = {};
  list.forEach(([h, c], i) => { const x = (lw / 2 + i * (W - lw) / (n - 1)).toFixed(1), col = CSSV[c] || c; (g[col] = g[col] || []).push(`M${x} ${H}V${H - h}`); });
  return `<svg width="100%" height="${H}" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" style="display:block">${Object.entries(g).map(([c, d]) => `<path d="${d.join('')}" stroke="${c}" stroke-width="${lw}"/>`).join('')}</svg>`;
}

// ---------- TIME: its own look. Next plan on top, then the day as a line ----------
function dayLine() {
  const now = 18.5, slots = [];
  const busyBoth = [[18.58, 18.92, 'r'], [19, 19.5, 'p'], [20, 20.75, 'r'], [21, 21.5, 'r'], [22, 22.5, 'r'], [22.5, 23.01, 'r']];
  const pastPlans = [[11, 12], [13, 14], [16, 18]];
  for (let i = 0; i <= 68; i++) {
    const t = 6 + i * 0.25;
    let c = 'var(--ghost)', h = 14;
    if (Math.abs(t - now) < 0.01) { c = 'var(--burnt)'; h = 34; }
    else if (t < now) { if (pastPlans.some(([a, b]) => t >= a && t < b)) { c = 'var(--mid)'; h = 20; } }
    else { const b = busyBoth.find(([a, z]) => t >= a - 0.01 && t < z); if (!b) { c = 'var(--good)'; h = 26; } else if (b[2] === 'p') { c = 'var(--ink)'; h = 30; } else { c = 'var(--graphite)'; h = 20; } }
    slots.push([h, c]);
  }
  return `<div class="w2-day">${svgTicks(slots, 34)}
    <div class="w2-ticks">${[['6 AM', 0], ['12', 6], ['6 PM', 12], ['11 PM', 17]].map(([l, h]) => `<span style="left:${(h / 17 * 100).toFixed(1)}%">${l}</span>`).join('')}</div>
    <div class="meta w2-key"><span><i style="background:var(--ink)"></i>Plans</span><span><i style="background:var(--graphite)"></i>Routines</span><span><i style="background:var(--good)"></i>Free together</span><span><i style="background:var(--burnt)"></i>Now</span></div></div>`;
}
// Routines have no tick (Ancy, 24 Nov: "it's routine, not a habit to track"): time first, then the job and its owner.
const rtMins = r => { const m = (r.time || '').match(/(\d+):?(\d*)\s*(AM|PM)/); return m ? (+m[1] % 12 + (m[3] === 'PM' ? 12 : 0)) * 60 + (+m[2] || 0) : 24 * 60; };
const rtRow = (r, opt = {}) => `<div class="row w2-rt"><button class="grow w2-rtb" data-a="sheet|routineSheet|${r.id}"><span class="m w2-rtime ${opt.past ? 'mid' : ''}">${r.time ? nums(r.time.replace(' AM', '').replace(' PM', '')) + `<span class="lab">${r.time.slice(-2)}</span>` : ''}</span><span class="grow"><div class="t ${opt.past ? 'mid' : ''}">${esc(r.name)}</div><div class="s">${nums(opt.meta || ownerWord(r.who))}${r.asked ? ' · <span class="burnt">Asked Ancy</span>' : ''}</div></span>${avatar(r.who, 26)}</button></div>`;
SCREENS.time = {
  tab: 'time',
  render() {
    const day1 = S.scn === 'dayone', next = !day1 && S.plans.find(p => p.id === 'p5');
    const daily = S.habits.filter(h => h.unit === 'day'), streak = 17 + (daily.every(h => h.done) ? 1 : 0), left = habitsLeftToday();
    const tr = todayRoutines(), trLeft = tr.filter(r => !r.done), today = S.plans.filter(p => p.day === S.day);
    if (day1) return `<div class="hdr"><div><h1 class="h1">Time</h1><div class="sub">Mon 1 Jun</div></div>${meBtn()}</div>
      <div class="sp24"></div>${placeholder(140)}<div class="sp20"></div><h2 class="h2" style="text-align:center">Your days, side by side</h2><div class="meta" style="text-align:center;margin-top:6px">Plans, routines and habits for both of you. Start with one.</div>
      <div class="sec"><div class="rows">${door('step|addPlan', 'calendar', 'Add a plan', 'Dinner, a call, a trip')}${door('go|routines|back=1', 'repeat', 'Set up a routine', 'Jobs at home, one owner each')}${door('go|habits|back=1', 'flame', 'Start a habit', 'Small, every day')}</div></div>`;
    // Time (Ancy, 24 Nov: "time itself should be a calendar view, with tabs, and below we will have routines"):
    // the calendar with Day / Week / Month on top, today's routines under it, habits as a door at the end.
    const cal = S.calView === 'week' ? calWeek() : S.calView === 'month' ? calMonth() : calDayFor();
    return cal + `
    <div class="sec">${sech('Routines today', nums(tr.length + ' today'))}<div class="rows">${tr.slice().sort((a, b) => rtMins(a) - rtMins(b)).map(r => rtRow(r, { past: rtMins(r) < 18.5 * 60 })).join('')}</div>
      <button class="w2-earlier" data-a="go|routines|back=1">See all routines ${i2('arrow', 14)}</button></div>
    ${(() => { // Habits today (Ancy, 24 Nov: "the habit streak for today shown, details inside the habit tracker"):
      // the streak big, then each habit as a ring you can tap to mark today. Weekly ones fill by the week.
      const fl = FLAME.replace(/width="52" height="52"/, 'width="34" height="34"').replace('#B3430F', left ? CK.ghost : '#B3430F'), C = 2 * Math.PI * 19;
      const tile = h => { const wk = h.unit === 'week', pct = wk ? Math.min(1, h.week[0] / h.week[1]) : h.done ? 1 : 0, full = pct >= 1;
        return `<button data-a="hab|${h.id}" aria-pressed="${h.done}" aria-label="${esc(h.name)}${h.done ? ', done today' : ', mark done for today'}" style="display:flex;flex-direction:column;align-items:center;gap:6px;min-width:0">
          <span style="position:relative;width:44px;height:44px"><svg width="44" height="44" viewBox="0 0 44 44" style="position:absolute;inset:0"><circle cx="22" cy="22" r="19" fill="${h.done ? 'var(--good)' : 'none'}" stroke="var(--line)" stroke-width="3"/>${pct > 0 ? `<circle cx="22" cy="22" r="19" fill="none" stroke="var(--good)" stroke-width="3" stroke-linecap="round" stroke-dasharray="${(C * pct).toFixed(1)} ${C.toFixed(1)}" transform="rotate(-90 22 22)"/>` : ''}</svg>
          <span style="position:absolute;inset:0;display:grid;place-items:center;color:${h.done ? '#fff' : 'var(--graphite)'}">${h.done ? i2('check', 18) : wk ? `<span class="m" style="font-size:12px">${h.week[0]}/${h.week[1]}</span>` : ''}</span></span>
          <span style="font-size:12px;line-height:15px;font-weight:600;text-align:center">${esc(h.name)}</span><span class="meta" style="font-size:11px;line-height:13px;margin-top:-4px;display:flex;align-items:center;gap:2px;color:${h.done || (wk && full) ? 'var(--burnt)' : 'var(--graphite)'}">${i2('flame', 12)}${nums(`${h.streak} ${wk ? (h.streak === 1 ? 'week' : 'weeks') : (h.streak === 1 ? 'day' : 'days')}`)}</span></button>`; };
      // Each habit keeps its own streak (Ancy, 24 Nov: "each habit will be in different phases"): the streak sits under
      // each ring; the top line only says what's left today.
      const leftNames = S.habits.filter(h => h.unit === 'day' && !h.done).map(h => h.name);
      return `<div class="sec">${sech('Habits today', `<button class="lab" data-a="go|habits|back=1" style="display:flex;gap:4px;align-items:center">Tracker ${i2('arrow', 14)}</button>`)}
      <div class="card" style="margin-top:10px;padding:16px"><button data-a="go|habits|back=1" style="display:flex;align-items:center;gap:10px;width:100%;text-align:left"><span style="display:flex">${fl}</span><span class="grow"><div class="b6">${left ? nums(`${left} left today`) : 'All done today'}</div><div class="meta ${left ? 'burnt' : 'good-ink'}">${left ? esc(leftNames.join(', ')) + ' keeps ' + (left === 1 ? 'its' : 'their') + ' streak going' : 'Every streak is safe'}</div></span></button>
        <div style="display:grid;grid-template-columns:repeat(${S.habits.length},1fr);gap:6px;margin-top:16px;padding-top:14px;border-top:1px solid var(--line)">${S.habits.map(tile).join('')}</div></div></div>`; })()}`;
  },
};
ACT.rtDone = id => { const r = S.routines.find(x => x.id === id); r.done = !r.done; refresh(); if (r.done) toast(`${esc(r.name)}, done`, () => { r.done = false; }); };

// ---------- ROUTINES: the setup place. One owner, notice to done ----------
SCREENS.routines = {
  tab: 'time', family: 'routines',
  render(p) {
    const f = S.rtFilter, pick = r => f === 'All' || (f === 'Yours' && r.who === 'You') || (f === 'Ancy’s' && r.who === 'Ancy') || (f === 'Together' && r.who === 'Both');
    const n = k => S.routines.filter(r => k === 'All' || (k === 'Yours' && r.who === 'You') || (k === 'Ancy’s' && r.who === 'Ancy') || (k === 'Together' && r.who === 'Both')).length;
    const grp = (g, t) => { const l = S.routines.filter(r => r.grp === g && pick(r)); if (!l.length) return ''; return `<div class="sec">${sech(t, nums(String(l.length)))}<div class="rows">${l.map(r => `<button class="row" data-a="sheet|routineSheet|${r.id}"><span class="m w2-rtime">${r.time ? nums(r.time.replace(' AM', '').replace(' PM', '')) + `<span class="lab">${r.time.slice(-2)}</span>` : (r.rep.match(/\d+/) || [''])[0] + `<span class="lab">${(r.rep.match(/\d+(\w\w)/) || ['', ''])[1]}</span>`}</span><span class="grow"><div class="t">${esc(r.name)}</div><div class="s">${nums(`${r.rep} · ${minsTxt(r.mins)}`)}${r.asked ? ' · <span class="burnt">Asked Ancy</span>' : ''}</div></span>${avatar(r.who, 26)}</button>`).join('')}</div></div>`; };
    const [tbAmt, tbH] = tbTotal();
    return `${backBar(`<button class="iconbtn burnt" data-a="sheet|addRoutine" aria-label="Add a routine">${i2('btnplus', 14)}</button>`)}
    <h1 class="h1">Routines</h1><div class="sub">Jobs at home. One owner each, from noticing to done.</div><div class="sp16"></div>
    <div class="chips nowrap">${['All', 'Yours', 'Ancy’s', 'Together'].map(k => `<button class="chip ${f === k ? 'inkon' : ''}" data-a="rtFilter|${k}">${k} <span class="m ${f === k ? '' : 'gr'}" style="font-size:13px">${n(k)}</span></button>`).join('')}</div>
    ${grp('day', 'Every day')}${grp('week', 'Every week')}${grp('month', 'Every month')}
    ${f === 'All' && tbAmt ? `<div class="sec">${sech('Time bought', 'Cook and house help')}
      <div class="w2-tb"><span class="m w2-tbn">${tbH}h</span><span><div class="b6" style="font-size:18px">back every month</div><div class="meta">${nums(`for ${'₹' + fmt(tbAmt)} a month`)}</div></span></div>
      <div class="rows">${S.bills.filter(b => TB[b.id]).map(b => `<button class="row" data-a="sheet|subSheet|${b.id}"><span class="grow"><div class="t">${esc(b.name)}</div><div class="s">${nums(`About ${TB[b.id]} hours a month`)}</div></span><span class="a">${mny(b.amt)}</span>${chev()}</button>`).join('')}</div>
      <div class="meta" style="margin-top:10px">Paying for time is money well spent. It’s yours to rest, or to spend together.</div></div>` : ''}
    <div class="meta" style="margin-top:22px">${nums('Tap one to hand it over. Owners get the reminders.')}</div>`;
  },
};
ACT.rtFilter = k => { S.rtFilter = k; refresh(); };

SHEETS.routineSheet = {
  render(p) {
    let r = S.routines.find(x => x.id === p.id);
    if (!r) { const s = S.sched.find(x => x.id === p.id); if (!s) return ''; r = { id: s.id, name: s.label, rep: 'Every day', time: s.time, mins: 30, who: s.who }; }
    const days = 'MTWTFSS'.split(''), on = r.rep === 'Every day' ? [0, 1, 2, 3, 4, 5, 6] : r.rep === 'Mon, Wed, Fri' ? [0, 2, 4] : r.rep === 'Saturdays' ? [5] : r.rep === 'Sundays' ? [6] : [];
    const own = r.who === 'Both' ? ['You do this one together.', 'Both of you get the reminder.'] : r.who === 'You' ? ['Yours, from noticing to done.', 'Only you get the reminder. Ancy sees it’s handled.'] : ['Ancy’s, from noticing to done.', 'Ancy gets the reminder. You see it’s handled.'];
    return `<div class="lab">Routine · ${ownerWord(r.who)}</div><h2 class="h2" style="margin-top:6px">${esc(r.name)}</h2><div class="meta">${nums(`${r.rep}${r.time ? ' · ' + r.time : ''} · ${minsTxt(r.mins)}`)}</div>
    <div class="w2-own">${avatar(r.who, 36)}<span><div class="b6">${own[0]}</div><div class="meta">${own[1]}</div></span></div>
    <div class="drow"><span>Repeats</span><span class="v" style="display:flex;gap:4px">${on.length ? days.map((d, i) => `<span class="w2-dd ${on.includes(i) ? 'on' : ''}">${d}</span>`).join('') : nums(r.rep)}</span></div>
    <div class="drow"><span>Remind me</span><span class="v">${r.time ? '10 min before' : nums('9 AM, on the day')}</span></div>
    <div class="sp20"></div>
    ${r.asked ? `<div class="card mist"><div class="b6">Asked Ancy to take it${r.asked === 'tonight' ? ' tonight' : ''}.</div><div class="meta">You’ll see it here when she says yes.</div></div>`
      : `<div class="${r.who === 'Both' ? '' : 'btns'}"><button class="btn ${r.done ? 'white' : 'burnt'}" data-a="rtDoneClose|${r.id}">${r.done ? 'Not handled yet' : 'It’s handled today'}</button>${r.who === 'You' ? `<button class="btn white" data-a="rtAsk|${r.id}">Can you take this?</button>` : r.who === 'Ancy' ? `<button class="btn white" data-a="rtTake|${r.id}">I’ll take it</button>` : ''}</div>`}
    <button class="textlink" data-a="rtEdit|${r.id}">Edit routine</button>`;
  },
};
Object.assign(ACT, {
  rtDoneClose: id => { const r = S.routines.find(x => x.id === id); if (r) r.done = !r.done; closeSheet(); refresh(); if (r && r.done) toast(`${esc(r.name)}, done`); },
  rtAsk: id => { sheetSwap('handOver', { id }); },
  rtTake: id => { const r = S.routines.find(x => x.id === id); r.who = 'You'; closeSheet(); refresh(); toast(`${esc(r.name)} is yours now. Ancy knows`); },
  rtEdit: id => { sheetSwap('addRoutine', { id }); },
});

// "Can you take this?" Hand a routine over, for tonight or for good.
SHEETS.handOver = {
  render(p) {
    const r = S.routines.find(x => x.id === (p.id || 'r3')); if (!r) return ''; S._ho = S._ho || 'tonight';
    return `<div class="lab">Hand it over</div><h2 class="h2" style="margin-top:6px">Can you take this?</h2>
    <div class="w2-ho"><span class="gr">${i2('handover', 22)}</span><span class="grow"><div class="b6">${esc(r.name)}</div><div class="meta">${nums(`${r.rep} · ${r.time}`)}</div></span>${avatar('Ancy', 30)}</div>
    <div class="lab flab">Ask Ancy for</div><div class="chips">${[['tonight', 'Just tonight'], ['good', 'From now on']].map(([k, l]) => `<button class="chip ${S._ho === k ? 'on' : ''}" data-a="hoSet|${k}">${l}</button>`).join('')}</div>
    <div class="meta" style="margin-top:12px">${S._ho === 'tonight' ? 'It comes back to you tomorrow.' : 'Ancy owns it from noticing to done. It leaves your list.'}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="hoSend|${r.id}">Ask Ancy</button>`;
  },
};
Object.assign(ACT, {
  hoSet: k => { S._ho = k; resheet(); },
  hoSend: id => { const r = S.routines.find(x => x.id === id); r.asked = S._ho; closeSheet(); refresh(); toast(S._ho === 'tonight' ? 'Asked Ancy to take tonight’s walk' : 'Asked Ancy to take it from now on'); S._ho = null; },
});

// New or edit routine: name, one owner, how often, time.
let RT = null;
SHEETS.addRoutine = {
  full: true,
  render(p) {
    const ed = p.id && S.routines.find(x => x.id === p.id);
    if (!RT || RT._k !== p._k) RT = ed ? { name: ed.name, who: ed.who, rep: ed.rep === 'Every day' ? 'Every day' : ed.grp === 'month' ? 'Every month' : ed.grp === 'week' ? 'Every week' : 'Some days', days: new Set(ed.rep === 'Mon, Wed, Fri' ? [0, 2, 4] : [0, 1, 2, 3, 4, 5, 6]), time: ed.time || '9:00 AM', mins: ed.mins, id: ed.id, _k: p._k = p._k || Math.random() }
      : { name: '', who: 'You', rep: 'Every day', days: new Set([0, 1, 2, 3, 4, 5, 6]), time: '9:00 PM', mins: 15, _k: p._k = p._k || Math.random() };
    const someDays = RT.rep === 'Some days';
    return `<div class="topbar">${i1('routine')}<span class="stepper">${RT.id ? 'Edit routine' : 'New routine'}</span></div><h2 class="title">${RT.id ? esc(RT.name) : 'What needs doing?'}</h2>
    <div class="lab flab">Name</div><div class="field"><input id="rtname" data-in="rtin" value="${esc(RT.name)}" placeholder="Take out the recycling" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">Who owns it</div><div class="chips">${[['You', 'You'], ['Ancy', 'Ancy'], ['Both', 'Together']].map(([k, l]) => `<button class="chip ${RT.who === k ? 'on' : ''}" data-a="rtset|who|${k}">${l}</button>`).join('')}</div>
    <div class="meta" style="margin-top:10px">${RT.who === 'Both' ? 'For things you do side by side, like dinner.' : 'One owner notices it, plans it and sees it through.'}</div>
    <div class="lab flab">How often</div><div class="chips">${['Every day', 'Some days', 'Every week', 'Every month'].map(c => `<button class="chip ${RT.rep === c ? 'on' : ''}" data-a="rtset|rep|${c}">${c}</button>`).join('')}</div>
    ${someDays ? `<div style="display:flex;justify-content:space-between;margin-top:14px">${'MTWTFSS'.split('').map((d, i) => `<button data-a="rtday|${i}" class="w2-dayb ${RT.days.has(i) ? 'on' : ''}">${d}</button>`).join('')}</div>` : ''}
    <div class="drow" style="margin-top:6px"><span>Time</span><span class="v">${nums(RT.time)} ${i2('right', 18)}</span></div>
    <div class="drow"><span>Takes</span><span class="v">${nums(minsTxt(RT.mins))} ${i2('right', 18)}</span></div>
    <div class="drow"><span>Remind</span><span class="v">${RT.who === 'Both' ? 'Both of you' : RT.who === 'You' ? 'Just you' : 'Just Ancy'}, ${nums('10 min before')} ${i2('right', 18)}</span></div>
    <div class="meta" style="margin-top:12px">Shows on both calendars on the day.</div>
    <div class="sp24"></div><button class="btn burnt" data-a="rtsave">${RT.id ? 'Save changes' : 'Save routine'}</button>
    ${RT.id ? `<button class="textlink burnt" data-a="rtstop|${RT.id}">Stop this routine</button>` : ''}`;
  },
};
Object.assign(ACT, {
  rtin: v => { RT.name = v; },
  rtset: (k, v) => { RT[k] = v; resheet(); },
  rtday: i => { i = +i; RT.days.has(i) ? RT.days.delete(i) : RT.days.add(i); resheet(); },
  rtsave: () => {
    if (!RT.name.trim()) { toast('Name the routine first'); return; }
    const grp = RT.rep === 'Every month' ? 'month' : RT.rep === 'Every week' ? 'week' : 'day';
    const rep = RT.rep === 'Some days' ? [...RT.days].sort().map(i => ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][i]).join(', ') : RT.rep === 'Every week' ? 'Sundays' : RT.rep === 'Every month' ? 'On the 1st' : 'Every day';
    if (RT.id) { const r = S.routines.find(x => x.id === RT.id); Object.assign(r, { name: RT.name.trim(), who: RT.who, rep, grp }); }
    else S.routines.push({ id: 'r' + Date.now(), name: RT.name.trim(), rep, time: RT.time, mins: RT.mins, who: RT.who, done: false, grp });
    const nm = RT.name.trim(), w = RT.who; RT = null; closeSheet(true); go('routines', { back: 1 }); toast(`${esc(nm)} is ${w === 'You' ? 'yours' : w === 'Ancy' ? 'Ancy’s' : 'on for both of you'}`);
  },
  rtstop: id => { const i = S.routines.findIndex(x => x.id === id), r = S.routines[i]; S.routines.splice(i, 1); RT = null; closeSheet(true); refresh(); toast(`${esc(r.name)} stopped`, () => S.routines.splice(i, 0, r)); },
});

// Time bought on the bills that buy it (cook, house help).
const _subSheetW2 = SHEETS.subSheet.render;
SHEETS.subSheet.render = function (p) {
  let h = _subSheetW2.call(this, p); const b = (S.bills || []).find(x => x.id === p.id);
  if (b && TB[b.id]) { const [a, hrs] = tbTotal(); h = h.replace('<div class="sp20"></div>', `<div class="w2-tbc"><div class="lab">Time bought</div><div class="b6" style="font-size:18px;margin-top:4px">${nums(`About ${TB[b.id]} hours a month, back to you both.`)}</div><div class="meta">${nums(`With the ${b.id === 'u9' ? 'house help' : 'cook'}, ₹${fmt(a)} buys you ${hrs} hours.`)}</div></div><div class="sp20"></div>`); }
  return h;
};

// ---------- HABITS: one miss is fine, 66 days till it sticks, fresh starts ----------
const STICK = { h1: 59, h4: 48 }; // days kept, out of the 66 it takes on average (Lally)
const _habitsW2 = SCREENS.habits.render;
SCREENS.habits.render = function (p) {
  let h = _habitsW2.call(this, p);
  h = h.replace(/<div class="sec"><div class="sech"><span class="t">End of day[\s\S]*$/, `<div class="sec"><div class="rows">${door('go|moodDay|back=1', 'smile', 'End of day', 'How was today? Three good things')}</div></div>`);
  h = h.replace('<div class="t">2 rest days left</div><div class="s">Use one on an off day and the streak stays.</div>', '<div class="t">One miss is fine</div><div class="s">2 rest days left in October. The streak stays.</div>');
  return h;
};
const _habitW2 = SCREENS.habit.render;
SCREENS.habit.render = function (p) {
  let h = _habitW2.call(this, p); const k = STICK[p.id]; if (!k) return h;
  const ticks = svgTicks(Array.from({ length: 66 }, (_, i) => [i === 65 ? 26 : 20, i < k ? 'var(--good)' : i === 65 ? 'var(--ink)' : 'var(--ghost)']), 26);
  const blk = `<div class="sec">${sech('Till it sticks', nums(`${66 - k} days to go`))}<div style="margin-top:10px">${ticks}</div>
    <div class="ticks"><span>${nums('Day 1')}</span><span>${nums('Day 66')}</span></div>
    <div class="meta" style="margin-top:8px">${nums(`${k} of 66 days kept. Habits take about 66 days to feel automatic. One miss won’t undo it.`)}</div></div>`;
  return h.replace('<div class="sec"><div class="sech"><span class="t">This week', blk + '<div class="sec"><div class="sech"><span class="t">This week');
};
const _addHabitW2 = SHEETS.addHabit.render;
SHEETS.addHabit.render = function (p) {
  let h = _addHabitW2.call(this, p);
  const starts = `<div class="lab flab">Starts</div><div class="chips">${['Tomorrow', 'Mon 26 Oct', 'Sun 1 Nov'].map(c => `<button class="chip ${S.habStart === c ? 'on' : ''}" data-a="habStart|${c}">${nums(c)}</button>`).join('')}</div>
    <div class="meta" style="margin-top:10px">A Monday or the 1st makes a good fresh start.</div>`;
  h = h.replace(/<div class="meta" style="margin-top:12px">[^<]*(<span[^>]*>[^<]*<\/span>[^<]*)*<\/div>\s*<div class="sp24"><\/div><button class="btn burnt" data-a="hbsave">/, `${starts}<div class="sp24"></div><button class="btn burnt" data-a="hbsave">`);
  return h;
};
ACT.habStart = c => { S.habStart = c; resheet(); };
const _hbsave = ACT.hbsave;
ACT.hbsave = () => { const st = S.habStart; _hbsave(); const t = document.querySelector('#toast'); if (t && HB === null) setTimeout(() => toast(`Starts ${st === 'Tomorrow' ? 'tomorrow' : st}`), 30); };

// ---------- MORE ----------
// More's nudge (Ancy, 24 Nov): one card at a time, money first, then dates, then the rest. Later hides it till
// tomorrow and shows the next one. Everything here is on the bell page too.
function moreNudge() {
  const k1 = S.cards.find(c => c.id === 'k1'), d5 = S.docs.find(d => d.id === 'd5'), d1 = S.docs.find(d => d.id === 'd1');
  const fromAncy = openTodos().filter(t => t.by === 'Ancy'), skip = S.nudgeSkip || (S.nudgeSkip = new Set());
  const all = [
    k1 && !k1.checked && { id: 'stmt', lab: 'Statement check', t: 'HDFC Regalia’s statement is in.', s: `Cove has ₹${fmt(k1.lastStmt)} for it. Does it match?`, go: 'sheet|stmtCheck|k1', btn: 'Check it' },
    d5 && d5.soon && { id: 'd5', lab: 'Renews soon', t: `Car insurance renews in ${d5.due} days.`, s: 'Add the new policy once ACKO sends it.', go: 'go|doc|id=d5', btn: 'Open it' },
    d1 && d1.soon && { id: 'd1', lab: 'Runs out', t: 'Ancy’s passport runs out on 4 Mar 2027.', s: 'Start the renewal early. Trips need it.', go: 'go|doc|id=d1', btn: 'Open it' },
    fromAncy.length && { id: 'todo', lab: 'From Ancy', t: `Ancy added ${fromAncy.length} to-do${fromAncy.length > 1 ? 's' : ''}.`, s: fromAncy.map(t => t.text).slice(0, 2).join(', '), go: 'go|todo|back=1', btn: 'See them' },
    S.mood === null && { id: 'mood', lab: 'Tonight', t: 'How was today?', s: 'One tap. Ancy sees it too.', go: 'go|moodDay|back=1', btn: 'Tell Cove' },
  ].filter(Boolean), live = all.filter(n => !skip.has(n.id)), n = live[0];
  if (!n) return '';
  return `<div class="card w2-nudge"><div class="between"><span class="lab">${n.lab}</span>${live.length > 1 ? `<span class="lab m" style="letter-spacing:0">${nums(`+${live.length - 1} more`)}</span>` : ''}</div><div class="b6" style="font-size:18px;margin-top:4px">${nums(esc(n.t))}</div><div class="meta">${nums(esc(n.s))}</div>
    <div class="hc-acts"><button class="btn burnt sm" data-a="${n.go}">${n.btn}</button><button class="btn sm line" data-a="nudgeLater|${n.id}">Later</button></div></div>`;
}
ACT.nudgeLater = id => { (S.nudgeSkip || (S.nudgeSkip = new Set())).add(id); if (id === 'stmt') S.cards[0].checked = 'later'; refresh(); toast('Back tomorrow', () => { S.nudgeSkip.delete(id); if (id === 'stmt') S.cards[0].checked = false; }); };
SCREENS.more = {
  tab: 'more',
  render() {
    const open = openTodos().length, soon = S.docs.filter(d => d.soon).sort((a, b) => a.due - b.due), k1 = S.cards.find(c => c.id === 'k1');
    return `<div class="hdr"><div><h1 class="h1">More</h1></div>${meBtn()}</div>
    ${S.scn !== 'dayone' ? moreNudge() : ''}
    <div class="cards2 w2-doors" style="margin-top:16px">
      ${doorCard('go|todo|back=1', 'tasks', 'To-do lists', open ? `${open} open` : 'All done', 'todo')}
      ${doorCard('go|moodDay|back=1', 'smile', 'Mood', S.mood === null ? 'How was today?' : 'Today is saved', 'mood')}
      ${doorCard('go|docs|back=1', 'folder', 'Documents', S.docs.length ? `${S.docs.length} papers${soon.length ? ` · ${soon.length} due` : ''}` : 'Keep your papers in one place', 'docs')}
      ${doorCard('go|accounts|back=1', 'card', 'Accounts and cards', `${S.cards.length} cards · 2 accounts`, 'accounts')}
    </div>
    <div class="sec"><div class="rows">${door('go|profile', 'user', 'Profile and settings', 'The Nest, privacy, reminders')}</div></div>`;
  },
};
// More doors as four white cards (Ancy, 24 Nov: "can these be 4 cards?"): icon box, chevron, name, one line.
// Primary icon style where one exists (Ancy, 24 Nov), the same 40px icons as the Money tiles.
function doorCard(act, icon, title, sub, prim) { return `<button class="card w2-door" data-a="${act}"><span class="between">${prim ? i1(prim, 40) : `<span class="w2-ib">${i2(icon, 20)}</span>`}${i2('right', 16)}</span><span class="b6 w2-dt">${title}</span><span class="meta">${nums(sub)}</span></button>`; }
ACT.stmtLater = () => { S.cards[0].checked = 'later'; refresh(); toast('Cove asks again tomorrow'); };

// ---------- MOOD: End of day, then the week ----------
SCREENS.moodDay = {
  tab: 'more', family: 'mood',
  render(p) {
    const moods = ['Low', 'Meh', 'Okay', 'Good', 'Great'], mc = ['#C75A55', '#C9846A', '#C2AE84', '#56933A', '#647F22'];
    const face = i => `<svg width="30" height="30" viewBox="0 0 30 30" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><path d="${['M9 21C11.5 17.5 18.5 17.5 21 21', 'M9 20C12 18.5 18 18.5 21 20', 'M9 19H21', 'M9 17C12 21 18 21 21 17', 'M8 16C11 23 19 23 22 16Z'][i]}"/></svg>`;
    const you = [3, 2, 4, 3, 1, 3, S.mood], ancy = [2, 3, 4, 4, 2, 3, 3];
    const dots = (who, arr) => `<div class="w2-mrow"><span class="b6" style="display:flex;gap:8px;align-items:center">${avatar(who, 22)}${who}</span>${arr.map((m, i) => `<i style="background:${m === null || m === undefined ? 'transparent' : mc[m]};${m === null || m === undefined ? 'box-shadow:inset 0 0 0 1px var(--ghost)' : ''}"></i>`).join('')}</div>`;
    return `${p && p.back ? backBar() : ''}<div class="hdr"><div><h1 class="h1">Mood</h1><div class="sub">${nums('Wed 21 Oct')}</div></div>${avatar('Both', 30)}</div>
    <div class="between"><span class="lab">How was today?</span><span class="meta" id="eodsave" style="display:flex;gap:4px;align-items:center">${eodSaved()}</span></div>
    <div class="mood" style="margin-top:12px">${moods.map((m, i) => `<button class="${S.mood === i ? 'on' : ''}" data-a="mood|${i}"><span class="face" style="${S.mood === i ? `background:${mc[i]};border-color:${mc[i]};color:#fff` : ''}">${face(i)}</span>${m}</button>`).join('')}</div>
    <div style="margin-top:14px">${svgTicks(Array.from({ length: 70 }, (_, i) => [i % 14 === 0 ? 24 : 18, S.mood === null ? 'var(--ghost)' : i < (S.mood + 1) * 14 ? mc[Math.floor(i / 14)] : 'var(--ghost)']), 24, 353, 1.2)}</div>
    <div class="chips nowrap w2-fade" style="margin-top:14px">${['Calm', 'Grateful', 'Motivated', 'Tired', 'Loved', 'Stressed', 'Anxious', 'Proud'].map(f => `<button class="chip ${S.feels.has(f) ? 'inkon' : ''}" data-a="feel|${f}">${f}</button>`).join('')}</div>
    <div class="meta" style="display:flex;gap:6px;align-items:center;margin-top:14px">${avatar('Ancy', 20)}Ancy felt calm and grateful today.</div>
    <div class="lab flab" style="margin-top:22px">Today in a line</div><div class="field" style="border-color:var(--line)"><input id="dline" data-in="dline" value="${esc(S.dayLine)}" placeholder="Start writing" style="font-size:16px" autocomplete="off"><span class="gr">${i2('image', 20)}</span><span class="gr">${i2('mic', 20)}</span></div>
    <div class="lab flab">Three good things</div>${[0, 1, 2].map(i => `<div class="field" style="border-color:var(--line)"><span class="m gr" style="font-size:14px">${i + 1}</span><input id="good${i}" data-in="good|${i}" value="${esc(S.goods[i])}" placeholder="Add one" style="font-size:16px" autocomplete="off"></div>`).join('')}
    <div class="sec">${sech('This week', 'Mostly good')}
      <div class="w2-mrow w2-mhead"><span></span>${'TFSSMTW'.split('').map((d, i) => `<span class="lab" style="${i === 6 ? 'color:var(--burnt)' : ''}">${d}</span>`).join('')}</div>
      ${dots('You', you)}${dots('Ancy', ancy)}</div>
    ${linkTo('Mood insights', 'go|mood')}
    <div class="meta" style="margin-top:10px">Only you two see this.</div>`;
  },
};

// ---------- DOCUMENTS ----------
const seesTxt = s => s === 'Both' ? 'Both of you' : s === 'You' ? 'Only you' : 'Only Ancy';
const docRow = d => `<button class="row" data-a="go|doc|id=${d.id}"><span class="gr">${i2('doc', 20)}</span><span class="grow"><div class="t">${esc(d.name)}</div><div class="s">${nums([d.ends ? (d.soon === 'Ends' ? 'Ends ' : d.soon === 'Renews' ? 'Renews ' : 'Valid till ') + d.ends : '', seesTxt(d.sees)].filter(Boolean).join(' · '))}</div></span>${d.sees !== 'Both' ? `<span class="gr">${i2('lock', 18)}</span>` : ''}${chev()}</button>`;
SCREENS.docs = {
  tab: 'more', family: 'docs',
  render() {
    const soon = S.docs.filter(d => d.soon).sort((a, b) => a.due - b.due);
    if (!S.docs.length) return `${backBar()}<h1 class="h1">Documents</h1><div class="sp24"></div>${placeholder(140)}<div class="sp20"></div><h2 class="h2" style="text-align:center">Your papers, safe in one place</h2><div class="meta" style="text-align:center;margin-top:6px">IDs, policies, warranties. Locked, and you pick who sees each one.</div><div class="sp24"></div><button class="btn burnt" data-a="sheet|addDoc">Add your first paper</button>`;
    return `${backBar(`<button class="iconbtn burnt" data-a="sheet|addDoc" aria-label="Add a paper">${i2('btnplus', 14)}</button>`)}
    <h1 class="h1">Documents</h1><div class="sub">${nums(`${S.docs.length} papers`)} · locked</div>
    <div class="sec">${sech('Coming up', nums(String(soon.length)))}<div class="rows">${soon.map(d => `<button class="row" data-a="go|doc|id=${d.id}"><span class="w2-due m ${d.due < 40 ? 'burnt' : ''}">${d.ends.split(' ').slice(0, 2).join(' ')}</span><span class="grow"><div class="t">${esc(d.name)}</div><div class="s">${d.id === 'd1' ? nums('Runs out 4 Mar 2027. Renew it now.') : d.soon === 'Renews' ? nums(`Renews in ${d.due} days. Cove reminds you both.`) : nums(`Ends in ${d.due} days.`)}</div></span>${chev()}</button>`).join('')}</div></div>
    <div class="sec">${sech('Folders', 'Edit', 'toast|Rename, reorder or add a folder')}${(() => { // Folders as tiles (Ancy, 24 Nov: "like Google folders, folder details and things inside it"): a folder
      // with its papers peeking out, then the name, the count and the first papers inside. A burnt tag when one is due.
      const art = (n, due) => { let ps = ''; for (let i = 0; i < Math.min(n, 3); i++) ps += `<g transform="rotate(${-5 + i * 5} ${76 + i * 6} 40)"><rect x="${40 + i * 7}" y="${16 + i * 4}" width="72" height="48" rx="3" fill="#fff" stroke="#1A1A1A" stroke-width="1.4"/><path d="M${48 + i * 7} ${27 + i * 4}H${80 + i * 7}M${48 + i * 7} ${34 + i * 4}H${98 + i * 7}" stroke="#BEBEBB" stroke-width="1.4" stroke-linecap="round"/></g>`;
        return `<svg width="100%" height="88" viewBox="0 0 160 88" preserveAspectRatio="xMidYMax meet" aria-hidden="true"><path d="M22 14H52L60 22H138C141.3 22 144 24.7 144 28V88H16V20C16 16.7 18.7 14 22 14Z" fill="#DADAD7" stroke="#1A1A1A" stroke-width="1.6" stroke-linejoin="round"/>${ps}<path d="M16 48C16 44.7 18.7 42 22 42H138C141.3 42 144 44.7 144 48V88H16V48Z" fill="#EFEFED" stroke="#1A1A1A" stroke-width="1.6" stroke-linejoin="round"/>${due ? '<rect x="28" y="54" width="22" height="6" rx="3" fill="#B3430F"/>' : ''}</svg>`; };
      return `<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-top:10px">${S.folders.map(f => { const l = S.docs.filter(d => d.f === f), mine = l.filter(d => d.sees !== 'Both').length, due = l.filter(d => d.soon).length;
        return `<button class="card" data-a="go|folder|f=${f}" style="padding:0;overflow:hidden;text-align:left;display:flex;flex-direction:column"><span style="display:block;background:var(--mist);padding:10px 8px 0">${art(l.length, due)}</span>
          <span style="display:block;padding:12px 14px 14px"><span style="display:flex;justify-content:space-between;align-items:center;gap:6px"><span class="b6">${f}</span>${due ? `<span class="m burnt" style="font-size:11px">${nums(due + ' due')}</span>` : ''}</span>
          <span class="meta" style="display:block;font-size:12px">${l.length ? nums(`${l.length} ${l.length === 1 ? 'paper' : 'papers'}`) + (mine ? nums(` · ${mine} private`) : '') : 'Empty'}</span>
          ${l.length ? `<span style="display:block;margin-top:8px;border-top:1px solid var(--line);padding-top:8px">${l.slice(0, 2).map(d => `<span style="display:block;font-size:12px;line-height:18px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;color:var(--graphite)">${esc(d.name)}</span>`).join('')}${l.length > 2 ? `<span class="meta" style="display:block;font-size:11px">${nums('+' + (l.length - 2) + ' more')}</span>` : ''}</span>` : ''}</span></button>`; }).join('')}</div></div>`; })()}
    <div class="meta" style="margin-top:14px">Locked with your phone’s lock. You pick who sees each paper.</div>`;
  },
};
SCREENS.folder = {
  tab: 'more', family: 'docs',
  render(p) {
    const l = S.docs.filter(d => d.f === p.f);
    return `${backBar(`<button class="pillbtn" data-a="toast|Rename this folder">Rename</button>`)}
    <h1 class="h1">${esc(p.f)}</h1><div class="sub">${nums(`${l.length} ${l.length === 1 ? 'paper' : 'papers'}`)}</div>
    <div class="sec"><div class="rows">${l.map(docRow).join('')}</div></div>
    <button class="btn white" style="margin-top:18px" data-a="sheet|addDoc|f=${esc(p.f)}">Add to ${esc(p.f)}</button>`;
  },
};
SCREENS.doc = {
  tab: 'more', family: 'docs',
  render(p) {
    const d = S.docs.find(x => x.id === p.id); if (!d) return `${backBar()}<h1 class="h1">Deleted</h1>`;
    const det = [['Insurer', d.by || ''], ['Policy number', d.id === 'd5' ? 'Ends in 4417' : ''], ['Covers', d.id === 'd5' ? 'Hyundai i20' : ''], [d.soon === 'Ends' ? 'Ends on' : 'Renews on', d.ends || ''], ['Remind me', d.ends ? '2 weeks before' : ''], ['Who sees it', seesTxt(d.sees)], ['Folder', d.f]].filter(([k, v]) => d.id === 'd5' || ['Who sees it', 'Folder', 'Renews on', 'Ends on', 'Remind me'].includes(k));
    return `${backBar(`<button class="pillbtn" data-a="toast|Edit the details">Edit</button>`)}
    <h1 class="h1">${esc(d.name)}</h1><div class="sub">${esc(d.f)}${d.added ? nums(' · added by you, ' + d.added) : ''}</div>
    <button class="w2-file" data-a="toast|Opens the PDF">${i2('doc', 28)}<span class="b6">${d.pages ? nums(`Policy PDF · ${d.pages} pages`) : 'Photo'}</span><span class="meta">Tap to open</span></button>
    ${d.soon ? `<div class="between" style="margin-top:22px"><span class="lab">${d.soon === 'Ends' ? 'Ends' : d.soon === 'Renews' ? 'Renews' : 'Runs out'}</span><span class="lab ${d.due < 40 ? 'burnt' : ''}">${nums(`In ${d.due} days`)}</span></div>
      <div class="w2-date m">${d.ends.split(' ').slice(0, 2).join(' ')}</div><div class="meta">${d.soon === 'Renews' ? 'Renew it, then add the new policy here. The old one stays in History.' : d.soon === 'Ends' ? 'Anything wrong with it? Claim before then.' : 'Passports take a few weeks. Start now.'}</div>` : ''}
    <div class="sec">${sech('Details', 'Edit anytime')}${det.map(([k, v]) => `<div class="drow"><span>${k}</span><span class="v ${v ? '' : 'add'}">${v ? nums(v) : 'Add'} ${i2('right', 18)}</span></div>`).join('')}</div>
    ${d.soon === 'Renews' ? `<div class="sp20"></div><button class="btn burnt" data-a="sheet|addDoc|f=${esc(d.f)}">Add the new policy</button>` : ''}
    <button class="textlink burnt" data-a="docDel|${d.id}">Delete this paper</button>`;
  },
};
ACT.docDel = id => { const i = S.docs.findIndex(x => x.id === id), d = S.docs[i]; S.docs.splice(i, 1); back(); toast(`${esc(d.name)} deleted`, () => S.docs.splice(i, 0, d)); };
let DC = null;
SHEETS.addDoc = {
  full: true,
  render(p) {
    if (!DC || DC._k !== p._k) DC = { name: '', f: p.f || 'Insurance', sees: 'Both', file: false, _k: p._k = p._k || Math.random() };
    return `<div class="topbar">${i1('document')}<span class="stepper">New paper</span></div><h2 class="title">Add a paper</h2><div class="line">A photo or a PDF, and the few details you’d look for.</div>
    <div class="picker-tiles two" style="margin-top:16px"><button class="tile ${DC.file === 'photo' ? 'w2-picked' : ''}" data-a="dcset|file|photo">${i2('camera', 26)}<span>Take a photo</span></button><button class="tile ${DC.file === 'pdf' ? 'w2-picked' : ''}" data-a="dcset|file|pdf">${i2('doc', 26)}<span>Pick a file</span></button></div>
    <div class="lab flab">Name</div><div class="field"><input id="dcname" data-in="dcin" value="${esc(DC.name)}" placeholder="Car insurance, 2027" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">Folder</div><div class="chips nowrap">${S.folders.map(f => `<button class="chip ${DC.f === f ? 'on' : ''}" data-a="dcset|f|${f}">${f}</button>`).join('')}</div>
    <div class="drow" style="margin-top:6px"><span>Runs out on</span><span class="v add">Add ${i2('right', 18)}</span></div>
    <div class="lab flab">Who sees it</div><div class="chips">${[['Both', 'Both of you'], ['You', 'Just you']].map(([k, l]) => `<button class="chip ${DC.sees === k ? 'on' : ''}" data-a="dcset|sees|${k}">${l}</button>`).join('')}</div>
    <div class="meta" style="margin-top:12px;display:flex;gap:6px;align-items:flex-start"><span class="gr">${i2('lock', 16)}</span>Locked with your phone’s lock. Add a date and Cove reminds ${DC.sees === 'Both' ? 'you both' : 'you'} before it runs out.</div>
    <div class="sp24"></div><button class="btn burnt" data-a="dcsave">Save paper</button>`;
  },
};
Object.assign(ACT, {
  dcin: v => { DC.name = v; },
  dcset: (k, v) => { DC[k] = v; resheet(); },
  dcsave: () => { if (!DC.name.trim()) { toast('Name the paper first'); return; } S.docs.push({ id: 'd' + Date.now(), name: DC.name.trim(), f: DC.f, who: 'You', sees: DC.sees }); const f = DC.f; DC = null; closeSheet(true); go('folder', { f }); toast('Saved and locked'); },
});

// ---------- ACCOUNTS AND CARDS (small) ----------
// Auto-debits from each account: loans on auto-debit, bills and subs on autopay, SIPs on auto. Card EMIs ride on the card bill.
function autoDebits(acct) {
  if (acct === '2290') return activeEmis().filter(e => e.who === 'Ancy' && e.how === 'auto').map(e => ({ name: e.name, line: e.lender, amt: e.amt, due: e.due }));
  return activeEmis().filter(e => e.who === 'You' && e.how === 'auto').map(e => ({ name: e.name, line: e.lender, amt: e.amt, due: e.due }))
    .concat(S.subs.concat(S.bills).filter(u => u.how === 'auto' && !u.yearly).map(u => ({ name: u.name, line: S.subs.includes(u) ? 'Subscription' : 'Bill', amt: u.amt, due: u.due })))
    .concat(S.goals.filter(g => g.how === 'Auto').map(g => ({ name: g.name, line: 'SIP', amt: g.sip, due: 25 }))).sort((a, b) => a.due - b.due);
}
const cardCycle = c => { const sp = c.spendKey ? S.spends.filter(s => s.pay === c.spendKey && s.day > c.stmt - 1 - 0 && s.day >= (c.stmt < S.day ? c.stmt + 1 : 1)) : [], em = activeEmis().filter(e => c.emis.includes(e.id)); return { sp, em, total: sp.reduce((a, s) => a + s.amt, 0) + em.reduce((a, e) => a + e.amt, 0) }; };
const nextStmt = c => c.stmt > S.day ? `${c.stmt} Oct` : `${c.stmt} Nov`, payBy = c => c.pay > c.stmt ? `${c.pay} ${c.stmt > S.day ? 'Oct' : 'Nov'}` : `${c.pay} ${c.stmt > S.day ? 'Nov' : 'Dec'}`;
SCREENS.accounts = {
  tab: 'more', family: 'accounts',
  render() {
    const a1 = autoDebits('7781'), t1 = a1.reduce((a, x) => a + x.amt, 0), a2 = autoDebits('2290'), t2 = a2.reduce((a, x) => a + x.amt, 0);
    return `${backBar(`<button class="iconbtn burnt" data-a="toast|Add a card or an account" aria-label="Add">${i2('btnplus', 14)}</button>`)}
    <h1 class="h1">Accounts and cards</h1><div class="sub">Only what Cove needs. Never your bank login.</div>
    <div class="sp16"></div><div class="between"><span class="lab">Keep in Bank ••7781</span><span class="lab">${nums('For November')}</span></div>
    <div class="big" style="margin-top:6px"><span class="r">₹</span>${fmt(t1)}</div>
    <div class="meta" style="margin-top:4px">${nums(`${a1.length} auto-debits. Your salary lands on 1 Nov, so you’re covered.`)}</div>
    ${(() => { // Accounts as passbooks, cards as cards (Ancy, 24 Nov). A passbook: a spine, the bank and owner on top,
      // ruled lines with what goes out next month (date, what, amount), and what to keep in it at the foot.
      const book = (id, who, list, tot) => { const rows = list.slice().sort((x, y) => x.due - y.due);
        return `<button data-a="go|bank|id=${id}" style="display:flex;width:100%;text-align:left;background:#FBFAF7;border:1px solid var(--line);border-radius:6px 14px 14px 6px;overflow:hidden;margin-top:10px"><span style="width:10px;flex:none;background:var(--ink)"></span><span style="flex:1;min-width:0;padding:14px 14px 12px">
          <span class="between"><span><span class="b6" style="display:block">${nums(`Bank ••${id}`)}</span><span class="meta" style="font-size:12px">${who} · savings account</span></span>${avatar(who === 'Yours' ? 'You' : 'Ancy', 26)}</span>
          <span style="display:grid;grid-template-columns:44px 1fr auto;gap:0 10px;margin-top:12px;font-size:12px"><span class="lab" style="font-size:10px;padding-bottom:4px;border-bottom:1px solid var(--ink)">Date</span><span class="lab" style="font-size:10px;padding-bottom:4px;border-bottom:1px solid var(--ink)">Goes out</span><span class="lab" style="font-size:10px;padding-bottom:4px;border-bottom:1px solid var(--ink);text-align:right">Debit</span>
          ${rows.slice(0, 4).map(r => `<span class="m gr" style="padding:7px 0;border-bottom:1px solid var(--line)">${nums(`${r.due} Nov`)}</span><span style="padding:7px 0;border-bottom:1px solid var(--line);white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(r.name)}</span><span class="m" style="padding:7px 0;border-bottom:1px solid var(--line);text-align:right">${nums('₹' + fmt(r.amt))}</span>`).join('')}</span>
          <span class="between" style="margin-top:10px"><span class="meta" style="font-size:12px">${rows.length > 4 ? nums(`+${rows.length - 4} more auto-debits`) : nums(`${rows.length} auto-debit${rows.length === 1 ? '' : 's'}`)}</span><span style="font-size:12px">Keep <b class="m">${nums('₹' + fmt(tot))}</b></span></span></span></button>`; };
      const L4 = { k1: '4821', k2: '1009', k3: '7342', k4: '5518', k5: '2207', k6: '6631' };
      const card = c => { const cy = cardCycle(c), bg = c.who === 'You' ? '#161616' : '#4A4A48';
        return `<button data-a="go|card|id=${c.id}" style="flex:none;width:272px;height:170px;border-radius:16px;background:${bg};color:#fff;padding:16px 16px 14px;display:flex;flex-direction:column;text-align:left;scroll-snap-align:start;position:relative;overflow:hidden">
          <i style="position:absolute;right:-40px;top:-60px;width:180px;height:180px;border-radius:50%;background:rgba(255,255,255,.06)"></i>
          <span class="between" style="position:relative"><span class="b6" style="color:#fff">${esc(c.name)}</span>${avatar(c.who, 24)}</span>
          <span style="display:flex;align-items:center;gap:12px;margin-top:14px;position:relative"><span style="width:32px;height:24px;border-radius:5px;background:#B3430F;opacity:.95;display:block"></span><span class="m" style="font-size:14px;letter-spacing:.08em;color:rgba(255,255,255,.85)">•••• •••• ${L4[c.id] || '0000'}</span></span>
          <span style="margin-top:auto;display:flex;justify-content:space-between;align-items:flex-end;position:relative"><span><span style="display:block;font-size:10px;letter-spacing:.08em;text-transform:uppercase;color:rgba(255,255,255,.6)">This cycle</span><span class="m" style="font-size:20px">${cy.total ? nums('₹' + fmt(cy.total)) : 'Nothing yet'}</span></span>
          <span style="text-align:right"><span style="display:block;font-size:10px;letter-spacing:.08em;text-transform:uppercase;color:rgba(255,255,255,.6)">Statement · Pay by</span><span class="m" style="font-size:13px">${nums(`${nextStmt(c)} · ${payBy(c)}`)}</span></span></span></button>`; };
      return `<div class="sec">${sech('Accounts', '2')}${book('7781', 'Yours', a1, t1)}${book('2290', 'Ancy’s', a2, t2)}</div>
      <div class="sec">${sech('Cards', nums(String(S.cards.length)))}<div style="display:flex;gap:10px;overflow-x:auto;scroll-snap-type:x mandatory;scroll-padding:0 24px;margin:10px -24px 0;padding:0 24px 6px;scrollbar-width:none">${S.cards.map(card).join('')}</div>`; })()}
      <div class="meta" style="margin-top:10px">Amounts so far this cycle, from the spends and EMIs in Cove.</div></div>
    <div class="meta" style="margin-top:18px">Nickname and last 4 only. Cove never connects to your bank.</div>`;
  },
};
SCREENS.card = {
  tab: 'more', family: 'accounts',
  render(p) {
    const c = S.cards.find(x => x.id === (p.id || 'k1')), cy = cardCycle(c), daysTo = c.stmt > S.day ? c.stmt - S.day : 31 - S.day + c.stmt;
    return `${backBar(`<button class="pillbtn" data-a="toast|Edit the card">Edit</button>`)}
    <h1 class="h1">${esc(c.name)}</h1><div class="sub">${c.who === 'You' ? 'Your card' : 'Ancy’s card'} · ${nums(`statement on the ${c.stmt}th`)}</div>
    <div class="between" style="margin-top:22px"><span class="lab">Next statement</span><span class="lab">${nums(`Pay by ${payBy(c)}`)}</span></div>
    <div class="w2-date m">${nextStmt(c)}</div><div class="meta">${nums(`In ${daysTo} days.`)}</div>
    ${c.lastStmt && c.checked !== true ? `<div class="card" style="margin-top:20px"><div class="lab">Statement check</div><div class="b6" style="font-size:18px;margin-top:4px">${nums(`The ${c.stmt} Oct statement is in.`)}</div><div class="meta">${nums(`Cove has ₹${fmt(c.lastStmt)} for it. Does it match?`)}</div><div class="hc-acts"><button class="btn burnt sm" data-a="sheet|stmtCheck|${c.id}">Check it</button></div></div>` : c.checked === true ? `<div class="meta good-ink" style="margin-top:14px;display:flex;gap:6px;align-items:center">${i2('check', 16)}${nums(`${c.stmt} Oct statement matched`)}</div>` : ''}
    <div class="sec">${sech('On it so far', mny(cy.total))}<div class="rows">
      ${cy.em.map(e => `<button class="row" data-a="go|emi|${e.id}"><span class="grow"><div class="t">${esc(e.name)}</div><div class="s">${nums(`EMI · ${e.left} left`)}</div></span><span class="a">${mny(e.amt)}</span></button>`).join('')}
      ${cy.sp.slice().sort((a, b) => b.day - a.day).map(s => `<button class="row" data-a="go|spend|${s.id}"><span class="grow"><div class="t">${esc(s.name)}</div><div class="s">${nums(`${s.cat} · ${s.day} Oct · ${s.who}`)}</div></span><span class="a">${mny(s.amt)}</span></button>`).join('')}</div></div>
    <div class="meta" style="margin-top:14px">Card EMIs are paid with the card bill. Pay the bill, then tick it.</div>`;
  },
};
SHEETS.stmtCheck = {
  render(p) {
    const c = S.cards.find(x => x.id === (p.id || 'k1')); if (!c) return '';
    return `<div class="lab">Statement check</div><h2 class="h2" style="margin-top:6px">${esc(c.name)}, ${nums(c.stmt + ' Oct')}</h2>
    <div class="between" style="margin-top:18px"><span class="lab">In Cove</span><span class="lab">${nums('13 Sep to 12 Oct')}</span></div>
    <div class="big" style="margin-top:6px"><span class="r">₹</span>${fmt(c.lastStmt)}</div>
    <div class="meta">${nums(`${c.lastN} spends and ${c.emis.length} EMIs.`)}</div>
    <div class="meta" style="margin-top:14px;font-size:16px;color:var(--ink)">Open your statement. Same total?</div>
    <div class="sp20"></div><div class="btns"><button class="btn burnt" data-a="stmtOk|${c.id}">It matches</button><button class="btn white" data-a="stmtOff|${c.id}">Something’s off</button></div>
    <div class="meta" style="margin-top:12px">Off? Add what Cove is missing. Nothing changes on its own.</div>`;
  },
};
Object.assign(ACT, {
  stmtOk: id => { const c = S.cards.find(x => x.id === id); c.checked = true; closeSheet(); refresh(); toast('Matched. See you next month'); },
  stmtOff: () => { closeSheet(); setTimeout(() => sheet('addSpend', {}), 220); },
});
SCREENS.bank = {
  tab: 'more', family: 'accounts',
  render(p) {
    const id = p.id || '7781', a = autoDebits(id), t = a.reduce((s, x) => s + x.amt, 0), yours = id === '7781';
    return `${backBar(`<button class="pillbtn" data-a="toast|Edit the account">Edit</button>`)}
    <h1 class="h1">Bank ••${id}</h1><div class="sub">${yours ? 'Yours' : 'Ancy’s'} · salary lands here on the 1st</div>
    <div class="between" style="margin-top:22px"><span class="lab">Keep in here</span><span class="lab">${nums('By 1 Nov')}</span></div>
    <div class="big" style="margin-top:6px"><span class="r">₹</span>${fmt(t)}</div><div class="meta">${nums(`for ${a.length} auto-debit${a.length === 1 ? '' : 's'} in November`)}</div>
    <div class="sp16"></div>${billsCal({ items: a.map(x => ({ paid: true, amt: x.amt, name: x.name, due: x.due })), days: 30, offset: 6, today: 0 }).replace(/<div class="between ck-foot">[\s\S]*?<\/div><\/div>$/, '</div>')}<div class="meta" style="margin-top:8px">Dark days: money leaves this account.</div>
    <div class="sec">${sech('Auto-debits', mny(t))}<div class="rows">${a.map(x => `<div class="row"><span class="m w2-rtime">${x.due}<span class="lab">Nov</span></span><span class="grow"><div class="t">${esc(x.name)}</div><div class="s">${esc(x.line)}</div></span><span class="a">${mny(x.amt)}</span></div>`).join('')}</div></div>
    <div class="meta" style="margin-top:14px">Cove can’t see the balance. It reminds you to top up on the 28th.</div>`;
  },
};

// ---------- PROFILE AND SETTINGS (from your photo) ----------
SCREENS.profile = {
  tab: 'more', family: 'profile',
  render() {
    const r = (ic, t, s, a) => door(a || `toast|${t}`, ic, t, s);
    return `${backBar()}
    <div class="w2-me">${avatar('You', 72)}<div><h1 class="h1">Saba</h1><div class="sub">${nums('In The Nest with Ancy since Jun 2026')}</div></div></div>
    <div class="sec">${sech('You')}<div class="rows">${r('user', 'Your profile', 'Name, photo, phone')}${r('bell', 'Reminders', 'Quiet from 10 PM to 7 AM')}</div></div>
    <div class="sec">${sech('The Nest')}<div class="rows">${r('home', 'The Nest', 'You and Ancy · invite by link or QR')}${r('shield', 'Privacy', 'What Ancy sees, paper by paper')}</div></div>
    <div class="sec">${sech('Money and time')}<div class="rows">${r('tag', 'Categories', 'For spends and bills')}${r('calendar', 'Month', 'Starts on the 1st')}</div></div>
    <div class="sec">${sech('Your data')}<div class="rows">${r('download', 'Export', 'Spends, bills and papers, as a file')}</div>
      <button class="textlink burnt" style="text-align:left" data-a="toast|Asks twice before anything goes">Delete everything</button></div>
    <div class="meta" style="margin-top:10px">You add everything yourself. Cove never reads your bank, SMS or email.</div>`;
  },
};
