// ================= PROGRESS CHARTS KIT (Ancy, 18 Nov: "everything needs to be shown visually"). One picture per question, always labelled =================
// Each returns HTML. Width follows the column (353 on a phone). Same drawings live in Figma: Charts kit.
const CK = { ink: '#111111', graphite: '#5F5F5F', mid: '#9A9A96', ghost: '#BEBEBB', line: '#D0D0CD', mist: '#F4F4F2', paper: '#FFFFFF', good: '#56933A', burnt: '#B3430F' };
const kx = (v, max, w) => Math.max(0, Math.min(w, v / max * w));
// Amounts (Ancy, 23 Nov): a page's main number is written in full (₹5,50,000). Everywhere secondary, and in every
// chart, it's short: K with one decimal (₹38.4K, ₹3.6K, ₹19K), L with two (₹1.46L, ₹6.49L, ₹5.5L), one from ₹10L (₹23.3L).
const short = v => v >= 100000 ? '₹' + (v / 100000).toFixed(v >= 1000000 ? 1 : 2).replace(/\.?0+$/, '') + 'L' : v >= 1000 ? '₹' + (v / 1000).toFixed(1).replace(/\.0$/, '') + 'K' : '₹' + v;

// 1. Spent against budget: a track to the budget's end, a marker at spent, a tick at today's pace.
function budgetTrack({ spent, budget, day, days }) {
  const W = 353, pace = Math.round(budget * day / days), over = spent > budget;
  const xs = kx(spent, budget, W), xp = kx(pace, budget, W), ahead = spent - pace;
  const pctS = xs / W * 100;
  return `<div class="ck ck-track">
    <div class="ck-mark" style="left:${pctS}%"><span class="m">₹${fmt(spent)}</span></div>
    <svg viewBox="0 0 ${W} 30" width="100%" height="30" preserveAspectRatio="none">
      <line x1="0" y1="18" x2="${W}" y2="18" stroke="${CK.ghost}" stroke-width="4"/>
      <line x1="0" y1="18" x2="${xs}" y2="18" stroke="${over ? CK.burnt : CK.ink}" stroke-width="4"/>
      <line x1="${xp}" y1="8" x2="${xp}" y2="28" stroke="${CK.graphite}" stroke-width="1.5"/>
      <circle cx="${Math.min(W - 7, Math.max(7, xs))}" cy="18" r="7" fill="${over ? CK.burnt : CK.ink}" stroke="${CK.paper}" stroke-width="2.5"/>
    </svg>
    <div class="ck-pace" style="left:${xp / W * 100}%">Today’s pace</div>
    <div class="between ck-foot"><span>${over ? `<span class="burnt">${nums('₹' + fmt(spent - budget) + ' over')}</span>` : nums('₹' + fmt(budget - spent) + ' left')}</span><span>${nums('Budget ₹' + fmt(budget))}</span></div>
    <div class="ck-line">${ahead > 0 ? `<span class="burnt">${nums('₹' + fmt(ahead))} ahead of pace</span> for day ${nums(day + '')}.` : `${nums('₹' + fmt(-ahead))} under pace. On track.`}</div>
  </div>`;
}

// 2. Loans going down: what's left, month by month, to loan-free. Solid behind today, light ahead.
function loanSeries(emis, back = 6) {
  const out = [], maxLeft = Math.max(...emis.map(e => e.left));
  for (let m = -back; m <= maxLeft; m++) {
    const v = emis.reduce((a, e) => {
      const paid = e.total - e.left;
      if (m < 0 && -m > paid) return a;            // the loan hadn't started yet
      return a + e.amt * Math.max(0, e.left - m);
    }, 0);
    out.push(v);
  }
  return { values: out, today: back };
}
function monthName(offset, base = { y: 2026, m: 9 }) {
  const t = base.y * 12 + base.m + offset, y = Math.floor(t / 12), m = t % 12;
  return ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][m] + ' ’' + String(y).slice(2);
}
function payoffLine({ values, today, endLabel }) {
  const W = 353, H = 132, top = 26, bot = 18, n = values.length, max = Math.max(...values);
  const X = i => i / (n - 1) * W, Y = v => top + (1 - v / max) * (H - top - bot);
  const pts = values.map((v, i) => [X(i), Y(v)]);
  const toP = a => a.map(([x, y], i) => (i ? 'L' : 'M') + x.toFixed(1) + ' ' + y.toFixed(1)).join(' ');
  const past = pts.slice(0, today + 1), ahead = pts.slice(today);
  const area = toP(pts) + ` L${W} ${H - bot} L0 ${H - bot} Z`;
  const [tx, ty] = pts[today], left = values[today];
  const zeroI = values.findIndex((v, i) => i > today && v === 0), zx = zeroI > 0 ? X(zeroI) : W;
  return `<div class="ck ck-payoff">
    <svg viewBox="0 0 ${W} ${H}" width="100%" height="${H}">
      <path d="${area}" fill="${CK.mist}"/>
      <line x1="0" y1="${H - bot}" x2="${W}" y2="${H - bot}" stroke="${CK.line}" stroke-width="1"/>
      <path d="${toP(ahead)}" stroke="${CK.ghost}" stroke-width="2" fill="none" stroke-linejoin="round"/>
      <path d="${toP(past)}" stroke="${CK.ink}" stroke-width="2" fill="none" stroke-linejoin="round"/>
      <line x1="${tx}" y1="${ty}" x2="${tx}" y2="${H - bot}" stroke="${CK.ink}" stroke-width="1"/>
      <circle cx="${tx}" cy="${ty}" r="5.5" fill="${CK.ink}" stroke="${CK.paper}" stroke-width="2"/>
      <circle cx="${zx}" cy="${H - bot}" r="5.5" fill="${CK.good}" stroke="${CK.paper}" stroke-width="2"/>
    </svg>
    <div class="ck-tag" style="left:${tx / W * 100}%;top:${Math.max(0, ty - 30)}px"><span class="m">${short(left)}</span> left today</div>
    <div class="between ck-foot"><span>${monthName(-today)}</span><span>Today</span><span class="good-ink">${endLabel}</span></div>
  </div>`;
}

// 3. Paid back on one loan: one mark per EMI, paid ones green.
function emiCount({ paid, total }) {
  const W = 353, pitch = W / total, w = Math.max(2, Math.min(4, pitch * 0.45));
  const marks = Array.from({ length: total }, (_, i) => `<rect x="${(i * pitch + (pitch - w) / 2).toFixed(1)}" y="0" width="${w.toFixed(1)}" height="16" fill="${i < paid ? CK.good : CK.ghost}"/>`).join('');
  return `<div class="ck ck-emi"><svg viewBox="0 0 ${W} 16" width="100%" height="16" preserveAspectRatio="none">${marks}</svg>
    <div class="between ck-foot"><span>${nums(`${paid} of ${total} EMIs paid`)}</span><span>${nums(`${total - paid} to go`)}</span></div></div>`;
}

// 4. Wealth growing: what it's worth, month by month, against what you put in.
function savingsSeries() {
  const put = [], worth = [], f = [1.018, 1.024, 1.021, 1.03, 1.036, 1.034, 1.045, 1.052, 1.049, 1.061, 1.07, 1.079];
  for (let i = 0; i < 12; i++) { const p = 392000 + 19000 * i; put.push(p); worth.push(i === 11 ? 648500 : Math.round(p * f[i] / 100) * 100); }
  return { put, worth };
}
function growthLine({ put, worth }) {
  const W = 353, PW = 268, H = 128, top = 12, bot = 18, n = put.length;
  const lo = Math.min(...put) * 0.96, hi = Math.max(...worth) * 1.02;
  const X = i => i / (n - 1) * PW, Y = v => top + (1 - (v - lo) / (hi - lo)) * (H - top - bot);
  let step = `M0 ${Y(put[0]).toFixed(1)}`; for (let i = 1; i < n; i++) step += ` L${X(i).toFixed(1)} ${Y(put[i - 1]).toFixed(1)} L${X(i).toFixed(1)} ${Y(put[i]).toFixed(1)}`;
  const wl = worth.map((v, i) => (i ? 'L' : 'M') + X(i).toFixed(1) + ' ' + Y(v).toFixed(1)).join(' ');
  const band = wl + ' ' + put.map((v, i) => [X(i), Y(v)]).reverse().map(([x, y]) => `L${x.toFixed(1)} ${y.toFixed(1)}`).join(' ') + ' Z';
  const gw = worth[n - 1], gp = put[n - 1];
  return `<div class="ck ck-growth">
    <svg viewBox="0 0 ${W} ${H}" width="100%" height="${H}">
      <line x1="0" y1="${H - bot}" x2="${PW}" y2="${H - bot}" stroke="${CK.line}" stroke-width="1"/>
      <path d="${band}" fill="${CK.good}" fill-opacity=".16"/>
      <path d="${step}" stroke="${CK.graphite}" stroke-width="1.5" fill="none"/>
      <path d="${wl}" stroke="${CK.good}" stroke-width="2.2" fill="none" stroke-linejoin="round"/>
      <circle cx="${PW}" cy="${Y(gw)}" r="5" fill="${CK.good}" stroke="${CK.paper}" stroke-width="2"/>
    </svg>
    <div class="ck-end" style="top:${Y(gw) - 10}px"><span class="m">${short(gw)}</span> worth</div>
    <div class="ck-end gr" style="top:${Math.max(Y(gp) - 2, Y(gw) + 14)}px"><span class="m">${short(gp)}</span> put in</div>
    <div class="between ck-foot" style="width:${PW / W * 100}%"><span>${monthName(-11)}</span><span>Now</span></div>
    <div class="ck-line"><span class="good-ink">${nums('+₹' + fmt(gw - gp))} grown</span> on what you put in.</div>
  </div>`;
}

