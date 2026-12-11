#!/usr/bin/env python3
"""Fails the build if any Cove token pair misses its WCAG 2.2 AA floor.

Text >= 4.5:1 on every surface, slip stop, and sky stop it can land on.
Non-text UI boundaries and state marks >= 3:1 (WCAG 1.4.11) across both modes
(dark, light) and both slip variants (paper, ink):
  - empty and upcoming EMI punches (slip punch dots, due rings, card ticks)
  - the light-mode slip edge (against outer light surfaces and inner paper stops)
  - toggles (off-track border, off-thumb, on-track fill, on-thumb)
  - the unticked checkbox (and ticked fill + checkmark)
  - input borders (resting and error borders on surfaces and slips)
  - the focus ring (line.focus on surfaces and slips)
  - meaningful chart lines (grid/pace/zero/track lines, category & dial arcs,
    sky NOW line across all 7 sky gradient stops)
"""
import json
import pathlib
import sys

d = json.load(open(pathlib.Path(__file__).parent.parent / 'design/tokens.json'))


def rgb(h):
    h = h.lstrip('#')
    if len(h) == 8:
        return tuple(int(h[i:i+2], 16) for i in (0, 2, 4)) + (int(h[6:8], 16) / 255,)
    return tuple(int(h[i:i+2], 16) for i in (0, 2, 4)) + (1.0,)


def over(fg, bg):
    a = fg[3]
    return tuple(fg[i] * a + bg[i] * (1.0 - a) for i in range(3)) + (1.0,)


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3)) + (1.0,)


def lum(c):
    def f(v):
        v = v / 255.0
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4

    return 0.2126 * f(c[0]) + 0.7152 * f(c[1]) + 0.0722 * f(c[2])


def cr(fg, bg):
    if len(fg) == 4 and fg[3] < 1.0:
        fg = over(fg, bg)
    L1, L2 = sorted((lum(fg), lum(bg)), reverse=True)
    return (L1 + 0.05) / (L2 + 0.05)


def val(g, n, m):
    v = d[g][n]['$value']
    return v[m] if isinstance(v, dict) and m in v else v


def sky_stops(mode):
    night = rgb(val('surface', 'canvas', mode))
    card = rgb(val('surface', 'card', mode))
    row = rgb(val('surface', 'row', mode))
    dawn = mix(card, rgb(val('accent', 'fill', mode)), 0.28)
    morning = mix(card, rgb(val('category', 'pets', mode)), 0.14)
    midday = mix(card, rgb(val('category', 'fuel', mode)), 0.14)
    dusk = mix(card, rgb(val('accent', 'fill', mode)), 0.24)
    twilight = mix(row, rgb(val('money', 'more', mode)), 0.14)
    pre_dawn = row
    return [
        ('night', night),
        ('dawn', dawn),
        ('morning', morning),
        ('midday', midday),
        ('dusk', dusk),
        ('twilight', twilight),
        ('preDawn', pre_dawn),
    ]


TEXT = [
    ('text', 'primary'),
    ('text', 'secondary'),
    ('text', 'tertiary'),
    ('accent', 'text'),
    ('accent', 'tint'),
    ('status', 'alertText'),
    ('money', 'more'),
    ('money', 'less'),
    ('status', 'good'),
]

# Non-text UI boundaries, state marks, and meaningful chart lines on surfaces:
# - line.control: empty/upcoming EMI card ticks, toggle off-track border,
#   unticked checkbox border, resting input border, chart pace/zero/grid/track lines
# - line.focus: focus ring / focused input border
# - accent.fill: toggle on-track, ticked checkbox fill, paid/due EMI tick, chart data stroke/bars
# - status.alert: overdue EMI tick, over-budget bar, error input border
# - status.good: settled state mark
# - text.secondary: toggle off-thumb inside off-track
# - text.tertiary: unticked checkbox / habit dot outline
SURFACE_MARKS = [
    ('line', 'control'),
    ('line', 'focus'),
    ('accent', 'fill'),
    ('status', 'alert'),
    ('status', 'good'),
    ('text', 'secondary'),
    ('text', 'tertiary'),
]

fails = []


def require(label, fg, bg, floor):
    r = cr(fg, bg)
    if r < floor:
        fails.append(f"{label} = {r:.2f} (need {floor:.1f})")


