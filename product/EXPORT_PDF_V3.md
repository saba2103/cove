# PDF export (V3.21h)

Decided by Saba on 13 Dec 2026: PDF export is added next to CSV, with a pure Dart package.

## The rule
- The Export sheet's "As" row offers CSV (default) and PDF. CSV output never changes.
- A PDF is one file per export (`cove-<mon>-<year>.pdf`): the title, the range and a made-on line on page 1; then one heading and one plain table per kind picked; "Page n of N" on every page; no graphics (PROPOSED 9, NO-FRAME).
- The PDF reads exactly the rows the CSV reads (`CoveExportBuilder.tables`), so the privacy rules are the CSV's: Mood is never read, another person's Just you documents are never listed, and a partner's unshared entries are not on this phone. Documents are listed (name, folder, ends on, added on), never their files, so a PDF never asks for the phone's lock.
- Fewer columns than the CSV so a row fits an A4 page; cells longer than 400 characters are cut with "...", so a row can never be taller than a page.

## How it is built
- Package `pdf` (Apache-2.0, pure Dart, no network, no native code). The bytes are written in a spawned isolate that a Stop kills at once (`renderExportPdfInBackground`); the database is read on the main isolate in steps, as for CSV.
- Fonts: Urbanist Regular and Bold for words, Space Mono Cove Regular for dates and amounts (rule 4), subset into the file. A character neither font has becomes "?" before layout, so the writer never prints a debug line with a character of a title.
- Nothing is logged; an error inside the isolate crosses back as a bare `StateError`.

## Open
- Names in Devanagari, Tamil and other Indian scripts show as "?". Showing them needs a bundled Noto font per script and the `pdf` package does not shape Indic scripts (conjuncts would be wrong), so this is left for Saba.