// 5. A goal: a ring filled to what's put in.
function goalRing({ put, target, size = 120 }) {
  const r = size / 2 - 6, c = 2 * Math.PI * r, p = Math.min(1, put / target), done = p >= 1;
  return `<div class="ck ck-ring" style="width:${size}px;height:${size}px">
    <svg viewBox="0 0 ${size} ${size}" width="${size}" height="${size}">
      <circle cx="${size / 2}" cy="${size / 2}" r="${r}" stroke="${CK.line}" stroke-width="6" fill="none"/>
      <circle cx="${size / 2}" cy="${size / 2}" r="${r}" stroke="${done ? CK.good : CK.ink}" stroke-width="6" fill="none" stroke-dasharray="${(c * p).toFixed(1)} ${c.toFixed(1)}" transform="rotate(-90 ${size / 2} ${size / 2})"/>
    </svg>
    <div class="ck-ring-in"><span class="m">${Math.round(p * 100)}%</span><span>${nums('of ' + short(target))}</span></div>
  </div>`;
}

// 6. Bills paid this month: one square per bill.
function paidSquares({ items }) {
  const paid = items.filter(x => x.paid).length, toGo = items.filter(x => !x.paid).reduce((a, x) => a + x.amt, 0);
  return `<div class="ck ck-sq"><div class="ck-sqs">${items.map(x => `<i class="${x.paid ? 'p' : x.next ? 'n' : ''}"></i>`).join('')}</div>
    <div class="between ck-foot"><span>${nums(`${paid} of ${items.length} paid`)}</span><span>${toGo ? nums('₹' + fmt(toGo) + ' to go') : '<span class="good-ink">All paid</span>'}</span></div></div>`;
}

// 7. Where the pay goes: one bar, every part named with its share.
function splitBar(parts) {
  const tot = parts.reduce((a, p) => a + p.v, 0), sh = shares(parts.map(p => p.v));
  return `<div class="ck ck-split"><div class="bar">${parts.map(p => `<i style="width:${p.v / tot * 100}%;background:${p.c}"></i>`).join('')}</div>
    <div class="ck-keys">${parts.map((p, i) => `<span><i style="background:${p.c}"></i>${p.l} <b class="m">${sh[i]}%</b></span>`).join('')}</div></div>`;
}

// ================= WIDGET KIT (Ancy, 18 Nov: Home as widgets people arrange). Small = half width, wide = full width =================
// Every widget: a label, one number, one small picture, one line. Tap opens its page.
function miniTrack(spent, budget, pace, W = 138) {
  const xs = kx(spent, budget, W), xp = kx(pace, budget, W), over = spent > budget;
  return `<svg class="wg-pic" viewBox="0 0 ${W} 14" width="100%" height="14" preserveAspectRatio="none"><line x1="0" y1="7" x2="${W}" y2="7" stroke="${CK.line}" stroke-width="4"/><line x1="0" y1="7" x2="${xs}" y2="7" stroke="${over ? CK.burnt : CK.ink}" stroke-width="4"/><line x1="${xp}" y1="0" x2="${xp}" y2="14" stroke="${CK.graphite}" stroke-width="1.5"/></svg>`;
}
function miniLine(values, today, W = 138, H = 40, color = CK.ink, after = CK.ghost) {
  const n = values.length, max = Math.max(...values), min = Math.min(...values);
  const X = i => i / (n - 1) * W, Y = v => 3 + (1 - (v - min) / ((max - min) || 1)) * (H - 6);
  const p = (a, o = 0) => a.map((v, i) => (i ? 'L' : 'M') + X(i + o).toFixed(1) + ' ' + Y(v).toFixed(1)).join(' ');
  const t = today ?? n - 1;
  return `<svg class="wg-pic" viewBox="0 0 ${W} ${H}" width="100%" height="${H}"><path d="${p(values.slice(t), t)}" stroke="${after}" stroke-width="2" fill="none"/><path d="${p(values.slice(0, t + 1))}" stroke="${color}" stroke-width="2" fill="none" stroke-linejoin="round"/><circle cx="${X(t)}" cy="${Y(values[t])}" r="3.5" fill="${color}"/></svg>`;
}
function miniSquares(items) {
  return `<div class="wg-sqs">${items.map(x => `<i class="${x.paid ? 'p' : x.next ? 'n' : ''}"></i>`).join('')}</div>`;
}
function wg({ size = 'small', label, icon, num, numSmall, pic, line, act, edit }) {
  return `<button class="wg ${size} ${edit ? 'edit' : ''}" data-a="${act || ''}">${edit ? `<span class="wg-x">−</span>` : ''}
    <div class="wg-lab">${icon ? i2(icon, 14) : ''}<span>${label}</span></div>
    <div class="wg-num m">${num}${numSmall ? `<span>${numSmall}</span>` : ''}</div>
    <div class="wg-body">${pic || ''}</div>
    <div class="wg-line">${line || ''}</div></button>`;
}
function widget(kind, opt = {}) {
  const e = opt.edit;
  if (kind === 'moneyLeft') {
    const inc = 550000, exp = 323637, sav = 19000, left = inc - exp - sav;
    return wg({ size: 'wide', label: 'Money left · ' + S.monthName, icon: 'wallet', num: '₹' + fmt(left), edit: e, act: 'root|money',
      pic: `<div class="bar" style="height:8px;margin-top:2px"><i style="width:${exp / inc * 100}%;background:var(--graphite)"></i><i style="width:${sav / inc * 100}%;background:var(--mid)"></i><i style="flex:1;background:var(--good)"></i></div><div class="ck-keys" style="margin-top:6px;font-size:12px"><span><i style="background:var(--graphite)"></i>Expenses <b class="m">${Math.round(exp / inc * 100)}%</b></span><span><i style="background:var(--mid)"></i>Saved <b class="m">${Math.round(sav / inc * 100)}%</b></span><span><i style="background:var(--good)"></i>Left <b class="m">${Math.round(left / inc * 100)}%</b></span></div>` });
  }
  if (kind === 'spent') {
    const sp = spentTotal(), b = S.budget || 50000, pace = Math.round(b * S.day / S.daysInMonth);
    return wg({ label: 'Spent', icon: 'card', num: short(sp), numSmall: ' of ' + short(b), edit: e, act: 'root|spends', pic: miniTrack(sp, b, pace), line: sp > pace ? `<span class="burnt">${nums(short(sp - pace))} ahead of pace</span>` : 'On pace' });
  }
  if (kind === 'bills') {
    const items = bsItems().sort((a, b) => a.due - b.due).map(x => ({ paid: isPaid(x), amt: x.amt, name: x.name, due: x.due })); const f = items.findIndex(x => !x.paid); if (f >= 0) items[f].next = true;
    const left = items.filter(x => !x.paid);
    return wg({ label: 'Bills', icon: 'note', num: left.length ? left.length + '' : '✓', numSmall: left.length ? ' to pay' : ' all paid', edit: e, act: 'go|bills|back=1', pic: miniSquares(items), line: left.length ? `${left[0].due === S.day + 1 ? '<span class="burnt">Tomorrow</span>' : nums(dueLabel(left[0].due))} · ${nums('₹' + fmt(left[0].amt))}` : 'All paid' });
  }
  if (kind === 'loanFree') {
    const ls = loanSeries(activeEmis());
    return wg({ label: 'Loan-free in', icon: 'steps', num: 'Aug ’29', edit: e, act: 'root|loans', pic: miniLine(ls.values, ls.today), line: nums(short(ls.values[ls.today]) + ' left') });
  }
  if (kind === 'savings') {
    const s = savingsSeries();
    return wg({ label: 'Savings', icon: 'savings', num: short(s.worth[11]), edit: e, act: 'root|savings', pic: miniLine(s.worth, 11, 138, 40, CK.good), line: `<span class="good-ink">${nums('+' + short(s.worth[11] - s.put[11]))} grown</span>` });
  }
  if (kind === 'goal') {
    return wg({ label: 'Goal', icon: 'gift', num: '69%', edit: e, act: 'root|savings', pic: `<div style="display:flex;align-items:center;gap:10px">${goalRing({ put: 27500, target: 40000, size: 52 }).replace('<div class="ck-ring-in">', '<div class="ck-ring-in" style="display:none">')}<span class="meta" style="font-size:13px;line-height:1.25">Amma &amp; Appa’s gift</span></div>`, line: nums('₹12,500 to go') });
  }
  if (kind === 'nextPlan') {
    return wg({ label: 'Next plan', icon: 'calendar', num: '7:00', numSmall: ' PM', edit: e, act: 'sheet|planSheet|p5', pic: `<div class="b6" style="font-size:15px;line-height:1.25">Call with Amma</div>`, line: `<span style="display:flex;align-items:center;gap:6px">${avatar('Both', 20)}in 30 min</span>` });
  }
  if (kind === 'streak') {
    const left = habitsLeftToday();
    return wg({ label: 'Streak', icon: 'flame', num: '17', numSmall: ' days', edit: e, act: 'go|habits|back=1', pic: `<div class="wg-week">${['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((d, i) => `<i class="${i < 2 ? 'k' : i === 2 ? 't' : ''}"><b>${d}</b></i>`).join('')}</div>`, line: left ? nums(left + ' left today') : '<span class="good-ink">All kept today</span>' });
  }
  if (kind === 'todo') {
    const o = openTodos();
    return wg({ label: 'To-do', icon: 'tasks', num: o.length + '', numSmall: ' open', edit: e, act: 'go|todo|back=1', pic: `<div class="wg-todo">${o.slice(0, 2).map(t => `<span><i></i>${esc(t.text)}</span>`).join('')}</div>`, line: '' });
  }
  return '';
}
const WIDGETS = ['moneyLeft', 'spent', 'bills', 'nextPlan', 'streak', 'todo', 'loanFree', 'savings', 'goal'];

