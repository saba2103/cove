// ================= TIME DATA =================
function seedTime() {
  const P = (id, day, time, end, name, who, kind, extra = {}) => ({ id, day, time, end, name, who, kind, ...extra });
  return {
    plans: [
      P('p1', 19, '10 AM', '', 'Plumber visit', 'You', 'plan'),
      P('p2', 21, '11 AM', '', 'Grocery run, Namdhari’s', 'You', 'plan'),
      P('p3', 21, '1 PM', '', 'Lunch with Meera', 'Ancy', 'plan'),
      P('p4', 21, '4 PM', '', 'Diwali shopping, Commercial Street', 'Ancy', 'plan'),
      P('p5', 21, '7 PM', '7:30', 'Call with Amma', 'Both', 'plan', { mins: 30, h: 19 }),
      P('p6', 22, '5:30 PM', '', 'Lyla and Cabo, vet', 'You', 'plan'),
      P('p7', 23, '8 PM', '', 'Dinner at Riya and Karan’s', 'Both', 'plan'),
      P('p8', 24, '9:40 AM', '', 'Amma and Appa land', 'You', 'big'),
      P('p10', 23, '8 PM', '', 'Team dinner, Indiranagar', 'Ancy', 'plan'),
    ],
    calDay: 21, clash: 'open',
    sched: [ // today, 6 PM onwards
      { id: 'r0', h: 18, label: 'Gym', kind: 'habit', who: 'You', hid: 'h2' },
      { id: 'r1', h: 18.58, label: 'Lyla and Cabo’s dinner', time: '6:35–6:55', kind: 'routine', who: 'Ancy' },
      { id: 'p5', h: 19, label: 'Call with Amma', kind: 'plan', who: 'Both' },
      { id: 'r2', h: 20, label: 'Dinner', time: '8:00–8:45', kind: 'routine', who: 'Both' },
      { id: 'r3', h: 21, label: 'Evening walk, Lyla and Cabo', time: '9:00–9:30', kind: 'routine', who: 'You' },
      { id: 'r4', h: 22, label: 'Read before bed', kind: 'habit', who: 'Both', hid: 'h4' },
      { id: 'r5', h: 22.5, label: 'Lights out', time: '10:30–11:00', kind: 'routine', who: 'Both' },
    ],
    earlier: [['6 AM', 'Coffee together · 6:00–6:30', 'routine'], ['6 AM', 'Morning walk', 'habit'], ['7 AM', 'Yoga', 'routine'], ['7 AM', 'Water the plants · 7:30–7:50', 'routine'], ['8 AM', 'Breakfast · 8:00–8:30', 'routine'], ['9 AM', 'Work · 9:00–1:00', 'routine'], ['11 AM', 'Grocery run, Namdhari’s', 'plan'], ['1 PM', 'Lunch · 1:00–1:45', 'routine'], ['1 PM', 'Lunch with Meera', 'plan'], ['2 PM', 'Work · 1:45–5:30', 'routine'], ['4 PM', 'Diwali shopping, Commercial Street', 'plan']],
    gaps: [{ id: 'q1', mins: '2 min', text: 'Pay the AC instalment' }, { id: 'q2', mins: '5 min', text: 'Book the gas cylinder' }, { id: 'q3', mins: '45 min', text: 'Clean the guest room, tomorrow' }],
    todos: [
      { id: 't1', text: 'Dishwasher tablets', list: 'Groceries', by: 'Ancy', done: false },
      { id: 't2', text: 'Gas cylinder', list: 'General', by: 'You', done: false, mins: '5 min' },
      { id: 't3', text: 'Clean the guest room', list: 'General', by: 'Ancy', done: false, mins: '45 min', due: 'Tomorrow', hidden: true },
      { id: 't4', text: 'Return the Myntra parcel', list: 'General', by: 'You', done: true },
      { id: 't5', text: 'Sunscreen', list: 'Goa packing', by: 'Ancy', done: true }, { id: 't6', text: 'Swimwear', list: 'Goa packing', by: 'Ancy', done: false },
      { id: 't7', text: 'Power bank', list: 'Goa packing', by: 'You', done: false }, { id: 't8', text: 'Flip-flops', list: 'Goa packing', by: 'You', done: true },
    ],
    todoList: 'General',
    habits: [
      { id: 'h1', name: 'Morning walk', freq: 'Every day', with: true, when: 'Morning', streak: 23, unit: 'day', done: true },
      { id: 'h2', name: 'Gym', freq: '3 a week', with: false, when: 'Evening', streak: 6, unit: 'week', done: false, week: [2, 3] },
      { id: 'h3', name: 'Cook at home', freq: '5 a week', with: true, when: 'Evening', streak: 4, unit: 'week', done: false, week: [2, 5] },
      { id: 'h4', name: 'Read before bed', freq: 'Every day', with: true, when: 'Night', streak: 17, unit: 'day', done: false },
    ],
    mood: null, feels: new Set(), dayLine: '', goods: ['', '', ''],
  };
}
function mostly(tt) { const t = [...tt].sort((a, b) => b.amt - a.amt), sh = x => esc(x.name.split(',')[0].split(' for ')[0]); return t.length > 1 && t[0].amt + t[1].amt > 0.6 * tt.reduce((a, s) => a + s.amt, 0) && t[1].amt > 0.5 * t[0].amt ? `${sh(t[0])} and ${sh(t[1]).toLowerCase().startsWith('diwali') ? 'the ' + sh(t[1]) : sh(t[1])} did most of it. ` : `${sh(t[0])} did most of it. `; }
const openTodos = () => S.todos.filter(t => !t.done && !t.hidden && t.list !== 'Goa packing');
const habitsLeftToday = () => S.habits.filter(h => h.unit === 'day' && !h.done).length; // weekly-target habits never count as left (rest days aren't misses)

// Home lives in home.js (widgets, 19 Nov).
Object.assign(ACT, {
  homeDue: k => { S.homeDue = k; refresh(); },
  hab: id => { const h = S.habits.find(x => x.id === id); h.done = !h.done; if (h.unit === 'day') h.streak += h.done ? 1 : -1; if (h.week) h.week[0] += h.done ? 1 : -1; refresh(); if (h.done) toast(`${esc(h.name)} done${h.unit === 'day' ? ` · ${h.streak} days in a row` : ''}`); },
  todo: id => { const t = S.todos.find(x => x.id === id); t.done = !t.done; refresh(); if (t.done) toast(`Ticked off ${esc(t.text)}`, () => { t.done = false; }); },
});

