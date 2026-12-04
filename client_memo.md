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
| Activity by specialty and month | Ready | Instant, even at three times today's volume |
| Conditions and treatments | Ready | Each visit counted once, even if a condition is listed twice |
| Readmissions by specialty | Ready | Two versions side by side: as written, and stricter |
| Revenue by specialty and month | Ready | Matches the hospital system to the cedi; unlinked bills apart |
| Hospital system untouched | Done | The reports only read from it; nothing in it was changed |
| Updated on a schedule | Ready | Nightly at 2 a.m. once switched on; a failed night changes nothing |
| Where providers worked before | Partly | Recorded from now on; 14 of the past 24 months rebuilt |
| (Extra) Can I trust the numbers? | Ready | One step gives green, amber or red before a meeting |

## What I recommend

1. **Choose the readmission definition** with your clinical and finance leads before next year's
   penalty planning; the choice is yours, not mine.
2. **Ask the billing team** to confirm whether the repeated bills are double billing, and to find why
   some bills point at visits that do not exist.
3. **Ask medical records** to review 462 pairs of patient records that share a name and date of birth.
4. **Do not move the reports to a different kind of database.** The current system already answers
   every question instantly; a move adds cost and risk for no gain.
5. **Name one person** to own the nightly update and the morning check.

## What I could not stand behind

- Providers' departments before July 2025 are assumed, not recorded; after it, a cover shift may look
  like a move.
- Whether the repeated bills are mistakes or genuine repeat charges.
- Speed beyond three times today's volume, or alongside the hospital's daytime load: I tested on one
  machine with nothing else running.
