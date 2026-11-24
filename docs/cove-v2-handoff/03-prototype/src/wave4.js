// ================= ROUND 3 · WAVE 3 (24 Nov): day one on every tab, joining by link or QR, illustrations =================
// Figma: row "Day one and joining" (1 · Joining, 2 · Day one, every tab, 3 · Illustrations: add your artwork here).
// Every page shows its day one in the Day one scenario: an illustration (one primary icon, scaled up, Ancy 24 Nov:
// "I just want 1 icon"), a headline, one line, two or three steps in any order. A tapped step reads Done.

const D1 = {
  home: { top: true, illo: 'home', h: 'Welcome home, Saba.', h2: 'Let’s set up money first.', line: 'Three steps, in any order.', note: 'You add everything yourself. Cove never reads your bank, SMS or email.',
    steps: [['income', 'Add your income', 'Salary or freelance. Cove plans around it.', 'sheet|howPaid'], ['@user', 'Invite Ancy', 'A link or a QR. It’s her home too.', 'go|invite|back=1'], ['plan', 'Add your first plan', 'Dinner, a call, a trip.', 'sheet|addPlan']] },
  money: { title: 'Money', illo: 'money', h: 'One look at your month', line: 'Add your pay and what goes out. Cove shows where it all goes.', note: 'Skip any step. Nothing locks.',
    steps: [['income', 'Add your income', 'Salary or freelance. Cove plans around it.', 'sheet|howPaid'], ['bill', 'Add your bills', 'Rent, the cook, Wi-Fi, Netflix.', 'go|bills|back=1'], ['loan', 'Add your loans', 'The EMI and how many are left.', 'go|loans|back=1']] },
  income: { title: 'Income', illo: 'income', h: 'Your pay plans the month', line: 'A fixed salary or money that varies. Cove plans around both.',
    steps: [['income', 'Add your income', 'Fixed salary, or money that varies.', 'sheet|howPaid'], ['@user', 'Ancy adds hers', 'From her phone, once she joins.', 'go|invite|back=1'], ['income', 'Add one-time money', 'Freelance, a bonus or rent. Any day.', 'sheet|addIncome|kind=One-time']] },
  bills: { title: 'Bills', back: true, illo: 'bills', h: 'Every bill, never late', line: 'Add them once. Cove reminds you before each one.', note: 'Bills stay out of your spends budget.',
    steps: [['bill', 'Add a monthly bill', 'Rent, the cook, house help, Wi-Fi.', 'sheet|addBill'], ['subscription', 'Add a subscription', 'Netflix, Spotify, the gym.', 'sheet|addBill|type=Subscription']] },
  loans: { title: 'Loans', illo: 'loans', h: 'See the day you’re loan-free', line: 'Add each loan once: the EMI and how many are left. Cove works out the rest.', note: 'No account numbers. Ever.',
    steps: [['loan', 'Add a bank loan', 'Car, home, personal, education.', 'sheet|addSub|type=Loan'], ['spend', 'Add a card EMI', 'Phones, laptops, no-cost EMIs.', 'sheet|addSub|type=Loan']] },
  savings: { title: 'Savings', illo: 'savings', h: 'Watch it grow', line: 'Bring in what you have, then the SIPs that keep it going.',
    steps: [['portfolio', 'Bring in what you have', 'Mutual funds, FDs, gold. Totals are enough.', 'sheet|bringIn|s=1'], ['sip', 'Start a SIP', 'Cove marks it saved each month.', 'sheet|addSaving'], ['goal', 'Set a goal', 'A trip, a gift, a safety net.', 'sheet|newGoal']] },
  time: { title: 'Time', illo: 'time', h: 'Your time, together', line: 'Plans, routines and habits in one place, for both of you.',
    steps: [['plan', 'Add a plan', 'Dinner, a call, a trip.', 'sheet|addPlan'], ['routine', 'Set up routines', 'Jobs at home, one owner each.', 'sheet|addRoutine'], ['habit', 'Start a habit', 'Something small, every day.', 'sheet|addHabit']] },
  routines: { title: 'Routines', back: true, illo: 'routines', h: 'Jobs at home, shared fairly', line: 'One owner each, from noticing to done. Only the owner gets the reminder.',
    steps: [['routine', 'Add a routine', 'Dinner, laundry, the plants.', 'sheet|addRoutine'], ['@user', 'Hand one over', 'Just tonight, or from now on.', 'toast|Add a routine first, then hand it over']] },
  habits: { title: 'Habits', illo: 'habits', h: 'Small things, every day', line: 'Start one. Cove counts the streak, and one miss is fine.',
    steps: [['habit', 'Start a habit', 'A walk, reading, cooking at home.', 'sheet|addHabit'], ['@user', 'Do it with Ancy', 'Keep each other going.', 'go|invite|back=1']] },
  todo: { title: 'To-do', illo: 'todo', h: 'Nothing to do. Nice.', line: 'Lists for groceries, packing or the house. Tick things off together.',
    steps: [['todo', 'Add a to-do', 'Type it, press enter. Done.', 'sheet|addTodo'], ['todo', 'Start a list', 'Groceries, Goa packing.', 'sheet|addTodo']] },
  moodDay: { title: 'Mood', back: true, illo: 'mood', h: 'How was today?', line: 'A face, a few words, three good things. Only you two see this.',
    steps: [['@smile', 'Check in tonight', 'Takes a minute before bed.', 'd1open|moodDay'], ['habit', 'Set a reminder', '9:30 PM works for most.', 'toast|Cove asks at 9:30 PM']] },
  docs: { title: 'Documents', back: true, illo: 'documents', h: 'Papers, safe and findable', line: 'IDs, insurance, warranties. Cove reminds you before anything runs out.', note: 'Locked with your phone’s lock.',
    steps: [['document', 'Add a paper', 'Take a photo or pick a file.', 'sheet|addDoc'], ['@user', 'Pick who sees it', 'Just you, or both of you.', 'sheet|addDoc']] },
  accounts: { title: 'Accounts and cards', back: true, illo: 'accounts', h: 'Know what goes out', line: 'Add the cards with a statement and the account your auto-debits come from.', note: 'Nickname and last 4 only. Cove never connects to your bank.',
    steps: [['spend', 'Add a card', 'Cove checks each statement with you.', 'toast|Add a card: nickname and last 4'], ['@bank', 'Add a bank account', 'So EMIs and bills find money waiting.', 'toast|Add an account: nickname and last 4']] },
};
function d1Icon(k) { return k[0] === '@' ? `<span class="d1-ib">${i2(k.slice(1), 22)}</span>` : i1(k); }
function d1Page(key, p = {}) {
  const c = D1[key], done = S.d1Done || {};
  const top = c.top ? `<div class="hm-top"><button class="hm-us" data-a="go|profile|back=1">${avatar('You', 28)}<span class="hm-names">Saba</span></button><button class="hm-set" data-a="go|profile|back=1" aria-label="Profile and settings">${i2('settings', 22)}</button></div>`
    : `${(c.back || p.back) ? backBar() : ''}<div class="hdr"><h1 class="h1">${c.title}</h1></div>`;
  return `${top}<div class="d1">${illo(c.illo)}
    <h2 class="d1-h ${c.h2 ? 'two' : ''}">${c.h}${c.h2 ? `<span>${c.h2}</span>` : ''}</h2>${c.line ? `<div class="d1-line">${nums(c.line)}</div>` : ''}
    <div class="lab" style="margin-top:26px">Start here</div><div class="sp12"></div>
    <div class="stack gap10">${c.steps.map(([ic, t, m, a], i) => { const k = key + i, d = done[k];
      return `<button class="card d1-step" data-a="d1|${k}|${a}" style="${d ? 'opacity:.55' : ''}">${d1Icon(ic)}<span class="grow"><div class="b6" style="font-size:16px">${t}</div><div class="meta" style="margin-top:3px">${d ? '<span class="good b6">Done</span>' : nums(m)}</div></span><span class="m mid" style="font-size:13px">0${i + 1}</span></button>`; }).join('')}</div>
    ${c.note ? `<div class="sp20"></div><div class="meta mid">${c.note}</div>` : ''}</div>`;
}
Object.assign(ACT, {
  d1: (k, name, ...args) => { S.d1Done = S.d1Done || {}; S.d1Done[k] = true; if (ACT[name]) ACT[name](...args); setTimeout(refresh, 60); },
  d1open: key => { S.d1Skip = S.d1Skip || {}; S.d1Skip[key] = true; refresh(); },
});
for (const k of Object.keys(D1)) {
  const s = SCREENS[k]; if (!s) continue; const r = s.render;
  s.render = function (p = {}) { return S.scn === 'dayone' && !(S.d1Skip && S.d1Skip[k]) ? d1Page(k, p) : r.call(this, p); };
}