// ================= CALENDAR =================
SCREENS.calendar = {
  tab: 'time',
  render(p) { return (p && p.back ? backBar() : '') + (S.calView === 'week' ? calWeek() : S.calView === 'month' ? calMonth() : calDayFor()); },
};
function calHead(title, sub) {
  return `<div class="hdr"><div><h1 class="h1">${title}</h1><div class="sub">${sub}</div></div><button class="pillbtn" data-a="sheet|whoMenu" style="padding:0 10px 0 4px">${S.who === 'Both' ? avatar('Both', 30) : avatar(S.who, 30)} ${S.who} ${i2('down', 16)}</button></div>
  <div class="seg" style="margin-bottom:18px">${[['day', 'Day'], ['week', 'Week'], ['month', 'Month']].map(([k, l]) => `<button class="${S.calView === k ? 'on' : ''}" data-a="calView|${k}">${l}</button>`).join('')}</div>`;
}
const calHost = () => (stack.length && stack[stack.length - 1].name === 'time' ? 'time' : 'calendar');
// Any other day: its bills, plans and the daily routines, with a way to add a plan.
function calAny(d) {
  const dt = calDate(d), mon = dt.toLocaleString('en', { month: 'short' }), wd = dt.toLocaleString('en', { weekday: 'long' }), inOct = dt.getMonth() === 9, past = d < 21;
  const ps = inOct ? S.plans.filter(p => p.day === d && mine(p.who)) : [], bills = inOct ? bsItems().filter(x => x.due === d) : [];
  const rts = S.routines.filter(r => r.grp === 'day' && mine(r.who));
  const rel = d === 22 ? 'tomorrow' : d === 20 ? 'yesterday' : past ? `${21 - d} days ago` : `in ${d - 21} days`;
  const ev = (cls, act, name, t, who) => `<button class="evt ${cls}" data-a="${act}" style="width:100%;text-align:left"><span>${esc(name)}</span><span class="m" style="font-size:12px">${t || ''}</span>${avatar(who, 22)}</button>`;
  return `${calHead(wd, nums(`${dt.getDate()} ${mon} · ${rel}`))}${weekStrip()}
  ${bills.length ? `<div class="sec">${sech('Bills due', nums(String(bills.length)))}<div class="rows">${bills.map(x => `<button class="row" data-a="go|bills|back=1"><span class="grow"><div class="t">${esc(x.name)}</div></span><span class="a">${mny(x.amt)}</span>${chev()}</button>`).join('')}</div></div>` : ''}
  <div class="sec">${sech('Plans', ps.length ? nums(String(ps.length)) : '')}${ps.length ? `<div class="stack gap6" style="margin-top:8px">${ps.map(p => ev(past ? 'past' : p.kind === 'big' ? 'big' : '', 'sheet|planSheet|' + p.id, p.name, p.time, p.who)).join('')}</div>` : `<div class="meta" style="margin-top:6px">${past ? 'Nothing was planned.' : 'Nothing planned yet. The evening is yours.'}</div>`}
    ${past ? '' : '<button class="btn white" style="margin-top:14px" data-a="sheet|addPlan">Add a plan</button>'}</div>
  <div class="sec">${sech('Routines', nums(rts.length + ' every day'))}<div class="stack gap6" style="margin-top:8px">${rts.map(r => ev('ghost', 'sheet|routineSheet|' + r.id, r.name, r.time, r.who)).join('')}</div></div>`;
}
const calDayFor = () => S.calDay === 23 ? calFri() : !S.calDay || S.calDay === 21 ? calDay() : calAny(S.calDay);
Object.assign(ACT, { wkMove: n => { S.wkOff = (S.wkOff || 0) + +n; S.calDay = (S.calDay || 21) + 7 * n; S.calView = 'day'; swap(calHost()); }, calToday: () => { S.wkOff = 0; S.calDay = 21; S.calView = 'day'; swap(calHost()); } });
Object.assign(ACT, { calView: v => { S.calView = v; if (v === 'day') S.calDay = S.calDay || 21; swap(calHost()); }, calDay: d => { S.calDay = +d; S.calView = 'day'; swap(calHost()); }, });
const mine = w => S.who === 'Both' || w === S.who || w === 'Both';
// Week strip (Ancy, 24 Nov: "I should be able to move and check other dates"): every day opens, arrows move a
// week back or ahead, Today jumps home. Days are counted from 1 Oct, so 32 is 1 Nov and 0 is 30 Sep.
const calDate = d => new Date(2026, 9, d);
function weekStrip() {
  const sel = S.calDay || 21, off = S.wkOff || 0, days = [19, 20, 21, 22, 23, 24, 25].map(d => d + off * 7);
  const a = calDate(days[0]), z = calDate(days[6]), mo = x => x.toLocaleString('en', { month: 'short' });
  const range = a.getMonth() === z.getMonth() ? `${a.getDate()}–${z.getDate()} ${mo(z)}` : `${a.getDate()} ${mo(a)} – ${z.getDate()} ${mo(z)}`;
  return `<div class="between" style="margin:-6px 0 6px"><button class="iconbtn w" style="width:32px;height:32px" data-a="wkMove|-1" aria-label="Last week"><span style="display:inline-block;transform:rotate(180deg)">${i2('right', 16)}</span></button>
    <span style="display:flex;gap:10px;align-items:center"><span class="lab m" style="letter-spacing:0">${range}</span>${off || sel !== 21 ? '<button class="lab burnt" data-a="calToday">Today</button>' : ''}</span>
    <button class="iconbtn w" style="width:32px;height:32px" data-a="wkMove|1" aria-label="Next week">${i2('right', 16)}</button></div>
  <div class="week">${days.map((d, i) => `<button data-a="${d === sel ? '' : 'calDay|' + d}" style="text-align:center"><div class="wd">${'MTWTFSS'[i]}</div><div class="wn ${d === 21 ? 'today' : d < 21 ? 'past' : ''} ${d === sel ? 'sel' : ''}">${calDate(d).getDate()}</div><div style="height:16px;margin-top:2px;display:flex;justify-content:center;gap:3px;align-items:center">${S.plans.filter(p => p.day === d && mine(p.who)).slice(0, 2).map(p => `<i class="dot" style="width:5px;height:5px;border-radius:3px;background:${p.kind === 'big' ? 'var(--burnt)' : 'var(--graphite)'}"></i>`).join('')}${[22, 25].includes(d) ? '<span class="m" style="font-size:10px;color:var(--mid)">₹</span>' : ''}</div></button>`).join('')}</div>`;
}
function calDay() {
  const sp = S.who === 'You' ? todaySpends().filter(s => s.who === 'You') : S.who === 'Ancy' ? todaySpends().filter(s => s.who === 'Ancy') : todaySpends();
  const free = S.plans.find(p => p.id === 'p5') ? 60 : 90, together = S.who === 'Both';
  const ticks = []; for (let i = 0; i < 49; i++) { const t = 18.5 + i * (4 / 48); const busy = (t >= 19 && t < 19.5 && S.plans.find(p => p.id === 'p5')) || (t >= 20 && t < 20.75) || (t >= 21 && t < 21.5) || (t >= 22 && t < 22.5); ticks.push(`<i style="height:${i === 0 ? 34 : busy ? 20 : 28}px;background:${i === 0 ? 'var(--burnt)' : busy ? 'var(--ghost)' : 'var(--good)'}"></i>`); }
  const show = S.calShow || { plan: 1, habit: 1, routine: 1, bday: 1 };
  const items = S.sched.filter(x => mine(x.who) && show[x.kind] && (x.kind !== 'plan' || S.plans.find(p => p.id === x.id)));
  const hours = [18, 19, 20, 21, 22, 23];
  return `${calHead('Wednesday', '21 Oct · today')}${weekStrip()}
  ${S.asked === 'open' ? `<div class="card" style="margin-top:18px"><div class="lab burnt">Ancy asked you</div><div class="b6" style="font-size:18px;margin-top:6px">Movie night at home</div><div class="meta">Thu 22 Oct · 8 PM · You’re both free</div><div class="sp12"></div><div style="display:flex;gap:16px;align-items:center"><button class="btn burnt sm" data-a="ask|yes">I’m in</button><button class="b6" data-a="ask|no">Not this time</button></div></div>` : ''}
  <div class="sec">${sech('All day')}
    ${(() => { // All day as three glanceable tiles (Ancy, 24 Nov: "can these be shown differently?"): the number first, the words under it.
      const hb = S.habits[2].week[0], C = 2 * Math.PI * 9;
      const tile = (act, pic, v, l) => `<button data-a="${act}" style="text-align:left;border:1px solid var(--line);border-radius:16px;padding:12px 12px 10px;display:flex;flex-direction:column;gap:8px;min-width:0"><span style="height:22px;display:flex;align-items:center">${pic}</span><span class="m" style="font-size:20px;line-height:22px;white-space:nowrap">${v}</span><span class="meta" style="font-size:12px;line-height:15px">${l}</span></button>`;
      const ring = `<svg width="22" height="22" viewBox="0 0 22 22"><circle cx="11" cy="11" r="9" fill="none" stroke="var(--line)" stroke-width="2.4"/><circle cx="11" cy="11" r="9" fill="none" stroke="var(--good)" stroke-width="2.4" stroke-linecap="round" stroke-dasharray="${(C * hb / 5).toFixed(1)} ${C.toFixed(1)}" transform="rotate(-90 11 11)"/></svg>`;
      return `<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;margin-top:8px">${tile('calView|week', `<span style="color:var(--burnt)">${i2('gift', 20)}</span>`, '<span class="burnt">Fri</span>', 'Riya’s birthday')}${tile('root|habits', ring, nums(`${hb}/5`), 'Cook at home this week')}${tile('spDaily', i2('wallet', 20), nums('₹' + fmt(sp.reduce((a, s) => a + s.amt, 0))), 'Spent today')}</div>`; })()}</div>
  <div class="sec">${sech('Schedule', show.habit || show.routine ? nums(items.filter(x => x.kind !== 'routine').length + ' left today') : nums(items.length + (items.length === 1 ? ' plan' : ' plans') + ' left today'))}
    <div class="chips nowrap" style="margin-top:6px">${[['plan', 'Plans'], ['habit', 'Habits'], ['routine', 'Routine'], ['bday', 'Birthdays & anniversaries']].map(([k, l]) => `<button class="chip ${show[k] ? 'fill' : ''}" data-a="calShow|${k}">${l}</button>`).join('')}</div>
    <button class="between" style="width:100%;padding:14px 0 6px" data-a="earlier"><span class="b6">Earlier today</span><span class="meta" style="display:flex;gap:4px;align-items:center">${nums(show.habit ? '3 plans, 2 habits done' : '3 plans')} ${i2(S.earlierOpen ? 'up' : 'down', 16)}</span></button>
    ${S.earlierOpen ? `<div class="stack gap6" style="margin-bottom:10px">${S.earlier.map(([t, l, k]) => `<div style="display:grid;grid-template-columns:44px 1fr;gap:8px;align-items:center"><span class="m mid" style="font-size:12px">${t}</span><span class="evt ${k === 'plan' ? 'past' : 'ghost'}" style="${k === 'habit' ? 'background:transparent;border:0;padding-left:0;color:var(--ink);font-weight:600' : ''}">${k === 'habit' ? `<span style="display:flex;gap:8px;align-items:center"><span class="circ done">${i2('check', 14)}</span>${esc(l)}</span>` : esc(l)}</span></div>`).join('')}</div>` : ''}
    <div style="position:relative">${hours.map(h => `<div style="display:grid;grid-template-columns:44px 1fr;gap:8px;min-height:${h === 23 ? 20 : 74}px"><span class="m mid" style="font-size:12px;padding-top:2px">${h > 12 ? h - 12 : h} PM</span><div style="border-top:1px solid var(--line);padding-top:6px" class="stack gap6">${items.filter(x => Math.floor(x.h) === h).map(calItem).join('')}</div></div>`).join('')}
      <div style="position:absolute;left:0;right:0;top:${0.5 * 74 + 6}px;display:flex;align-items:center;gap:4px"><span class="m burnt" style="font-size:12px;width:44px">6:30</span><i style="display:block;width:7px;height:7px;border-radius:4px;background:var(--burnt);margin-left:4px"></i><i style="flex:1;height:1.5px;background:var(--burnt);display:block"></i></div></div>
    ${hiddenNote(show)}</div>
  <div class="sec"><div class="between"><span class="lab">Rest of today</span><span class="lab m" style="letter-spacing:0">6:30 to 10:30 PM</span></div>
    <div style="display:flex;gap:14px;align-items:flex-end;margin-top:8px"><span style="font-family:var(--f-num);font-size:72px;line-height:72px;letter-spacing:-.06em">${free === 60 ? '1h' : '1h 30'}</span><span style="padding-bottom:6px"><div class="b6" style="font-size:20px">free${together ? ' together' : ''}, in 3 short gaps</div><div class="meta">${S.who === 'You' ? 'Tomorrow: 4h free' : 'Tomorrow: 3h 30 min free after 7 PM'}</div></span></div>
    <div style="margin-top:14px">${'<div class="lines" style="height:34px">' + ticks.join('') + '</div>'}</div><div class="ticks"><span></span><span>7</span><span>8</span><span>9</span><span>10 PM</span></div>
    ${S.who === 'You' ? '<div class="meta" style="margin-top:8px">Ancy is free 8:45 to 10 PM</div>' : ''}
    <div class="between meta" style="margin-top:10px"><span style="display:flex;gap:10px"><span><i class="dot" style="width:3px;background:var(--good)"></i> Free</span><span><i class="dot" style="width:3px;background:var(--ghost)"></i> Busy</span><span><i class="dot" style="width:3px;background:var(--burnt)"></i> Now</span></span><button class="link" style="padding:0" data-a="scrollGaps">Fill your free time ${i2('arrow', 14)}</button></div></div>
  <div class="sec" id="gaps" style="border-top:0;padding-top:0">${sech('Fill the gaps', nums(S.gaps.filter(g => !g.added).length + ' quick things'))}<div class="rows">${S.gaps.map(g => `<div class="row"><span class="m gr" style="width:52px;font-size:14px">${g.mins}</span><span class="grow t n ${g.added ? 'mid' : ''}">${esc(g.text)}</span><button class="iconbtn w" style="width:34px;height:34px" data-a="gap|${g.id}" aria-label="Add to tonight">${g.added ? i2('check', 16) : i2('plus', 16)}</button></div>`).join('')}</div></div>`;
}
function calFri() {
  const show = S.calShow || { plan: 1, habit: 1, routine: 1, bday: 1 };
  const dinners = S.plans.filter(p => p.day === 23 && mine(p.who) && show.plan);
  const clashOn = S.clash !== 'kept' && dinners.length > 1;
  const rest = [
    { h: 18.58, label: 'Lyla and Cabo’s dinner', time: '6:35–6:55', kind: 'routine', who: 'Ancy' },
    { h: 22, label: 'Read before bed', kind: 'habit', who: 'Both' },
    { h: 22.5, label: 'Lights out', time: '10:30–11:00', kind: 'routine', who: 'Both' },
  ].filter(x => mine(x.who) && show[x.kind]);
  const hours = [18, 19, 20, 21, 22, 23], top = h => (h - 18) * 74 + 6;
  const item = x => x.kind === 'habit'
    ? `<div class="evt habit" style="position:absolute;left:0;right:0;top:${top(x.h)}px"><span style="display:flex;gap:10px;align-items:center"><span class="circ" style="border-color:var(--ghost)"></span>${esc(x.label)}</span>${avatar(x.who, 22)}</div>`
    : `<div class="evt ghost" style="position:absolute;left:0;right:0;top:${top(x.h)}px"><span>${esc(x.label)}</span><span class="m" style="font-size:12px">${x.time}</span>${avatar(x.who, 20)}</div>`;
  const block = p => `<button class="evt" data-a="toast|${esc(p.name)} · 8 to 10 PM" style="flex-direction:column;align-items:flex-start;justify-content:flex-start;gap:4px;height:${2 * 74 - 10}px;text-align:left;${clashOn ? 'box-shadow:inset 0 0 0 1.5px var(--burnt)' : ''}"><span style="line-height:20px">${esc(p.name)}</span><span class="m gr" style="font-size:12px;font-weight:400">8:00–10:00</span><span style="flex:1"></span>${avatar(p.who, 20)}</button>`;
  const card = !clashOn ? '' : `<div class="card" style="margin:12px 0 4px"><div class="lab burnt">Clash at 8 PM</div>
    <div class="b6" style="font-size:17px;margin-top:6px">${S.clash === 'asked' ? 'Asked Ancy to move it.' : 'Ancy has a team dinner then.'}</div>
    <div class="meta" style="margin-top:2px">${S.clash === 'asked' ? 'Cove tells you when she does.' : 'Same time as Riya and Karan’s. Ask her to move it, or keep both.'}</div>
    <div style="display:flex;gap:8px;margin-top:12px">${S.clash === 'asked' ? '' : '<button class="btn ink sm" data-a="clash|ask">Ask Ancy</button>'}<button class="btn sm" style="border:1px solid var(--ghost)" data-a="clash|kept">Keep both</button></div></div>`;
  return `${calHead('Friday', nums('23 Oct'))}${weekStrip()}
  <div class="sec">${sech('All day', '1 birthday')}
    <button class="row" data-a="toast|Riya turns 31. Dinner at hers at 8"><span style="color:var(--burnt);width:22px;display:grid;place-items:center">${i2('gift', 18)}</span><span class="grow t n">Riya’s birthday is today</span>${chev()}</button></div>
  <div class="sec">${sech('Schedule', clashOn ? '1 clash' : nums(dinners.length + (dinners.length === 1 ? ' plan' : ' plans')))}
    <div class="chips nowrap" style="margin-top:6px">${[['plan', 'Plans'], ['habit', 'Habits'], ['routine', 'Routine'], ['bday', 'Birthdays & anniversaries']].map(([k, l]) => `<button class="chip ${show[k] ? 'fill' : ''}" data-a="calShow|${k}">${l}</button>`).join('')}</div>
    ${card}
    <div style="position:relative;margin-top:14px">${hours.map(h => `<div style="display:grid;grid-template-columns:44px 1fr;gap:8px;height:${h === 23 ? 20 : 74}px"><span class="m mid" style="font-size:12px;padding-top:2px">${h - 12} PM</span><div style="border-top:1px solid var(--line)"></div></div>`).join('')}
      <div style="position:absolute;left:52px;right:0;top:0;bottom:0">${rest.map(item).join('')}
        ${dinners.length ? `<div style="position:absolute;left:0;right:0;top:${top(20)}px;display:grid;grid-template-columns:repeat(${dinners.length},1fr);gap:6px">${dinners.map(block).join('')}</div>` : ''}</div></div>
    ${hiddenNote(show)}</div>`;
}
Object.assign(ACT, {
  clash: k => { S.clash = k === 'ask' ? 'asked' : 'kept'; refresh(); toast(k === 'ask' ? 'Asked Ancy to move her team dinner' : 'Both stay. Cove won’t flag this again'); },
});
function hiddenNote(show) {
  const off = ['plan', 'habit', 'routine'].filter(k => !show[k]), nm = { plan: 'Plans', habit: 'Habits', routine: 'Routine' };
  if (!off.length) return '';
  const t = off.length === 3 ? 'Nothing to show. Tap a chip to bring it back.' : off.length === 2 && show.plan ? 'Plans only. Tap Habits or Routine to bring them back.' : `${off.map(k => nm[k]).join(' and ')} hidden. Tap the chip${off.length > 1 ? 's' : ''} to bring ${off.length > 1 || off[0] !== 'routine' ? 'them' : 'it'} back.`;
  return `<div class="meta" style="margin-top:14px" id="hiddenNote">${t}</div>`;
}
function calItem(x) {
  if (x.kind === 'habit') { const h = S.habits.find(k => k.id === x.hid); return `<button class="evt habit" data-a="hab|${h.id}"><span style="display:flex;gap:10px;align-items:center"><span class="circ ${h.done ? 'done' : ''}">${h.done ? i2('check', 14) : ''}</span>${esc(x.label)}</span>${avatar(x.who, 22)}</button>`; }
  if (x.kind === 'routine') return `<button class="evt ghost" data-a="sheet|routineSheet|${x.id}"><span>${esc(x.label)}</span><span class="m" style="font-size:12px">${x.time}</span>${avatar(x.who, 20)}</button>`;
  return `<button class="evt" data-a="sheet|planSheet|${x.id}"><span>${esc(x.label)}</span>${avatar(x.who, 24)}</button>`;
}
Object.assign(ACT, {
  ask: a => { S.asked = a; if (a === 'yes') { S.plans.push({ id: 'p9', day: 22, time: '8 PM', name: 'Movie night at home', who: 'Both', kind: 'plan' }); toast('Movie night is on. Ancy knows'); } else toast('Cove let Ancy know, kindly'); refresh(); },
  calShow: k => { S.calShow = S.calShow || { plan: 1, habit: 1, routine: 1, bday: 1 }; S.calShow[k] = !S.calShow[k]; refresh(); },
  earlier: () => { S.earlierOpen = !S.earlierOpen; refresh(); },
  gap: id => { const g = S.gaps.find(x => x.id === id); g.added = !g.added; refresh(); if (g.added) toast(`${esc(g.text.split(',')[0])} goes in tonight’s gap`); },
  scrollGaps: () => { const el = cur().el, g = el.querySelector('#gaps'); if (g) el.scrollTo({ top: g.offsetTop - 70, behavior: 'smooth' }); },
  spDaily: () => { sheet('daySheet', { d: S.day }); }, // Spent today opens today only (Ancy, 24 Nov), not the month
});
function calWeek() {
  const days = [[19, 'Mon'], [20, 'Tue'], [21, 'Today'], [22, 'Thu'], [23, 'Fri'], [24, 'Sat'], [25, 'Sun']];
  const free = [0, 0, 1, 4, 2.5, 6.5, 10], max = 10;
  const extra = { 19: ['ok', 'All habits kept · ₹2,250 spent'], 20: ['ok', 'All habits kept · ₹905 spent'], 21: ['free', '1h free together tonight'], 22: ['due', 'Due ₹8,874'], 23: ['free', 'Both free 5:30 to 7:30 PM'], 24: ['free', 'Both free 1:30 to 8 PM'], 25: ['due', 'Due ₹44,201'] };
  return `${calHead('This week', '19 to 25 Oct')}
  <div class="between"><span class="lab">Rest of the week</span><span class="lab m" style="letter-spacing:0">21 to 25 Oct</span></div>
  <div style="display:flex;gap:14px;align-items:flex-end;margin-top:6px"><span style="font-family:var(--f-num);font-size:72px;line-height:72px;letter-spacing:-.06em">${S.who === 'Both' ? '23h' : '31h'}</span><span style="padding-bottom:6px"><div class="b6" style="font-size:20px">free${S.who === 'Both' ? ' together' : ''}</div><div class="meta">Most on Sunday: ${S.who === 'Both' ? '10h' : '12h 30 min'}</div></span></div>
  <div style="display:grid;grid-template-columns:repeat(7,1fr);gap:10px;align-items:end;height:70px;margin-top:16px">${free.map(f => `<div style="height:${Math.max(2, f / max * 64)}px;width:26px;margin:0 auto;background:repeating-linear-gradient(0deg,var(--good) 0 2px,transparent 2px 3.5px)"></div>`).join('')}</div>
  <div style="display:grid;grid-template-columns:repeat(7,1fr);gap:10px;margin-top:6px">${'MTWTFSS'.split('').map((d, i) => `<span class="m" style="font-size:11px;text-align:center;color:${i === 2 ? 'var(--burnt)' : 'var(--mid)'}">${d}</span>`).join('')}</div>
  <div class="sec">${sech('Day by day', nums(`${S.plans.filter(p => mine(p.who)).length} plans · ₹53,075 due`))}
  ${days.map(([d, l]) => { const ps = S.plans.filter(p => p.day === d && mine(p.who)); const [k, txt] = extra[d];
    return `<div style="display:grid;grid-template-columns:52px 1fr;gap:10px;padding:14px 0;border-bottom:1px solid var(--line)"><button style="text-align:left" data-a="${d === 21 || d === 23 ? 'calDay|' + d : ''}"><div class="m" style="font-size:26px;line-height:28px;${d < 21 ? 'color:var(--mid)' : ''}">${d}</div><div class="lab ${d === 21 ? 'burnt' : ''}" style="font-size:11px">${l}</div></button><div class="stack gap8">
      ${d === 23 ? `<div class="b6" style="display:flex;gap:8px;align-items:center;color:var(--ink)"><span class="burnt">${i2('gift', 18)}</span>Riya’s birthday</div>` : ''}
      ${d === 23 && S.clash !== 'kept' && ps.filter(p => p.time === '8 PM').length > 1 ? `<button class="meta burnt b6" style="text-align:left" data-a="calDay|23">${nums('Clash at 8 PM. See the day')} ${i2('arrow', 14)}</button>` : ''}
      ${ps.map(p => `<button style="display:grid;grid-template-columns:56px 1fr;gap:8px;align-items:center;width:100%" data-a="${p.id === 'p5' ? 'sheet|planSheet|p5' : 'toast|' + esc(p.name)}"><span class="m gr" style="font-size:12px">${p.time}</span><span class="evt ${d < 21 || (d === 21 && p.id !== 'p5') ? 'past' : ''}">${p.kind === 'big' ? `<span><span class="tag" style="display:flex;gap:4px;align-items:center">${i2('flag', 12)}Big day</span>${esc(p.name)}</span>` : esc(p.name)}${avatar(p.who, 22)}</span></button>`).join('')}
      <div class="meta" style="display:flex;gap:8px;align-items:center;${k === 'due' ? 'justify-content:space-between' : ''}">${k === 'ok' ? `<span class="circ done" style="width:18px;height:18px">${i2('check', 12)}</span>${nums(txt)}` : k === 'due' ? `<span style="display:flex;gap:8px"><span class="m">₹</span><b class="ink">Due</b></span><span class="m ink">${txt.replace('Due ', '')}</span>` : `<span style="color:var(--good)">|||</span>${nums(txt)}`}</div>
      ${d === 21 ? `<div class="meta" style="display:flex;gap:8px;align-items:center"><span class="circ" style="width:18px;height:18px;border-color:var(--good);border-right-color:var(--line)"></span>${nums('2 of 3 habits · ₹5,631 spent so far')}</div>` : ''}
    </div></div>`; }).join('')}</div>`;
}
function calMonth() {
  const off = 3, cells = [], sel = S.calSel || 21;
  for (let i = 0; i < off; i++) cells.push('<div></div>');
  for (let d = 1; d <= 31; d++) { const ps = S.plans.filter(p => p.day === d && mine(p.who)); const big = ps.some(p => p.kind === 'big'), due = [22, 25, 1].includes(d) && d >= 21;
    cells.push(`<button data-a="calSel|${d}" style="height:52px;border-radius:12px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:4px;${d === sel ? 'background:var(--paper);' : ''}"><span class="m" style="font-size:16px;color:${d === 21 ? 'var(--burnt)' : d < 21 ? 'var(--mid)' : 'var(--ink)'}">${d}</span><span style="display:flex;gap:3px;height:6px;align-items:center">${ps.length ? `<i class="dot" style="width:5px;height:5px;border-radius:3px;background:${big ? 'var(--burnt)' : 'var(--graphite)'}"></i>` : ''}${due ? '<span class="m" style="font-size:10px;color:var(--mid)">₹</span>' : ''}${d === 23 ? '<i class="dot" style="width:5px;height:5px;border-radius:3px;background:var(--c-gifts)"></i>' : ''}</span></button>`); }
  const ps = S.plans.filter(p => p.day === sel && mine(p.who));
  return `${calHead('October', nums(`2026 · ${S.plans.filter(p => mine(p.who)).length + 5} plans · 3 birthdays`))}
  <div class="week" style="margin-bottom:4px">${'MTWTFSS'.split('').map(x => `<div class="wd">${x}</div>`).join('')}</div><div style="display:grid;grid-template-columns:repeat(7,1fr);gap:2px">${cells.join('')}</div>
  <div class="meta" style="display:flex;gap:12px;margin-top:10px;flex-wrap:wrap"><span><i class="dot" style="width:6px;height:6px;border-radius:3px;background:var(--graphite)"></i> Plans</span><span><i class="dot" style="width:6px;height:6px;border-radius:3px;background:var(--burnt)"></i> Big day</span><span><span class="m">₹</span> Due</span></div>
  <div class="sec">${sech(`${dowOct(sel)} ${sel} Oct${sel === 21 ? ' · Today' : ''}`, nums(ps.length + ' plan' + (ps.length === 1 ? '' : 's')))}
    <div class="stack gap8" style="margin-top:8px">${ps.map(p => `<div style="display:grid;grid-template-columns:56px 1fr;gap:8px;align-items:center"><span class="m gr" style="font-size:12px">${p.time}</span><span class="evt ${sel < 21 ? 'past' : ''}">${esc(p.name)}${avatar(p.who, 22)}</span></div>`).join('') || '<div class="meta">No plans. A good day to keep free.</div>'}</div>
    ${sel === 21 ? `<button class="btn white" style="margin-top:16px" data-a="calView|day">Open the day</button>` : `<button class="btn white" style="margin-top:16px" data-a="sheet|addPlan">Add a plan on ${sel} Oct</button>`}</div>`;
}
ACT.calSel = d => { S.calSel = +d; refresh(); };
SHEETS.whoMenu = {
  render() { return `<div class="lab">Show</div><div class="sp8"></div>${[['Both', 'Both of you'], ['You', 'You'], ['Ancy', 'Ancy']].map(([k, l]) => `<button class="mitem ${S.who === k ? 'on' : ''}" data-a="setWho|${k}">${avatar(k, 30)}<span class="grow t">${l}</span>${S.who === k ? i2('check', 18) : ''}</button>`).join('')}`; },
};
ACT.setWho = w => { S.who = w; closeSheet(); };
SHEETS.planSheet = {
  render(p) {
    const pl = S.plans.find(x => x.id === p.id); if (!pl) return '';
    return `<div class="lab">Plan</div><h2 class="h2" style="margin-top:6px">${esc(pl.name)}</h2><div class="sp12"></div>
    ${[['Time', '7:00 to 7:30 PM'], ['Repeats', 'Once'], ['Who', pl.who === 'Both' ? 'Both of you' : pl.who], ['Reminder', '15 min before']].map(([k, v]) => `<div class="drow"><span>${k}</span><span class="v">${nums(v)} ${i2('right', 18)}</span></div>`).join('')}
    <div class="sp20"></div><div class="btns"><button class="btn white" data-a="movePlan|${pl.id}">Move it</button><button class="btn white burnt" data-a="cancelPlan|${pl.id}">Cancel plan</button></div>
    <div class="meta" style="margin-top:12px">Cancel it and you both get 1h 30 min free tonight.</div>`;
  },
};
Object.assign(ACT, {
  cancelPlan: id => { const i = S.plans.findIndex(x => x.id === id), pl = S.plans[i]; S.plans.splice(i, 1); closeSheet(); toast(`${esc(pl.name)} cancelled`, () => S.plans.splice(i, 0, pl)); },
  movePlan: () => { closeSheet(); setTimeout(() => sheet('addPlan', { move: 1 }), 200); },
});
SHEETS.routineSheet = {
  render(p) {
    const r = S.sched.find(x => x.id === p.id);
    return `<div class="lab">Routine</div><h2 class="h2" style="margin-top:6px">${esc(r.label)}</h2><div class="meta">${nums('30 min a day · 3h 30 min a week')}</div><div class="sp12"></div>
    <div class="drow"><span>Time</span><span class="v">${nums(r.time.replace('–', ' to ') + ' PM')}</span></div>
    <div class="drow"><span>Repeats</span><span class="v" style="display:flex;gap:4px">${'MTWTFSS'.split('').map(d => `<span style="width:22px;height:22px;border-radius:11px;background:var(--ink);color:#fff;font-size:12px;display:grid;place-items:center">${d}</span>`).join('')}</span></div>
    <div class="drow"><span>Who</span><span class="v">${r.who === 'Both' ? 'Both of you' : r.who}</span></div><div class="drow"><span>Reminder</span><span class="v">10 min before</span></div>
    <div class="sp20"></div><div class="btns"><button class="btn white" data-a="skipRoutine|${r.id}">Skip tonight</button><button class="btn white" data-a="askAncy">Ask Ancy</button></div>
    <div class="meta" style="margin-top:12px">Skip it and you both get 1h 30 min free tonight.</div>`;
  },
};
Object.assign(ACT, {
  skipRoutine: id => { const i = S.sched.findIndex(x => x.id === id), r = S.sched[i]; S.sched.splice(i, 1); closeSheet(); toast('Skipped for tonight', () => S.sched.splice(i, 0, r)); },
  askAncy: () => { closeSheet(); toast('Asked Ancy to take tonight’s walk'); },
});
let PL = null;
SHEETS.addPlan = {
  full: true,
  render(p) {
    if (!PL || PL._k !== p._k) PL = { name: '', who: 'Both', rep: 'Once', big: false, slot: 0, days: new Set(['S']), _k: p._k = p._k || Math.random() };
    return `<div class="topbar">${i1('plan')}<span class="stepper">New plan · 1/2</span></div><h2 class="title">What’s the plan?</h2>
    <div class="lab flab">Name</div><div class="field"><input id="plname" data-in="plin" value="${esc(PL.name)}" placeholder="Coffee with Meera and Arjun" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">Who</div><div class="chips">${['You', 'Ancy', 'Both'].map(w => `<button class="chip ${PL.who === w ? 'on' : ''}" data-a="plset|who|${w}">${w === 'Both' ? 'Both of you' : w}</button>`).join('')}</div>
    <div class="lab flab">Repeats</div><div class="chips">${['Once', 'Every day', 'Weekdays', 'Weekly', 'Monthly', 'Yearly'].map(w => `<button class="chip ${PL.rep === w ? 'on' : ''}" data-a="plset|rep|${w}">${w}</button>`).join('')}<button class="chip ${PL.big ? 'on' : ''}" data-a="plbig">${i2('flag', 14)} Big day</button></div>
    <div class="meta" style="margin-top:10px">Repeats show as a routine. Big days stand out on your month.</div>
    <div class="sp24"></div><button class="btn burnt" data-a="plnext">Next</button>`;
  },
};
SHEETS.addPlan2 = {
  full: true,
  render() {
    const once = PL.rep === 'Once', slots = [['Thu 22', 'after 7 PM'], ['Fri 23', '5:30 to 7:30 PM'], ['Sat 24', '1:30 to 8 PM'], ['Sun 25', 'all day']];
    return `<div class="topbar"><button class="back" data-a="step|addPlan|_k=${PL._k}">${i2('left', 18)} 1/2</button><span class="stepper">New plan · 2/2</span></div><h2 class="title">When?</h2>
    <div class="line">${esc(PL.name || 'New plan')} · ${PL.who === 'Both' ? 'both of you' : PL.who === 'You' ? 'you' : 'Ancy'}${once ? '' : ' · ' + PL.rep.toLowerCase()}</div>
    ${once ? `<div class="lab flab">${PL.who === 'Both' ? 'You’re both free' : 'You’re free'}</div><div class="rows">${slots.map(([d, t], i) => `<button class="row" data-a="plset|slot|${i}"><span class="circ ${PL.slot == i ? 'done' : ''}" style="${PL.slot == i ? '' : 'border-color:var(--ghost)'}">${PL.slot == i ? i2('check', 14) : ''}</span><span class="grow"><div class="t">${d}</div><div class="s">${t}</div></span></button>`).join('')}<button class="row" data-a="pickDay">${PL.slot === 'any' ? `<span class="circ done">${i2('check', 14)}</span><span class="grow"><div class="t">${dowOct(PL.anyDay)} ${PL.anyDay}</div><div class="s">${nums(PL.anyTime)}</div></span>` : `<span class="circ" style="border-style:dashed;border-color:var(--ghost)"></span><span class="grow t n gr">Any day, any time</span>`}${chev()}</button></div>
      <div class="drow"><span>Time</span><span class="v">${nums(PL.slot === 'any' ? PL.anyTime + ' to ' + endOf(PL.anyTime) : ['7 to 9 PM', '5:30 to 7 PM', '4 to 6 PM', '11 AM to 1 PM'][PL.slot])} ${i2('right', 18)}</span></div>`
      : `<div class="lab flab">On</div><div style="display:flex;gap:6px">${['M', 'T', 'W', 'Th', 'F', 'Sa', 'S'].map(d => `<button data-a="plday|${d}" style="width:40px;height:40px;border-radius:20px;font-weight:600;display:grid;place-items:center;${PL.days.has(d) ? 'background:var(--ink);color:#fff' : 'border:1px solid var(--ghost)'}">${d[0]}</button>`).join('')}</div>
      <div class="drow" style="margin-top:8px"><span>Time</span><span class="v">${nums('10 to 10:45 AM')} ${i2('right', 18)}</span></div>`}
    <div class="drow"><span>Remind me</span><span class="v">1 hour before ${i2('right', 18)}</span></div>
    <div class="meta ${once && PL.slot === 'any' && clashFor(PL.anyDay, PL.anyTime, PL.who) ? 'burnt' : ''}" style="margin-top:12px">${once ? (PL.slot === 'any' ? clashLine(PL.anyDay, PL.anyTime) : PL.slot == 0 ? 'Ancy has Gym till 7:30 PM. You can still add it.' : 'Cove adds it to both calendars.') : nums(`${PL.days.size * 45} min a week. Shows as a routine.`)}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="plsave">Save plan</button>`;
  },
};
Object.assign(ACT, {
  plin: v => { PL.name = v; },
  plset: (k, v) => { PL[k] = k === 'slot' ? +v : v; resheet(); },
  plbig: () => { PL.big = !PL.big; resheet(); },
  plday: d => { PL.days.has(d) ? PL.days.delete(d) : PL.days.add(d); resheet(); },
  plnext: () => { if (!PL.name.trim()) { toast('Name the plan first'); return; } sheetSwap('addPlan2'); },
  plsave: () => {
    const any = PL.rep === 'Once' && PL.slot === 'any';
    const day = any ? PL.anyDay : [22, 23, 24, 25][PL.slot] || 22, time = any ? PL.anyTime : ['7 PM', '5:30 PM', '4 PM', '11 AM'][PL.slot] || '7 PM';
    if (any && !PL.force && clashFor(day, time, PL.who)) { PL.alt = 0; sheetSwap('planClash'); return; }
    savePlan(day, time);
  },
  pickDay: () => { if (PL.slot !== 'any') { PL.anyDay = PL.anyDay || 27; PL.anyTime = PL.anyTime || '7 PM'; } sheetSwap('pickDay'); },
  pdset: (k, v) => { PL[k] = k === 'anyDay' ? +v : v; resheet(); },
  pickDone: () => { PL.slot = 'any'; PL.force = false; sheetSwap('addPlan2'); },
  plalt: i => { PL.alt = +i; resheet(); },
  plmove: () => { const a = altsFor(PL.anyDay)[PL.alt]; savePlan(a.day, a.start); },
  plforce: () => { PL.force = true; ACT.plsave(); },
});
function savePlan(day, time) {
  S.plans.push({ id: 'p' + Date.now(), day, time, name: PL.name.trim(), who: PL.who, kind: PL.big ? 'big' : 'plan' });
  const nm = PL.name.trim(); PL = null; closeSheet(true); S.calView = 'week'; root('calendar'); toast(`${esc(nm)} is on the calendar`);
}
const hourOf = t => { const m = String(t).match(/(\d+)(?::(\d+))?\s*(AM|PM)/); return m ? (+m[1] % 12) + (m[3] === 'PM' ? 12 : 0) + (m[2] ? +m[2] / 60 : 0) : 0; };
const endOf = t => { const h = hourOf(t) + 2, hh = Math.floor(h), mm = Math.round((h - hh) * 60); return `${hh % 12 || 12}${mm ? ':' + String(mm).padStart(2, '0') : ''} ${hh >= 12 ? 'PM' : 'AM'}`; };
function clashFor(day, time, who) {
  const h = hourOf(time);
  return S.plans.filter(p => p.day === day && Math.abs(hourOf(p.time) - h) < 1.5 && (who === 'Both' || p.who === 'Both' || p.who === who)).sort((a, b) => (b.who === 'Both') - (a.who === 'Both'))[0];
}
const busyWho = c => c.who === 'Both' ? 'You’re both busy then.' : c.who === 'You' ? 'You’re busy then.' : `${c.who}’s busy then.`;
function clashLine(day, time) { const c = clashFor(day, time, PL.who); return c ? nums(`${c.who === 'Both' ? 'You both have' : c.who === 'You' ? 'You have' : c.who + ' has'} ${c.name} at ${c.time}. You can still add it.`) : (PL.who === 'Both' ? 'You’re both free then.' : 'You’re free then.'); }
const FREE = { 21: ['after 8 PM', '8 PM'], 22: ['after 7 PM', '7 PM'], 23: ['5:30 to 7:30 PM', '5:30 PM'], 24: ['1:30 to 8 PM', '1:30 PM'], 25: ['all day', '11 AM'], 26: ['after 7 PM', '7 PM'], 27: ['after 7:30 PM', '7:30 PM'], 28: ['after 7 PM', '7 PM'], 29: ['after 6 PM', '6 PM'], 30: ['after 7 PM', '7 PM'], 31: ['all day', '11 AM'] };
const altsFor = d => [d, d + 1].filter(x => FREE[x]).map(x => ({ day: x, span: FREE[x][0], start: FREE[x][1] }));
const ensurePL = () => { if (!PL) PL = { name: 'Coffee with Meera and Arjun', who: 'Both', rep: 'Once', big: false, slot: 'any', days: new Set(['S']), _k: Math.random() }; PL.anyDay = PL.anyDay || 23; PL.anyTime = PL.anyTime || '8 PM'; PL.alt = PL.alt || 0; };
SHEETS.pickDay = {
  full: true,
  render() {
    ensurePL();
    const cells = []; for (let i = 0; i < 3; i++) cells.push('<div></div>');
    const free = [22, 23, 24, 25, 27, 29, 31];
    for (let d = 1; d <= 31; d++) { const past = d < 21, on = PL.anyDay === d;
      cells.push(`<button ${past ? 'disabled' : `data-a="pdset|anyDay|${d}"`} style="height:46px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px"><span class="m" style="font-size:16px;width:38px;height:38px;border-radius:19px;display:grid;place-items:center;${on ? 'box-shadow:inset 0 0 0 1.5px var(--ink);background:var(--paper);' : ''}color:${past ? 'var(--ghost)' : d === 21 ? 'var(--burnt)' : 'var(--ink)'}">${d}</span><i style="width:4px;height:4px;border-radius:2px;background:${free.includes(d) && !past ? 'var(--good)' : 'transparent'}"></i></button>`); }
    const c = clashFor(PL.anyDay, PL.anyTime, PL.who);
    return `<div class="topbar"><button class="back" data-a="step|addPlan2">${i2('left', 18)} When</button><span class="stepper">New plan · 2/2</span></div><h2 class="title">Pick a day</h2>
    <div class="between" style="margin:4px 0 8px"><span class="b6">October <span class="m">2026</span></span></div>
    <div class="week" style="margin-bottom:2px">${'MTWTFSS'.split('').map(x => `<div class="wd">${x}</div>`).join('')}</div><div style="display:grid;grid-template-columns:repeat(7,1fr)">${cells.join('')}</div>
    <div class="meta" style="margin-top:6px">Green dot: you’re both free.</div>
    <div class="lab flab">Starts</div><div class="chips">${['10 AM', '1 PM', '5:30 PM', '7 PM', '8 PM'].map(t => `<button class="chip ${PL.anyTime === t ? 'on' : ''}" data-a="pdset|anyTime|${t}">${nums(t)}</button>`).join('')}</div>
    <div class="drow" style="margin-top:6px"><span>${dowOct(PL.anyDay)} ${PL.anyDay} Oct</span><span class="v">${nums(PL.anyTime + ' to ' + endOf(PL.anyTime))}</span></div>
    <div class="meta ${c ? 'burnt' : ''}" style="margin-top:12px">${clashLine(PL.anyDay, PL.anyTime)}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="pickDone">Done</button>`;
  },
};
SHEETS.planClash = {
  full: true,
  render() {
    ensurePL(); let c = clashFor(PL.anyDay, PL.anyTime, PL.who);
    if (!c) { PL.anyDay = 23; PL.anyTime = '8 PM'; c = clashFor(23, '8 PM', PL.who) || S.plans[0]; }
    const alts = altsFor(PL.anyDay), a = alts[PL.alt] || alts[0];
    return `<div class="topbar"><button class="back" data-a="step|addPlan2">${i2('left', 18)} When</button><span class="stepper">New plan · 2/2</span></div>
    <h2 class="title">${busyWho(c)}</h2><div class="line">${nums(`${dowOct(PL.anyDay)} ${PL.anyDay} at ${c.time} is ${esc(c.name)}.`)}</div>
    <div class="lab flab" style="display:flex;gap:6px;align-items:center"><span style="color:var(--good)">|||</span>${PL.who === 'Both' ? 'You’re both free' : 'You’re free'}</div>
    <div class="rows">${alts.map((x, i) => `<button class="row" data-a="plalt|${i}"><span class="grow t ${PL.alt === i ? '' : 'n'}">${nums(`${dowOct(x.day)} ${x.day} · ${x.span}`)}</span><span class="circ ${PL.alt === i ? '' : ''}" style="${PL.alt === i ? 'border-width:6px' : 'border-color:var(--ghost)'}"></span></button>`).join('')}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="plmove">${nums(a.day === PL.anyDay ? 'Move it to ' + a.start : `Move it to ${dowOct(a.day)} ${a.day}`)}</button>
    <button class="textlink" data-a="plforce">Add it anyway</button>`;
  },
};

// ================= TO-DO =================
SCREENS.todo = {
  tab: 'more', family: 'todo',
  render(p) {
    const lists = ['General', 'Groceries', 'Goa packing'], l = S.todoList, items = S.todos.filter(t => t.list === l && !t.hidden), open = items.filter(t => !t.done), done = items.filter(t => t.done);
    return `${p && p.back ? backBar() : ''}<div class="hdr"><div><h1 class="h1">To-do</h1><div class="sub">${nums(openTodos().length + ' open · added by both of you')}</div></div><button class="iconbtn burnt" data-a="sheet|addTodo" aria-label="Add a to-do">${i2('btnplus', 14)}</button></div>
    <div class="chips nowrap">${lists.map(x => { const n = S.todos.filter(t => t.list === x && !t.done && !t.hidden).length; return `<button class="chip ${l === x ? 'on' : ''}" data-a="todoList|${x}">${x} <span class="m gr" style="font-size:13px">${n}</span></button>`; }).join('')}<button class="chip dash" data-a="toast|New lists come with the next update">+ New list</button></div>
    <div class="sec">${sech(l, l === 'Goa packing' ? nums(`${done.length} of ${items.length} packed`) : '')}
      ${l === 'Goa packing' ? `<div style="display:flex;gap:4px;margin:6px 0 2px">${items.map((t, i) => `<i style="flex:1;height:4px;border-radius:2px;display:block;background:${i < done.length ? 'var(--good)' : 'var(--ghost)'}"></i>`).join('')}</div>` : ''}
      <div class="rows">${open.map(t => `<button class="row" data-a="todo|${t.id}" data-lp="${t.id}"><span class="box"></span><span class="grow"><div class="t n">${esc(t.text)}</div>${t.mins || t.due ? `<div class="s">${[t.mins, t.due].filter(Boolean).join(' · ')}</div>` : ''}</span>${avatar(t.by, 24)}</button>`).join('') || '<div class="meta" style="padding:14px 0">All done here.</div>'}
      <div class="row"><span class="box" style="border-color:var(--ghost)"></span><input class="grow quick" placeholder="Add to ${l}" data-enter="tdquick|${l}" enterkeyhint="done" autocomplete="off"></div></div></div>
    ${done.length ? `<div class="sec">${sech('Done', nums(String(done.length)))}<div class="rows">${done.map(t => `<button class="row" data-a="todo|${t.id}" data-lp="${t.id}"><span class="box on">${i2('check', 14)}</span><span class="grow"><div class="t n mid" style="text-decoration:line-through">${esc(t.text)}</div></span></button>`).join('')}</div></div>` : ''}
    <div class="meta" style="margin-top:18px">Hold a to-do to edit, move or delete it.</div>`;
  },
};
ACT.todoList = l => { S.todoList = l; refresh(); };
// Hold a to-do (Ancy, 24 Nov: "we cannot edit or delete? can we have it on long press?"): opens a small sheet to
// rename it, move it to another list, or delete it with Undo. Right-click does the same on a computer.
(() => {
  let h = null, eat = false;
  const open = id => { eat = true; setTimeout(() => { eat = false; }, 500); if (navigator.vibrate) try { navigator.vibrate(10); } catch (_) { } sheet('todoMenu', { id }); };
  document.addEventListener('pointerdown', e => { const r = e.target.closest && e.target.closest('[data-lp]'); if (!r) return; h = { x: e.clientX, y: e.clientY, t: setTimeout(() => { h = null; open(r.dataset.lp); }, 480) }; });
  document.addEventListener('pointermove', e => { if (h && Math.hypot(e.clientX - h.x, e.clientY - h.y) > 8) { clearTimeout(h.t); h = null; } });
  ['pointerup', 'pointercancel'].forEach(ev => document.addEventListener(ev, () => { if (h) { clearTimeout(h.t); h = null; } }));
  document.addEventListener('click', e => { if (eat && e.target.closest && e.target.closest('[data-lp]')) { e.stopPropagation(); e.preventDefault(); eat = false; } }, true);
  document.addEventListener('contextmenu', e => { const r = e.target.closest && e.target.closest('[data-lp]'); if (r) { e.preventDefault(); open(r.dataset.lp); } });
})();
SHEETS.todoMenu = {
  render(p) {
    const t = S.todos.find(x => x.id === p.id); if (!t) return '';
    if (!S._tm || S._tm.id !== t.id) S._tm = { id: t.id, text: t.text, list: t.list };
    return `<div class="lab">To-do · added by ${t.by === 'You' ? 'you' : esc(t.by)}</div>
    <div class="row" style="border:0;padding-top:8px"><span class="box ${t.done ? 'on' : ''}">${t.done ? i2('check', 14) : ''}</span><input id="tmtext" class="grow quick" data-in="tmin" data-enter="tmSave" value="${esc(S._tm.text)}" enterkeyhint="done" autocomplete="off"></div>
    <div class="lab flab">List</div><div class="chips nowrap">${['General', 'Groceries', 'Goa packing'].map(c => `<button class="chip ${S._tm.list === c ? 'on' : ''}" data-a="tmList|${c}">${c}</button>`).join('')}</div>
    <div class="sp20"></div><button class="btn burnt" data-a="tmSave">Save</button>
    <button class="textlink burnt" data-a="tmDel|${t.id}">Delete this to-do</button>`;
  },
};
Object.assign(ACT, {
  tmin: v => { S._tm.text = v; },
  tmList: l => { S._tm.list = l; resheet(); },
  tmSave: () => { const m = S._tm, t = m && S.todos.find(x => x.id === m.id); if (!t) return; if (!m.text.trim()) { toast('Type what needs doing'); return; }
    const was = { text: t.text, list: t.list }; t.text = m.text.trim(); t.list = m.list; S._tm = null; closeSheet(true); refresh();
    if (was.text !== t.text || was.list !== t.list) toast(was.list !== t.list ? `Moved to ${t.list}` : 'Saved', () => { t.text = was.text; t.list = was.list; }); },
  tmDel: id => { const i = S.todos.findIndex(x => x.id === id), t = S.todos[i]; S.todos.splice(i, 1); S._tm = null; closeSheet(true); refresh(); toast(`${esc(t.text)} deleted`, () => { S.todos.splice(i, 0, t); }); },
});
let TD = null;
SHEETS.addTodo = {
  render(p) {
    if (!TD || TD._k !== p._k) TD = { text: '', list: p.list || (S.todoList || 'General'), _k: p._k = p._k || Math.random() };
    return `<div class="row" style="border:0;padding-top:4px"><span class="box" style="border-color:var(--ghost)"></span><input id="tdtext" class="grow quick" data-in="tdin" data-enter="tdsave" value="${esc(TD.text)}" placeholder="What needs doing?" enterkeyhint="done" autocomplete="off"></div>
    <div class="chips nowrap" style="margin-top:6px">${['General', 'Groceries', 'Goa packing'].map(c => `<button class="chip ${TD.list === c ? 'on' : ''}" data-a="tdset|list|${c}">${c}</button>`).join('')}</div>
    <div class="sp20"></div><button class="btn burnt" data-a="tdsave">Add</button>`;
  },
  after(el) { const i = el.querySelector('#tdtext'); if (i) setTimeout(() => i.focus(), 250); },
};
Object.assign(ACT, {
  tdin: v => { TD.text = v; },
  tdset: (k, v) => { TD[k] = v; resheet(); },
  tdsave: () => {
    if (!TD.text.trim()) { toast('Type what needs doing'); return; }
    const t = TD.text.trim(); S.todos.push({ id: 't' + Date.now(), text: t, list: TD.list, by: 'You', done: false });
    S.todoList = TD.list; TD = null; closeSheet(true); refresh(); toast(`Added ${esc(t)}`);
  },
  tdquick: (v, l) => { const t = String(v || '').trim(); if (!t) return; S.todos.push({ id: 't' + Date.now(), text: t, list: l || 'General', by: 'You', done: false }); refresh(); const i = cur().el.querySelector('input.quick'); if (i) i.focus(); },
});

// ================= HABITS =================
SCREENS.habits = {
  tab: 'time', family: 'habits',
  render(p) {
    const daily = S.habits.filter(h => h.unit === 'day'), allDaily = daily.every(h => h.done), streak = 17 + (allDaily ? 1 : 0);
    const off = 3, cells = [];
    for (let i = 0; i < off; i++) cells.push('<div></div>');
    for (let d = 1; d <= 31; d++) { const k = d < 21 ? (d === 3 ? 's' : 'k') : d === 21 && allDaily ? 'k' : ''; cells.push(`<div class="hcell ${k} ${d === 21 ? 'today' : ''}">${d}</div>`); }
    const groups = ['Morning', 'Evening', 'Night'];
    const left = daily.filter(h => !h.done);
    const moods = ['Low', 'Meh', 'Okay', 'Good', 'Great'], mc = ['#C75A55', '#C9846A', '#C2AE84', '#56933A', '#647F22'];
    const face = i => `<svg width="30" height="30" viewBox="0 0 30 30" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"><path d="${['M9 21C11.5 17.5 18.5 17.5 21 21', 'M9 20C12 18.5 18 18.5 21 20', 'M9 19H21', 'M9 17C12 21 18 21 21 17', 'M8 16C11 23 19 23 22 16Z'][i]}"/></svg>`;
    return `${p && p.back ? backBar() : ''}<div class="hdr"><div><h1 class="h1">Habits</h1><div class="sub">${S.habits.length} habits</div></div><div class="hdr-r"><button class="iconbtn burnt" data-a="sheet|addHabit" aria-label="Add a habit">${i2('btnplus', 14)}</button><span class="pillbtn" style="padding:0 12px 0 4px">${avatar('You', 30)} You</span></div></div>
    <div class="inkrule"></div><div class="between" style="margin-top:10px"><span class="lab burnt" style="display:flex;gap:4px;align-items:center">${i2('flame', 16)}Your streak</span><span class="lab">Your best yet</span></div>
    <div style="display:flex;gap:14px;align-items:flex-end;margin-top:6px"><span style="font-family:var(--f-num);font-size:85px;line-height:82px;letter-spacing:-.06em">${streak}</span><span style="padding-bottom:8px"><div class="b6" style="font-size:22px">days in a row</div><div class="meta">every habit kept</div></span></div>
    <div class="between" style="margin:18px 0 8px"><span class="b6">October</span><span style="display:flex;gap:8px">${i2('left', 18)}${i2('right', 18)}</span></div>
    <div class="week" style="margin-bottom:4px">${'MTWTFSS'.split('').map(x => `<div class="wd">${x}</div>`).join('')}</div><div style="display:grid;grid-template-columns:repeat(7,1fr);gap:6px">${cells.join('')}</div>
    <div class="between meta" style="margin-top:10px;font-size:12px"><span>None</span><span style="flex:1;margin:0 8px;height:4px;border-radius:2px;background:linear-gradient(90deg,#fff,var(--kept-soft),var(--under))"></span><span>All done</span></div>
    <div style="margin-top:12px;font-size:15px">${left.length ? `<b>${left.length} left:</b> ${left.map(h => esc(h.name)).join(', ')}${left.some(h => h.id === 'h4') ? ' at <span class="m">10</span> PM' : ''} keeps it going.` : '<b class="good">All done today.</b> The streak goes on.'}</div>
    <button class="row" style="margin-top:6px" data-a="toast|Rest days keep a streak on an off day"><span class="gr">${i2('pause', 22)}</span><span class="grow"><div class="t">2 rest days left</div><div class="s">Use one on an off day and the streak stays.</div></span>${chev()}</button>
    <div class="sec">${sech('Today', 'Wed 21 Oct')}${groups.map(g => { const l = S.habits.filter(h => h.when === g); if (!l.length) return ''; return `<div class="lab" style="margin:12px 0 2px">${g}</div><div class="rows">${l.map(h => `<div class="row"><button class="circ ${h.done ? 'done' : ''}" data-a="hab|${h.id}" aria-label="Tick ${esc(h.name)}" style="${!h.done && h.week ? 'border-color:var(--good);border-right-color:var(--line);border-bottom-color:var(--line)' : ''}">${h.done ? i2('check', 14) : ''}</button><button class="grow" style="display:flex;align-items:center;gap:12px;text-align:left" data-a="go|habit|id=${h.id}"><span class="grow"><div class="t">${esc(h.name)}</div><div class="s">${h.freq}${h.with ? ' · with Ancy' : ''}${h.week ? nums(` · ${h.week[0]} of ${h.week[1]} this week`) : ''}</div>${last14(h)}</span>${(() => { // Streak as its own badge (Ancy, 24 Nov: "the streak is the main gamified element, it needs its own hierarchy").
        // Burnt and lit once today is kept (or the week's target is met); calm grey with the flame out while it's still open.
        const kept = h.done || (h.week && h.week[0] >= h.week[1]);
        return `<span style="flex:none;width:68px;padding:8px 0 7px;border-radius:16px;background:${kept ? '#F6E3D8' : 'var(--mist)'};display:flex;flex-direction:column;align-items:center" aria-label="${h.streak} ${h.unit} streak"><span style="display:flex;color:${kept ? 'var(--burnt)' : 'var(--ghost)'}">${i2('flame', 18)}</span><span class="m" style="font-size:26px;line-height:28px;letter-spacing:-.04em;color:${kept ? 'var(--burnt)' : 'var(--ink)'}">${h.streak}</span><span style="font-size:13px;font-weight:600;color:${kept ? 'var(--burnt)' : 'var(--graphite)'}">${h.unit === 'week' ? (h.streak === 1 ? 'week' : 'weeks') : (h.streak === 1 ? 'day' : 'days')}</span></span>`; })()}</button></div>`).join('')}</div>`; }).join('')}</div>
    <div class="sec"><div class="sech"><span class="t">End of day</span><span class="mt" id="eodsave">${eodSaved()}</span></div>
      <div class="mood" style="margin-top:12px">${moods.map((m, i) => `<button class="${S.mood === i ? 'on' : ''}" data-a="mood|${i}"><span class="face" style="${S.mood === i ? `background:${mc[i]};border-color:${mc[i]};color:#fff` : ''}">${face(i)}</span>${m}</button>`).join('')}</div>
      <div style="margin-top:14px">${'<div class="lines thin" style="height:24px">' + Array.from({ length: 70 }, (_, i) => `<i style="height:${i % 14 === 0 ? 24 : 18}px;background:${S.mood === null ? 'var(--ghost)' : i < (S.mood + 1) * 14 ? mc[Math.floor(i / 14)] : 'var(--ghost)'}"></i>`).join('') + '</div>'}</div>
      <div class="chips" style="margin-top:14px">${['Motivated', 'Grateful', 'Calm', 'Tired', 'Loved', 'Stressed', 'Anxious', 'Angry', 'Proud'].map(f => `<button class="chip ${S.feels.has(f) ? 'on' : ''}" data-a="feel|${f}">${f}</button>`).join('')}</div>
      <div class="between" style="margin-top:14px"><span class="meta" style="display:flex;gap:6px;align-items:center">${avatar('Ancy', 20)}Ancy: calm, grateful</span><button class="link" style="padding:0" data-a="go|mood">Mood insights ${i2('arrow', 14)}</button></div>
      <div class="lab flab" style="margin-top:22px">Today in a line</div><div class="field" style="border-color:var(--line)"><input id="dline" data-in="dline" value="${esc(S.dayLine)}" placeholder="Start writing" style="font-size:16px" autocomplete="off"><span class="gr">${i2('image', 20)}</span><span class="gr">${i2('mic', 20)}</span></div>
      <div class="lab flab">Three good things</div>${[0, 1, 2].map(i => `<div class="field" style="border-color:var(--line)"><span class="m gr" style="font-size:14px">${i + 1}</span><input id="good${i}" data-in="good|${i}" value="${esc(S.goods[i])}" placeholder="Add one" style="font-size:16px" autocomplete="off"></div>`).join('')}</div>`;
  },
};
const eodSaved = () => S.mood !== null || S.feels.size || S.dayLine || S.goods.some(Boolean) ? `<span class="good" style="display:flex;gap:4px;align-items:center">${i2('check', 14)}Saved</span> · shared with Ancy` : 'Saves as you go';
const eodMark = () => { const m = document.querySelector('#eodsave'); if (m) m.innerHTML = eodSaved(); };
Object.assign(ACT, {
  mood: i => { S.mood = +i; refresh(); },
  feel: f => { S.feels.has(f) ? S.feels.delete(f) : S.feels.add(f); refresh(); },
  dline: v => { S.dayLine = v; eodMark(); },
  good: (v, i) => { S.goods[+i] = v; eodMark(); },
});
const L14 = { h1: 'kkkkkkkkkkkkk', h2: 'k.k.k.k.k..kk', h3: 'kk.kkk.kk.kkk', h4: 'kkkkkkkkkkkkk' };
function last14(h) {
  const p = (L14[h.id] || '.............') + (h.done ? 'k' : '-');
  // Clearer (Ancy, 24 Nov: "can these counts be more visible?"): 14 small squares, green for kept, grey for a
  // rest day, an outline for today if it's still open, and the count in words beside them.
  const kept = p.split('').filter(c => c === 'k').length;
  return `<div class="hbars" aria-label="${kept} of the last 14 days" style="align-items:center"><span style="display:flex;gap:3px">${p.split('').map(c => `<i style="width:10px;height:10px;border-radius:3px;box-sizing:border-box;background:${c === 'k' ? 'var(--good)' : c === '.' ? 'var(--line)' : 'transparent'};${c === '-' ? 'border:1.5px solid var(--ghost)' : ''}"></i>`).join('')}</span><span class="m" style="font-size:12px;color:var(--graphite);margin-left:8px">${kept}/14</span></div>`;
}
const HDET = {
  h1: { best: 'Best 31 days', since: 'Since Tue 29 Sep', days: 30, miss: [6], from: '22 Sep', stats: [['Kept in October', '21 of 21', 'so far'], ['With Ancy', '18 of 21', 'days together']], week: [1, 1], d: [['How often', 'Every day'], ['When', 'Morning, 7:00 AM'], ['Remind me', 'At 7:00 AM'], ['With', 'Ancy'], ['Started', 'Thu 13 Aug']] },
  h2: { best: 'Best 9 weeks', since: 'Since Mon 7 Sep', counts: [3, 3, 1, 3, 3, 3, 3, 3, 3], of: 3, from: '17 Aug', stats: [['In October', '8 sessions', 'on plan every week'], ['Last 10 weeks', '27', 'sessions in all']], week: [1, 1], d: [['How often', '3 a week'], ['When', 'Evening, any time'], ['Remind me', 'Off'], ['With', 'Just you'], ['Started', 'Mon 1 Jun']] },
  h3: { best: 'Best 6 weeks', since: 'Since Mon 21 Sep', counts: [5, 5, 5, 5, 3, 5, 5, 5, 5], of: 5, from: '17 Aug', stats: [['In October', '14 meals', 'cooked at home'], ['With Ancy', '11 of 14', 'cooked together']], week: [1, 1], d: [['How often', '5 a week'], ['When', 'Evening, any time'], ['Remind me', 'At 6:30 PM'], ['With', 'Ancy'], ['Started', 'Mon 3 Aug']] },
  h4: { best: 'Best 24 days', since: 'Since Sun 4 Oct', days: 30, miss: [11], from: '22 Sep', stats: [['Kept in October', '19 of 20', 'one night missed'], ['With Ancy', '15 of 20', 'nights together']], week: [1, 1], d: [['How often', 'Every day'], ['When', 'Night, 10:00 PM'], ['Remind me', 'At 10:00 PM'], ['With', 'Ancy'], ['Started', 'Mon 1 Jun']] },
};
SCREENS.habit = {
  tab: 'time', family: 'habits',
  render(p) {
    const h = S.habits.find(x => x.id === p.id);
    if (!h) return `${backBar()}<h1 class="h1">Stopped</h1><div class="sub">This habit is gone.</div>`;
    const D = HDET[h.id] || { best: 'New habit', since: h.unit === 'day' ? 'Starts tomorrow' : 'Starts this week', days: h.unit === 'day' ? 30 : 0, miss: [], counts: h.unit === 'week' ? [] : null, of: h.week ? h.week[1] : 3, from: '22 Sep', stats: [['Kept so far', '0', 'a fresh start'], ['With', h.with ? 'Ancy' : 'Just you', '']], week: [], d: [['How often', h.freq], ['When', h.when], ['Remind me', 'Off'], ['With', h.with ? 'Ancy' : 'Just you'], ['Started', 'Today']], fresh: 1 };
    const daily = h.unit === 'day', fresh = D.fresh;
    let bars;
    if (daily) { const n = D.days; bars = `<div style="display:flex;justify-content:space-between;margin-top:20px">${Array.from({ length: n }, (_, i) => { const last = i === n - 1, c = fresh ? 'var(--line)' : D.miss.includes(i) ? 'var(--burnt)' : last ? (h.done ? 'var(--good)' : 'var(--line)') : 'var(--good)'; return hatch(c, 28, 3, 1, 'width:7px'); }).join('')}</div><div class="ticks"><span>${D.from.toUpperCase()}</span><span>21 OCT</span></div>`; }
    else { const cs = (D.counts || []).concat([h.week ? h.week[0] : 0]), pad = 10 - cs.length; bars = `<div style="display:flex;justify-content:space-between;align-items:flex-end;height:48px;margin-top:20px">${Array.from({ length: pad }, () => '<i style="width:26px;height:1px;background:var(--line);display:block"></i>').join('')}${cs.map((c, i) => { const last = i === cs.length - 1, col = last ? 'var(--ghost)' : c < D.of ? 'var(--burnt)' : 'var(--good)', hh = Math.max(4, Math.round(Math.min(1, c / D.of) * 44)); return `<span style="width:26px;border-top:1px solid ${col}">${hatch(col, hh - 1, 3)}</span>`; }).join('')}</div><div class="ticks"><span>${D.from.toUpperCase()}</span><span>THIS WEEK</span></div>`; }
    const days = 'MTWTFSS'.split(''), wk = daily ? days.map((d, i) => i < 2 ? (fresh ? 'soft' : 'done') : i === 2 ? (h.done ? 'done' : 'today') : 'soft') : days.map((d, i) => i < 2 && h.week && h.week[0] - (h.done ? 1 : 0) > i ? 'done' : i === 2 ? (h.done ? 'done' : 'today') : 'soft');
    const doneN = wk.filter(x => x === 'done').length;
    const wkMeta = daily ? nums(`${doneN} of 3 so far`) : h.week[0] >= h.week[1] ? 'Done for the week' : nums(`${h.week[1] - h.week[0]} more by Sun`);
    const streak = daily ? h.streak : h.streak, unitW = daily ? (streak === 1 ? 'day' : 'days') : (streak === 1 ? 'week' : 'weeks');
    return `${backBar(`<button class="pillbtn" data-a="toast|Editing habits comes with the next update">Edit</button>`)}
    <h1 class="h1">${esc(h.name)}</h1>
    <div class="between" style="margin-top:24px"><span class="lab burnt">${daily ? 'Day streak' : 'Week streak'}</span><span class="lab">${nums(D.best)}</span></div>
    <div style="display:flex;gap:14px;align-items:flex-end;margin-top:6px"><span style="font-family:var(--f-num);font-size:85px;line-height:82px;letter-spacing:-.06em">${streak}</span><span style="padding-bottom:8px"><div class="b6" style="font-size:22px">${unitW} in a row</div><div class="meta">${nums(D.since)}</div></span></div>
    ${bars}
    <div style="display:grid;grid-template-columns:1fr 1fr;gap:16px;margin-top:22px;border-top:1px solid var(--line);padding-top:14px">${D.stats.map(([l, v, m]) => `<div><div class="lab">${l}</div><div class="m" style="font-size:22px;margin-top:6px">${v}</div><div class="meta" style="margin-top:2px">${m}</div></div>`).join('')}</div>
    <div class="sec">${sech('This week', wkMeta)}<div style="display:flex;justify-content:space-between;margin-top:10px">${wk.map((st, i) => `<button style="display:flex;flex-direction:column;align-items:center;gap:6px" data-a="${i === 2 ? 'hab|' + h.id : ''}"><span class="circ ${st === 'done' ? 'done' : ''}" style="width:30px;height:30px;${st === 'soft' ? 'border-color:var(--ghost)' : ''}">${st === 'done' ? i2('check', 16) : ''}</span><span class="lab" style="font-size:12px;${i === 2 ? 'color:var(--burnt)' : ''}">${days[i]}</span></button>`).join('')}</div></div>
    <div class="sec">${sech('Details', 'Edit anytime')}${D.d.map(([k, v]) => `<button class="drow" data-a="toast|Editing habits comes with the next update"><span>${k}</span><span class="v">${nums(v)} ${i2('right', 18)}</span></button>`).join('')}</div>
    <div class="between" style="margin-top:18px"><button class="gr" style="font-size:16px;font-weight:500" data-a="habPause|${h.id}">Pause for a few days</button><button class="burnt b6" style="font-size:16px" data-a="habStop|${h.id}">Stop this habit</button></div>`;
  },
};
Object.assign(ACT, {
  habPause: id => toast('Paused till Sun 25 Oct. The streak waits'),
  habStop: id => { const i = S.habits.findIndex(x => x.id === id), h = S.habits[i]; S.habits.splice(i, 1); back(); toast(`${esc(h.name)} stopped`, () => S.habits.splice(i, 0, h)); },
});
SCREENS.mood = {
  tab: 'more', family: 'mood',
  render() {
    const MC = ['#C75A55', '#C9846A', '#C2AE84', '#56933A', '#647F22'], ML = ['Low', 'Meh', 'Okay', 'Good', 'Great'];
    const you = [3, 2, 4, 3, 1, 3, S.mood ?? 3], ancy = [2, 3, 4, 4, 2, 3, 3], all = you.concat(ancy);
    const cnt = ML.map((_, i) => all.filter(v => v === i).length), mode = cnt.indexOf(Math.max(...cnt)), gg = all.filter(v => v >= 3).length;
    const base = { Calm: 6, Grateful: 5, Motivated: 4, Tired: 3 }; S.feels.forEach(f => base[f] = (base[f] || 0) + 1);
    const felt = Object.entries(base).sort((a, b) => b[1] - a[1]).slice(0, 4);
    const goods = S.goods.filter(x => x.trim()).map(x => [x, 'You · Today', 'You']).concat([['Lyla finally sat on command', 'You · Thu 15', 'You'], ['Pancakes on the balcony', 'Ancy · Sat 17', 'Ancy'], ['Amma’s call ran an hour', 'You · Mon 19', 'You']]).slice(0, 3);
    const face = i => `<svg width="30" height="30" viewBox="0 0 30 30" fill="none" stroke="#fff" stroke-width="1.8" stroke-linecap="round"><path d="${['M9 21C11.5 17.5 18.5 17.5 21 21', 'M9 20C12 18.5 18 18.5 21 20', 'M9 19H21', 'M9 17C12 21 18 21 21 17', 'M8 16C11 23 19 23 22 16Z'][i]}"/></svg>`;
    const row = (who, arr) => `<div style="display:grid;grid-template-columns:66px repeat(7,1fr);align-items:center;height:36px"><span style="display:flex;gap:8px;align-items:center" class="b6">${avatar(who, 24)}<span style="font-size:15px">${who}</span></span>${arr.map(m => `<span style="display:grid;place-items:center"><i title="${ML[m]}" style="display:block;width:26px;height:26px;border-radius:13px;background:${MC[m]}"></i></span>`).join('')}</div>`;
    return `${backBar()}
    <div class="hdr" style="align-items:flex-start"><div><h1 class="h1">Mood insights</h1><div class="sub">Last 7 days · with Ancy</div></div>${avatar('Both', 30)}</div>
    <div class="between" style="margin-top:22px"><span class="lab">Mostly</span><span class="lab">${nums('14 check-ins')}</span></div>
    <div style="display:flex;gap:14px;align-items:center;margin-top:6px"><span class="b7" style="font-size:54px;line-height:60px;letter-spacing:-.02em">${ML[mode]}</span><span style="width:56px;height:56px;border-radius:28px;background:${MC[mode]};display:grid;place-items:center">${face(mode)}</span></div>
    <div class="meta" style="font-size:16px;margin-top:4px">${nums(`Good or Great on ${gg} of them.`)}</div>
    <div class="sec">${sech('Day by day')}
      <div style="display:grid;grid-template-columns:66px repeat(7,1fr);margin-top:12px"><span></span>${'TFSSMTW'.split('').map((d, i) => `<span class="lab" style="text-align:center;${i === 6 ? 'color:var(--burnt)' : ''}">${d}</span>`).join('')}</div>
      ${row('You', you)}${row('Ancy', ancy)}
      <div class="meta" style="display:flex;gap:12px;margin:10px 0 0 66px;font-size:13px">${ML.map((m, i) => `<span style="display:flex;gap:5px;align-items:center"><i style="width:8px;height:8px;border-radius:4px;background:${MC[i]};display:block"></i>${m}</span>`).join('')}</div></div>
    <div class="sec">${sech('Felt most')}<div class="rows">${felt.map(([f, n]) => `<div class="row"><span class="grow t">${f}</span><span class="hbars" style="margin:0">${Array.from({ length: 14 }, (_, i) => `<i style="height:18px;background:${i < n ? 'var(--ink)' : 'var(--ghost)'}"></i>`).join('')}</span><span class="meta" style="width:64px;text-align:right">${nums(n + ' times')}</span></div>`).join('')}</div></div>
    <div class="card" style="margin-top:22px"><div class="lab">Stands out</div><div class="b6" style="font-size:20px;margin-top:6px">Saturday was your best day.</div><div class="meta" style="font-size:15px;margin-top:4px">Both Great. Every habit kept, lunch cooked at home together.</div></div>
    <div class="sec">${sech('Three good things', 'From your week')}<div class="rows">${goods.map(([t, m, w]) => `<div class="row">${avatar(w, 28)}<span class="grow"><div class="t">${esc(t)}</div><div class="s">${nums(m)}</div></span></div>`).join('')}</div></div>
    <div class="meta" style="margin-top:14px">Only you two see this.</div>`;
  },
};
let HB = null;
SHEETS.addHabit = {
  full: true,
  render(p) {
    if (!HB || HB._k !== p._k) HB = { name: '', freq: 'Weekdays', days: new Set([0, 1, 2, 3, 4]), times: 3, with: 'Just you', _k: p._k = p._k || Math.random() };
    const f = HB.freq, setDays = { 'Every day': [0, 1, 2, 3, 4, 5, 6], Weekdays: [0, 1, 2, 3, 4], Weekends: [5, 6] };
    const dn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return `<div class="topbar">${i1('habit')}<span class="stepper">New habit</span></div><h2 class="title">What’s the habit?</h2>
    <div class="lab flab">Name</div><div class="field"><input id="hbname" data-in="hbin" value="${esc(HB.name)}" placeholder="Stretch" autocomplete="off">${i2('edit', 18)}</div>
    <div class="lab flab">How often</div><div class="chips">${['Every day', 'Weekdays', 'Weekends', 'Times a week', 'Custom'].map(c => `<button class="chip ${f === c ? 'on' : ''}" data-a="hbset|${c}">${c}</button>`).join('')}</div>
    ${f === 'Times a week' ? `<div class="between" style="margin-top:16px"><span class="b6">Times a week</span><span style="display:flex;gap:14px;align-items:center;background:var(--paper);border-radius:20px;padding:4px 6px"><button class="iconbtn" style="width:32px;height:32px" data-a="hbtimes|-1">−</button><span class="m" style="font-size:18px">${HB.times}</span><button class="iconbtn" style="width:32px;height:32px" data-a="hbtimes|1">+</button></span></div><div class="meta" style="margin-top:8px">${nums(`Any ${HB.times} days count. The streak is by the week.`)}</div>`
      : `<div style="display:flex;justify-content:space-between;margin-top:14px">${'MTWTFSS'.split('').map((d, i) => `<button data-a="hbday|${i}" style="width:40px;height:40px;border-radius:20px;font-weight:600;display:grid;place-items:center;${HB.days.has(i) ? 'background:var(--paper);box-shadow:inset 0 0 0 1.5px var(--ink)' : 'color:var(--mid);border:1px solid var(--line)'}">${d}</button>`).join('')}</div><div class="meta" style="margin-top:8px">${f === 'Custom' ? [...HB.days].sort().map(i => dn[i]).join(', ').replace(/, ([^,]*)$/, ' and $1') + '. Tap a day to change it.' : 'Tap any day to make your own.'}</div>`}
    <div class="drow" style="margin-top:6px"><span>When</span><span class="v">${f === 'Times a week' ? 'Evening, any time' : nums('Morning, 7:00 AM')} ${i2('right', 18)}</span></div>
    <div class="drow"><span>Remind me</span><span class="v">${f === 'Times a week' ? 'Off' : nums('At 7:00 AM')} ${i2('right', 18)}</span></div>
    <div class="lab flab">With</div><div class="chips">${['Just you', 'With Ancy'].map(c => `<button class="chip ${HB.with === c ? 'on' : ''}" data-a="hbwith|${c}">${c}</button>`).join('')}</div>
    <div class="meta" style="margin-top:12px">${f === 'Times a week' ? nums(`Starts this week. ${HB.times} to go by Sun 25 Oct.`) : 'Starts tomorrow, with your morning habits.'}</div>
    <div class="sp24"></div><button class="btn burnt" data-a="hbsave">Save habit</button>`;
    function _() { return setDays; }
  },
};
Object.assign(ACT, {
  hbin: v => { HB.name = v; },
  hbset: f => { HB.freq = f; const m = { 'Every day': [0, 1, 2, 3, 4, 5, 6], Weekdays: [0, 1, 2, 3, 4], Weekends: [5, 6], Custom: [0, 2, 4] }[f]; if (m) HB.days = new Set(m); resheet(); },
  hbday: i => { i = +i; HB.days.has(i) ? HB.days.delete(i) : HB.days.add(i); HB.freq = HB.days.size === 7 ? 'Every day' : 'Custom'; resheet(); },
  hbtimes: d => { HB.times = Math.max(1, Math.min(7, HB.times + +d)); resheet(); },
  hbwith: w => { HB.with = w; resheet(); },
  hbsave: () => {
    if (!HB.name.trim()) { toast('Name the habit first'); return; }
    S.habits.push({ id: 'h' + Date.now(), name: HB.name.trim(), freq: HB.freq === 'Times a week' ? HB.times + ' a week' : HB.freq, with: HB.with === 'With Ancy', when: HB.freq === 'Times a week' ? 'Evening' : 'Morning', streak: 0, unit: HB.freq === 'Times a week' ? 'week' : 'day', done: false, week: HB.freq === 'Times a week' ? [0, HB.times] : null });
    const n = HB.name.trim(); HB = null; closeSheet(true); root('habits'); toast(`${esc(n)} starts tomorrow`);
  },
});

