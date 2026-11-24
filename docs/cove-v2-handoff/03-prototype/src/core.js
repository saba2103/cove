// ---------- helpers ----------
const $ = (s, r = document) => r.querySelector(s);
const esc = s => String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
function fmt(n) {
  n = Math.round(Math.abs(n));
  const s = String(n); if (s.length <= 3) return s;
  const last = s.slice(-3); let rest = s.slice(0, -3); const parts = [];
  while (rest.length > 2) { parts.unshift(rest.slice(-2)); rest = rest.slice(0, -2); }
  if (rest) parts.unshift(rest);
  return parts.join(',') + ',' + last;
}
const sign = n => n < 0 ? '−' : '';
const mny = (n, cls = '') => `<span class="m ${cls}">${sign(n)}₹${fmt(n)}</span>`;
const mnyS = (n, cls = '') => `<span class="m ${cls}">${n > 0 ? '+' : sign(n)}₹${fmt(n)}</span>`;
function shortK(n, floor) {
  const a = Math.abs(n), s = sign(n);
  const t = (v, d) => { let x = floor ? Math.floor(v * 10 ** d) / 10 ** d : +v.toFixed(d); return String(x).replace(/\.0$/, ''); };
  if (a >= 1e5) return s + '₹' + t(a / 1e5, a >= 1e6 ? 1 : 2).replace(/(\.\d)0$/, '$1') + 'L';
  if (a >= 1e4) return s + '₹' + t(a / 1e3, 1) + 'K';
  if (a >= 1e3) return s + '₹' + t(a / 1e3, 1) + 'K';
  return s + '₹' + Math.round(a);
}
const shk = (n, cls = '', floor) => `<span class="m ${cls}">${shortK(n, floor)}</span>`;
const heroM = (n, cls = '') => `<div class="hero ${cls}">${n < 0 ? '−' : ''}<span class="r">₹</span>${fmt(n)}</div>`;
const bigM = (n, cls = '') => `<div class="big ${cls}">${n < 0 ? '−' : ''}<span class="r">₹</span>${fmt(n)}</div>`;
// digits inside a sentence go mono
const nums = s => String(s).replace(/([+−-]?₹?\d(?:[\d,.:]*\d)?(?:%|K|L)?)/g, '<span class="m">$1</span>'); // a full stop or comma after a number stays in Urbanist
const pct = (a, b) => b ? Math.round(a / b * 100) : 0;
const avatar = (who, size = 28) => who === 'Both' || who === 'Both of you'
  ? `<span class="avs"><img class="av" style="width:${size}px;height:${size}px" src="${AV.You}" alt="You"><img class="av" style="width:${size}px;height:${size}px" src="${AV.Ancy}" alt="Ancy"></span>`
  : `<img class="av" style="width:${size}px;height:${size}px" src="${AV[who] || AV.You}" alt="${esc(who)}">`;
const CATC = { Groceries: 'var(--c-groceries)', Home: 'var(--c-home)', Health: 'var(--c-health)', Gifts: 'var(--c-gifts)', Fuel: 'var(--c-fuel)', Pets: 'var(--c-pets)', Travel: 'var(--c-travel)', 'Eating out': 'var(--c-eatingout)' };
const CATS = ['Groceries', 'Eating out', 'Home', 'Fuel', 'Pets', 'Travel', 'Health', 'Gifts'];
const DOW = ['Thu', 'Fri', 'Sat', 'Sun', 'Mon', 'Tue', 'Wed']; // Oct 2026: 1 Oct is Thursday
const dowOct = d => DOW[(d - 1) % 7];
const sech = (t, meta = '', a = '') => `<div class="sech"><span class="t">${t}</span>${a ? `<button class="mt" data-a="${a}">${meta}</button>` : `<span class="mt">${meta}</span>`}</div>`;
const chev = () => `<span class="chev">${i2('right', 18)}</span>`;
const linkTo = (txt, a) => `<div class="linkrow"><button class="link" data-a="${a}">${txt} ${i2('arrow', 14)}</button></div>`;
const backBar = (right = '') => `<div class="backbar"><button class="iconbtn" data-a="back" aria-label="Back">${i2('left')}</button>${right}</div>`;
function lineBars(n, filledTo, colorA, colorB, h = 26, cls = '') {
  let s = '';
  for (let i = 0; i < n; i++) s += `<i style="height:${h}px;background:${i < filledTo ? colorA : colorB}"></i>`;
  return `<div class="lines ${cls}" style="height:${h}px">${s}</div>`;
}
// 1px hatch, like the hand-drawn line graphics in Figma (pitch = line + gap)
const hatch = (color, h, pitch = 5, lw = 1, extra = '') => `<i class="hatch" style="height:${h}px;background:repeating-linear-gradient(90deg,${color} 0 ${lw}px,transparent ${lw}px ${pitch}px);${extra}"></i>`;
function ring(p, size = 76, color = 'var(--good)') {
  const n = 40, r = size / 2 - 5, c = size / 2; let s = '';
  for (let i = 0; i < n; i++) {
    const a = (i / n) * Math.PI * 2 - Math.PI / 2, x1 = c + Math.cos(a) * (r - 7), y1 = c + Math.sin(a) * (r - 7), x2 = c + Math.cos(a) * r, y2 = c + Math.sin(a) * r;
    s += `<line x1="${x1.toFixed(1)}" y1="${y1.toFixed(1)}" x2="${x2.toFixed(1)}" y2="${y2.toFixed(1)}" stroke="${i / n < p / 100 ? color : '#BEBEBB'}" stroke-width="1.5"/>`;
  }
  return `<div class="ring" style="width:${size}px;height:${size}px"><svg width="${size}" height="${size}">${s}</svg><div class="pct">${p}%</div></div>`;
}