# 1. Dark & light app surfaces (canvas, card, row, sheet)
for mode in ('dark', 'light'):
    surfaces = {k: rgb(val('surface', k, mode)) for k in ('canvas', 'card', 'row', 'sheet')}

    for g, n in TEXT:
        c = rgb(val(g, n, mode))
        for sn, sv in surfaces.items():
            require(f"{mode}: {g}.{n} on surface.{sn}", c, sv, 4.5)

    for g, n in SURFACE_MARKS:
        c = rgb(val(g, n, mode))
        for sn, sv in surfaces.items():
            require(f"{mode} mark: {g}.{n} on surface.{sn}", c, sv, 3.0)

    # Toggle on-thumb & ticked checkbox checkmark on accent.fill
    require(
        f"{mode}: text.onAccent on accent.fill",
        rgb(val('text', 'onAccent', mode)),
        rgb(val('accent', 'fill', mode)),
        4.5,
    )

    # Category marks & chart series on every surface in both modes
    for k in d['category']:
        cat_c = rgb(val('category', k, mode))
        for sn, sv in surfaces.items():
            require(f"{mode} chart/mark: category.{k} on surface.{sn}", cat_c, sv, 3.0)

    # Routines sky gradient: text.sky >= 4.5:1 and NOW line (line.focus) >= 3.0:1
    # across every stop and every interpolated point between stops
    stops = sky_stops(mode)
    sky_text = rgb(val('text', 'sky', mode))
    sky_now = rgb(val('line', 'focus', mode))
    for i in range(len(stops) - 1):
        s0_name, s0_col = stops[i]
        s1_name, s1_col = stops[i + 1]
        worst_text = min(cr(sky_text, mix(s0_col, s1_col, t / 20.0)) for t in range(21))
        if worst_text < 4.5:
            fails.append(
                f"{mode} sky: text.sky on {s0_name}->{s1_name} = {worst_text:.2f} (need 4.5)"
            )
        worst_now = min(cr(sky_now, mix(s0_col, s1_col, t / 20.0)) for t in range(21))
        if worst_now < 3.0:
            fails.append(
                f"{mode} sky chart: line.focus (NOW) on {s0_name}->{s1_name} = {worst_now:.2f} (need 3.0)"
            )


# 2. Paper slip variant (paper.from, paper.via, paper.to) + light-mode slip edge
paper_stops = {k: rgb(val('paper', k, 'light')) for k in ('from', 'via', 'to')}
PAPER_TEXT = [
    ('paper', 'ink'),
    ('paper', 'ink2'),
    ('paper', 'ink3'),
    ('paper', 'accent'),
    ('status', 'good'),
]
# Non-text marks on paper:
# - paper.ink3: empty/upcoming EMI punches, paid faded due-circle, missed streak cells, CoveDial track
# - paper.accent: paid EMI punches, due-circle ring, done streak cells, today ring
# - line.control / line.focus / text.tertiary / accent.fill / status.alert: innerTheme controls & checkboxes
# - category.* (light): CoveDial category share arcs
PAPER_MARKS = [
    ('paper', 'ink3'),
    ('paper', 'accent'),
    ('status', 'good'),
    ('status', 'alert'),
    ('line', 'control'),
    ('line', 'focus'),
    ('text', 'tertiary'),
] + [('category', k) for k in d['category']]

for g, n in PAPER_TEXT:
    c = rgb(val(g, n, 'light'))
    for sn, sv in paper_stops.items():
        require(f"paper text: {g}.{n} on paper.{sn}", c, sv, 4.5)

for g, n in PAPER_MARKS:
    c = rgb(val(g, n, 'light'))
    for sn, sv in paper_stops.items():
        require(f"paper mark: {g}.{n} on paper.{sn}", c, sv, 3.0)

# Light-mode slip edge (paper.edge): must clear 3:1 against outer light surfaces
# AND against inner paper stops (composited over paper if translucent).
edge_light = rgb(val('paper', 'edge', 'light'))
edge_dark = rgb(val('paper', 'edge', 'dark'))
if edge_dark[3] != 0.0:
    fails.append(f"dark paper.edge must stay transparent (alpha={edge_dark[3]:.2f})")