// ================= + PICKER (Ancy, 18 Nov: only what you add often: Spend, Saving, Plan, To-do. Bills, loans and habits are added from their own pages) =================
SHEETS.picker = {
  render() {
    const t = (ic, l, a) => `<button class="tile pk" data-a="${a}">${i1(ic, 54)}<span>${l}</span></button>`;
    const nam = S.spends.find(s => s.name.startsWith('Namdhari')) || SEED.spends.find(s => s.name.startsWith('Namdhari'));
    return `<h2 class="h2" style="margin:4px 0 18px">What are you adding?</h2>
    <div class="picker-tiles four">${t('spend', 'Spend', 'step|addSpend')}${t('savings', 'Saving', 'step|addSaving')}${t('plan', 'Plan', 'step|addPlan')}${t('todo', 'To-do', 'step|addTodo')}</div>
    <div class="sec">${sech('Add again', '2')}
      <button class="row" data-a="step|addSpend|again=${nam ? nam.id : ''}"><span class="gr">${i2('repeat', 20)}</span><span class="grow"><div class="t">Namdhari’s</div><div class="s">Groceries · both of you · UPI</div></span><span class="as" style="font-size:14px">Last ${mny(842)}</span></button>
      <button class="row" data-a="step|addSaving|kind=One-time|amt=5000|goal=Emergency fund"><span class="gr">${i2('repeat', 20)}</span><span class="grow"><div class="t">Emergency fund</div><div class="s">Savings · both of you · Bank ••7781</div></span><span class="as" style="font-size:14px">Last ${mny(5000)}</span></button></div>`;
  },
};

