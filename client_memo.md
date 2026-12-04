# Memo to Efua

**From:** Jonathan Tsekpo
**Date:** 4 December 2026
**Subject:** Your four leadership reports: what is ready, what I found, what I recommend

## What I found

Run directly against the hospital system, your four reports took up to 3 seconds each at today's
volume and up to 11 seconds at three times that volume, too slow to pull up in a meeting. More
important, three problems in the records change your numbers. The 30-day readmission rule as written
counts follow-up appointments, planned returns and patients who died, which gives 24.2% across the
hospital. A stricter reading, counting only unplanned returns to a hospital bed, gives 5.4%. It also
changes which specialty looks worst: cancer care has the highest rate under the rule as written and the
lowest under the stricter one.
GH₵870,114.83 of bills appear twice, exactly, and GH₵636,177.56 of bills belong to no visit at all,
so they cannot be placed in any specialty's revenue.

## What I built

| What you asked for | Status | Evidence |
|---|---|---|
| Specialty activity by month | Ready | Answers in a fraction of a second, even at three times today's volume |
| Conditions and treatments that go together | Ready | Same; each visit counted once, even where a condition was recorded twice |
| Readmission rates by specialty | Ready, two versions | The rule as written and a stricter version, side by side, until you choose |
| Revenue by specialty by month | Ready | Totals match the hospital system to the cedi, apart from the unlinked bills, which are counted separately |
| Hospital system never touched | Done | The reports only read from it; nothing in it was changed |
| Updated on a schedule | Ready to switch on | Designed to run every night at 2 a.m. once your team adds it to the server's timetable; a second copy cannot run at the same time; a failed night leaves yesterday's numbers intact |
| Where providers worked in the past | Partly | Every move is recorded from now on; the last 14 of 24 months were rebuilt from visit records |
| (Extra) Can I trust today's numbers? | Ready | A one-step check gives green, amber or red before a meeting |

## What I recommend

1. **Choose the readmission definition** with your clinical and finance leads before next year's
   penalty planning. I have shown both versions; the choice is yours, not mine.
2. **Ask the billing team** to confirm whether the repeated bills are double billing, and to find why
   some bills point at visits that do not exist.
3. **Ask medical records** to review 462 pairs of patient records that share a name and date of birth.
4. **Do not move the reports to a different kind of database.** The current system already answers
   every question instantly; a move would add cost and risk for no gain.
5. **Name one person** to own the nightly update and the morning check.

## What I could not stand behind

- Which department a provider worked in before July 2025: those 10 months are assumed, not recorded.
  After July 2025, a provider covering a shift elsewhere may look like a move.
- Whether the repeated bills are mistakes or genuine repeat charges.
- Speed beyond three times today's volume, or with the hospital's daytime load running alongside;
  I tested on one machine with nothing else running.