// ================= KIT v2 (Ancy's references, 18 Nov): tick rulers and tick arcs, Today pills, dotted futures, dot grids,
// token stacks, hatched remainders, dotted stat rules, status pills, insight cards. Cove colours only, flat. =================
const statusPill = (text, tone = 'good') => `<span class="ck-pill"><i style="background:${tone === 'good' ? CK.good : tone === 'burnt' ? CK.burnt : CK.mid}"></i>${text}</span>`;
const deltaTag = (text, dir, good) => `<span class="ck-delta" style="color:${good ? '#3F7A2A' : CK.burnt}">${dir === 'up' ? '▲' : '▼'} ${nums(text)}</span>`;
const insightCard = (title, line, tone = 'burnt') => `<div class="ck-insight" style="border-left-color:${tone === 'good' ? CK.good : CK.burnt}"><div class="t">${title}</div><div class="s">${nums(line)}</div></div>`;
const statRow = items => `<div class="ck-stats">${items.map(([l, v]) => `<div><div class="lab">${l}</div><div class="m v">${v}</div></div>`).join('')}</div>`;

// Spent against budget, big: a half dial of ticks (one per ₹1,000), ink up to what's spent, burnt tick at today's pace.
function budgetArc({ spent, budget, day, days }) {
  const W = 353, H = 190, cx = W / 2, cy = 178, R = 160, N = 50, over = spent > budget;
  const pace = budget * day / days, s = Math.min(N, spent / budget * N), p = pace / budget * N;
  let ticks = '';
  for (let i = 0; i <= N; i++) {
    const a = Math.PI - i / N * Math.PI, major = i % 25 === 0, len = major ? 22 : 14, on = i <= s;
    const x1 = cx + Math.cos(a) * R, y1 = cy - Math.sin(a) * R, x2 = cx + Math.cos(a) * (R - len), y2 = cy - Math.sin(a) * (R - len);
    ticks += `<line x1="${x1.toFixed(1)}" y1="${y1.toFixed(1)}" x2="${x2.toFixed(1)}" y2="${y2.toFixed(1)}" stroke="${on ? (over ? CK.burnt : CK.ink) : CK.line}" stroke-width="${on ? 2.2 : 1.6}" stroke-linecap="round"/>`;
  }
  const ap = Math.PI - p / N * Math.PI, px1 = cx + Math.cos(ap) * (R + 8), py1 = cy - Math.sin(ap) * (R + 8), px2 = cx + Math.cos(ap) * (R - 34), py2 = cy - Math.sin(ap) * (R - 34);
  const lx = cx + Math.cos(ap) * (R + 16), ly = cy - Math.sin(ap) * (R + 16);
  const ahead = spent - pace, left = budget - spent, dLeft = days - day;
  return `<div class="ck ck-arc">
    <svg viewBox="0 0 ${W} ${H}" width="100%" height="${H}">${ticks}<line x1="${px1.toFixed(1)}" y1="${py1.toFixed(1)}" x2="${px2.toFixed(1)}" y2="${py2.toFixed(1)}" stroke="${CK.burnt}" stroke-width="2.5" stroke-linecap="round"/></svg>
    <div class="ck-arc-pace" style="left:${Math.min(84, Math.max(16, lx / W * 100))}%;top:${ly - 18}px">Today’s pace</div>
    <div class="ck-arc-in">${over ? statusPill('Over budget', 'burnt') : ahead > 0 ? statusPill('Ahead of pace', 'burnt') : statusPill('On track')}
      <div class="m ck-big">₹${fmt(spent)}</div><div class="ck-of">${nums('of ₹' + fmt(budget))}</div></div>
    <div class="between ck-ends"><span class="m">₹0</span><span class="m">${short(budget)}</span></div>
    ${over ? insightCard(nums('₹' + fmt(spent - budget)) + ' over', 'Hold big spends till the 1st.') : insightCard(`Keep to ${nums('₹' + fmt(Math.floor(left / dLeft)))} a day`, `That lasts the ${nums('₹' + fmt(left))} left till ${nums(days + '')} ${S.monthShort}.`, ahead > 0 ? 'burnt' : 'good')}
  </div>`;
}

// Small ruler of ticks (widgets): ink to the value, burnt tick at pace.
function tickRuler(value, max, mark, W = 142, H = 22) {
  const N = 30; let t = '';
  for (let i = 0; i <= N; i++) { const x = 1 + i / N * (W - 2), on = i / N <= value / max, major = i % 15 === 0; t += `<line x1="${x.toFixed(1)}" y1="${major ? 0 : 6}" x2="${x.toFixed(1)}" y2="${H - 4}" stroke="${on ? CK.ink : CK.line}" stroke-width="${on ? 1.8 : 1.3}" stroke-linecap="round"/>`; }
  const mx = 1 + mark / max * (W - 2);
  return `<svg class="wg-pic" viewBox="0 0 ${W} ${H}" width="100%" height="${H}">${t}<line x1="${mx}" y1="0" x2="${mx}" y2="${H}" stroke="${CK.burnt}" stroke-width="2.2" stroke-linecap="round"/></svg>`;
}

