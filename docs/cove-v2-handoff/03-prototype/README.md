# 03 · The prototype

A clickable copy of the whole app in one web page. It's the reference for behaviour and maths, not production code (plain JavaScript, no framework, everything in memory).

- **Open:** `index.html` in Chrome. Works offline. On a laptop, the phone sits in the middle with a side panel: **Scenarios** (Today, Day one, Missed a payment, Over budget, Month end) and **Try** (shortcuts into flows).
- **Online copy:** https://claude.ai/artifact/4FnzSzmHCCeMbVR5Qg399i
- **Rebuild after a change:** `python3 build.py` (joins `shell.html`, `src/style.css` and the `src/*.js` files into `index.html`).
- **Tests:** Node + Playwright. From `tests/`: `node smoke.js` (every page renders), `node same16.js` (same spend twice), and the others per area. Screenshots go to your temp folder.
- **Demo data:** `demo-data.json` is the prototype's demo month (Wed 21 Oct 2026) in the prototype's own shape. The v2 shape is in `01-spec/`.

## Where things are in `src/`

| File | What's in it |
|---|---|
| `data.js` | Demo spends, past months, budgets |
| `icons.js` | Primary icons (PNG, `I1P`) and secondary icons (SVG paths, `I2`) |
| `avatars.js` | Demo photos |
| `core.js` | State `S`, scenarios, number formats (`fmt`, `shortK`, `nums`), navigation (`go`, `root`), sheets, toast, the action dispatcher |
| `charts.js` | Kit charts: payoff line, growth and projection (8% a year), dials, `short()` |
| `spends.js` | Spends, Category, Spend, Search, Filter, add a spend, budget, month report, income sheets, `stats()` (pace, runs out, keep to) |
| `money.js` | Money, Loans (all loans, a loan, close early), Savings (goals, kinds), Bills, add forms for loans, bills, savings and goals |
| `time.js` | Calendar, plans, clashes, To-do, Habits, Mood, Home widgets kit |
| `home.js` | Home, widgets, edit Home, add a widget, notifications |
| `wave1.js` | Round 2 money pages: Spent arc card, loans plan (`loanPlan()`), emergency fund, payday, income, big-spend pause, Money page |
| `illo.js` | Illustrations (one primary icon each) |
| `wave2.js` | Time page, Routines, time bought, More, Mood page, Documents, Accounts and cards, Profile |
| `wave3.js` | Celebration pages |
| `wave4.js` | Day one on every page, joining (welcome, invite, partner's phone, joined), same spend twice |
| `boot.js` | Side panel (Scenarios, Try), type steps (13 / 15 / 17) |
| `style.css` | All styles; `:root` holds the tokens |

Later files override earlier ones (for example `wave1.js` replaces parts of `spends.js`), so when two files disagree, the later one in `build.py`'s list wins.

## Fakes to replace in the real app

Fixed demo days instead of real dates · one phone playing both people · fixed streak (17), worth-now values and time-bought hours · no reminders · photo and file slots are placeholders · Space Mono from the web instead of Space Mono Cove.