light_surfaces = {k: rgb(val('surface', k, 'light')) for k in ('canvas', 'card', 'row', 'sheet')}
for pn, pv in paper_stops.items():
    rendered_edge = over(edge_light, pv) if edge_light[3] < 1.0 else edge_light
    require(f"light slip edge: paper.edge on paper.{pn}", rendered_edge, pv, 3.0)
    for sn, sv in light_surfaces.items():
        require(
            f"light slip edge: paper.edge (at paper.{pn}) vs surface.{sn}",
            rendered_edge,
            sv,
            3.0,
        )


# 3. Ink slip variant (slip.inkFrom, slip.inkVia, slip.inkTo)
ink_stops = {k: rgb(val('slip', k, 'dark')) for k in ('inkFrom', 'inkVia', 'inkTo')}
INK_TEXT = [
    ('text', 'primary'),
    ('text', 'secondary'),
    ('accent', 'text'),
    ('money', 'more'),
    ('money', 'less'),
    ('status', 'good'),
    ('slip', 'inkText3'),
    ('slip', 'inkAlertText'),
]
# Non-text marks on ink:
# - slip.inkMark: empty/upcoming EMI punches, paid faded due-circle, missed streak cells, CoveDial track
# - accent.fill: paid EMI punches, due-circle ring, done streak cells, today ring
# - line.control / line.focus / text.tertiary / status.alert: innerTheme controls & checkboxes
# - category.* (dark): CoveDial category share arcs on ink
INK_MARKS = [
    ('slip', 'inkMark'),
    ('accent', 'fill'),
    ('status', 'good'),
    ('status', 'alert'),
    ('line', 'control'),
    ('line', 'focus'),
    ('text', 'tertiary'),
] + [('category', k) for k in d['category']]

for g, n in INK_TEXT:
    c = rgb(val(g, n, 'dark'))
    for sn, sv in ink_stops.items():
        require(f"ink text: {g}.{n} on slip.{sn}", c, sv, 4.5)

for g, n in INK_MARKS:
    c = rgb(val(g, n, 'dark'))
    for sn, sv in ink_stops.items():
        require(f"ink mark: {g}.{n} on slip.{sn}", c, sv, 3.0)


# 4. Person avatar initials across person gradients
for p, l in (('a', 'aLabel'), ('b', 'bLabel')):
    g = d['person'][p]['$value']
    lab = rgb(d['person'][l]['$value'])
    f, t = rgb(g['from']), rgb(g['to'])
    worst = min(cr(lab, mix(f, t, x / 100.0)) for x in range(101))
    if worst < 4.5:
        fails.append(f"person.{p} initial across its gradient = {worst:.2f} (need 4.5)")
# person.both is unfilled: its ring endpoints clear 3:1 or sit beside text.primary ampersand

# 5. Cove v3 light-only tokens (design/tokens.v3.json)
#    Surfaces: bg (#e8e8e8), mist (#f4f4f2), paper (#ffffff).
#    Floors:
#      - normal text >= 4.5:1
#      - large text (24dp+ regular or 18.66dp+ bold) >= 3.0:1
#      - meaningful non-text marks & interactive boundaries >= 3.0:1
#    Raw Figma colours that miss a floor must NOT be altered silently; instead
#    the raw value is asserted unchanged and its paired accessible substitute
#    token is verified across bg, mist, and paper.
v3 = json.load(open(pathlib.Path(__file__).parent.parent / 'design/tokens.v3.json'))


def v3_hex(g, n):
    return v3[g][n]['$value'].lower()


def v3_rgb(g, n):
    return rgb(v3_hex(g, n))


