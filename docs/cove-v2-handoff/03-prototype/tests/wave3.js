// Wave 3: celebration pages render, link back, and the last bill of October opens the bills celebration.
const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 393, height: 852 } });
  const errs = []; p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(500);
  const txt = () => p.evaluate(() => (sheets.length ? sheets[sheets.length - 1].body : cur().el).innerText.replace(/\s+/g, ' '));
  const ok = async (s, l) => { const t = await txt(); if (!t.toLowerCase().includes(s.toLowerCase())) { console.log('MISSING', l, s); errs.push(l); } };
  const ev = async c => { await p.evaluate(c); await p.waitForTimeout(450); };
  for (const [id, s] of [['loanFree', 'You’re loan-free'], ['goal', 'The gift is ready'], ['fund', 'emergency fund is full'], ['budget', 'inside the budget'], ['bills', 'Every bill is paid'], ['habit', 'Morning walk stuck']]) { await ev(`root('home'); go('cele',{id:'${id}'})`); await ok(s, id); }
  const tab = await p.evaluate(() => navTab()); if (tab !== 'time') errs.push('habit tab ' + tab);
  await ev("root('home'); go('celeList')"); await ok('Habit sticks', 'list');
  await ev("root('bills'); ACT.markPaid('u22')"); await p.waitForTimeout(600); await ok('Every bill is paid', 'last bill triggers');
  await ev("root('home'); go('cele',{id:'budget'})"); await ev("ACT.celeReport()"); await p.waitForTimeout(500); await ok('September report', 'report link');
  console.log('errors', errs.length, errs); await b.close();
})();