// ---------- state ----------
let S;
function freshState(scn = 'today') {
  const st = {
    scn, day: 21, monthName: 'October', monthShort: 'Oct', daysInMonth: 31,
    spends: SEED.spends.map(s => ({ ...s })),
    budget: SEED.budget, catBudgets: { ...SEED.catBudgets }, warnAt: 80,
    spTab: 'cat', search: '', filt: { who: 'Everyone', cat: 'All', pay: 'Any', month: 'October' },
    income: [
      { id: 'i1', name: 'Salary', who: 'You', amt: 320000, kind: 'Every month', from: 'Studio Nine', into: 'Bank ••7781', day: 1, cat: 'Salary' },
      { id: 'i2', name: 'Salary', who: 'Ancy', amt: 190000, kind: 'Every month', from: '', into: 'Bank ••2290', day: 1, cat: 'Salary' },
      { id: 'i3', name: 'Logo for Ria’s café', who: 'You', amt: 40000, kind: 'One-time', from: 'Ria’s café', into: 'Bank ••7781', day: 21, cat: 'Freelance' },
    ],
    who: 'Both', calView: 'day', asked: 'open', homeDue: 'week',
    closePick: new Set(), justClosed: null, emiSort: 'who', emiFold: {}, subsTab: 'All', allTab: 'All',
    paidExtra: new Set(), savTab: 'goals',
  };
  Object.assign(st, seedMoney(), seedTime());
  if (scn === 'dayone') { st.spends = []; st.income = []; st.budget = 0; st.catBudgets = {}; st.day = 1; st.monthName = 'June'; st.monthShort = 'Jun'; st.daysInMonth = 30; st.dayOneDone = {}; }
  if (scn === 'over') { st.spends = st.spends.concat(SEED.lateOct.filter(s => s.day <= 30).map(s => ({ ...s }))); st.day = 30; }
  if (scn === 'monthend') { st.spends = []; st.day = 1; st.monthName = 'November'; st.monthShort = 'Nov'; st.daysInMonth = 30; st.octFull = SEED.spends.concat(SEED.lateOct); }
  if (scn === 'missed') { st.day = 26; st.spends = st.spends.concat(SEED.lateOct.filter(s => s.day <= 26).map(s => ({ ...s }))); st.missedEmi = true; st.missedSaving = true;
    const c1 = st.savDue.find(c => c.id === 'c1'), c2 = st.savDue.find(c => c.id === 'c2'); c1.state = 'miss'; c2.state = 'done'; st.goals[0].saved += 15000; st.holdings[0].worth += 15000; st.holdings[0].put += 15000; st.history.unshift({ month: 'OCTOBER', goal: 'Emergency fund', amt: 15000, line: '25 Oct · SIP · Mutual funds · auto' }); }
  return st;
}

