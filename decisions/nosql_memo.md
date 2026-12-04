# Storage recommendation: should HealthTech move its reporting to a document database such as MongoDB?

- **Date:** 2026-12-04
- **Author:** Jonathan Tsekpo

## 1. Recommendation

No. Keep the reporting layer in the existing relational database (PostgreSQL), as built. A document
database would make the four questions harder to answer correctly, and would add a new product that
the brief rules out this year.

## 2. What the data and the questions are like

- **The records are highly connected.** One encounter links a patient, a provider, a specialty, a
  department, its diagnoses, its procedures and its bills. Providers, specialties and diagnosis codes
  are shared by many thousands of encounters.
- **Every question crosses thousands of records.** Volume and revenue add up across all encounters in a
  month; diagnosis-procedure pairs are counted across all encounters; a readmission links one patient's
  encounter to their *next* encounter, which is a separate record.
- **New questions keep coming.** The brief already expects change requests, and compliance added a
  history requirement (where a provider worked at the time) that was not in the original design.

## 3. Why that points to a relational database, and what would make the opposite right

A document database is fastest when each question reads one document: "show me this patient's record".
These questions are the opposite: they join and add up across many records. In a document store we
would either embed the shared data (copying a provider's department into every encounter, so a move
must be rewritten in thousands of places and history is lost), or reference it and do the joining in
application code, which is slower and easier to get wrong. Adding up money across documents is also
where double counting creeps in (data_findings.md F-02, F-03 show how easily bill-to-visit links break
even with a relational schema).

Measured: the relational reporting layer already answers all four questions in under 3 ms at three
times the expected volume, against a 2-second target (measurement_report.md). There is no speed problem
left for a different database to solve.

**The opposite answer would be right if:** the main need were serving one patient's or one encounter's
whole record at very high volume (a mobile app, say); the record shapes varied widely between
departments and changed often; or the data grew beyond what one server can hold and had to be spread
across many machines. None of these is true for Dr Mensah's reporting today.

## 4. Where a document or key-value store genuinely fits

- **Cached finished reports:** a key-value store could hold each rendered monthly report for instant
  delivery.
- **Unstructured documents:** referral letters, discharge summaries and scanned forms vary in shape and
  are read one at a time.
- **An audit trail or event log:** append-only records of who viewed what, written fast and rarely
  joined.

Today the current database can do all of these too (JSON columns, ordinary tables), so none of them
justifies a new product this year.

A note on consistency: the usual worry with distributed document stores, that a reader may briefly see
an older copy of a record, does not matter here, because these reports are up to a day old by design.
What matters is that the numbers agree with each other and with the clinical system. Today the fact
table, bridges and answer tables are rebuilt and committed together in one transaction each night, then
reconciled to the cedi against the source (ADR-005, and the health check). A document store is built
around writing one document at a time. Keeping totals spread across thousands of documents in step, and
proving they still reconcile, would become our own code's job, and that is where errors such as double
counting go unnoticed. The reporting layer already borrows the idea document databases are known for,
query-first design: its answer tables are shaped around the four questions, inside a relational database.

## 5. What this recommendation costs, and what I could not verify

- **Costs:** extra tables beside the clinical data; a nightly refresh (4 min 47 s to 6 min 34 s at 3x
  volume) that someone must own and watch; numbers are as fresh as last night's refresh.
- **Could not verify:** tested only up to three times the expected volume (1.66 million encounters),
  on one laptop with no other load; the larger data was made by copying real patients, so it has the
  same patterns, not new ones. I did not build and time a document-database version, so the comparison
  above is reasoned from how the questions work, not measured.
