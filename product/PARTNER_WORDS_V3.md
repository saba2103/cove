# Words for the partner and for Documents (V3.21g)

Saba's decisions of 13 Dec 2026.

## "Your partner", never "Partner"
- No screen shows "Partner" as if it were a name: not before a partner joins, not while their name is empty.
- In a sentence: "your partner" (mid-sentence) or "Your partner" (at the start, or alone as a label or value). With a name, the name. Never a pronoun.
- No chip or tile for a person who does not exist: with no partner, the who-pays tiles, view pill and plan/routine "who" chips show no partner choice (as built). A partner who has joined but has no name yet shows as "Your partner".
- The partner profile's stored placeholder `'Partner'` is not changed; `lib/v3/view/partner_words.dart` reads it as "no name" (`partnerNameOf`, `partnerOrYourPartner`, `partnerMidSentence`). `v3HomeHeaderProvider` and `v3TimePeopleProvider` use it, so every v3 screen built on them gets it.
- Profile: no partner "Invite your partner"; joined with no name "You and your partner" (PROPOSED); with a name "You and Ancy".

## Documents, not Papers
- Wherever a person reads it, the folder and page are "Documents", and a count says "3 documents" / "1 document". A single item in running text stays "a paper" where the frame says so ("Add a paper", "Delete this paper?", "You pick who sees each paper").
- Code names stay (`LocalPapers`, `papers_repository.dart`, `v3MorePapersProvider`, `papers.csv`, `paper_files/` in the export, `papers/` storage paths).

## The typing page
- After five wrong tries: "Too many tries. Try again later." The page still waits a minute in memory; the server's limit (5 failed lookups an hour) is unchanged, so the page promises no time.