RAW_V3_FIGMA_VALUES = [
    ('color', 'bg', '#e8e8e8'),
    ('color', 'ink', '#111111'),
    ('color', 'graphite', '#5f5f5f'),
    ('color', 'mid', '#9a9a96'),
    ('color', 'ghost', '#bebebb'),
    ('color', 'line', '#d0d0cd'),
    ('color', 'mist', '#f4f4f2'),
    ('color', 'paper', '#ffffff'),
    ('color', 'burnt', '#b3430f'),
    ('color', 'overText', '#a8322f'),
    ('status', 'good', '#56933a'),
    ('status', 'goodText', '#3f7a2a'),
    ('status', 'spendOver', '#d44c4c'),
    ('money', 'billsFill', '#6c8f96'),
    ('money', 'billsText', '#396d77'),
    ('category', 'travel', '#165695'),
    ('category', 'groceries', '#a98822'),
    ('category', 'health', '#1db4b3'),
    ('category', 'eatingOut', '#cf7786'),
    ('category', 'home', '#7160ae'),
    ('category', 'fuel', '#318dc5'),
    ('category', 'gifts', '#7b3a6a'),
    ('category', 'pets', '#a1b866'),
    ('savings', 'ramp1', '#2f5e1e'),
    ('savings', 'ramp2', '#3f7a2a'),
    ('savings', 'ramp3', '#56933a'),
    ('savings', 'ramp4', '#6fa84f'),
    ('savings', 'ramp5', '#8eb759'),
    ('savings', 'ramp6', '#a6c77a'),
    ('savings', 'ramp7', '#b6d093'),
    ('savings', 'ramp8', '#bcd39c'),
    ('savings', 'ramp9', '#cbddb2'),
    ('mood', 'low', '#c75a55'),
    ('mood', 'meh', '#c9846a'),
    ('mood', 'okay', '#c2ae84'),
    ('mood', 'good', '#56933a'),
    ('mood', 'great', '#647f22'),
]

for g, n, expected in RAW_V3_FIGMA_VALUES:
    actual = v3_hex(g, n)
    if actual != expected:
        fails.append(
            f"v3 raw design token {g}.{n} changed ({actual} != {expected}); "
            "keep raw Figma value and add a separate substitute token"
        )

v3_surfaces = {
    k: v3_rgb('color', k) for k in ('bg', 'mist', 'paper', 'goodTint')
}

V3_TEXT = [
    ('color', 'ink'),
    ('color', 'graphite'),
    ('color', 'midText'),
    ('color', 'burnt'),
    ('color', 'overText'),
    ('status', 'goodTextOnBg'),
    ('money', 'billsText'),
]

V3_LARGE_TEXT = [
    ('color', 'ghostLarge'),
    ('status', 'goodText'),
]

V3_MARKS = [
    ('color', 'ink'),
    ('color', 'graphite'),
    ('color', 'midMark'),
    ('color', 'burnt'),
    ('status', 'good'),
    ('status', 'spendOver'),
    ('money', 'billsFillMark'),
    ('category', 'travel'),
    ('category', 'groceriesMark'),
    ('category', 'healthMark'),
    ('category', 'eatingOutMark'),
    ('category', 'home'),
    ('category', 'fuelMark'),
    ('category', 'gifts'),
    ('category', 'petsMark'),
    ('category', 'brown'),
    ('category', 'slate'),
    ('savings', 'ramp1'),
    ('savings', 'ramp2'),
    ('savings', 'ramp3'),
]

for g, n in V3_TEXT:
    c = v3_rgb(g, n)
    for sn, sv in v3_surfaces.items():
        require(f"v3 text: {g}.{n} on color.{sn}", c, sv, 4.5)

# V3.12a: spend/over-text is the error-state text colour, 6.6:1 on white at
# small sizes (change 01). spend/over (#d44c4c) is 4.25:1 on white, so it is
# outline and lines only: it must never join V3_TEXT, and it must keep failing
# the small-text floor (if it ever passed, its role would need a fresh decision).
require("v3 error text: color.overText on color.paper (6.6:1)",
        v3_rgb('color', 'overText'), v3_surfaces['paper'], 6.6)
if ('status', 'spendOver') in V3_TEXT:
    fails.append("v3 status.spendOver is listed as text; it is outline and lines only (use color.overText)")
if cr(v3_rgb('status', 'spendOver'), v3_surfaces['paper']) >= 4.5:
    fails.append("v3 status.spendOver now passes 4.5:1 on paper; recheck its outline-only role")

# Raw status.goodText (#3f7a2a) passes small text on mist, paper, and goodTint (fails only on bg at 4.25)
for sn in ('mist', 'paper', 'goodTint'):
    require(
        f"v3 text: status.goodText on color.{sn}",
        v3_rgb('status', 'goodText'),
        v3_surfaces[sn],
        4.5,
    )