// ---------- router ----------
const SCREENS = {}, SHEETS = {}, ACT = {};
let stack = [];
function screenEl(name, p) {
  const el = document.createElement('div');
  el.className = 'screen';
  el.innerHTML = SCREENS[name].render(p || {});
  el.dataset.name = name;
  return el;
}
function after(name, el, p) { if (SCREENS[name].after) SCREENS[name].after(el, p || {}); }
function go(name, p = {}) {
  closeMenu();
  const host = $('#screens');
  const el = screenEl(name, p); el.classList.add('in');
  host.appendChild(el);
  const prev = stack[stack.length - 1];
  stack.push({ name, p, el });
  requestAnimationFrame(() => requestAnimationFrame(() => { el.classList.remove('in'); if (prev) prev.el.classList.add('under'); }));
  after(name, el, p); syncNav();
}
function back() {
  if (sheets.length) return closeSheet();
  if (menuOpen) return closeMenu();
  if (stack.length < 2) return;
  const gone = stack.pop(), prev = stack[stack.length - 1];
  refreshEl(prev);
  prev.el.classList.remove('under');
  gone.el.classList.add("in");
  setTimeout(() => gone.el.remove(), 360);
  syncNav();
}
function root(name, p = {}, dir = 0) { // dir: +1 slides in from the right, −1 from the left, 0 fades
  closeMenu();
  const host = $('#screens');
  const el = screenEl(name, p); el.classList.add(dir > 0 ? 'from-r' : dir < 0 ? 'from-l' : 'fade');
  host.appendChild(el);
  const old = stack; stack = [{ name, p, el }];
  if (dir) old.forEach(s => s.el.classList.add(dir > 0 ? 'to-l' : 'to-r'));
  requestAnimationFrame(() => requestAnimationFrame(() => el.classList.remove('fade', 'from-r', 'from-l')));
  setTimeout(() => old.forEach(s => s.el.remove()), dir ? 420 : 220);
  after(name, el, p); syncNav();
}
function swap(name, p = {}) { // replace the top screen in place (same depth)
  const t0 = stack[stack.length - 1];
  t0.name = name; t0.p = p; t0.el.dataset.name = name;
  t0.el.innerHTML = SCREENS[name].render(p); t0.el.scrollTop = 0; after(name, t0.el, p); syncNav();
}
function refreshEl(s) { const y = s.el.scrollTop; s.el.innerHTML = SCREENS[s.name].render(s.p); s.el.scrollTop = y; after(s.name, s.el, s.p); }
function refresh() { if (stack.length) refreshEl(cur()); if (sheets.length) resheet(); syncNav(); }
const cur = () => stack[stack.length - 1];

// ---------- sheets ----------
let sheets = [];
function sheet(name, p = {}) {
  closeMenu();
  const def = SHEETS[name];
  const wrap = document.createElement('div');
  wrap.className = 'sw-wrap';
  wrap.innerHTML = `<div class="dim" data-a="close"></div><div class="sheet ${def.full ? 'full' : ''}" role="dialog" aria-modal="true"><div class="grab" aria-label="Drag down to close"><i></i></div><div class="body"></div></div>`;
  $('#phone').appendChild(wrap);
  const s = { name, p, wrap, body: $('.body', wrap) };
  sheets.push(s);
  s.body.innerHTML = def.render(p);
  if (def.after) def.after(s.body, p);
  dragClose(s);
  requestAnimationFrame(() => requestAnimationFrame(() => wrap.classList.add('open')));
}
function closeSheet(all) {
  const n = all ? sheets.length : 1;
  for (let i = 0; i < n; i++) {
    const s = sheets.pop(); if (!s) break;
    s.wrap.classList.remove('open');
    setTimeout(() => s.wrap.remove(), 340);
  }
  if (stack.length) refreshEl(cur());
  if (sheets.length) resheet();
  syncNav();
}
function sheetSwap(name, p = {}) { // next step inside the same sheet
  const s = sheets[sheets.length - 1];
  s.name = name; s.p = p;
  const def = SHEETS[name];
  const sh = $('.sheet', s.wrap); sh.classList.toggle('full', !!def.full);
  s.body.style.opacity = 0;
  setTimeout(() => { s.body.innerHTML = def.render(p); s.body.scrollTop = 0; if (def.after) def.after(s.body, p); s.body.style.transition = 'opacity .18s'; s.body.style.opacity = 1; }, 90);
}
function resheet() {
  const s = sheets[sheets.length - 1]; if (!s) return;
  const y = s.body.scrollTop; const ae = document.activeElement; const fid = ae && ae.id && s.body.contains(ae) ? ae.id : null; const sel = fid ? [ae.selectionStart, ae.selectionEnd] : null;
  s.body.innerHTML = SHEETS[s.name].render(s.p); s.body.scrollTop = y;
  if (SHEETS[s.name].after) SHEETS[s.name].after(s.body, s.p);
  if (fid) { const el = document.getElementById(fid); if (el) { el.focus(); try { el.setSelectionRange(sel[0], sel[1]); } catch (e) { } } }
}
function dragClose(s) {
  const g = $('.grab', s.wrap), sh = $('.sheet', s.wrap);
  let y0 = null, dy = 0;
  g.addEventListener('pointerdown', e => { y0 = e.clientY; dy = 0; sh.style.transition = 'none'; g.setPointerCapture(e.pointerId); });
  g.addEventListener('pointermove', e => { if (y0 === null) return; dy = Math.max(0, e.clientY - y0); sh.style.transform = `translateY(${dy}px)`; });
  const end = () => { if (y0 === null) return; sh.style.transition = ''; sh.style.transform = ''; y0 = null; if (dy > 90) closeSheet(); else if (dy < 4) closeSheet(); };
  g.addEventListener('pointerup', end); g.addEventListener('pointercancel', end);
}

