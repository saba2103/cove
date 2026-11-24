const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 1 });
  const errs = [];
  p.on('pageerror', e => errs.push('PAGEERR ' + e.message));
  p.on('console', m => { if (m.type() === 'error') errs.push('CONSOLE ' + m.text()); });
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html'));
  await p.waitForTimeout(700);
  const full = async name => { const h = await p.evaluate(() => { const s = cur().el; return s.scrollHeight; }); await p.evaluate(() => { const ph = document.querySelector('#phone') || document.body; }); await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/${name}.png` }); };
  const tall = async name => {
    const h = await p.evaluate(() => cur().el.scrollHeight);
    await p.setViewportSize({ width: 393, height: Math.max(852, h + 140) }); await p.waitForTimeout(300);
    await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/${name}.png` });
    await p.setViewportSize({ width: 393, height: 852 }); await p.waitForTimeout(150);
  };
  const out = [];
  for (const scn of ['today', 'dayone', 'missed', 'over', 'monthend']) {
    await p.evaluate(s => { setScenario(s); }, scn); await p.waitForTimeout(500);
    await p.evaluate(() => { closeSheet(true); root('home'); }); await p.waitForTimeout(400);
    out.push(scn + ': ' + (await p.evaluate(() => [...document.querySelectorAll('#homegrid .wg-slot')].map(s => s.dataset.k + '=' + s.innerText.replace(/\s+/g, ' ').trim().slice(0, 70)).join(' | '))));
    await tall('home-' + scn);
  }
  // edit mode, delete, add, drag
  await p.evaluate(() => { setScenario('today'); }); await p.waitForTimeout(400);
  await p.evaluate(() => { closeSheet(true); root('home'); }); await p.waitForTimeout(300);
  await p.click('[data-a="homeEdit"]'); await p.waitForTimeout(300);
  await tall('home-edit');
  await p.click('[data-a="homeDel|nextPlan"]', { force: true }); await p.waitForTimeout(300);
  out.push('after del: ' + (await p.evaluate(() => S.home.join(','))));
  await p.locator('[data-a="sheet|addWidget"]').evaluate(el => el.scrollIntoView({ block: 'center' })); await p.waitForTimeout(200); await p.click('[data-a="sheet|addWidget"]', { force: true }); await p.waitForTimeout(500);
  await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/home-addsheet.png' });
  await p.click('[data-a="homeAdd|nextPlan"]'); await p.waitForTimeout(500);
  out.push('after add: ' + (await p.evaluate(() => S.home.join(','))));
  // drag spent onto streak
  await p.evaluate(() => cur().el.scrollTop = 0); await p.waitForTimeout(200); const a = await p.locator('.wg-slot[data-k="spent"]').boundingBox(), c = await p.locator('.wg-slot[data-k="streak"]').boundingBox();
  await p.mouse.move(a.x + 60, a.y + 60); await p.mouse.down(); await p.mouse.move(a.x + 80, a.y + 90, { steps: 4 }); await p.mouse.move(c.x + 60, c.y + 60, { steps: 10 }); await p.mouse.up(); await p.waitForTimeout(300);
  out.push('after drag: ' + (await p.evaluate(() => S.home.join(','))));
  await p.click('[data-a="homeDone"]', { force: true }); await p.waitForTimeout(300);
  // long press enters edit
  await p.evaluate(() => cur().el.scrollTop = 0); await p.waitForTimeout(200); const s2 = await p.locator('.wg-slot[data-k="bills"]').boundingBox();
  await p.mouse.move(s2.x + 50, s2.y + 50); await p.mouse.down(); await p.waitForTimeout(700); await p.mouse.up(); await p.waitForTimeout(300);
  out.push('long press edit: ' + (await p.evaluate(() => S.homeEdit)) + ' screen ' + (await p.evaluate(() => cur().name)));
  await p.evaluate(() => { S.homeEdit = false; S.home = null; refresh(); });
  // to-do quick add and tick
  await p.fill('#homegrid input.quick', 'Buy diyas'); await p.press('#homegrid input.quick', 'Enter'); await p.waitForTimeout(200);
  out.push('todo add: ' + (await p.evaluate(() => S.todos.some(t => t.text === 'Buy diyas'))));
  await p.click('[data-a="todo|t1"]'); await p.waitForTimeout(200);
  out.push('todo tick: ' + (await p.evaluate(() => S.todos.find(t => t.id === 't1').done)));
  // taps open pages
  for (const a of ['root|spends', 'go|bills|back=1', 'go|habits|back=1']) { await p.evaluate(() => { closeSheet(true); root('home'); }); await p.waitForTimeout(250); await p.click(`#homegrid [data-a="${a}"]`); await p.waitForTimeout(350); out.push(a + ' -> ' + (await p.evaluate(() => cur().name))); }
  // monthend card
  await p.evaluate(() => { setScenario('monthend'); }); await p.waitForTimeout(700); await p.evaluate(() => { closeSheet(true); root('home'); }); await p.waitForTimeout(300);
  await p.click('[data-a="homeReport"]'); await p.waitForTimeout(500); out.push('report sheet: ' + (await p.evaluate(() => sheets.length && sheets[sheets.length - 1].name)));
  console.log(out.join('\n')); console.log('ERRORS', errs.length, errs.slice(0, 5).join('\n'));
  await b.close();
})();
