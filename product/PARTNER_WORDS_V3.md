# Words for the partner and for Documents (V3.21g)

Saba's decisions of 13 Dec 2026.

## "Your partner", never "Partner"
- No screen shows "Partner" as if it were a name: not before a partner joins, not while their name is empty.
- In a sentence: "your partner" (mid-sentence) or "Your partner" (at the start, or alone as a label or value). With a name, the name. Never a pronoun.
- No chip or tile for a person who does not exist: with no partner, the who-pays tiles, view pill and plan/routine "who" chips show no partner choice (as built). A partner who has joined but has no name yet shows as "Your partner".
- The partner profile's stored placeholder `'Partner'` is not changed; `lib/v3/view/partner_words.dart` reads it as "no name" (`partnerNameOf`, `partnerOrYourPartner`, `partnerMidSentence`). `v3HomeHeaderProvider` and `v3TimePeopleProvider` use it, so every v3 screen built on them gets it.
- Profile: no partner "Invite your partner"; joined with no name "You and your partner" (PROPOSED); with a name "You and Ancy".

## Documents, not Papers
- Wherever a person reads it, the folder and page are "Documents", and a count says "3 documents" / "1 document". The singular is "a document" too (Saba, 17 Dec 2026, V3.21s; it replaces V3.21g's "a paper" where the frame said so): "Add a document", "Delete this document?", "You pick who sees each document". The frames still say "paper"; the build wins until Ancy changes them. `v3_phase6_hardening_test.dart` greps every string in `lib/` for "paper"/"papers" and lists the few allowed exceptions by exact string.
- Code names stay (`LocalPapers`, `papers_repository.dart`, `v3MorePapersProvider`, `papers.csv`, `paper_files/` in the export, `papers/` storage paths).

## The typing page
- After five wrong tries: "Too many tries. Try again later." The page still waits a minute in memory; the server's limit (5 failed lookups an hour) is unchanged, so the page promises no time.
