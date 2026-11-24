const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const errs = [];
  const p = await b.newPage({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 2 });
  p.on('pageerror', e => errs.push(e.message));
  await p.goto('file://' + require('path').resolve(__dirname, '../index.html')); await p.waitForTimeout(900);
  await p.evaluate(() => root('todo')); await p.waitForTimeout(400);
  await p.locator('#screens .screen:last-child input.quick').fill('Call the plumber'); await p.keyboard.press('Enter'); await p.waitForTimeout(300);
  const n = await p.evaluate(() => S.todos.filter(t => t.text === 'Call the plumber').length);
  await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/shots4/td-page.png' });
  await p.evaluate(() => sheet('addTodo')); await p.waitForTimeout(500); await p.keyboard.type('Buy batteries'); await p.waitForTimeout(100); await p.screenshot({ path: require('os').tmpdir() + '/cove-shots/shots4/td-sheet.png' });
  await p.keyboard.press('Enter'); await p.waitForTimeout(400);
  const m = await p.evaluate(() => S.todos.filter(t => t.text === 'Buy batteries').length);
  console.log('quick add', n, 'sheet add', m); console.log(errs.join('\n') || 'no page errors'); await b.close();
})();
