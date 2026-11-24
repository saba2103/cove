const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 393, height: 852 } }); const errs = [];
  p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(900);
  const full = async (n) => { await p.waitForTimeout(450); const h = await p.evaluate(() => cur().el.scrollHeight); await p.setViewportSize({ width: 393, height: Math.min(h + 140, 3400) }); await p.waitForTimeout(250); await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/test/c_${n}.png` }); await p.setViewportSize({ width: 393, height: 852 }); };
  await p.evaluate(() => root('money')); await full('money');
  await p.evaluate(() => sheet('report', { m: 'October' })); await p.waitForTimeout(500); await p.evaluate(() => { const s = document.querySelector('.sheet .body') || document.querySelector('.sheet'); s.scrollTop = 520; }); await p.waitForTimeout(300); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/test/c_report.png' });
  await p.evaluate(() => { closeSheet(true); setScenario('dayone'); root('money'); }); await full('dayone');
  console.log(errs.length ? errs : 'no errors'); await b.close();
})();