// ================= TIME and MORE front doors (Ancy, 18 Nov: Home · Money · Time · More). Simple until Round 3 designs them =================
function door(act, icon, title, sub) {
  return `<button class="row door" data-a="${act}"><span class="ib">${i2(icon, 20)}</span><span class="grow"><div class="t">${title}</div><div class="s">${nums(sub)}</div></span><span class="chev">${i2('chev16', 16)}</span></button>`;
}
SCREENS.time = {
  tab: 'time',
  render() {
    const day1 = S.scn === 'dayone', today = S.plans.filter(p => p.day === S.day), next = !day1 && S.plans.find(p => p.id === 'p5');
    const daily = S.habits.filter(h => h.unit === 'day'), streak = 17 + (daily.every(h => h.done) ? 1 : 0), left = habitsLeftToday();
    return `<div class="hdr"><div><h1 class="h1">Time</h1><div class="sub">${S.scn === 'dayone' ? 'Mon 1 Jun' : nums('Wed 21 Oct')}</div></div></div>
    <div class="sp12"></div><div class="lab">Next up</div>
    ${next ? `<button class="card nextup" data-a="sheet|planSheet|p5"><span class="m nt">7:00<span class="lab">PM</span></span><span class="grow"><div class="t">Call with Amma</div><div class="s">Both of you · in 30 min</div></span>${avatar('Both', 30)}</button>`
      : `<div class="meta" style="padding:10px 0 4px">Nothing planned yet. Add a plan with the + button.</div>`}
    <div class="sec"><div class="rows">
      ${door('go|calendar|back=1', 'calendar', 'Calendar', day1 ? 'Nothing planned yet' : `${today.length} plans today`)}
      ${door('go|habits|back=1', 'flame', 'Habits', day1 ? 'Start your first habit' : `${left ? left + ' left today · ' : 'All done today · '}${streak}-day streak`)}
    </div></div>`;
  },
};
SCREENS.more = {
  tab: 'more',
  render() {
    const open = openTodos().length;
    return `<div class="hdr"><div><h1 class="h1">More</h1></div></div>
    <div class="sec" style="margin-top:8px"><div class="rows">
      ${door('go|todo|back=1', 'tasks', 'To-do lists', open ? `${open} open` : 'All done')}
      ${door('go|mood|back=1', 'note', 'Mood', 'Mostly good this week')}
    </div></div>`;
  },
};