# Inverse white text (color.paper) on ink pill and burnt action/card fills, plus toastUndo on ink
for fill_name in ('ink', 'burnt'):
    require(
        f"v3 inverse text: color.paper on color.{fill_name}",
        v3_rgb('color', 'paper'),
        v3_rgb('color', fill_name),
        4.5,
    )
# V3.19d: the file viewer's words on its dark ground.
for text_name in ('paper', 'ghost'):
    require(
        f"v3 file viewer: color.{text_name} on color.viewerGround",
        v3_rgb('color', text_name),
        v3_rgb('color', 'viewerGround'),
        4.5,
    )
# V3.19e: the words on the card faces (change 65).
for face in ('cardFaceYours', 'cardFaceTheirs'):
    for text_name in ('paper', 'ghost'):
        require(
            f"v3 card face: color.{text_name} on color.{face}",
            v3_rgb('color', text_name),
            v3_rgb('color', face),
            4.5,
        )
require(
    "v3 toast undo: color.toastUndo on color.ink",
    v3_rgb('color', 'toastUndo'),
    v3_rgb('color', 'ink'),
    4.5,
)
require(
    "v3 selected day secondary text: color.ghost on color.ink",
    v3_rgb('color', 'ghost'),
    v3_rgb('color', 'ink'),
    4.5,
)

for g, n in V3_LARGE_TEXT:
    c = v3_rgb(g, n)
    for sn, sv in v3_surfaces.items():
        require(f"v3 large text: {g}.{n} on color.{sn}", c, sv, 3.0)

for g, n in V3_MARKS:
    c = v3_rgb(g, n)
    for sn, sv in v3_surfaces.items():
        require(f"v3 mark: {g}.{n} on color.{sn}", c, sv, 3.0)