// ---------- Joining: first open, invite by link or QR, Ancy's side, Ancy is in ----------
function qrSvg() {
  const N = 25; let seed = 7; const rnd = () => (seed = (seed * 9301 + 49297) % 233280) / 233280;
  const dk = []; for (let y = 0; y < N; y++) { dk.push([]); for (let x = 0; x < N; x++) dk[y].push(rnd() > 0.52); }
  const finder = (ox, oy) => { for (let y = -1; y <= 7; y++) for (let x = -1; x <= 7; x++) { const X = ox + x, Y = oy + y; if (X < 0 || Y < 0 || X >= N || Y >= N) continue; const ring = Math.max(Math.abs(x - 3), Math.abs(y - 3)); dk[Y][X] = ring === 3 || ring <= 1; } };
  finder(0, 0); finder(N - 7, 0); finder(0, N - 7); for (let i = 8; i < N - 8; i++) { dk[6][i] = i % 2 === 0; dk[i][6] = i % 2 === 0; }
  let r = ''; for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) if (dk[y][x]) r += `<rect x="${x}" y="${y}" width="1.02" height="1.02"/>`;
  return `<svg viewBox="0 0 ${N} ${N}" width="168" height="168" fill="var(--ink)" shape-rendering="crispEdges" aria-label="QR code to join">${r}</svg>`;
}
const joinActs = (a, aAct, b, bAct) => `<div class="btns" style="margin-top:28px"><button class="btn burnt" data-a="${aAct}">${a}</button><button class="btn white" data-a="${bAct}">${b}</button></div>`;
SCREENS.welcome = { tab: 'home', render() {
  return `<div class="d1 j1">${illo('welcome', 200)}<h1 class="h1 j-t">Welcome to Cove</h1><div class="d1-line">Money and time, for the two of you. One calm home.</div>
    ${joinActs('Start our home', 'joinStart', 'I have an invite', 'go|joinInvite|back=1')}<div class="sp20"></div><div class="meta mid">You add everything yourself. Cove never reads your bank, SMS or email.</div></div>`; } };
