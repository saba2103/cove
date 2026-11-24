const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 393, height: 852 } });
  const errs = [];
  p.on('pageerror', e => errs.push('PAGEERR ' + e.message));
  p.on('console', m => { if (m.type() === 'error') errs.push('CONSOLE ' + m.text()); });
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html'));
  await p.waitForTimeout(800);
  const res = await p.evaluate(async () => {
    const out = [];
    const wait = ms => new Promise(r => setTimeout(r, ms));
    const tryR = (label, f) => { try { f(); out.push('ok ' + label); } catch (e) { out.push('FAIL ' + label + ': ' + e.message + ' @ ' + (e.stack || '').split('\n')[1]); } };
    for (const scn of Object.keys(SCN)) {
      setScenario(scn); await wait(500);
      for (const name of Object.keys(SCREENS)) {
        const ps = { spCat: [{ id: 'Eating out' }, { id: 'Travel' }], spend: [{ id: 's38' }], emi: [{ id: 'e1' }, { id: 'e7' }, { id: 'e17' }], goal: [{ id: 'g1' }, { id: 'g2' }, { id: 'g3' }], holding: [{ id: 'h1' }, { id: 'h3' }], subsAll: [{}, { t: 'Subs' }] }[name] || [{}];
        for (const pp of ps) tryR(scn + ' screen ' + name + JSON.stringify(pp), () => SCREENS[name].render(pp));
      }
      for (const name of Object.keys(SHEETS)) {
        const ps = { delSpend: [{ id: 's38' }], daySheet: [{ d: '21' }, { d: '3' }], report: [{ m: 'October' }, { m: 'September' }, { m: 'August' }, { m: 'June' }], subSheet: [{ id: 'u4' }], monthSheet: [{ i: '0' }, { i: '5' }, { i: '13' }], didPay: [{ id: 'e1' }], didPut: [{ id: 'c1' }], editSalary: [{ id: 'i1' }], planSheet: [{ id: 'p5' }], routineSheet: [{ id: 'r3' }], bringIn: [{ s: '1' }, { s: '2' }, { s: '3' }], addSpend2: [{}] }[name] || [{}];
        for (const pp of ps) {
          if (name === 'addSpend2' || name === 'whenPick') { D = draftNew({}); D.amtStr = '842'; }
          if (name === 'dueDay' || name === 'howOften') { SHEETS.addSub.render({}); }
          if (name === 'addPlan2') SHEETS.addPlan.render({});
          tryR(scn + ' sheet ' + name + JSON.stringify(pp), () => SHEETS[name].render(pp));
        }
      }
    }
    setScenario('today'); await wait(400);
    return out.filter(x => x.startsWith('FAIL'));
  });
  console.log(res.join('\n') || 'all renders ok');
  console.log(errs.join('\n') || 'no page errors');
  await b.close();
})();
