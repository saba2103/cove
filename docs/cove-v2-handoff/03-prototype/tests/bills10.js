const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 393, height: 852 } });
  const errs = []; p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(900);
  const full = async (n) => { await p.waitForTimeout(450); const h = await p.evaluate(() => cur().el.scrollHeight); await p.setViewportSize({ width: 393, height: Math.min(h + 140, 3400) }); await p.waitForTimeout(250); await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/test/b_${n}.png` }); await p.setViewportSize({ width: 393, height: 852 }); };
  await p.evaluate(() => { root('spends'); }); await p.waitForTimeout(400);
  await p.evaluate(() => { const el = cur().el; el.scrollTo(0, el.scrollHeight); }); await p.waitForTimeout(300); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/test/b_spends_end.png' });
  await p.locator('button.link:has-text("All bills")').first().click(); await full('bills');
  await p.locator('[aria-label="Add a bill"]').click(); await p.waitForTimeout(500);
  await p.locator('#lname').fill('Gardener'); await p.locator('#lamt').fill('1500'); await p.locator('.chip:has-text("Home")').first().click();
  await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/test/b_add.png' });
  await p.locator('button:has-text("Save bill")').click(); await p.waitForTimeout(500);
  console.log(await p.evaluate(() => [cur().name, S.bills.length, billTotal(), moneyLeft()]));
  await p.evaluate(() => sheet('subSheet', { id: 'u1' })); await p.waitForTimeout(400); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/test/b_rent.png' });
  console.log(errs.length ? errs : 'no errors'); await b.close();
})();