# Surface-specific passing checks for raw mark colours kept alongside *Mark tokens
for sn in ('mist', 'paper'):
    require(
        f"v3 mark: money.billsFill on color.{sn}",
        v3_rgb('money', 'billsFill'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 mark: category.groceries on color.{sn}",
        v3_rgb('category', 'groceries'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 mark: category.fuel on color.{sn}",
        v3_rgb('category', 'fuel'),
        v3_surfaces[sn],
        3.0,
    )
require(
    "v3 mark: category.eatingOut on color.paper",
    v3_rgb('category', 'eatingOut'),
    v3_surfaces['paper'],
    3.0,
)

# Phase 3 (V3.3i) Money, Income, Report & Give-it-a-job surface pairs:
# - Money/Income split-bar Bills caption (money.billsText on bg) & Expenses mini-bar
# - Report positive deltas, Money date "Seen", and Give-it-a-job split caption (status.goodTextOnBg on bg)
# - Money status card positive sublines ("All paid", "Loan-free", "+₹19K this month") on paper
# - Income danger text button ("Stop this salary", "Delete this income") in burnt on bg
require(
    "v3 phase3 split-bar bills caption: money.billsText on color.bg",
    v3_rgb('money', 'billsText'),
    v3_surfaces['bg'],
    4.5,
)
require(
    "v3 phase3 report & payday positive caption: status.goodTextOnBg on color.bg",
    v3_rgb('status', 'goodTextOnBg'),
    v3_surfaces['bg'],
    4.5,
)
require(
    "v3 phase3 money status card positive subline: status.goodText on color.paper",
    v3_rgb('status', 'goodText'),
    v3_surfaces['paper'],
    4.5,
)
require(
    "v3 phase3 income danger text button: color.burnt on color.bg",
    v3_rgb('color', 'burnt'),
    v3_surfaces['bg'],
    4.5,
)

# Phase 4 (V3.4l) Bills, Loans, All loans, loan pages, Close early and celebration
# surface pairs (each pair is a text or mark the Phase 4 screens draw):
# - Bills and Loans headings, amounts and captions: ink and graphite on bg and paper
# - Missed card ("Missed ₹25,201 for Wedding loan") and "JUST ADDED" caps: burnt on paper and bg
# - "ALL PAID", "Paid" and "Loan-free" green words: status.goodTextOnBg on bg and paper
# - Bills teal caption (money.billsText) on paper rows
# - Tick bars: status.good paid ticks on paper and bg (3:1 marks)
# - Primary button labels: color.paper on color.burnt
for text_name, group, token in (
    ("ink", "color", "ink"),
    ("graphite", "color", "graphite"),
    ("burnt", "color", "burnt"),
    ("goodTextOnBg", "status", "goodTextOnBg"),
    ("money.billsText", "money", "billsText"),
):
    for sn in ("bg", "paper"):
        require(
            f"v3 phase4 text: {text_name} on color.{sn}",
            v3_rgb(group, token),
            v3_surfaces[sn],
            4.5,
        )
for sn in ("bg", "paper"):
    require(
        f"v3 phase4 loan tick bar paid ticks: status.good on color.{sn}",
        v3_rgb('status', 'good'),
        v3_surfaces[sn],
        3.0,
    )
require(
    "v3 phase4 primary button label: color.paper on color.burnt",
    v3_rgb('color', 'paper'),
    v3_rgb('color', 'burnt'),
    4.5,
)

# Phase 5 (V3.5g) Accounts and cards, Card page, Bank account page, Statement
# check, and Account chips surface pairs:
# - Bank dark-day calendar circle: color.ink on color.bg (>= 3:1 mark) and
#   color.paper day numeral on color.ink (>= 4.5:1 text)
# - Selected account chip (`choice` on-state): color.ink text & 1.5dp border on color.paper
# - Unselected account chip & dashed "+ Add account" border: color.midMark on color.bg & color.paper (>= 3:1)
# - Stopped account rows & Day-one privacy footnote: color.midText on color.bg (>= 4.5:1)
# - Statement check "Checked" line & tick icon: status.goodTextOnBg on color.bg (>= 4.5:1)
# - Statement check "Check it" / "It matches" CTA: color.paper on color.burnt (>= 4.5:1)
require(
    "v3 phase5 bank dark-day circle: color.ink on color.bg",
    v3_rgb('color', 'ink'),
    v3_surfaces['bg'],
    3.0,
)
require(
    "v3 phase5 bank dark-day numeral: color.paper on color.ink",
    v3_rgb('color', 'paper'),
    v3_rgb('color', 'ink'),
    4.5,
)
require(
    "v3 phase5 selected account chip text: color.ink on color.paper",
    v3_rgb('color', 'ink'),
    v3_surfaces['paper'],
    4.5,
)
for sn in ('bg', 'paper'):
    require(
        f"v3 phase5 account chip / +Add account border: color.midMark on color.{sn}",
        v3_rgb('color', 'midMark'),
        v3_surfaces[sn],
        3.0,
    )
require(
    "v3 phase5 stopped account row & footnote: color.midText on color.bg",
    v3_rgb('color', 'midText'),
    v3_surfaces['bg'],
    4.5,
)
require(
    "v3 phase5 statement checked line: status.goodTextOnBg on color.bg",
    v3_rgb('status', 'goodTextOnBg'),
    v3_surfaces['bg'],
    4.5,
)
require(
    "v3 phase5 statement check CTA: color.paper on color.burnt",
    v3_rgb('color', 'paper'),
    v3_rgb('color', 'burnt'),
    4.5,
)

# Phase 6 (V3.6g) Bring in live growth chip: burnt on burntTint (down) and
# goodText on goodTint (up), both small mono text (>= 4.5:1).
require(
    "v3 phase6 bring-in down chip: color.burnt on color.burntTint",
    v3_rgb('color', 'burnt'),
    v3_rgb('color', 'burntTint'),
    4.5,
)
require(
    "v3 phase6 bring-in up chip: status.goodText on color.goodTint",
    v3_rgb('status', 'goodText'),
    v3_rgb('color', 'goodTint'),
    4.5,
)


# Phase 6 (V3.6j) Savings, goal page, kind page, sheets and celebrations:
# - Gains (sign + words, never colour alone): status.goodText small text on the
#   white cards (worth now "Grown", goal ring status, kind rows) and
#   status.goodTextOnBg on bg (Saved together "grew", Update values preview).
# - Losses and "1 behind": color.burnt small text on bg, mist and paper.
# - Missed month: the dashed color.burnt circle and the color.ink "now" circle
#   (>= 3:1 marks) on bg and paper.
# - Put-in month circle, goal ticks, ring fill and growth bars: status.good
#   (>= 3:1 marks) on bg and paper; the paper tick inside the green circle.
# - Hints and "Add a photo": color.midText on bg and paper (>= 4.5:1).
# - Ring tracks, ahead circles and the savings ramp strip are decoration only:
#   every one sits beside its number or month in text.
for sn in ('paper', 'mist'):
    require(
        f"v3 phase6 gain text: status.goodText on color.{sn}",
        v3_rgb('status', 'goodText'),
        v3_surfaces[sn],
        4.5,
    )
require(
    "v3 phase6 gain text on bg: status.goodTextOnBg on color.bg",
    v3_rgb('status', 'goodTextOnBg'),
    v3_surfaces['bg'],
    4.5,
)
for sn in ('bg', 'mist', 'paper'):
    require(
        f"v3 phase6 loss / behind text: color.burnt on color.{sn}",
        v3_rgb('color', 'burnt'),
        v3_surfaces[sn],
        4.5,
    )
for sn in ('bg', 'paper'):
    require(
        f"v3 phase6 missed month dashed circle: color.burnt on color.{sn}",
        v3_rgb('color', 'burnt'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 phase6 now month circle: color.ink on color.{sn}",
        v3_rgb('color', 'ink'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 phase6 put-in circle / goal ticks / growth bars: status.good on color.{sn}",
        v3_rgb('status', 'good'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 phase6 hint and Add a photo: color.midText on color.{sn}",
        v3_rgb('color', 'midText'),
        v3_surfaces[sn],
        4.5,
    )
require(
    "v3 phase6 tick inside put-in circle: color.paper on status.good",
    v3_rgb('color', 'paper'),
    v3_rgb('status', 'good'),
    3.0,
)

# Phase 7 (V3.7n) Time: Calendar Day / Week / Month, Routines, Habits, the
# habit pages, Add plan, the ask and clash cards and the Home Time widgets.
# - Plan cards: ink names on planTint (both of you) and on planSolo (one
#   person), graphite names on planSolo (>= 4.5:1).
# - Routine cards, hour labels and the now line: graphite small text on the
#   bg hatch, midText hour labels on bg, the burnt "now" time on bg.
# - Clash outline: burnt (>= 3:1 mark) on planTint and on bg; "1 clash" and
#   the clash card words carry the meaning.
# - Habit marks: the green kept circle and strip ticks (status.good) on bg
#   and paper, the empty circle in midMark (>= 3:1); the burnt rest-day tick
#   and ring on bg and paper. "1 rest day" / "1 missed" are in the words.
# - Free strips: the green "free together" band on bg and paper (>= 3:1).
# - Ghost strip ticks, the busy band and the line ticks (missed, off days)
#   are decoration only: every one sits beside its count in words.
plan_surfaces = {
    'planTint': v3_rgb('color', 'planTint'),
    'planSolo': v3_rgb('color', 'planSolo'),
}
for pn in ('planTint', 'planSolo'):
    require(
        f"v3 phase7 plan card name: color.ink on color.{pn}",
        v3_rgb('color', 'ink'),
        plan_surfaces[pn],
        4.5,
    )
require(
    "v3 phase7 one-person plan card name: color.graphite on color.planSolo",
    v3_rgb('color', 'graphite'),
    plan_surfaces['planSolo'],
    4.5,
)
require(
    "v3 phase7 clash outline: color.burnt on color.planTint",
    v3_rgb('color', 'burnt'),
    plan_surfaces['planTint'],
    3.0,
)
require(
    "v3 phase7 routine card text: color.graphite on color.bg",
    v3_rgb('color', 'graphite'),
    v3_surfaces['bg'],
    4.5,
)
require(
    "v3 phase7 hour labels: color.midText on color.bg",
    v3_rgb('color', 'midText'),
    v3_surfaces['bg'],
    4.5,
)
require(
    "v3 phase7 now time and line: color.burnt on color.bg",
    v3_rgb('color', 'burnt'),
    v3_surfaces['bg'],
    4.5,
)
for sn in ('bg', 'paper'):
    require(
        f"v3 phase7 kept circle / strip tick / free-together band: status.good on color.{sn}",
        v3_rgb('status', 'good'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 phase7 empty habit circle: color.midMark on color.{sn}",
        v3_rgb('color', 'midMark'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 phase7 rest-day tick and clash outline: color.burnt on color.{sn}",
        v3_rgb('color', 'burnt'),
        v3_surfaces[sn],
        3.0,
    )
require(
    "v3 phase7 week dots and habit rows: color.ink on color.paper",
    v3_rgb('color', 'ink'),
    v3_surfaces['paper'],
    4.5,
)

# Phase 8 (V3.8l) More: To-do, Mood and insights, Documents, Profile, Export,
# Day one and Joining.
# - To-do: the ink tick box (>= 3:1 mark) on bg and paper and the paper tick
#   inside the filled box; the green progress bar is status.good (phase 7).
#   The ghost box on the add row is decoration beside its hint text.
# - Mood faces: the graphite face and the midMark ring (phase 7) on bg and
#   paper; the paper face inside the green selected circle. Each face carries
#   its level word underneath.
# - Mood dots and the insights hero: mood.low, mood.good and mood.great reach
#   3:1 on paper; mood.meh and mood.okay do not and are decoration only
#   (asserted unchanged above): every dot and face is named by its word
#   ("You, Thu: Good", "Mostly Good") in text and to the screen reader.
# - Paper dates: the date caps ("IN 32 DAYS") are graphite on paper and
#   bg; urgent dates are burnt (phase 6 pairs) and always carry the days.
# - Documents lock line and Export / Delete everything body: graphite on bg
#   and paper.
for sn in ('bg', 'paper'):
    require(
        f"v3 phase8 to-do tick box: color.ink on color.{sn}",
        v3_rgb('color', 'ink'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 phase8 mood face: color.graphite on color.{sn}",
        v3_rgb('color', 'graphite'),
        v3_surfaces[sn],
        3.0,
    )
    require(
        f"v3 phase8 paper date and lock line: color.graphite on color.{sn}",
        v3_rgb('color', 'graphite'),
        v3_surfaces[sn],
        4.5,
    )
require(
    "v3 phase8 to-do tick inside the filled box: color.paper on color.ink",
    v3_rgb('color', 'paper'),
    v3_rgb('color', 'ink'),
    3.0,
)
require(
    "v3 phase8 selected mood face: color.paper on status.good",
    v3_rgb('color', 'paper'),
    v3_rgb('status', 'good'),
    3.0,
)
for mn in ('low', 'good', 'great'):
    require(
        f"v3 phase8 mood mark: mood.{mn} on color.paper",
        v3_rgb('mood', mn),
        v3_surfaces['paper'],
        3.0,
    )

# Phase 13 (V3.13f, V3.13h) the burnt Bills widget, To pay (Figma 692:12703):
# - "₹3.6K left", the day and the label: color.paper on color.burnt (text).
# - "of ₹1.46L", the month and the bill's name: paper at 72% on burnt, the
#   design value. It is 3.67:1, under the 4.5:1 text floor. Saba decides
#   (build/reports/V3.13f.md, V3.13h.md); 85% would pass at 4.52:1. Pinned
#   here with its ratio so the value cannot change without a fresh decision.
# - The tick's ring at 85% is a mark (>= 3:1); its check at 50% sits inside
#   the ring and is decoration (the card also says "left" in words).
_burnt = v3_rgb('color', 'burnt')
_paper = v3_rgb('color', 'paper')
require("v3 phase13 bills to pay: color.paper on color.burnt", _paper, _burnt, 4.5)
_quiet72 = cr(rgb('#eacabc'), _burnt)  # paper at 72% over burnt, as drawn
print(f"v3 phase13 bills to pay quiet text: paper 72% on color.burnt = {_quiet72:.2f}:1 (below 4.5, Saba decides; 85% = {cr(_paper[:3] + (0.85,), _burnt):.2f}:1)")
if abs(_quiet72 - 3.67) > 0.01:
    fails.append(f"v3 phase13 bills quiet text (paper 72% on burnt) changed to {_quiet72:.2f}:1; update the pinned 3.67 with its decision")
require("v3 phase13 bills quiet text at the passing alternative: paper 85% on color.burnt", _paper[:3] + (0.85,), _burnt, 4.5)
require("v3 phase13 bills tick ring: paper 85% on color.burnt", _paper[:3] + (0.85,), _burnt, 3.0)

if fails:
    print("CONTRAST GATE FAILED\n" + "\n".join("  ! " + f for f in fails))
    sys.exit(1)
print("contrast gate: all pairs pass")
