const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const errs = [];
  const p = await b.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
  p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(900);
  await p.evaluate(() => { root('spends'); sheet('report', { m: 'August' }); }); await p.waitForTimeout(600); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/shots4/report.png' });
  await p.evaluate(() => { closeSheet(true); sheet('addSaving', { kind: 'One-time' }); }); await p.waitForTimeout(600); await p.evaluate(() => sheets[0].body.scrollTo(0, 400)); await p.waitForTimeout(300); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/shots4/saving.png' });
  console.log(errs.join('\n') || 'no page errors'); await b.close();
})();
