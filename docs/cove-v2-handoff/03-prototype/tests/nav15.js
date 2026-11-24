const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 1 });
  const errs = []; p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(800);
  const navBox = async () => p.evaluate(() => { const i = document.querySelector('.nav-ind').getBoundingClientRect(), on = document.querySelector('.navpill button.on').getBoundingClientRect(); return [Math.round(i.x), Math.round(i.width), Math.round(on.x), Math.round(on.width), document.querySelector('.navpill button.on').dataset.tab]; });
  console.log('start', await navBox());
  await p.click('.navpill [data-tab="time"]');
  for (const t of [60, 140, 260, 520]) { await p.waitForTimeout(t === 60 ? 60 : t - [0, 60, 140, 260][[60, 140, 260, 520].indexOf(t)]); await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/t${t}.png`, clip: { x: 0, y: 0, width: 393, height: 852 } }); console.log(t, await navBox(), await p.evaluate(() => [...document.querySelectorAll('#screens .screen')].map(s => s.dataset.name + ':' + getComputedStyle(s).opacity.slice(0, 4) + ':' + getComputedStyle(s).transform.split(',')[4]).join(' | '))); }
  await p.click('.navpill [data-tab="money"]'); await p.waitForTimeout(600); console.log('money', await navBox(), await p.evaluate(() => cur().name));
  await p.click('.navpill [data-tab="more"]'); await p.waitForTimeout(600); console.log('more', await navBox());
  await p.click('.navpill [data-tab="home"]'); await p.waitForTimeout(600); console.log('home', await navBox(), await p.evaluate(() => document.querySelectorAll('#screens .screen').length));
  // same tab: scroll to top
  await p.evaluate(() => cur().el.scrollTop = 400); await p.click('.navpill [data-tab="home"]'); await p.waitForTimeout(700); console.log('scrollTop after same-tab tap', await p.evaluate(() => cur().el.scrollTop));
  // deep then tab: habits from time
  await p.click('.navpill [data-tab="time"]'); await p.waitForTimeout(500); await p.click('[data-a="go|habits|back=1"]'); await p.waitForTimeout(500); await p.click('.navpill [data-tab="time"]'); await p.waitForTimeout(500); console.log('time root again', await p.evaluate(() => cur().name + ' ' + stack.length));
  await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/shots6/nav-more.png', clip: { x: 0, y: 760, width: 393, height: 92 } });
  console.log('errors', errs.length, errs.slice(0, 3));
  await b.close();
})();
