// ================= HOME (Round 2, 19 Nov): your widgets =================
// Each of you has your own Home. Hold a widget (or tap Edit Home) to move it, − to take it off, + Add a widget.
// A missed payment or the month report sits on top as one card and can't be taken off.
const HOME_DEFAULT = ['spent', 'bills', 'nextPlan', 'streak', 'gallery', 'bigDays', 'goal', 'todoWide', 'loanFree', 'savings']; // Ancy's Home (23 Nov), no repeats; still being arranged
const WIDE = ['moneyLeft', 'goal', 'nextPlan', 'todoWide'];
const TALL = ['streak']; // half width, two rows tall (Ancy, 23 Nov: streak "vertically long", half, not full width)
const W_NAMES = { goal: 'Goals', moneyLeft: 'Money left', spent: 'Spent', bills: 'Bills', nextPlan: 'Next plan', streak: 'Streak', todoWide: 'To-do', todo: 'To-do, small', loanFree: 'Loan-free in', savings: 'Savings', bigDays: 'Big days', gallery: 'Photos' };
const W_ALL = ['moneyLeft', 'spent', 'bills', 'nextPlan', 'streak', 'todoWide', 'loanFree', 'bigDays', 'gallery', 'savings', 'goal', 'todo'];
const homeList = () => (S.home = S.home || HOME_DEFAULT.slice());