// ---------- nav & menus ----------
let menuOpen = null;
const MONEY = ['money', 'spends', 'loans', 'savings', 'income'];
function navTab() { const t = cur(); return t ? (SCREENS[t.name].tab || 'home') : 'home'; }
// Fluid tab bar (Ancy, 19 Nov): one ink pill glides under the tabs, the label opens as it lands.
const TAB_ORDER = ['home', 'money', 'time', 'more'];
function syncNav() {
  const t = menuOpen || navTab(), pill = document.querySelector('.navpill'); if (!pill) return;
  const bs = [...pill.querySelectorAll('button')], i = Math.max(0, bs.findIndex(b => b.dataset.tab === t));
  bs.forEach((b, k) => b.classList.toggle('on', k === i));
  const A = 2.3, u = (pill.clientWidth - 12) / (A + bs.length - 1);
  pill.style.gridTemplateColumns = bs.map((_, k) => (k === i ? A : 1) + 'fr').join(' ');
  const ind = pill.querySelector('.nav-ind'); if (ind) { ind.style.width = (A * u) + 'px'; ind.style.transform = `translateX(${i * u}px)`; }
}
addEventListener('resize', () => { const ind = document.querySelector('.nav-ind'); if (ind) { ind.style.transition = 'none'; syncNav(); ind.offsetWidth; ind.style.transition = ''; } });
function moneyFamily() { const t = cur(); return t ? (SCREENS[t.name].family || '') : ''; }
function openMenu(which) {
  if (menuOpen === which) return closeMenu();
  menuOpen = which;
  const fam = moneyFamily();
  const items = which === 'money' ? [
    ['spends', 'Spends', S.scn === 'dayone' ? 'Nothing added yet' : `₹${fmt(spentTotal())} this month`, 'receipt'],
    ['subs', 'Subs / Loans', `${activeEmis().length + S.subs.length} running · ₹${fmt(loanSubTotal())} a month`, 'steps'],
    ['savings', 'Savings', `₹${fmt(savedNow())} saved · ${S.goals.length} goals`, 'savings'],
    ['income', 'Income', regularPay() ? `₹${fmt(payPlan().left)} left each month` : 'Add your pay', 'wallet'],
  ] : [
    ['todo', 'To-do', `${openTodos().length} open · added by both of you`, 'todo'],
    ['habits', 'Habits', `${S.habits.length} habits · ${habitsLeftToday()} left today`, 'habit'],
  ];
  $('#menu').innerHTML = `<div class="lab">${which === 'money' ? 'Money' : 'List'}</div>` + items.map(([id, t, s, ic]) =>
    `<button class="mitem ${fam === id ? 'on' : ''}" data-a="menuGo|${id}"><span class="ib">${i2(ic, 18)}</span><span class="grow"><div class="t">${t}</div><div class="s">${nums(s)}</div></span><span class="gr">${i2('chev16', 16)}</span></button>`).join('');
  $('#menuwrap').classList.add('open'); syncNav();
}
function closeMenu() { if (!menuOpen) return; menuOpen = null; $('#menuwrap').classList.remove('open'); syncNav(); }

