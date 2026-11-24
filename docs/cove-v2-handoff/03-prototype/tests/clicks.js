const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1440, height: 920 } });
  const errs = [];
  p.on('pageerror', e => errs.push('PAGEERR ' + e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(1000);
  const tries = await p.locator('#tries button').allTextContents();
  for (let i = 0; i < tries.length; i++) { await p.locator('#tries button').nth(i).click(); await p.waitForTimeout(700); const st = await p.evaluate(() => ({ top: cur().name, sheets: sheets.map(s => s.name) })); console.log(tries[i], '→', JSON.stringify(st)); }
  for (const s of ['today', 'dayone', 'missed', 'over', 'monthend']) { await p.locator(`#scn button[data-a="scn|${s}"]`).click(); await p.waitForTimeout(600); }
  // nav + menu + back
  await p.locator('#scn button[data-a="scn|today"]').click(); await p.waitForTimeout(500);
  await p.locator('.navpill [data-tab=money]').click(); await p.waitForTimeout(300);
  await p.locator('.mx-side:has-text("Other")').first().click(); await p.waitForTimeout(500);
  await p.locator('.row:has-text("Eating out")').first().click(); await p.waitForTimeout(500);
  await p.locator('.row:has-text("Toit")').first().click(); await p.waitForTimeout(500);
  await p.locator('text=Delete this spend').click(); await p.waitForTimeout(500);
  await p.locator('.sheet button:has-text("Delete")').first().click(); await p.waitForTimeout(600);
  console.log('after delete', await p.evaluate(() => [cur().name, spentTotal(), catSpent('Eating out')]));
  await p.locator('#toast button').click(); await p.waitForTimeout(300);
  console.log('after undo', await p.evaluate(() => [spentTotal(), catSpent('Eating out')]));
  await p.locator('[data-a="back"]').last().click(); await p.waitForTimeout(500);
  console.log('after back', await p.evaluate(() => cur().name));
  // add spend crossing budget via keypad clicks
  await p.locator('.fab').click(); await p.waitForTimeout(400); await p.locator('.tile:has-text("Spend")').click(); await p.waitForTimeout(400);
  for (const k of '12420') { await p.locator(`.keypad button[data-a="key|${k}"]`).click(); }
  console.log('warn:', await p.locator('#warn').textContent());
  await p.locator('.sheet button:has-text("Next")').click(); await p.waitForTimeout(400);
  await p.locator('.sheet button:has-text("Save spend")').click(); await p.waitForTimeout(600);
  console.log('toast:', await p.locator('#toast').textContent(), '| top:', await p.evaluate(() => cur().name));
  // drag-close a sheet
  await p.evaluate(() => sheet('monthPick')); await p.waitForTimeout(500);
  const g = await p.locator('.sheet .grab').boundingBox();
  await p.mouse.move(g.x + g.width / 2, g.y + 10); await p.mouse.down(); await p.mouse.move(g.x + g.width / 2, g.y + 200, { steps: 8 }); await p.mouse.up(); await p.waitForTimeout(500);
  console.log('sheets after drag', await p.evaluate(() => sheets.length));
  console.log(errs.join('\n') || 'no page errors');
  await b.close();
})();