SCREENS.invite = { tab: 'home', render() {
  return `${backBar()}<div class="lab">The Nest</div><h1 class="h1 j-t" style="margin-top:6px">Bring Ancy in</h1><div class="d1-line">Cove works best with both of you. Send the link, or let her scan the QR.</div>
    <div class="card j-qr">${qrSvg()}<div class="m" style="font-size:15px;margin-top:16px">cove.app/join/8K2Q</div><div class="meta" style="font-size:13px;margin-top:4px">Ancy scans this, or taps the link.</div></div>
    ${joinActs('Share the link', 'toast|Link ready. Send it to Ancy', 'Copy link', 'toast|Link copied')}<div class="sp16"></div><div class="meta mid">${nums('The link works for 7 days, and only once.')}</div>
    <button class="link" style="margin-top:14px" data-a="go|joinInvite|back=1">See it on Ancy’s phone ${i2('arrow', 14)}</button>`; } };
SCREENS.joinInvite = { tab: 'home', render() {
  return `${backBar()}<div class="d1 j1">${illo('join', 200)}<div class="j-from">${avatar('You', 28)}<span class="lab">Saba invited you</span></div><h1 class="h1 j-t">Join The Nest</h1>
    <div class="d1-line">You’ll both see money and time. Your mood and papers stay yours until you share them.</div>
    ${joinActs('Join Saba', 'go|joined|back=1', 'Not now', 'back')}<div class="sp16"></div><div class="meta mid">Cove never reads your bank, SMS or email.</div></div>`; } };