function homeWidget(kind) {
  const day1 = S.scn === 'dayone';
  if (kind === 'moneyLeft') {
    const inc = monthIn();
    if (!inc) return `<button class="wg wide" data-a="sheet|addIncome|kind=Every month"><div class="wg-lab">${i2('wallet', 14)}<span>Money left · ${S.monthName}</span></div>
      <div class="wg-num" style="font-family:var(--f-word);font-weight:700;font-size:22px;letter-spacing:0">Add your income</div><div class="wg-line">See what’s left after bills, loans and savings.</div></button>`;
    const exp = expensesTotal(), sav = sipTotal(), left = moneyLeft(), [pE, pS, pL] = shares([exp, sav, Math.max(0, left)]);
    const toPay = S.day === 1 ? 'Payday today' : nums(`${S.daysInMonth - S.day + 1} days to payday`);
    // Ancy's Money left (23 Nov, Figma 608:6345): three steps rising to what's left. Expenses is a flat rule,
    // Saved a short green hairline block, Left the tallest block in burnt. Each rule carries its label.
    const step = (cls, name, v) => `<div class="ml-step ${cls}"><div class="ml-l">${name} <b class="m">${v}%</b></div><i class="ml-r"></i><i class="ml-h"></i></div>`;
    return `<button class="wg wide ml" data-a="root|money"><div class="wg-lab">${i2('wallet', 14)}<span>Money left</span><span class="wg-lab-r"><span>${toPay}</span></span></div>
      <div class="ml-num m ${left < 0 ? 'burnt' : ''}">${left < 0 ? '−' : ''}₹${fmt(Math.abs(left))}</div>
      <div class="ml-steps">${step('e', 'Expenses', pE)}${step('s', 'Saved', pS)}${step('l', 'Left', pL)}</div></button>`;
  }
  if (kind === 'spent') {
    const sp = spentTotal(), b = S.budget || 0;
    if (!b) return `<button class="wg" data-a="sheet|budget"><div class="wg-lab">${i2('card', 14)}<span>Spent</span></div><div class="wg-num m">${short(sp)}</div><div class="wg-body"></div><div class="wg-line" style="white-space:normal">No budget yet. <span class="burnt">Set one</span></div></button>`;
    return spentDial(sp, b);
  }
  if (kind === 'nextPlan') {
    const next = !day1 && S.plans.find(p => p.id === 'p5');
    if (!next) return `<button class="wg" data-a="sheet|addPlan"><div class="wg-lab">${i2('calendar', 14)}<span>Next plan</span></div><div class="wg-num" style="font-family:var(--f-word);font-weight:700;font-size:22px;letter-spacing:0">Free</div><div class="wg-body"><div class="meta" style="font-size:14px">Nothing planned yet.</div></div><div class="wg-line"><span class="burnt">Add a plan</span></div></button>`;
    return nextPlanWidget(next);
  }
  if (kind === 'streak') {
    if (day1) return `<button class="wg wide" data-a="go|habits|back=1"><div class="wg-lab">${i2('flame', 14)}<span>Habits</span></div><div class="wg-num m">0<span> day streak</span></div><div class="wg-line">Start your first habit</div></button>`;
    return habitsWidget();
  }
  if (kind === 'todoWide') {
    const o = openTodos(), shown = o.slice(0, 3);
    return `<div class="wg wide wg-list"><button class="wg-lab" data-a="go|todo|back=1" style="width:100%">${i2('tasks', 14)}<span>To-do</span><span class="wg-lab-r"><span>${o.length ? nums(o.length + ' open') : 'All done'}</span>${i2('chev16', 14)}</span></button>
      <div class="wg-rows">${shown.map(t => `<button class="wg-row" data-a="todo|${t.id}"><span class="box"></span><span class="grow">${esc(t.text)}</span>${avatar(t.by, 22)}</button>`).join('')}
      <div class="wg-row"><span class="box add">${i2('plus', 14)}</span><input class="grow quick" placeholder="Add to the list" data-enter="tdquick|General" enterkeyhint="done" autocomplete="off"></div></div></div>`;
  }
  if (kind === 'bills') return billsWidget();
  if (kind === 'goal') return day1 ? widget2(kind) : goalsWidget();
  if (kind === 'loanFree') return loanFreeWidget() || widget2(kind);
  if (kind === 'bigDays') return bigDaysWidget();
  if (kind === 'gallery') return galleryWidget();
  if (kind === 'savings') return savingsWidget();
  return widget2(kind);
}
function homeCard() { // one card at a time; it can't be taken off Home
  const card = (ring, title, line, a1, l1, a2, l2) => `<div class="card hcard"><div class="hc-top">${ring ? '<span class="circ miss"></span>' : ''}<span class="grow"><div class="b6 hc-t">${title}</div><div class="meta">${line}</div></span></div><div class="hc-acts ${ring ? 'in' : ''}"><button class="btn burnt sm" data-a="${a1}">${l1}</button><button class="btn sm line" data-a="${a2}">${l2}</button></div></div>`;
  if (S.missedEmi) return card(1, nums('Missed ₹25,201 for Wedding loan'), 'Due Sun 25 Oct. Pay it today, then mark it paid.', 'sheet|didPay|e1', 'Mark it paid', 'remind', 'Remind me tonight');
  if (S.missedSaving) return card(1, nums('Missed ₹4,000 for Amma & Appa’s gift'), 'Due Sun 25 Oct. Put it in now, or skip this month.', 'sheet|didPut|c1', 'Put it in', 'skipSave', 'Skip this month');
  if (S.scn === 'monthend' && !S.reportSeen) return card(0, 'October report is ready', 'Ten minutes on the 1st, both of you. One look back, one decision.', 'homeReport', 'Open the report', 'homeLater', 'Later');
  // Payday (23 Nov): Money left came off Home. On the 1st, after the report, the money with no plan gets one nudge.
  if (S.day === 1 && regularPay() && !S.paydayJobSeen) { const free = Math.max(0, payPlan().free); if (free > 0) return card(0, nums(`₹${fmt(free)} has no plan yet`), 'Give it a job before it blends into the month. Savings first?', 'homeJob', 'Give it a job', 'homeJobLater', 'Later'); }
  return '';
}
// The headline is one thing, picked by when you open Home (Ancy, 23 Nov): a payment or the month comes first,
// then morning = the day ahead, afternoon = spends, evening = time together, night = what's left before bed.
const HOME_HOUR = { today: 18.5, dayone: 9.2, missed: 9.7, over: 8.1, monthend: 10.3 };
const homeHour = () => S.homeHour != null ? S.homeHour : (HOME_HOUR[S.scn] || 12);
function homeStatus() {
  if (S.missedEmi || S.missedSaving) return ['One EMI slipped by.', 'Sort it today.'];
  if (S.scn === 'dayone') return ['Welcome home, Saba.', 'Let’s set up money first.'];
  if (S.scn === 'monthend' && !S.reportSeen) return ['Payday! A fresh month.', 'Plan it together today.'];
  const sp = spentTotal(), b = S.budget || 0;
  if (b && sp > b) return ['October ran over budget.', 'Go slow till payday.'];
  const h = homeHour();
  if (h >= 5 && h < 12) return ['A full day ahead.', 'Free together from 7:30.'];
  if (h >= 12 && h < 17) return b && sp > b * S.day / S.daysInMonth ? ['Spends are a bit speedy.', 'One less takeaway?'] : ['Spends are on track.', 'Nice. Keep it going.'];
  if (h >= 17 && h < 22) return ['Free at 7:30.', 'Movie night?'];
  const left = S.habits.filter(x => x.unit === 'day' && !x.done);
  return left.length ? [left.length === 1 ? 'One habit left.' : `${left.length} habits left.`, `${left[0].name}?`] : ['All done for today.', 'Sleep well, you two.'];
}
// Notifications (Ancy, 24 Nov: "a notification icon so we can keep track of all recent notifications, date wise").
// Bell on Home with a burnt dot while something is new. The page groups by day; a tap opens the thing and marks it read.
const NOTIFS = [
  { id: 'n1', day: 'Today', t: '6:10 PM', ic: 'calendar', who: 'Ancy', text: 'Ancy asked: movie night at home, Thu 8 PM?', act: 'root|time' },
  { id: 'n2', day: 'Today', t: '5:00 PM', ic: 'note', text: 'HDFC Regalia’s statement is in. Does ₹26,872 match?', act: 'sheet|stmtCheck|k1' },
  { id: 'n3', day: 'Today', t: '9:00 AM', ic: 'receipt', text: 'Car insurance is due tomorrow · ₹3,600', act: 'go|bills|back=1' },
  { id: 'n4', day: 'Today', t: '7:05 AM', ic: 'flame', text: 'Morning walk done. 23 days in a row', act: 'go|habits|back=1', read: true },
  { id: 'n5', day: 'Yesterday', t: '9:40 PM', ic: 'repeat', who: 'Ancy', text: 'Ancy took tonight’s walk with Lyla and Cabo', act: 'go|routines|back=1', read: true },
  { id: 'n6', day: 'Yesterday', t: '8:15 PM', ic: 'wallet', text: 'Spends are ahead of pace. ₹11.6K of the budget left', act: 'root|spends', read: true },
  { id: 'n7', day: 'Mon 19 Oct', t: '10:30 AM', ic: 'gift', text: 'Riya’s birthday is on Friday. Plan something?', act: 'root|time', read: true },
  { id: 'n8', day: 'Mon 19 Oct', t: '10:00 AM', ic: 'savings', text: '₹19,000 went into savings for October', act: 'root|savings', read: true },
];
SCREENS.notifs = {
  tab: 'home',
  render(p = {}) {
    const u = NOTIFS.filter(n => !n.read).length, days = [...new Set(NOTIFS.map(n => n.day))];
    const row = n => `<button class="row" data-a="notif|${n.id}"><span class="w2-ib" style="flex:none;${n.read ? '' : 'color:var(--burnt)'}">${i2(n.ic, 20)}</span><span class="grow"><div class="t" style="font-weight:${n.read ? 500 : 600}">${nums(esc(n.text))}</div><div class="s">${nums(n.t)}${n.who ? ' · ' + n.who : ''}</div></span>${n.read ? '' : '<i style="flex:none;width:8px;height:8px;border-radius:4px;background:var(--burnt)"></i>'}</button>`;
    return `${p.back ? backBar(u ? '<button class="lab burnt" data-a="notifAll">Mark all read</button>' : '') : ''}<h1 class="h1">Notifications</h1><div class="sub">${u ? nums(`${u} new`) : 'You’re all caught up'}</div>
    ${days.map(d => `<div class="sec">${sech(d)}<div class="rows">${NOTIFS.filter(n => n.day === d).map(row).join('')}</div></div>`).join('')}
    <div class="meta" style="margin-top:22px">Cove keeps the last 30 days here.</div>`;
  },
};
Object.assign(ACT, {
  notif: id => { const n = NOTIFS.find(x => x.id === id); n.read = true; const [a, ...r] = n.act.split('|'); if (ACT[a]) ACT[a](...r); },
  notifAll: () => { NOTIFS.forEach(n => { n.read = true; }); refresh(); },
});
SCREENS.home = {
  tab: 'home',
  render() {
    const edit = S.homeEdit, list = homeList(), day1 = S.scn === 'dayone';
    // Pack the grid (2 columns): wide = 2 cols, tall = 2 rows, dense, then a half widget left alone in its row fills it.
    const cells = [], at = {}, free = (r, c) => !(cells[r] && cells[r][c]);
    list.forEach(k => { const w = WIDE.includes(k) ? 2 : 1, h = TALL.includes(k) ? 2 : 1;
      for (let r = 0; ; r++) for (let c = 0; c + w <= 2; c++) { let ok = true; for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (!free(r + y, c + x)) ok = false;
        if (ok) { for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) (cells[r + y] = cells[r + y] || [])[c + x] = k; at[k] = { r, c, w, h }; return; } } });
    list.forEach(k => { const p = at[k]; if (p.w === 1 && p.h === 1 && free(p.r, 1 - p.c)) { p.c = 0; p.w = 2; } });
    const place = k => { const p = at[k]; return `grid-row:${p.r + 1} / span ${p.h};grid-column:${p.c + 1} / span ${p.w}`; };
    const slot = k => `<div class="wg-slot ${at[k].w === 2 ? 'wide' : ''} ${TALL.includes(k) ? 'tall' : ''} ${edit ? 'edit' : ''}" style="${place(k)}" data-k="${k}">${homeWidget(k)}${edit ? `<button class="wg-x" data-a="homeDel|${k}" aria-label="Take ${W_NAMES[k]} off Home">−</button>` : ''}</div>`;
    const [l1, l2] = homeStatus();
    const head = edit
      ? `<div class="hdr" style="align-items:center"><div><h1 class="h1">Edit Home</h1><div class="sub">Hold and drag to move. Tap − to take one off.</div></div><button class="btn ink sm" style="width:auto;padding:0 18px" data-a="homeDone">Done</button></div>`
      : `<div class="hm-top"><button class="hm-us" data-a="go|profile|back=1" aria-label="Saba and Ancy, your profile">${avatar('Both', 28)}<span class="hm-names">Saba &amp; Ancy</span></button><span class="hm-top-r">${(() => { const u = NOTIFS.filter(n => !n.read).length; return `<button class="hm-set" data-a="go|notifs|back=1" aria-label="Notifications${u ? `, ${u} new` : ''}" style="position:relative;margin-right:0">${i2('bell', 22)}${u ? '<i style="position:absolute;top:6px;right:7px;width:9px;height:9px;border-radius:5px;background:var(--burnt)"></i>' : ''}</button>`; })()}<button class="hm-set" data-a="go|profile|back=1" aria-label="Profile and settings">${i2('settings', 22)}</button></span></div>
      <h1 class="h1 hm-h">${nums(l1)}<br><span class="mid">${nums(l2)}</span></h1>`;
    return `${head}<div class="sp20"></div>${homeCard()}
    <div class="wgrid" id="homegrid">${list.map(slot).join('')}
      ${edit ? `<button class="wg-add" data-a="sheet|addWidget">${i2('plus', 18)} Add a widget</button>` : ''}</div>
    ${edit ? '' : `<div class="sp20"></div><button class="pillbtn" style="margin:0 auto;display:flex;padding:0 16px;gap:6px" data-a="homeEdit">${i2('edit', 16)} Edit Home</button>
    <div class="sp24"></div><div class="meta" style="font-size:16px;color:var(--graphite);text-align:center">${day1 ? 'Add a few things and Home fills in.' : 'Two lives. One calm home.'}</div>`}<div class="sp24"></div>`;
  },
};
SHEETS.addWidget = {
  render() {
    const on = homeList(), hasTodo = on.includes('todoWide') || on.includes('todo');
    const left = W_ALL.filter(k => !on.includes(k) && !((k === 'todo' || k === 'todoWide') && hasTodo));
    return `<div class="lab">Your Home</div><h2 class="h2" style="margin-top:6px">Add a widget</h2><div class="meta">Tap one to add it. Ancy’s Home stays as she set it.</div><div class="sp16"></div>
    ${left.length ? `<div class="wgrid wg-pick">${left.map(k => `<div class="wg-slot ${WIDE.includes(k) ? 'wide' : ''}"><div class="wg-prev" role="button" tabindex="0" data-a="homeAdd|${k}" aria-label="Add ${W_NAMES[k]}">${homeWidget(k)}</div></div>`).join('')}</div>`
      : '<div class="meta" style="padding:8px 0 4px">Every widget is on your Home.</div>'}
    <div class="meta" style="margin-top:14px">More come with Routines, Mood and Documents.</div><div class="sp8"></div>`;
  },
};
Object.assign(ACT, {
  goalStep: d => { S.homeGoal = (S.homeGoal ?? 1) + (+d); refresh();
    const w = document.querySelector('#homegrid .gl2'); if (w) [w.querySelector('.gl-chip'), w.querySelector('.gl-main')].forEach(el => el && el.animate && el.animate([{ transform: `translateX(${+d * 28}px)`, opacity: 0 }, { transform: 'none', opacity: 1 }], { duration: 240, easing: 'cubic-bezier(.22,1,.36,1)' })); },
  homeJob: () => { S.paydayJobSeen = true; refresh(); sheet('payday'); },
  homeJobLater: () => { S.paydayJobSeen = true; refresh(); toast('It stays on Income', () => { S.paydayJobSeen = false; }); },
  homeAt: h => { if (S.scn !== 'today') setScenario('today'); closeSheet(true); S.homeHour = +h; const hh = Math.floor(+h), mm = Math.round((+h - hh) * 60); $('#sbtime').textContent = `${hh > 12 ? hh - 12 : hh}:${String(mm).padStart(2, '0')}`; root('home'); },
  homeEdit: () => { S.homeEdit = true; refresh(); },
  homeDone: () => { S.homeEdit = false; refresh(); },
  homeDel: k => { const l = homeList(), i = l.indexOf(k); if (i < 0) return; l.splice(i, 1); refresh(); toast(`${W_NAMES[k]} taken off Home`, () => { l.splice(i, 0, k); }); },
  homeAdd: k => { homeList().push(k); closeSheet(true); refresh(); toast(`${W_NAMES[k]} added to Home`); setTimeout(() => { const el = cur().el.querySelector(`.wg-slot[data-k="${k}"]`); if (el) el.scrollIntoView({ behavior: 'smooth', block: 'center' }); }, 350); },
  homeReport: () => { S.reportSeen = true; refresh(); sheet('report', { m: 'October' }); },
  homeLater: () => { S.reportSeen = true; refresh(); toast('The report stays on Spends', () => { S.reportSeen = false; }); },
});
// Goals widget (Ancy, 24 Nov): swipe left or right to flip goals; a tap opens Savings. A swipe never counts as a tap.
(() => {
  let sw = null, eatClick = false;
  document.addEventListener('pointerdown', e => { const w = e.target.closest && e.target.closest('#homegrid .gl2'); sw = w && !S.homeEdit ? { x: e.clientX, y: e.clientY } : null; });
  document.addEventListener('pointerup', e => {
    if (!sw) return; const dx = e.clientX - sw.x, dy = e.clientY - sw.y; sw = null;
    if (Math.abs(dx) > 36 && Math.abs(dx) > Math.abs(dy) * 1.4) { eatClick = true; setTimeout(() => { eatClick = false; }, 350); ACT.goalStep(dx < 0 ? 1 : -1); }
  });
  document.addEventListener('click', e => { if (eatClick && e.target.closest && e.target.closest('#homegrid .gl2')) { e.stopPropagation(); e.preventDefault(); eatClick = false; } }, true);
})();
// Hold a widget to start editing; in edit mode, drag one onto another to swap places.
(() => {
  let hold = null, drag = null, swallow = false; const eat = () => { swallow = true; setTimeout(() => { swallow = false; }, 450); };
  const grid = t => t.closest && t.closest('#homegrid');
  document.addEventListener('pointerdown', e => {
    if (!grid(e.target) || e.target.closest('.wg-x') || e.target.closest('input')) return;
    const slot = e.target.closest('.wg-slot'); if (!slot) return;
    if (!S.homeEdit) { hold = { x: e.clientX, y: e.clientY, t: setTimeout(() => { hold = null; eat(); S.homeEdit = true; refresh(); }, 520) }; return; }
    const r = slot.getBoundingClientRect(), k = r.width / slot.offsetWidth || 1;
    drag = { slot, x: e.clientX, y: e.clientY, k, moved: false }; try { slot.setPointerCapture(e.pointerId); } catch (_) { }
  });
  document.addEventListener('pointermove', e => {
    if (hold && Math.hypot(e.clientX - hold.x, e.clientY - hold.y) > 8) { clearTimeout(hold.t); hold = null; }
    if (!drag) return;
    const dx = (e.clientX - drag.x) / drag.k, dy = (e.clientY - drag.y) / drag.k;
    if (!drag.moved && Math.hypot(dx, dy) < 6) return;
    drag.moved = true; drag.slot.classList.add('drag'); drag.slot.style.transform = `translate(${dx}px,${dy}px) scale(1.03)`;
  });
  const end = e => {
    if (hold) { clearTimeout(hold.t); hold = null; }
    if (!drag) return; const d = drag; drag = null;
    if (!d.moved) return; eat();
    d.slot.style.visibility = 'hidden'; const under = document.elementFromPoint(e.clientX, e.clientY); d.slot.style.visibility = '';
    const t = under && under.closest('#homegrid .wg-slot'), l = homeList();
    if (t && t !== d.slot) { const a = l.indexOf(d.slot.dataset.k), b = l.indexOf(t.dataset.k); l.splice(a, 1); l.splice(b, 0, d.slot.dataset.k); }
    refresh();
  };
  document.addEventListener('pointerup', end); document.addEventListener('pointercancel', end);
  document.addEventListener('click', e => { if (swallow && grid(e.target)) { swallow = false; e.stopPropagation(); e.preventDefault(); } else swallow = false; }, true);
})();
