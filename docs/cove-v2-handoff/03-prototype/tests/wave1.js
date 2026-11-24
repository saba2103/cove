const { chromium } = require('playwright');
const scn = process.argv[2] || 'today';
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 1 });
  const errs = []; p.on('pageerror', e => errs.push(e.message)); p.on('console', m => { if (m.type() === 'error') errs.push(m.text()); });
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(700);
  const tall = async (name, how) => {
    await p.evaluate(how); await p.waitForTimeout(500);
    const h = await p.evaluate(() => { const s = sheets.length ? sheets[sheets.length - 1].body : cur().el; return s.scrollHeight; });
    await p.setViewportSize({ width: 393, height: Math.min(4000, Math.max(852, h + 160)) }); await p.waitForTimeout(350);
    await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/shots7/${name}.png` });
    await p.setViewportSize({ width: 393, height: 852 }); await p.waitForTimeout(150);
  };
  await p.evaluate(s => setScenario(s), scn); await p.waitForTimeout(600);
  const pages = { money: () => { closeSheet(true); root('money'); }, income: () => { closeSheet(true); root('income'); }, spends: () => { closeSheet(true); root('spends'); }, bills: () => { closeSheet(true); root('bills'); }, loans: () => { closeSheet(true); root('loans'); }, savings: () => { closeSheet(true); root('savings'); }, closed: () => { closeSheet(true); root('loanClosed'); },
    report: () => { closeSheet(true); root('spends'); setTimeout(() => sheet('report', { m: 'October' }), 50); }, payday: () => { closeSheet(true); root('income'); setTimeout(() => sheet('payday'), 50); },
    bigspend: () => { closeSheet(true); root('spends'); setTimeout(() => { sheet('addSpend', {}); D.amtStr = '6500'; D.cat = 'Gifts'; resheet(); }, 60); },
    newloan: () => { closeSheet(true); root('loans'); setTimeout(() => { sheet('addSub', { type: 'Loan' }); L.amt = '18465'; L.name = 'Car loan'; resheet(); }, 60); },
    salary: () => { closeSheet(true); root('income'); setTimeout(() => { sheet('editSalary', { id: 'i1' }); setTimeout(() => ACT.salAmt('340000'), 120); }, 60); } };
  const only = process.argv[3] ? process.argv[3].split(',') : Object.keys(pages);
  for (const k of only) await tall(`${scn}-${k}`, pages[k]);
  console.log('errors', errs.length, errs.slice(0, 4).join(' | '));
  await b.close();
})();
