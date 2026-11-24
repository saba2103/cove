const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const errs = [];
  const p = await b.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
  p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(900);
  const shot = async (n, y = 0) => { await p.evaluate(y => cur().el.scrollTo(0, y), y); await p.waitForTimeout(350); await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/shots4/${n}.png` }); };
  await shot('home-top', 0); await shot('home-spent', 640); await shot('home-due', 1280);
  await p.evaluate(() => root('spends')); await p.waitForTimeout(400); await shot('spends-top', 0); await shot('spends-runs', 480);
  await p.evaluate(() => ACT.tab('money')); await p.waitForTimeout(400); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/shots4/menu.png' }); await p.evaluate(() => closeMenu());
  await p.evaluate(() => { root('habits'); }); await p.waitForTimeout(300); await p.evaluate(() => go('habit', { id: 'h1' })); await shot('walk', 0);
  await p.evaluate(() => back()); await p.waitForTimeout(300); await p.evaluate(() => go('habit', { id: 'h2' })); await shot('gym', 0);
  await p.evaluate(() => back()); await p.waitForTimeout(300); await shot('habits-rows', 820); await shot('habits-mood', 1350);
  await p.evaluate(() => { S.calView = 'day'; S.calDay = 21; root('calendar'); }); await p.waitForTimeout(300); await shot('cal-rest', 380);
  await p.evaluate(() => go('emi', { id: S.emis ? S.emis[0].id : 'e1' })).catch(() => {}); await p.waitForTimeout(400); await shot('emi', 0);
  console.log(errs.join('\n') || 'no page errors'); await b.close();
})();
