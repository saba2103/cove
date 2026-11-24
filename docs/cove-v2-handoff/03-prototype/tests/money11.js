const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 393, height: 852 } });
  const errs = []; p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(900);
  const full = async (n) => { await p.waitForTimeout(450); const h = await p.evaluate(() => cur().el.scrollHeight); await p.setViewportSize({ width: 393, height: Math.min(h + 140, 3400) }); await p.waitForTimeout(250); await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/test/m_${n}.png` }); await p.setViewportSize({ width: 393, height: 852 }); };
  await p.locator('.navpill [data-tab=money]').click(); await full('money');
  await p.locator('.mx-side:has-text("Loans")').first().click(); await full('loans');
  await p.evaluate(() => back()); await p.waitForTimeout(400);
  await p.locator('.mx-side:has-text("Bills")').first().click(); await full('bills');
  await p.evaluate(() => back()); await p.waitForTimeout(400);
  await p.locator('[data-a="go|income|back=1"]').first().click(); await full('income');
  await p.evaluate(() => root('home')); await full('home');
  await p.evaluate(() => sheet('picker')); await p.waitForTimeout(400); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/test/m_picker.png' });
  await p.evaluate(() => { closeSheet(true); go('bills'); sheet('addBill', { type: 'Subscription' }); }); await p.waitForTimeout(400); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/test/m_addsub.png' });
  await p.evaluate(() => { closeSheet(true); setScenario('dayone'); root('money'); }); await full('dayone');
  console.log(errs.length ? errs : 'no errors'); await b.close();
})();
