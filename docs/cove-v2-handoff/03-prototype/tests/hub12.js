const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const errs = [];
  for (const [w, h, n] of [[393, 852, 'phone'], [1280, 900, 'desk']]) {
    const p = await b.newPage({ viewport: { width: w, height: h } }); p.on('pageerror', e => errs.push(e.message));
    await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(900);
    await p.locator('.navpill [data-tab=money]').click(); await p.waitForTimeout(600);
    await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/test/h_${n}.png` });
    if (n === 'phone') { const hh = await p.evaluate(() => cur().el.scrollHeight); await p.setViewportSize({ width: 393, height: hh + 140 }); await p.waitForTimeout(300); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/test/h_full.png' });
      await p.setViewportSize({ width: 393, height: 852 }); await p.evaluate(() => go('income', { back: 1 })); await p.waitForTimeout(500); const h2 = await p.evaluate(() => cur().el.scrollHeight); await p.setViewportSize({ width: 393, height: h2 + 140 }); await p.waitForTimeout(300); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/test/h_income.png' }); }
    await p.close();
  }
  console.log(errs.length ? errs : 'no errors'); await b.close();
})();
