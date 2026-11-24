const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const errs = [], fails = [];
  const p = await b.newPage({ viewport: { width: 393, height: 852 } });
  p.on('pageerror', e => errs.push('PAGEERR ' + e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(1000);
  const shot = async n => { await p.waitForTimeout(450); await p.screenshot({ path: require('os').tmpdir() + `/cove-shots/shots3/${n}.png` }); };
  const click = async sel => { await p.locator(`#screens .screen:last-child [data-a="${sel}"], .sheet [data-a="${sel}"]`).first().click(); await p.waitForTimeout(420); };
  const txt = async () => p.evaluate(() => (sheets.length ? sheets[sheets.length - 1].body : cur().el).innerText);
  const expect = async (s, label) => { const t = (await txt()).replace(/\s+/g, ' '); if (!t.includes(s)) fails.push(`${label}: missing "${s}"`); };
  // Habits list -> detail
  await p.evaluate(() => root('habits')); await p.waitForTimeout(400);
  await p.evaluate(() => cur().el.scrollTo(0, 820)); await shot('a-habits-rows');
  const bars = await p.evaluate(() => cur().el.querySelectorAll('.hbars').length); if (bars !== 4) fails.push('hbars ' + bars);
  await click('go|habit|id=h1'); await expect('23', 'walk'); await expect('days in a row', 'walk'); await expect('3 of 3 so far', 'walk'); await shot('b-walk');
  await p.evaluate(() => cur().el.scrollTo(0, 900)); await shot('b2-walk-bottom');
  await p.evaluate(() => back()); await p.waitForTimeout(400);
  await click('go|habit|id=h2'); await expect('weeks in a row', 'gym'); await expect('1 more by Sun', 'gym'); await expect('27', 'gym'); await shot('c-gym');
  await click('hab|h2'); await expect('Done for the week', 'gym tick'); await shot('c2-gym-ticked');
  await p.evaluate(() => back()); await p.waitForTimeout(400);
  // feelings + mood insights
  await p.evaluate(() => go('moodDay', { back: 1 })); await p.waitForTimeout(500); await click('feel|Proud'); await click('mood|4');
  await click('go|mood'); await expect('Mood insights', 'mood'); await expect('check-ins', 'mood'); await expect('Proud', 'mood felt? (may be cut)'); await shot('d-mood');
  await p.evaluate(() => cur().el.scrollTo(0, 700)); await shot('d2-mood-bottom');
  // calendar chips off
  await p.evaluate(() => { S.calView = 'day'; S.calDay = 21; root('calendar'); }); await p.waitForTimeout(400);
  await click('calShow|habit'); await click('calShow|routine');
  await expect('Plans only. Tap Habits or Routine to bring them back.', 'chips off'); await expect('1 plan left today', 'chips off meta');
  await p.evaluate(() => { const n = document.querySelector('#hiddenNote'); cur().el.scrollTo(0, n.offsetTop - 500); }); await shot('e-plans-only');
  await click('calShow|habit'); await click('calShow|routine');
  // Fri 23 clash
  await click('calDay|23'); await expect('Ancy has a team dinner then.', 'fri'); await expect('Riya’s birthday is today', 'fri');
  await p.evaluate(() => cur().el.scrollTo(0, 250)); await shot('f-fri-clash');
  await click('clash|ask'); await expect('Asked Ancy to move it.', 'asked'); await shot('f2-asked');
  await click('clash|kept'); const t = await txt(); if (t.includes('Clash at 8 PM')) fails.push('clash card still there after keep');
  await click('calDay|21'); await expect('Wednesday', 'back to wed');
  // week view link
  await p.evaluate(() => { S.clash = 'open'; S.calView = 'week'; refresh(); }); await expect('Clash at 8 PM', 'week clash line');
  // add plan clash flow
  await p.evaluate(() => { sheet('addPlan'); }); await p.waitForTimeout(400);
  await p.locator('#plname').fill('Coffee with Meera and Arjun'); await click('plnext');
  await click('pickDay'); await expect('Pick a day', 'pickday'); await click('pdset|anyDay|23'); await click('pdset|anyTime|8 PM');
  await expect('You both have Dinner at Riya and Karan’s at 8 PM. You can still add it.', 'pick warn'); await shot('g-pickday');
  await click('pickDone'); await expect('Fri 23', 'any row'); await click('plsave');
  await expect('You’re both busy then.', 'clash sheet'); await expect('Move it to 5:30 PM', 'clash sheet btn'); await shot('h-clash-sheet');
  await click('plalt|1'); await expect('Move it to Sat 24', 'alt'); await click('plalt|0');
  await click('plmove'); await p.waitForTimeout(300);
  const added = await p.evaluate(() => S.plans.find(x => x.name === 'Coffee with Meera and Arjun')); if (!added || added.day !== 23 || added.time !== '5:30 PM') fails.push('plan move ' + JSON.stringify(added));
  // add anyway
  await p.evaluate(() => { sheet('addPlan'); }); await p.waitForTimeout(400); await p.locator('#plname').fill('Drinks'); await click('plnext'); await click('pickDay'); await click('pdset|anyDay|23'); await click('pdset|anyTime|8 PM'); await click('pickDone'); await click('plsave'); await click('plforce');
  const d2 = await p.evaluate(() => S.plans.find(x => x.name === 'Drinks')); if (!d2 || d2.time !== '8 PM') fails.push('add anyway ' + JSON.stringify(d2));
  // to-do goa
  await p.evaluate(() => { root('todo'); }); await p.waitForTimeout(300); await click('todoList|Goa packing'); await expect('2 of 4 packed', 'goa'); await shot('i-goa');
  // try entries
  await p.evaluate(() => ACT.try('planclash')); await p.waitForTimeout(1200); await expect('Fri 23', 'try planclash'); await shot('j-try-planclash');
  console.log(fails.join('\n') || 'all checks pass'); console.log(errs.join('\n') || 'no page errors');
  await b.close();
})();