SCREENS.joined = { tab: 'home', render() {
  return `${backBar()}<div class="d1 j1">${illo('joined', 200)}<div class="lab good-ink" style="margin-top:28px">In The Nest, both of you</div><h1 class="h1 j-t" style="margin-top:6px">Ancy is in</h1>
    <div class="d1-line">${nums('You both see the same month now. Ten minutes on the 1st keeps it calm.')}</div>
    ${joinActs('Open Money', 'tab|money', 'Later', 'root|home')}<div class="sp16"></div><div class="meta mid">Only you two see this home.</div></div>`; } };
ACT.joinStart = () => root('home');
if (!ACT.root) ACT.root = k => root(k);

// Try menu: the joining flow (entries live in boot.js)
ACT.d1try = k => { setScenario('dayone'); closeSheet(true); setTimeout(() => { if (k === 'welcome') go('welcome'); else go('invite'); }, 380); };

// ---------- The same spend twice (Ancy, 24 Nov: "if the amount and the name is matching") ----------
// Saving a spend with the same name and the same amount as one already in, a day apart or less, by either of you,
// pauses on one quick sheet: who added it and when, the spend itself, Add it again (burnt) or Don't add.
// Edits never ask. The name match ignores case, extra spaces and the kind of apostrophe.
const normName = s => String(s || '').toLowerCase().replace(/[’‘`]/g, "'").replace(/\s+/g, ' ').trim();
function sameSpend(name, amt, day) {
  const n = normName(name);
  return S.spends.filter(s => s.amt === amt && normName(s.name) === n && Math.abs(s.day - day) <= 1).sort((a, b) => b.day - a.day)[0];
}
const _saveSpendOnce = ACT.saveSpend;
ACT.saveSpend = force => {
  if (!D || D.editing || force === 'again') return _saveSpendOnce();
  const a = amtNum(); if (!a) return;
  const m = sameSpend((D.note || '').trim() || D.name || D.cat, a, D.day);
  if (!m) return _saveSpendOnce();
  sheetSwap('sameSpend', { id: m.id });
};
ACT.sameSkip = () => { closeSheet(true); D = null; toast('Not added. The first one stays.'); };
SHEETS.sameSpend = {
  render(p) {
    const s = S.spends.find(x => x.id === p.id); if (!s) return '';
    const by = s.who === 'You' ? 'You' : 'Ancy', when = s.day === S.day ? 'today' : s.day === S.day - 1 ? 'yesterday' : 'on ' + dLabel(s.day);
    return `<div class="lab">Added already?</div><h2 class="h2 ss-t">${by} added this ${when}</h2>
    <div class="meta" style="margin-top:6px">Same name, same amount. Add it again only if you paid twice.</div>
    <div class="card ss-row"><span class="sw" style="background:${CATC[s.cat]}"></span><span class="grow"><div class="t n">${esc(s.name)}</div><div class="s">${nums(`${s.cat} · ${by} · ${s.time}`)}</div></span><span class="a">${mny(s.amt)}</span></div>
    <div class="btns"><button class="btn burnt" data-a="saveSpend|again">Add it again</button><button class="btn white" data-a="sameSkip">Don’t add</button></div>`;
  },
};
// Try: Ancy logged the Diwali gifts at 4:30 PM; you add the same one tonight.
ACT.trySame = () => { if (S.scn !== 'today') setScenario('today'); closeSheet(true); root('spends'); setTimeout(() => { sheet('addSpend', { cat: 'Gifts' }); D.amtStr = '2491'; D.note = 'Diwali gifts for Amma, Appa'; D.who = 'Ancy'; sheetSwap('addSpend2'); }, 380); };