// Loans going down v2: Today pill, dotted future, stat row under.
function payoffLine2({ values, today }, W = 353, ringC = '#E8E8E8') {
  const H = 150, top = 34, bot = 20, n = values.length, max = Math.max(...values);
  const X = i => i / (n - 1) * W, Y = v => top + (1 - v / max) * (H - top - bot);
  const pts = values.map((v, i) => [X(i), Y(v)]), P = a => a.map(([x, y], i) => (i ? 'L' : 'M') + x.toFixed(1) + ' ' + y.toFixed(1)).join(' ');
  const [tx, ty] = pts[today];
  return `<div class="ck ck-payoff2">
    <svg viewBox="0 0 ${W} ${H}" width="100%" height="${H}">
      <line x1="0" y1="${H - bot}" x2="${W}" y2="${H - bot}" stroke="${CK.line}" stroke-width="1"/>
      <path d="${P(pts.slice(today))}" stroke="${CK.graphite}" stroke-width="2.4" fill="none" stroke-dasharray="0.1 6" stroke-linecap="round"/>
      <path d="${P(pts.slice(0, today + 1))}" stroke="${CK.ink}" stroke-width="2.4" fill="none" stroke-linejoin="round"/>
      <line x1="${tx}" y1="${ty + 8}" x2="${tx}" y2="${H - bot}" stroke="${CK.ink}" stroke-width="1"/>
      <circle cx="${tx}" cy="${ty}" r="6" fill="${CK.ink}" stroke="${ringC}" stroke-width="3"/>
      <circle cx="${W - 6}" cy="${H - bot}" r="6" fill="${CK.good}" stroke="${ringC}" stroke-width="3"/>
    </svg>
    <span class="ck-today" style="left:${tx / W * 100}%;top:${ty - 34}px">Today</span>
    <div class="between ck-foot"><span>${monthName(-today)}</span><span class="good-ink">Loan-free · Aug ’29</span></div>
  </div>`;
}

// EMIs paid v2: a dot grid, one row a year.
function dotGrid({ paid, total, cols = 12 }) {
  const r = 9, gap = (353 - cols * 2 * r) / (cols - 1), rows = Math.ceil(total / cols), H = rows * (2 * r) + (rows - 1) * 8;
  let d = '';
  for (let i = 0; i < total; i++) { const c = i % cols, ro = Math.floor(i / cols), x = r + c * (2 * r + gap), y = r + ro * (2 * r + 8);
    d += i < paid ? `<circle cx="${x.toFixed(1)}" cy="${y}" r="${r}" fill="${CK.ink}"/>` : i === paid ? `<circle cx="${x.toFixed(1)}" cy="${y}" r="${r - 1.2}" fill="none" stroke="${CK.burnt}" stroke-width="2.4"/>` : `<circle cx="${x.toFixed(1)}" cy="${y}" r="${r}" fill="${CK.line}"/>`; }
  return `<div class="ck"><svg viewBox="0 0 353 ${H}" width="100%" height="${H}">${d}</svg>
    <div class="between ck-foot"><span>${nums(`${paid} of ${total} EMIs paid`)}</span><span>One row is a year</span></div></div>`;
}

// Worth growing v2: the past year, then where this pace takes you (fading bars, dotted line).
function projection(w0, sip, months, rate = 0.08) { const r = rate / 12, out = []; for (let m = 0; m <= months; m++) out.push(Math.round(w0 * Math.pow(1 + r, m) + sip * ((Math.pow(1 + r, m) - 1) / r))); return out; }
function growthFuture({ put, worth }, W = 353, ringC = '#E8E8E8') {
  const H = 170, top = 30, bot = 20, past = 12, fut = projection(worth[11], 19000, 50), all = worth.concat(fut.slice(1));
  const n = all.length, max = Math.max(...all), PW = Math.round(120 * W / 353);
  const X = i => i < past ? i / (past - 1) * PW : PW + (i - (past - 1)) / (n - past) * (W - PW - 8), Y = v => top + (1 - v / max) * (H - top - bot);
  let bars = ''; for (let i = past; i < n; i += 3) { const x = X(i), y = Y(all[i]), o = (0.25 + 0.6 * (i - past) / (n - past)).toFixed(2); bars += `<rect x="${(x - 2.5).toFixed(1)}" y="${y.toFixed(1)}" width="5" height="${(H - bot - y).toFixed(1)}" rx="1" fill="${CK.good}" fill-opacity="${o}"/>`; }
  const P = (a, o = 0) => a.map((v, i) => (i ? 'L' : 'M') + X(i + o).toFixed(1) + ' ' + Y(v).toFixed(1)).join(' ');
  let step = `M0 ${Y(put[0]).toFixed(1)}`; for (let i = 1; i < past; i++) step += ` L${X(i).toFixed(1)} ${Y(put[i - 1]).toFixed(1)} L${X(i).toFixed(1)} ${Y(put[i]).toFixed(1)}`;
  const end = all[n - 1];
  return `<div class="ck ck-growth2">
    <svg viewBox="0 0 ${W} ${H}" width="100%" height="${H}">
      <line x1="0" y1="${H - bot}" x2="${W}" y2="${H - bot}" stroke="${CK.line}" stroke-width="1"/>
      ${bars}
      <path d="${step}" stroke="${CK.graphite}" stroke-width="1.5" fill="none"/>
      <path d="${P(all.slice(past - 1), past - 1)}" stroke="${CK.good}" stroke-width="2" fill="none" stroke-dasharray="0.1 5" stroke-linecap="round"/>
      <path d="${P(worth)}" stroke="${CK.good}" stroke-width="2.4" fill="none" stroke-linejoin="round"/>
      <line x1="${PW}" y1="${top - 6}" x2="${PW}" y2="${H - bot}" stroke="${CK.ink}" stroke-width="1"/>
      <circle cx="${PW}" cy="${Y(worth[11])}" r="6" fill="${CK.good}" stroke="${ringC}" stroke-width="3"/>
      <circle cx="${X(n - 1)}" cy="${Y(end)}" r="5" fill="${CK.paper}" stroke="${CK.good}" stroke-width="2"/>
    </svg>
    <span class="ck-today" style="left:${PW / W * 100}%;top:${top - 32}px">Today</span>
    <div class="ck-proj" style="top:${Y(end) - 24}px"><span class="m">${short(end)}</span> by Dec ’30</div>
    <div class="between ck-foot"><span>${monthName(-11)}</span><span>At this pace</span></div>
  </div>`;
}

