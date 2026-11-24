// ---------- shell ----------
(function shell() {
  $('#nav').innerHTML = `<div class="navpill"><i class="nav-ind" aria-hidden="true"></i>
    <button data-tab="home" data-a="tab|home" aria-label="Home">${i2('home', 22)}<span class="lbl">Home</span></button>
    <button data-tab="money" data-a="tab|money" aria-label="Money">${i2('money', 22)}<span class="lbl">Money</span></button>
    <button data-tab="time" data-a="tab|time" aria-label="Time">${i2('clock', 22)}<span class="lbl">Time</span></button>
    <button data-tab="more" data-a="tab|more" aria-label="More">${i2('more', 22)}<span class="lbl">More</span></button>
  </div><button class="fab" data-a="add" aria-label="Add something">${i2('fabplus', 24)}</button>`;
  $('#scn').innerHTML = Object.entries(SCN).map(([k, v]) => `<button data-a="scn|${k}">${v.label}<span>${v.sub}</span></button>`).join('');
  const tries = [
    ['Open Cove for the first time', 'd1try|welcome'], ['Invite Ancy by link or QR', 'd1try|invite'],
    ['Add a spend and watch the budget move', 'try|spend'], ['Add a spend Ancy already added', 'trySame'], ['Push October over its budget', 'try|over'], ['Open a category, then a spend', 'try|cat'],
    ['Search “auto” and filter', 'try|search'], ['Pick a past month', 'try|months'], ['Read October’s report', 'try|report'],
    ['Close three loans early', 'try|close'], ['See a loan close', 'try|loanClosed'], ['Give your pay a job', 'try|payday'], ['Add a loan', 'try|loan'], ['Tick a saving you put in', 'try|save'],
    ['Answer Ancy’s plan', 'try|ask'], ['Tick tonight’s habits', 'try|habits'], ['Add a to-do', 'try|todo'],
    ['See Friday’s clash', 'try|clash'], ['Add a plan that clashes', 'try|planclash'], ['Open a habit', 'try|habit'], ['Log today’s mood', 'try|mood'], ['Hand a routine over', 'try|handover'], ['See the time you buy', 'try|timebought'], ['Open a paper that renews soon', 'try|doc'], ['Check a card statement', 'try|stmt'], ['Profile and settings', 'try|profile'], ['Celebration pages', 'try|cele'], ['Pay the last bill of October', 'try|lastBill'], ['Home in the morning', 'homeAt|9'], ['Home in the afternoon', 'homeAt|14'], ['Home in the evening', 'homeAt|18.5'], ['Home at night', 'homeAt|22.5'], ['Edit Home: move, take off, add', 'try|homeEdit'], ['Design kit: charts and widgets', 'try|kit'],
  ];
  $('#tries').innerHTML = tries.map(([l, a]) => `<button data-a="${a}">${l}</button>`).join('');
})();
ACT.try = k => {
  if (S.scn !== 'today' && !['report'].includes(k)) setScenario('today');
  closeSheet(true);
  const later = f => setTimeout(f, 380);
  ({
    spend: () => { root('spends'); later(() => sheet('addSpend')); },
    over: () => { root('spends'); later(() => { sheet('addSpend', { cat: 'Travel' }); D.amtStr = '12420'; resheet(); }); },
    cat: () => { root('spends'); later(() => go('spCat', { id: 'Eating out' })); },
    search: () => { root('spends'); later(() => { S.search = 'auto'; go('search'); }); },
    months: () => { root('spends'); later(() => sheet('monthPick')); },
    report: () => setScenario('monthend'),
    close: () => { root('loans'); later(() => { go('emis'); setTimeout(() => go('closeEarly'), 380); }); },
    loan: () => { root('loans'); later(() => sheet('addSub', { type: 'Loan' })); },
    save: () => { root('savings'); later(() => sheet('didPut', { id: 'c1' })); },
    ask: () => { S.calView = 'day'; S.calDay = 21; root('calendar'); },
    clash: () => { S.calView = 'day'; S.calDay = 23; root('calendar'); },
    planclash: () => { S.calView = 'day'; S.calDay = 21; root('calendar'); later(() => { sheet('addPlan'); PL.name = 'Coffee with Meera and Arjun'; PL.slot = 'any'; PL.anyDay = 23; PL.anyTime = '8 PM'; sheetSwap('addPlan2'); }); },
    habit: () => { root('habits'); later(() => go('habit', { id: 'h1' })); },
    mood: () => { root('more'); later(() => go('moodDay', { back: 1 })); },
    handover: () => { root('time'); later(() => sheet('routineSheet', { id: 'r3' })); },
    timebought: () => { root('time'); later(() => { go('routines', { back: 1 }); setTimeout(() => sheet('subSheet', { id: 'u9' }), 420); }); },
    doc: () => { root('more'); later(() => { go('docs', { back: 1 }); setTimeout(() => go('doc', { id: 'd5' }), 380); }); },
    stmt: () => { root('more'); later(() => sheet('stmtCheck', { id: 'k1' })); },
    profile: () => { root('more'); later(() => go('profile')); },
    cele: () => { root('home'); later(() => go('celeList')); },
    lastBill: () => { root('bills'); later(() => sheet('subSheet', { id: 'u22' })); },
    habits: () => root('habits'),
    todo: () => { root('todo'); later(() => sheet('addTodo')); },
    kit: () => { root('home'); later(() => go('kit')); },
    loanClosed: () => { root('loans'); later(() => go('loanClosed', { back: 1 })); },
    payday: () => { setScenario('monthend'); later(() => { closeSheet(true); root('income'); later(() => sheet('payday')); }); },
    homeEdit: () => { setScenario('today'); later(() => { S.homeEdit = true; refresh(); }); },
  })[k]();
};
function fitPhone() {
  const ph = $('#phone');
  if (innerWidth <= 520) { ph.style.zoom = ''; ph.classList.remove('zoomed'); return; }
  const z = Math.min((innerHeight - 48) / 852, (innerWidth - 120) / 393, 1.45);
  if (z > 1.01) { ph.style.zoom = z.toFixed(3); ph.classList.add('zoomed'); } else { ph.style.zoom = ''; ph.classList.remove('zoomed'); }
}
addEventListener('resize', fitPhone); fitPhone();
boot();
// Type steps per screen (Ancy, 24 Nov: "a lot of font sizes in a single frame looks clumsy"): every word up to 18px
// snaps to one of three steps, 13 / 15 / 17; display sizes snap to 22 / 26 / 32 / 42. Giant hero numbers (54+) keep theirs.
(() => {
  const step = fs => fs <= 13.5 ? 13 : fs <= 15.5 ? 15 : fs <= 18.5 ? 17 : fs < 24 ? 22 : fs < 30 ? 26 : fs < 37 ? 32 : fs < 54 ? 42 : fs;
  const snap = root => { root.querySelectorAll('*').forEach(e => {
    if (e.closest('svg') && e.tagName !== 'text') return;
    if (e.closest('.mx-split, .mx-side')) return; // the Money ladder's labels are set to fit side by side
    if (![...e.childNodes].some(n => n.nodeType === 3 && n.textContent.trim())) return;
    const fs = parseFloat(getComputedStyle(e).fontSize); if (!fs) return;
    const t = step(fs); if (Math.abs(t - fs) > .1) e.style.setProperty('font-size', t + 'px', 'important'); }); };
  let q = false; const run = () => { q = false; const ph = document.getElementById('phone'); if (ph) snap(ph); };
  new MutationObserver(() => { if (!q) { q = true; requestAnimationFrame(run); } }).observe(document.body, { childList: true, subtree: true });
  window.addEventListener('load', run); setTimeout(run, 300);
})();