// ---------- toast ----------
let toastT, toastUndo;
function toast(msg, undo) {
  const t = $('#toast');
  t.innerHTML = `<span>${msg}</span>${undo ? '<button data-a="undo">Undo</button>' : ''}`;
  toastUndo = undo; t.classList.add('show');
  clearTimeout(toastT); toastT = setTimeout(() => t.classList.remove('show'), 3200);
}

// ---------- actions ----------
Object.assign(ACT, {
  go: (n, ...a) => go(n, argsOf(a)),
  root: (n, ...a) => root(n, argsOf(a)),
  swap: (n, ...a) => swap(n, argsOf(a)),
  back: () => back(),
  sheet: (n, ...a) => sheet(n, argsOf(a)),
  step: (n, ...a) => sheetSwap(n, argsOf(a)),
  close: () => closeSheet(),
  closeAll: () => closeSheet(true),
  tab: t => {
    // Ancy, 18 Nov: Home · Money · Time · More, no dropdowns. 19 Nov: pages slide the way the pill moves.
    const from = TAB_ORDER.indexOf(navTab()), to = TAB_ORDER.indexOf(t); if (to < 0) return;
    if (from === to && stack.length === 1 && cur().name === t) { cur().el.scrollTo({ top: 0, behavior: 'smooth' }); return; }
    root(t, {}, from === to ? 0 : to > from ? 1 : -1);
  },
  closeMenu: () => closeMenu(),
  menuGo: id => { closeMenu(); root(id === 'todo' ? 'todo' : id); },
  add: () => sheet('picker'),
  undo: () => { $('#toast').classList.remove('show'); if (toastUndo) { toastUndo(); toastUndo = null; refresh(); } },
  scn: s => { setScenario(s); },
});
function argsOf(a) { const p = {}; a.forEach(x => { const i = x.indexOf('='); if (i > 0) p[x.slice(0, i)] = x.slice(i + 1); else p.id = x; }); return p; }
document.addEventListener('click', e => {
  const el = e.target.closest('[data-a]'); if (!el) return;
  const [name, ...args] = el.dataset.a.split('|');
  if (ACT[name]) { e.preventDefault(); ACT[name](...args); }
});
document.addEventListener('input', e => {
  const el = e.target.closest('[data-in]'); if (!el) return;
  const [name, ...args] = el.dataset.in.split('|');
  if (ACT[name]) ACT[name](el.value, ...args);
});
document.addEventListener('keydown', e => {
  if (e.key === 'Enter' && e.target.dataset && e.target.dataset.enter) { e.preventDefault(); const [n, ...a] = e.target.dataset.enter.split('|'); if (ACT[n]) ACT[n](e.target.value, ...a); return; }
  if (e.key === 'Escape') back();
  const s = sheets[sheets.length - 1];
  if (s && SHEETS[s.name].keys && !(e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA')) SHEETS[s.name].keys(e);
});

// ---------- scenarios ----------
const SCN = {
  today: { label: 'Today', sub: 'Wed 21 Oct, 6:30 PM', time: '6:30', start: 'home' },
  dayone: { label: 'Day one', sub: 'Mon 1 Jun, nothing added', time: '9:12', start: 'welcome' },
  missed: { label: 'Missed a payment', sub: 'Mon 26 Oct', time: '9:40', start: 'loans' },
  over: { label: 'Over budget', sub: 'Fri 30 Oct', time: '8:05', start: 'spends' },
  monthend: { label: 'Month end', sub: 'Sun 1 Nov, the report', time: '10:20', start: 'spends' },
};
function setScenario(s) {
  closeSheet(true); closeMenu();
  S = freshState(s);
  $('#sbtime').textContent = SCN[s].time;
  document.querySelectorAll('#side .demo button').forEach(b => b.classList.toggle('on', b.dataset.a === 'scn|' + s));
  root(SCN[s].start);
  if (s === 'monthend') setTimeout(() => sheet('report', { m: 'October' }), 450);
  try { history.replaceState(null, '', s === 'today' ? location.pathname : '#' + s); } catch (e) { }
}
function boot() {
  const h = (location.hash || '').slice(1);
  setScenario(SCN[h] ? h : 'today');
}