// Bills paid v2: the month as dots. Big dot = a bill's day: ink paid, burnt ring next.
function billsCal({ items, days = 31, offset = 3, today = 21 }) {
  const byDay = {}; items.forEach(x => { (byDay[x.due] = byDay[x.due] || []).push(x); });
  const pitch = 353 / 7, r = 13, rows = Math.ceil((days + offset) / 7), H = rows * 34;
  // Paid: green fill. Next due: burnt fill. Later dues: burnt outline. Today: ink disc (or an ink ring if a bill sits on today).
  const nextDay = (items.filter(x => !x.paid).sort((a, b) => a.due - b.due)[0] || {}).due;
  const num = (x, y, day, ink) => `<text x="${x.toFixed(1)}" y="${y + 4}" text-anchor="middle" font-size="11" fill="${ink}" font-family="Space Mono, monospace">${day}</text>`;
  let d = ''; for (let i = 0; i < days; i++) { const day = i + 1, k = i + offset, c = k % 7, ro = Math.floor(k / 7), x = pitch * c + pitch / 2, y = 16 + ro * 34, b = byDay[day], isToday = day === today;
    if (b) { const paid = b.every(z => z.paid);
      if (isToday) d += `<circle cx="${x.toFixed(1)}" cy="${y}" r="${r + 3.5}" fill="none" stroke="${CK.ink}" stroke-width="1.5"/>`;
      d += paid ? `<circle cx="${x.toFixed(1)}" cy="${y}" r="${r}" fill="${CK.good}"/>${num(x, y, day, '#fff')}`
        : day === nextDay ? `<circle cx="${x.toFixed(1)}" cy="${y}" r="${r}" fill="${CK.burnt}"/>${num(x, y, day, '#fff')}`
        : `<circle cx="${x.toFixed(1)}" cy="${y}" r="${r - 1.2}" fill="${CK.paper}" stroke="${CK.burnt}" stroke-width="2.4"/>${num(x, y, day, CK.burnt)}`; }
    else if (isToday) d += `<circle cx="${x.toFixed(1)}" cy="${y}" r="${r}" fill="${CK.ink}"/>${num(x, y, day, '#fff')}`;
    else d += `<circle cx="${x.toFixed(1)}" cy="${y}" r="3" fill="${day <= today ? CK.ghost : CK.line}"/>`; }
  const head = ['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((w, i) => `<span style="left:${(pitch * i + pitch / 2) / 353 * 100}%">${w}</span>`).join('');
  const paid = items.filter(x => x.paid).length, next = items.filter(x => !x.paid).sort((a, b) => a.due - b.due)[0];
  return `<div class="ck ck-cal"><div class="ck-calh">${head}</div><svg viewBox="0 0 353 ${H}" width="100%" height="${H}">${d}</svg>
    <div class="between ck-foot"><span>${nums(`${paid} of ${items.length} paid`)}</span><span>${next ? `${esc(next.name)}, <span class="burnt">${next.due === today + 1 ? 'tomorrow' : nums(next.due + '')}</span>` : '<span class="good-ink">All paid</span>'}</span></div></div>`;
}

// Where the pay goes v2: a band, the unplanned part hatched.
function splitBand(parts) {
  const tot = parts.reduce((a, p) => a + p.v, 0), sh = shares(parts.map(p => p.v));
  return `<div class="ck"><div class="ck-band">${parts.map(p => `<i style="width:${p.v / tot * 100}%;${p.hatch ? `background:repeating-linear-gradient(135deg, var(--ghost) 0 1.5px, transparent 1.5px 5px);box-shadow:inset 0 0 0 1.5px var(--ghost)` : `background:${p.c}`}"></i>`).join('')}</div>
    <div class="ck-keys">${parts.map((p, i) => `<span><i style="${p.hatch ? 'background:repeating-linear-gradient(135deg, var(--graphite) 0 1px, transparent 1px 3px)' : `background:${p.c}`}"></i>${p.l} <b class="m">${sh[i]}%</b></span>`).join('')}</div></div>`;
}

// Token stack (widgets): checks for done, a burnt ring for next, dots for the rest.
function tokens(done, next, rest, max = 4) {
  const shown = Math.min(done, max);
  return `<div class="ck-tokens">${done > max ? `<b class="m">+${done - max}</b>` : ''}${Array.from({ length: shown }, () => `<i class="ok">${i2('check', 12)}</i>`).join('')}${next ? '<i class="nx"></i>' : ''}${Array.from({ length: Math.min(rest, 4) }, () => '<u></u>').join('')}${rest > 4 ? `<b class="m" style="margin:0 0 0 6px">+${rest - 4}</b>` : ''}</div>`;
}
function miniArc(value, max, mark, W = 142) {
  const H = 74, cx = W / 2, cy = 70, R = 66, N = 24; let t = '';
  for (let i = 0; i <= N; i++) { const a = Math.PI - i / N * Math.PI, on = i / N <= value / max, len = i % 12 === 0 ? 12 : 8;
    t += `<line x1="${(cx + Math.cos(a) * R).toFixed(1)}" y1="${(cy - Math.sin(a) * R).toFixed(1)}" x2="${(cx + Math.cos(a) * (R - len)).toFixed(1)}" y2="${(cy - Math.sin(a) * (R - len)).toFixed(1)}" stroke="${on ? CK.ink : CK.line}" stroke-width="${on ? 2 : 1.4}" stroke-linecap="round"/>`; }
  const ap = Math.PI - mark / max * Math.PI;
  t += `<line x1="${(cx + Math.cos(ap) * (R + 3)).toFixed(1)}" y1="${(cy - Math.sin(ap) * (R + 3)).toFixed(1)}" x2="${(cx + Math.cos(ap) * (R - 16)).toFixed(1)}" y2="${(cy - Math.sin(ap) * (R - 16)).toFixed(1)}" stroke="${CK.burnt}" stroke-width="2.2" stroke-linecap="round"/>`;
  return `<svg class="wg-pic" viewBox="0 0 ${W} ${H}" width="100%" height="${H}">${t}</svg>`;
}

// Spent widget = Ancy's design (23 Nov, Figma 608:7247): a small card. On top a light block; the share of the
// budget spent is drawn in faint lines across it. Under it the caps label and the budget pill, then the amount.
function spentDial(sp, b) {
  const over = sp > b, f = Math.min(1, sp / b);
  const pill = over ? `<span class="burnt">${nums(short(sp - b) + ' over')}</span>` : nums('of ' + short(b));
  return `<button class="wg sph ${over ? 'over' : ''}" data-a="root|spends"><span class="sph-track"><i style="width:${(f * 100).toFixed(1)}%"></i></span>
    <span class="sph-row"><span class="wg-lab">${i2('card', 14)}<span>Spent</span></span><span class="sp-pill">${pill}</span></span>
    <span class="sph-num m ${over || sp > b * S.day / S.daysInMonth ? 'burnt' : ''}">${short(sp)}</span></button>`; // burnt when ahead of pace (Ancy's Figma)
}
// What the Spent widget tells you to do: keep to a daily amount when spends run fast.
function spentLine(sp, b) {
  if (sp > b) return `<span class="burnt">${nums('₹' + fmt(sp - b))} over</span>`;
  const daysLeft = Math.max(1, S.daysInMonth - S.day), pace = b * S.day / S.daysInMonth;
  return sp > pace ? `<span class="burnt">${nums('Keep to ₹' + fmt(Math.floor((b - sp) / daysLeft)) + ' a day')}</span>` : '<span class="good-ink">On track</span>';
}
// Loan-free widget (Ancy, 23 Nov): a small card, all loans together. On top the months as dots, one row a year:
// months already paid in grey, this month ringed, every month to loan-free in burnt, lighter as each loan closes
// (the shade follows that month's EMIs). Under it what's left of what you two took. Then the date you're free.
function loanFreeWidget() {
  // Loan-free, small, on burnt (Ancy, 23 Nov: "I'll make this orange"; the hairline graph "is not nice, can we do
  // a candle view"). LOAN-FREE IN on top, then candles: one rounded bar for every 4 months, its height = what's
  // left on all your loans together at the start of those months, burning down to nothing. Paid candles faint,
  // this one solid white with a dot over it, the ones to go in soft white. Then what's left of what you took
  // together, and the date. Everything white on the orange.
  const es = activeEmis(); if (!es.length) return '';
  const taken = es.reduce((a, e) => a + e.amt * e.total, 0), left = es.reduce((a, e) => a + e.amt * e.left, 0);
  const maxLeft = Math.max(...es.map(e => e.left)), last = es.find(e => e.left === maxLeft), past = last.total - last.left, n = past + maxLeft;
  const bal = m => es.reduce((s, e) => s + e.amt * Math.max(0, Math.min(e.total, e.left - m)), 0), top = bal(-past);
  // Ancy's spacing (Figma 519:3234): candles 7 wide up to 35.5 tall in a 39 box, the shortest 5.4, a 6.3 dot 2px over today's.
  const step = 4, k = Math.ceil(n / step), W = 143, H = 39, B = 35.5, cw = 7, gap = (W - k * cw) / (k - 1), now = Math.floor(past / step);
  let c = '';
  for (let i = 0; i < k; i++) { const m = i * step - past, h = Math.max(5.4, bal(m) / top * B), x = (i * (cw + gap)).toFixed(1);
    c += `<rect x="${x}" y="${(B - h).toFixed(1)}" width="${cw}" height="${h.toFixed(1)}" rx="${Math.min(cw, h) / 2}" fill="#fff" fill-opacity="${i < now ? .3 : i === now ? 1 : .62}"/>`;
    if (i === now) c += `<circle cx="${(+x + cw / 2).toFixed(1)}" cy="${(B - h - 2.2 - 3.15).toFixed(1)}" r="3.15" fill="#fff"/>`; }
  const end = new Date(2026, 9 + maxLeft, 1);
  return `<button class="wg lf2 lf3" data-a="root|loans" aria-label="Loan-free in ${end.toLocaleString('en', { month: 'long' })} ${end.getFullYear()}. ${short(left)} left of ${short(taken)} taken together."><span class="wg-lab lf2-lab" aria-hidden="true">${i2('steps', 14)}<span>Loan-free in</span></span>
    <svg class="lf2-dots" width="${W}" height="${H}" viewBox="0 0 ${W} ${H}" aria-hidden="true">${c}</svg>
    <span class="lf2-ax" aria-hidden="true"><span>${nums(short(left) + ' left')}</span><span>${nums('of ' + short(taken))}</span></span>
    <span class="lfs-when" aria-hidden="true"><b>${end.toLocaleString('en', { month: 'short' })}</b> <span class="m">${end.getFullYear()}</span></span></button>`;
}
// Savings, small (Ancy, 23 Nov: "just have an upward arrow, and then show the amount saved or invested").
// Same build as Bills and Big days: title, this month's line, a green up arrow beside what it's all worth now,
// SAVED AND INVESTED in caps. Opens Savings.
const UP = '<svg class="sv-up" width="22" height="22" viewBox="0 0 22 22" aria-hidden="true"><path d="M11 18V5M5.5 10.5L11 5l5.5 5.5" stroke="#56933A" stroke-width="2.2" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>';
function savingsWidget() {
  const none = S.scn === 'dayone', worth = none ? 0 : savedNow(), month = none ? 0 : sipTotal();
  const big = worth ? short(worth) : '₹0';
  return `<button class="wg bl3 sv" data-a="root|savings" aria-label="Savings. ${big} saved and invested${month ? `, ₹${fmt(month)} this month` : ''}"><span class="bl3-open"><span class="wg-lab">${i2('savings', 14)}<span>Savings</span></span>
    <span class="bl3-s ${month ? 'good-ink' : ''}">${month ? nums(`+${month >= 1e5 ? short(month) : '₹' + (month / 1e3).toFixed(1).replace(/\.0$/, '') + 'K'} this month`) : 'Nothing saved yet'}</span>
    <span class="bl3-num sv-num"><b class="m"><i>₹</i>${big.slice(1)}</b>${UP}</span><span class="bl3-l">Saved and invested</span></span></button>`;
}
// Big days, small (Ancy, 23 Nov): the next date that matters to you two, counted down in days. Same build as
// Bills: title, the date, a big count, the name in caps. Birthdays, anniversaries, festivals, trips.
const BIG_DAYS = [
  { id: 'd1', name: 'Diwali', note: 'At Amma’s', at: [2026, 10, 8] },
  { id: 'd2', name: 'Lyla turns 4', note: 'Cake for the dogs', at: [2026, 10, 14] },
  { id: 'd3', name: 'Our anniversary', note: '5 years', at: [2027, 5, 12] },
];
function bigDaysWidget() {
  const mi = ['January','February','March','April','May','June','July','August','September','October','November','December'].indexOf(S.monthName);
  const today = new Date(2026, mi < 0 ? 9 : mi, S.day), day = 864e5;
  const up = BIG_DAYS.map(b => ({ ...b, d: new Date(...b.at), n: Math.round((new Date(...b.at) - today) / day) })).filter(b => b.n >= 0).sort((a, b) => a.n - b.n);
  const b = up[0]; if (!b) return '';
  const when = b.d.toLocaleString('en', { weekday: 'short' }) + ', ' + b.d.getDate() + ' ' + b.d.toLocaleString('en', { month: 'short' });
  // Ancy, 23 Nov: the date leads, the count goes small. Same build as Bills.
  const wd = b.d.toLocaleString('en', { weekday: 'short' }), count = b.n === 0 ? 'Today' : b.n === 1 ? 'Tomorrow' : `in ${b.n} days`;
  return `<div class="wg bl3 bd"><button class="bl3-open" data-a="bigDays" aria-label="${esc(b.name)}, ${when}, ${count}"><span class="wg-lab">${i2('gift', 14)}<span>Big days</span></span><span class="bl3-s">${nums(`${wd} · ${count}`)}</span>
    <span class="bl3-num"><b class="m burnt">${b.d.getDate()}</b><span>${b.d.toLocaleString('en', { month: 'short' })}</span></span><span class="bl3-l">${esc(b.name)}</span></button></div>`;
}
// Photos, small (Ancy, 23 Nov): photos you two add yourselves (no photo library link, so no "a year ago").
// Empty: tap to add one. Added: your photo with the caption you gave it; with more than one, a new one each day.
// Black and white like every photo in Cove.
const galList = () => (S.gal = S.gal || (S.scn === 'dayone' ? [] : [GAL[0]]));
function galleryWidget() {
  const l = galList();
  if (!l.length) return `<button class="wg gal-empty" data-a="galAdd"><span class="gal-ic">${i2('image', 22)}</span><span class="gal-t">Add a photo of you two</span><span class="gal-s">Pin a favourite to Home.</span></button>`;
  const g = l[S.day % l.length];
  return `<button class="wg gal" data-a="sheet|gallery" aria-label="Photos. ${esc(g.caption)}"><img src="${g.src}" alt=""></button>`; // just the photo (Ancy's Figma, 23 Nov)
}
SHEETS.gallery = {
  render() {
    const l = galList();
    return `<div class="lab">Your photos · ${l.length}</div><div class="sp12"></div><div class="gal-grid">${l.map(g => `<figure><img src="${g.src}" alt="${esc(g.caption)}"><figcaption>${esc(g.caption)} <span>· added by ${esc(g.by)}</span></figcaption></figure>`).join('')}</div>
      <div class="sp20"></div><button class="btn white" data-a="galAdd">${i2('image', 18)} Add a photo</button>`;
  },
};
ACT.galAdd = () => { const l = galList(); l.push({ ...GAL[0], caption: l.length ? 'Sunday in the park' : 'With Lyla and Cabo', by: 'You' }); closeSheet(true); refresh(); toast('Photo added to Home'); };
// Habits widget, wide (Ancy, 23 Nov, from a streak reference): a tile with the flame and the streak, today's
// daily habits kept against how many there are, and this week as checks (kept green, today ringed burnt, ahead empty).
const FLAME = '<svg width="52" height="52" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 2.5c.6 3.1 3.4 4.6 4.8 7.2 1.5 2.8 1.1 6.4-1.2 8.6-2.1 2-5.4 2.4-7.9 1.1C5 18 3.9 14.6 5 11.7c.6-1.6 1.7-2.6 2.6-3.9.2 1.5.9 2.6 2 3.3C9.6 8.1 10.6 5 12 2.5Z" fill="#B3430F"/><path d="M12 19.3c-1.8 0-3.1-1.3-3.1-3 0-1.5 1.1-2.5 1.9-3.5.3 1 .9 1.6 1.6 2 .1-1.1.6-2 1.3-2.8.8 1.2 1.6 2.4 1.6 3.8 0 1.9-1.4 3.5-3.3 3.5Z" fill="#FFFFFF"/></svg>';
function habitsWidget() {
  // Habits, one habit at a time (Ancy, 23 Nov, her Figma 658:11700). The pill picks any habit. The flame in the
  // middle is the tick: grey until you do it today, tap it and it lights up, today counts and the number goes up.
  // Then the week, then how much time is left to do it.
  // A missed day uses one of the month's 2 rest days; with none left, the count starts again from day 1.
  const auto = S.habits.find(h => h.unit === 'day' && !h.done) || S.habits[0];
  const h = (S.hbPick && S.habits.find(x => x.id === S.hbPick)) || auto, weekly = h.unit === 'week', name = esc(h.name);
  const todayIdx = { today: 2, missed: 0, over: 4, monthend: 6 }[S.scn] ?? 2; // Wed 21 Oct · Mon 26 Oct · Fri 30 Oct · Sun 1 Nov
  const ck = '<svg width="10" height="10" viewBox="0 0 12 12" aria-hidden="true"><path d="M3 6.2L5.1 8.2L9 4" stroke="#fff" stroke-width="1.8" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  const before = weekly ? h.week[0] - (h.done ? 1 : 0) : 0; // week[0] already counts today's session once ticked
  const doneDays = weekly ? new Set([...Array.from({ length: todayIdx }, (_, i) => i).filter((_, i, a) => i >= a.length - before), ...(h.done ? [todayIdx] : [])]) : null;
  const days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'].map((d, i) => {
    const st = weekly ? (doneDays.has(i) ? 'k' : i === todayIdx ? 't' : '') : (i < todayIdx || (i === todayIdx && h.done) ? 'k' : i === todayIdx ? 't' : '');
    return `<span class="hb-d ${st}"><i>${st === 'k' ? ck : ''}</i><b>${d}</b></span>`; }).join('');
  // Time left (Ancy, 23 Nov: the bar should show how much time is left, and look worried when it's running out;
  // the Best / With Ancy numbers made way for it). Daily: the clock runs from 6 AM to midnight. Weekly: the days
  // left this week for the sessions still to do. Under 3 hours (or too few days) it turns burnt and says what
  // midnight costs: a rest day while there are any, then the count goes back to 0. Done: "Safe for today".
  const hr = homeHour(), rest = 2;
  let pct, left, urgent, cost;
  if (weekly) {
    const need = Math.max(0, h.week[1] - h.week[0]), dLeft = 7 - todayIdx;
    pct = dLeft / 7; left = `${dLeft} ${dLeft === 1 ? 'day' : 'days'} left for ${need} more`; urgent = need > 0 && dLeft <= need; cost = 'or it’s back to week 0';
  } else {
    const mins = Math.max(0, Math.round((24 - hr) * 60)), hh = Math.floor(mins / 60), mm = mins % 60;
    pct = Math.min(1, (24 - hr) / 18); left = `${hh ? hh + 'h ' : ''}${mm ? mm + 'm ' : ''}left`; urgent = mins < 180; cost = rest ? 'or a rest day goes' : 'or it’s back to day 0';
  }
  // The ring around the flame is the clock (Ancy, 23 Nov): it runs down as the day goes, burnt when time's short,
  // and goes away once today is done. Ancy's layout (Figma 665:6278): the pill, then the time left (or "Done for
  // today") under it, the ring with the flame (a soft glow behind it), then Day and the count.
  const R = 41, CIRC = 2 * Math.PI * R, done = h.done;
  const ring = done ? '' : `<svg class="hb2-ring ${urgent ? 'urg' : ''}" width="88" height="88" viewBox="0 0 88 88" aria-hidden="true"><circle cx="44" cy="44" r="${R}" fill="none" stroke="${CK.line}" stroke-width="3"/><circle class="hb2-left" cx="44" cy="44" r="${R}" fill="none" stroke="${urgent ? CK.burnt : CK.graphite}" stroke-width="3" stroke-linecap="round" stroke-dasharray="${(CIRC * pct).toFixed(1)} ${CIRC.toFixed(1)}" transform="rotate(-90 44 44)"/></svg>`;
  const line = done ? `<span class="hb2-hint done">${weekly && h.week[0] >= h.week[1] ? 'Week kept' : 'Done for today'}</span>`
    : `<span class="hb2-hint ${urgent ? 'urg' : ''}">${weekly ? nums(left) : nums(left).replace(/class="m"/g, 'class="m t"')}</span>${urgent ? `<span class="hb2-cost">${cost}</span>` : ''}`;
  const fc = done ? '#B3430F' : CK.ghost, glow = FLAME.match(/<path d="([^"]+)" fill="#B3430F"/)[1];
  const fire = FLAME.replace(/width="52" height="52"/, 'width="38" height="38" style="overflow:visible"').replace('#B3430F', fc)
    .replace('<path', `<path d="${glow}" fill="${fc}" opacity=".59" style="filter:blur(2.3px)"/><path`);
  return `<div class="wg hb hb2" data-a="go|habits|back=1" role="button" aria-label="Open Habits" style="cursor:pointer"><div class="wg-lab" style="margin:0 0 8px">${i2('flame', 14)}<span>Habits</span></div><div class="hb-tile hb2-tile"><button class="hb-pick hb2-pick" data-a="sheet|habitPick" aria-label="Pick a habit. Now ${name}">${name}${i2('down', 12)}</button>
      <span class="hb2-under">${line}</span>
      <span class="hb2-fw">${ring}<button class="hb2-fire ${done ? 'on' : ''}" data-a="fire|${h.id}" aria-pressed="${done}" aria-label="${done ? `${name} is done today` : `Mark ${name} done for today. ${left}`}">${fire}</button></span>
      <button class="hb2-count" data-a="go|habits|back=1" aria-label="${weekly ? 'Week' : 'Day'} ${h.streak} of ${name}. Open Habits"><span>${weekly ? 'Week' : 'Day'}</span><b class="m">${h.streak}</b></button></div>
    <span class="hb-week">${days}</span></div>`;
}
SHEETS.habitPick = {
  render() {
    const cur = (S.hbPick && S.habits.find(x => x.id === S.hbPick)) || S.habits.find(h => h.unit === 'day' && !h.done) || S.habits[0];
    const opt = h => `<button class="mitem ${cur.id === h.id ? 'on' : ''}" data-a="hbPick|${h.id}"><span class="grow"><span class="t" style="display:block">${esc(h.name)}</span><span class="meta">${nums(`${h.unit === 'week' ? 'Week' : 'Day'} ${h.streak} · ${h.freq}${h.done ? ' · done today' : ''}`)}</span></span>${cur.id === h.id ? i2('check', 18) : ''}</button>`;
    return `<div class="lab">Pick a habit</div><div class="sp8"></div>${S.habits.map(opt).join('')}<div class="sp12"></div><div class="meta" style="font-size:13px">Tap the flame on Home each day you do it. Miss a day and one of your 2 rest days covers it. With none left, it starts again from day 1.</div>`;
  },
};
ACT.hbPick = id => { S.hbPick = id; closeSheet(); refresh(); };
ACT.fire = id => {
  const h = S.habits.find(x => x.id === id), el = document.querySelector(`[data-a="fire|${id}"]`);
  if (h.done) { toast(`${esc(h.name)} is done for today`, () => ACT.hab(id)); return; }
  S.hbPick = id; // keep showing this habit once it's done
  if (el) { el.classList.add('on', 'lit'); const p = el.querySelector('path'); if (p) p.setAttribute('fill', '#B3430F'); }
  setTimeout(() => ACT.hab(id), 450);
};
ACT.habT = id => {
  const h = S.habits.find(x => x.id === id), el = document.querySelector(`[data-a="habT|${id}"]`);
  if (!h.done && el) { el.classList.add('k'); setTimeout(() => ACT.hab(id), 450); } else ACT.hab(id);
};

