# Fonts

| Font | Used for | Where to get it | Licence |
|---|---|---|---|
| **Urbanist** (400, 500, 600, 700) | every word | Google Fonts | SIL Open Font Licence |
| **Space Mono Cove** (Light 300 to Bold 700, plus a variable font) | every digit and every ₹ | **Included:** `fonts/Space Mono Cove/`. Cove's own cut of Space Mono (Medium and SemiBold added between Regular and Bold). | SIL Open Font Licence 1.1 (`OFL.txt` inside) |
| Space Mono (400, 700) | what the prototype uses on the web; not needed in the app | Google Fonts | SIL Open Font Licence |

- Urbanist has **no ₹ glyph**. ₹ must always be set in the number font, also inside sentences.
- Inside a sentence only the number is in the number font; spaces and the full stop after it stay in Urbanist.
- Big numbers (40px and up): tracking −4% to −7%, ₹ at half the size of the digits.
- Bundle the fonts with the app (don't load them from the web), so the app works offline.