// ================= DESIGN KIT (Round 1): the charts and widgets, live, from the side panel =================
SCREENS.kit = {
  tab: 'home',
  render() {
    const wl = S.emis.find(e => e.id === 'e1'), ls = loanSeries(activeEmis()), P = payPlan(), sv = savingsSeries();
    const bills = bsItems().map(x => ({ paid: isPaid(x), amt: x.amt, name: x.name, due: x.due }));
    const kq = (h, q) => `<div class="kit-h">${h}</div><div class="kit-q">${q}</div>`;
    const tot = ls.values[0] ? null : null;
    return `${backBar()}<h1 class="h1">Design kit</h1><div class="sub">v2 · from Ancy’s references</div>
    ${kq('Spent against budget', 'Are we spending inside the budget?')}${budgetArc({ spent: spentTotal(), budget: S.budget || 50000, day: S.day, days: S.daysInMonth })}
    ${kq('Loans going down', 'When are we loan-free?')}<div class="between" style="align-items:flex-end"><div><div class="m" style="font-size:40px;letter-spacing:-.06em;line-height:1">${short(ls.values[ls.today])}</div><div class="meta">left to pay</div></div>${deltaTag(short(ls.values[ls.today - 1] - ls.values[ls.today]) + ' this month', 'down', true)}</div><div class="sp12"></div>${payoffLine2(ls)}
    ${statRow([['Every month', short(activeEmis().reduce((a, e) => a + e.amt, 0))], ['Paid back', '47%'], ['Loans', activeEmis().length + '']])}
    ${kq('EMIs paid', 'How much of this loan is paid back?')}<div class="meta" style="margin-bottom:10px">${esc(wl.name)}</div>${dotGrid({ paid: wl.total - wl.left, total: wl.total })}
    ${kq('Worth growing', 'Is our money growing?')}<div class="between" style="align-items:flex-end"><div><div class="m" style="font-size:40px;letter-spacing:-.06em;line-height:1">₹${fmt(sv.worth[11])}</div><div class="meta">worth now</div></div>${deltaTag('₹' + fmt(sv.worth[11] - sv.put[11]) + ' · 7.9%', 'up', true)}</div><div class="sp12"></div>${growthFuture(sv)}
    ${insightCard('Future you, at this pace', 'Keep the ₹19,000 SIPs going and it grows on its own.', 'good')}
    ${kq('Bills this month', 'Is everything paid?')}${billsCal({ items: bills })}
    ${kq('Where the pay goes', 'Does every rupee have a job?')}${splitBand([{ l: 'Loans', v: P.loans, c: CK.ink }, { l: 'Bills', v: P.rent + P.subs, c: CK.graphite }, { l: 'Savings', v: P.sav, c: CK.good }, { l: 'Budget', v: P.bud, c: CK.mid }, { l: 'No plan', v: P.free > 0 ? P.free : 0, hatch: 1 }])}
    ${kq('Goal ring', 'How close is this goal?')}<div style="display:flex;gap:18px;align-items:center">${goalRing({ put: 27500, target: 40000 })}<div><div class="b6">Amma &amp; Appa’s gift</div><div class="meta">${nums('₹12,500 to go')}</div><div style="margin-top:8px">${tokens(4, 1, 1, 4)}</div></div></div>
    <div class="kit-h" style="margin-top:36px">Widgets</div><div class="kit-q">Small and wide. A label, one number, one picture, one line.</div>
    <div class="wgrid">${['moneyLeft', 'spent', 'bills', 'nextPlan', 'streak', 'todo', 'loanFree', 'savings', 'goal'].map(k => widget2(k)).join('')}</div>
    <div class="kit-h">Edit Home</div><div class="kit-q">Hold a widget to move it. Tap − to take it off.</div>
    <div class="wgrid">${widget('spent', { edit: 1 })}${widget('todo', { edit: 1 })}</div><div class="sp40"></div>`;
  },
};