// Goals widget, wide (Ancy, 23 Nov, from her step-counter reference): one goal at a time, ‹ › to flip through
// them. The amount put in leads; a wide shallow arc fills to it; a gap in the arc marks where the next
// instalment lands; Start and Goal at the ends; the monthly amount and the done-by date in two pills.
function goalsWidget() {
  // Goals (Ancy's redesign in Figma, 23 Nov; Widget/Goals 519:3266): a mist card, ‹ the goal's name ›, a wide
  // shallow arc that fills green to what's put in (a small gap where the next instalment lands), the amount put
  // in big under the top of the arc, then Goal (the target) on the left and By when on the right.
  const gs = S.goals; if (!gs.length) return '';
  const i = ((S.homeGoal ?? 1) % gs.length + gs.length) % gs.length, g = gs[i];
  const W = 321, Hh = 64, s = 54, r = (W * W / 4 + s * s) / (2 * s), cx = W / 2, cy = 10 + r;
  const a0 = Math.atan2(Hh - cy, -cx), a1 = Math.atan2(Hh - cy, cx), pt = f => { const a = a0 + f * (a1 - a0); return [cx + r * Math.cos(a), cy + r * Math.sin(a)]; };
  const arc = (f0, f1, col, w) => { const [x0, y0] = pt(f0), [x1, y1] = pt(f1); return `<path d="M${x0.toFixed(1)} ${y0.toFixed(1)}A${r.toFixed(1)} ${r.toFixed(1)} 0 0 1 ${x1.toFixed(1)} ${y1.toFixed(1)}" stroke="${col}" stroke-width="${w}" stroke-linecap="round" fill="none"/>`; };
  const f = Math.min(1, g.saved / g.target), fn = Math.min(g.target, g.saved + g.sip) / g.target, gap = 0.012;
  return `<div class="wg wide gl gl2" style="touch-action:pan-y"><div class="wg-lab" style="margin-bottom:4px">${i2('flag', 14)}<span>Goals</span></div><div class="gl-top"><button class="gl-ar" data-a="goalStep|-1" aria-label="Previous goal">${i2('left', 16)}</button><span class="gl-chip">${esc(g.name)}</span><button class="gl-ar" data-a="goalStep|1" aria-label="Next goal">${i2('right', 16)}</button></div>
    <button class="gl-main" data-a="root|savings" aria-label="${esc(g.name)}: ₹${fmt(g.saved)} put in of ₹${fmt(g.target)}, by ${g.by}. Open Savings"><div class="gl-arc2"><svg width="${W}" height="${Hh + 4}" viewBox="0 0 ${W} ${Hh + 4}" aria-hidden="true">${arc(0, Math.max(0, fn - gap), CK.line, 2)}${arc(Math.min(1, fn + gap), 1, CK.line, 2)}${f > 0 ? arc(0, f, CK.good, 5) : ''}</svg>
      <div class="gl-num m">₹${fmt(g.saved)}</div></div>
      <div class="gl-foot"><span><i>Goal</i><b class="m">₹${fmt(g.target)}</b></span><span class="r"><i>By when</i><b class="m">${g.by}</b></span></div></button></div>`;
}
// Next plan widget, wide (Ancy, 23 Nov, from her reference): the plan's name, a small evening timeline
// (one tick every 10 minutes), the plan's minute in burnt with a dark time bubble, hour labels under it.
function nextPlanWidget(plan) {
  const W = 321, t0 = (plan.h || 19) - 1, hours = 5, per = 6, n = hours * per, pitch = W / n;
  const ph = plan.h || 19, at = (ph - t0) * per, X = at * pitch + pitch / 2;
  const ticks = Array.from({ length: n + 1 }, (_, i) => i === at ? '' : `<path d="M${(i * pitch + pitch / 2).toFixed(1)} 30V44" stroke="${CK.ghost}" stroke-width="1"/>`).join('');
  const hr = h => { const v = h > 12 ? h - 12 : h; return `${v}${h === t0 ? (h >= 12 ? ' PM' : ' AM') : ''}`; };
  const labs = Array.from({ length: hours + 1 }, (_, k) => `<span style="left:${((k * per) * pitch + pitch / 2).toFixed(1)}px">${nums(hr(t0 + k))}</span>`).join('');
  const tm = `${ph > 12 ? ph - 12 : ph}:00`;
  return `<button class="wg wide np" data-a="sheet|planSheet|${plan.id}"><div class="np-top"><span class="wg-lab">${i2('calendar', 14)}<span>Next plan</span></span><span class="np-in">${avatar(plan.who || 'Both', 20)}${nums('in 30 min')}</span></div>
    <div class="np-name">${esc(plan.name || plan.label)}</div>
    <div class="np-line"><svg width="${W}" height="44" viewBox="0 0 ${W} 44" aria-hidden="true">${ticks}<path d="M${X.toFixed(1)} 24V44" stroke="${CK.burnt}" stroke-width="2.5" stroke-linecap="round"/></svg>
      <span class="np-bub m" style="left:${X.toFixed(1)}px">${tm}<small> PM</small></span><div class="np-labs">${labs}</div></div></button>`;
}
// Bills widget (Ancy, 23 Nov): no token circles (those are for habits), no amount. How many are left,
// one hairline per bill (paid green, the next one burnt, the rest ghost), and the next bill by name.
// When all are paid it says so and when the next one is due.
function billsWidget() {
  // Bills = Ancy's design (23 Nov, Figma 632:8998), three moments in a month:
  // 1. To pay: what's left of the month's bills ("₹3.6K left of ₹1.46L", both short, Ancy 23 Nov), the next
  //    bill's date big with its name, and an empty tick to mark it paid right here.
  // 2. All paid: a small celebration (soft green, a green check with a little confetti, "All paid!"), and
  //    "Nothing due till 2 Nov". The last tick also opens the "Every bill is paid" page.
  // 3. Four days before the next month: "Upcoming bills", what they'll need (₹1.46L) and when they start.
  const items = bsItems().slice().sort((a, b) => a.due - b.due), left = items.filter(x => !isPaid(x)), n = items.length;
  const MONTHS = ['January','February','March','April','May','June','July','August','September','October','November','December'];
  const mi = MONTHS.indexOf(S.monthName), tot = items.reduce((a, x) => a + x.amt, 0), owe = left.reduce((a, x) => a + x.amt, 0);
  const ck = '<svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><path d="M3.2 6.3L5 8L8.8 4.2" stroke="#fff" stroke-width="1.5" fill="none" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  if (left.length) {
    const next = left[0];
    // The tick is a checkbox: empty till someone pays the bill, tap fills it green, then the card moves to the next bill.
    const k1 = v => v >= 1e5 ? short(v) : v >= 1e3 ? '₹' + (v / 1e3).toFixed(1).replace(/\.0$/, '') + 'K' : '₹' + fmt(v); // ₹3.6K, never rounded to ₹4K
    return `<div class="wg bl3 bl3-due"><button class="bl3-open" data-a="go|bills|back=1"><span class="wg-lab">${i2('receipt', 14)}<span>Bills</span></span><span class="bl3-s">${nums(k1(owe))} left <span class="g">of ${nums(short(tot))}</span></span>
      <span class="bl3-num"><b class="m">${next.due}</b><span>${S.monthShort}</span></span><span class="bl3-l">${esc(next.name)}</span></button><button class="bl3-tick" data-a="billTick|${next.id}" aria-label="Mark ${esc(next.name)} paid">${ck}</button></div>`;
  }
  const first = items[0], nd = new Date(2026, mi + 1, first.due), nMon = nd.toLocaleString('en', { month: 'short' });
  const toNext = S.daysInMonth - S.day + 1; // days till the 1st of next month
  if (toNext <= 4) {
    return `<button class="wg bl3 bl3-up" data-a="go|bills|back=1" aria-label="Upcoming bills: ${short(tot)} from ${nd.getDate()} ${nMon}"><span class="bl3-open"><span class="wg-lab">${i2('receipt', 14)}<span>Upcoming bills</span></span>
      <span class="bl3-s g">${nums(`From ${nd.toLocaleString('en', { weekday: 'short' })}, ${nd.getDate()} ${nMon}`)}</span>
      <span class="bl3-num sv-num"><b class="m"><i>₹</i>${short(tot).slice(1)}</b></span><span class="bl3-l">${nums(`${n} bills · ${esc(first.name)} first`)}</span></span><span class="bd-ic">${i2('receipt', 18)}</span></button>`;
  }
  const conf = [[-16, 4, 30, 'var(--burnt)'], [-8, -8, -20, 'var(--good)'], [6, -10, 50, '#C2AE84'], [18, -2, -40, 'var(--burnt)'], [-20, 18, 70, 'var(--good)'], [22, 16, 15, '#C2AE84']]
    .map(([x, y, r, c], i) => `<span class="cf" style="--x:${x}px;--y:${y}px;--r:${r}deg;--c:${c};--d:${i * 40}ms"></span>`).join('');
  return `<button class="wg bl3 bl3-cele" data-a="go|bills|back=1" aria-label="All ${MONTHS[mi]} bills paid, ${short(tot)}. Nothing due till ${nd.getDate()} ${nMon}"><span class="bl3-open"><span class="wg-lab">${i2('receipt', 14)}<span>Bills</span></span>
    <span class="bl3-s good-ink">${nums(`${short(tot)} paid for ${MONTHS[mi]}`)}</span><span class="bl3-yay">All paid!</span><span class="bl3-l">${nums(`Nothing due till ${nd.getDate()} ${nMon}`)}</span></span>
    <span class="bl3-tick done" aria-hidden="true">${ck}${conf}</span></button>`;
}
ACT.bigDays = () => { S.calView = 'month'; root('time'); }; // Big days opens the calendar, which is the Time tab now
ACT.billTick = id => {
  const b = document.querySelector(`[data-a="billTick|${id}"]`); if (!b || b.classList.contains('on')) return;
  b.classList.add('on'); b.setAttribute('aria-pressed', 'true'); setTimeout(() => ACT.markPaid(id), 650);
};
function widget2(kind) {
  if (kind === 'spent') return spentDial(spentTotal(), S.budget || 50000);
  if (kind === 'bills') return billsWidget();
  if (kind === 'streak') {
    return `<button class="wg" data-a="go|habits|back=1"><div class="wg-lab">${i2('flame', 14)}<span>Streak</span></div>
      <div class="wg-num m">17<span> days</span></div><div class="wg-body">${tokens(2, 1, 4, 4)}</div>
      <div class="wg-line">${nums(habitsLeftToday() + ' left today')}</div></button>`;
  }
  if (kind === 'loanFree') {
    const ls = loanSeries(activeEmis());
    return `<button class="wg" data-a="root|loans"><div class="wg-lab">${i2('steps', 14)}<span>Loan-free in</span></div>
      <div class="wg-num m">Aug ’29</div><div class="wg-body">${miniLine2(ls.values, ls.today)}</div><div class="wg-line">${nums(short(ls.values[ls.today]) + ' left')}</div></button>`;
  }
  return widget(kind);
}
function miniLine2(values, today, W = 142, H = 40) {
  const n = values.length, max = Math.max(...values), X = i => i / (n - 1) * W, Y = v => 4 + (1 - v / max) * (H - 8);
  const p = (a, o = 0) => a.map((v, i) => (i ? 'L' : 'M') + X(i + o).toFixed(1) + ' ' + Y(v).toFixed(1)).join(' ');
  return `<svg class="wg-pic" viewBox="0 0 ${W} ${H}" width="100%" height="${H}"><path d="${p(values.slice(today), today)}" stroke="${CK.graphite}" stroke-width="2" fill="none" stroke-dasharray="0.1 4.5" stroke-linecap="round"/><path d="${p(values.slice(0, today + 1))}" stroke="${CK.ink}" stroke-width="2" fill="none"/><circle cx="${X(today)}" cy="${Y(values[today])}" r="3.5" fill="${CK.ink}"/><circle cx="${W - 3.5}" cy="${Y(0)}" r="3.5" fill="${CK.good}"/></svg>`;
}
