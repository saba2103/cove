// The same spend twice: same name + amount a day apart asks first; Don't add keeps one; Add it again adds; edits never ask.
const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const p = await b.newPage({ viewport: { width: 393, height: 852 } });
  const errs = []; p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(500);
  const ev = async c => { const r = await p.evaluate(c); await p.waitForTimeout(450); return r; };
  const n0 = await ev("S.spends.length");
  await ev("ACT.trySame()"); await p.waitForTimeout(500);
  await ev("ACT.saveSpend()");
  const t = await ev("sheets.length ? sheets[sheets.length-1].name + ' | ' + sheets[sheets.length-1].body.innerText.replace(/\\s+/g,' ') : 'none'");
  console.log('sheet:', t.slice(0, 200)); if (!t.startsWith('sameSpend') || !t.includes('Ancy added this today')) errs.push('no pause');
  await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/same_sheet.png' });
  await ev("ACT.sameSkip()");
  if (await ev("S.spends.length") !== n0) errs.push('skip added'); 
  const toastTxt = await ev("document.getElementById('toast').innerText"); console.log('toast:', toastTxt); if (!toastTxt.includes('Not added')) errs.push('toast');
  await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/same_skip.png' });
  await ev("ACT.trySame()"); await p.waitForTimeout(500); await ev("ACT.saveSpend()"); await ev("ACT.saveSpend('again')");
  if (await ev("S.spends.length") !== n0 + 1) errs.push('again did not add');
  // a different amount saves straight away
  await ev("ACT.trySame()"); await p.waitForTimeout(500); await ev("D.amtStr='2490'"); await ev("ACT.saveSpend()");
  if (await ev("S.spends.length") !== n0 + 2) errs.push('different amount asked');
  // the same name and amount a week apart saves straight away (Vegetables ₹400 on the 3rd and the 10th)
  await ev("closeSheet(true); sheet('addSpend',{cat:'Groceries'}); D.amtStr='400'; D.note='vegetables'"); await ev("sheetSwap('addSpend2')"); await p.waitForTimeout(300); await ev("ACT.saveSpend()");
  const nm = await ev("sheets.length ? sheets[sheets.length-1].name : 'none'"); console.log('a week apart ->', nm, 'day', await ev('S.day'));
  console.log('errors', errs.length, errs); await b.close();
})();
