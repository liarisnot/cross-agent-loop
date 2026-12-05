<!-- persona: style | agent: cursor | model: glm-5.2-high -->
# Style Goldfish Review — `brainstorm.md` Detailed Implementation Plan (lines 308–427)

Mode: REVIEW. Lines 1–307 read for context only. Findings below.

---

## Blocker
None.

---

## Major

**1. Ambiguous sentence structure — file 12 (`docs/HANDOFF.md`), line ~398**
- **Style Rationale**: "Add the backfill of the project mark to the five existing design docs (`feature-skill.md` replaces its `*Drafted with EGM*` line and provenance comment; the others have no footer) to the README-refresh item, as separate work after this feature" stacks two `to`-phrases ("to the five existing design docs" … "to the README-refresh item"), so the verb's object and destination are hard to separate on first read. A fresh reader cannot tell whether the backfill lands on the docs or on the README-refresh item.
- **Fix**: Reorder so the destination is unambiguous, e.g. "Add to the README-refresh item the backfill of the project mark onto the five existing design docs (…), as separate work after this feature (author, 2026-12-04)."

---

## Nit

**2. Informal absolute phrasing — line 310**
- **Style Rationale**: "Nothing here edits the vendored EGM files or the personas (G2, decision 001)." reads as conversational ("Nothing here edits"). The claim is a scope statement with evidence (G2, decision 001), so it is a `KEEP` on calibration grounds, but the wording is imprecise for an engineering doc.
- **Fix**: "This plan does not edit the vendored EGM files or the personas (G2, decision 001)."

**3. Uncalibrated negative claim — file 1 (`delegate.ps1`), summary JSON bullet**
- **Style Rationale**: "No existing test asserts the exact summary key set." asserts a negative over all existing tests without naming the evidence reviewed. Per the objectivity rule, a claim about existing/tested behavior should match its evidence. The risk if wrong is low (Pester would catch a broken assertion), but the sentence as written cannot be verified from the doc.
- **Recommended action**: `CALIBRATE` — point at the test file(s) reviewed, or soften to "No existing test in `DelegateLaunch.Tests.ps1` asserts the exact summary key set (verified <date>)".

**4. Imprecise "only code change" — Order step 1, line ~419**
- **Style Rationale**: "1. **`delegate.ps1 -Mode`, its schema, tests and `SKILL.md` rows** (files 1–4). The only code change." Groups file 1 (PowerShell), file 2 (JSON schema), file 3 (Pester tests), and file 4 (`SKILL.md` docs) under "The only code change." Files 2 and 4 are not code, so the label overstates. This is a scope-calibration issue, not fluff.
- **Recommended action**: `CALIBRATE` — "The only executable-code change is file 1; files 2–4 are its schema, tests, and doc rows."

**5. Ambiguous "ignore" — file 1, first proposed-change bullet**
- **Style Rationale**: "Non-review profiles ignore `-Mode review`." can be read two ways: non-review profiles ignore the `-Mode` parameter entirely, or they ignore specifically the value `review`. Since `-Mode brainstorm` with a non-review profile is the failing case (next bullet), the default-`review` behavior for non-review profiles should be stated unambiguously.
- **Fix**: "Non-review profiles ignore `-Mode` (the default `review` is a no-op for them)."

**6. Undefined informal metaphor — file 5, Step 2 difference bullet, line ~360**
- **Style Rationale**: "the failed-lens ladder" uses "ladder" as a metaphor not defined in the Terms section. A fresh reader has to infer it means the failed-run handling sequence. The surrounding bullets do define the sequence, but the label itself adds a jargon term.
- **Fix**: "the failed-lens handling" or "the failed-lens sequence".

**7. Filler fragment — file 13, line ~404**
- **Style Rationale**: "Nothing else changes here." is a boundary statement (useful), but "here" is a filler referent. Low impact.
- **Fix**: "No other changes in this file." or drop the sentence (the prior bullets already bound the scope).

**8. Informal "walked" — Order step 2, line ~421**
- **Style Rationale**: "CUJs 1–4 are walked at sign-off." "walked" is colloquial for "reviewed/verified step by step". Minor tone slippage in an otherwise dry plan.
- **Fix**: "CUJs 1–4 are reviewed at sign-off."

---

## Items checked, no finding (KEEP, not reported as findings)

- Line 310's scope claim is evidence-backed (G2, decision 001).
- File 1 "the regression test in file 3 checks the task file and the `agy` arguments" matches file 3's described regression test (Mode: REVIEW, standard, `Harness context`, `review.schema.json`, `mode: review`).
- File 2's P1 rationale ("Probe P1 … showed that `agy -p --mode plan` without a schema writes a plan file and asks for approval") is stated once in the DIP scope; no in-scope repetition. (The same rationale appears in the feature-spec and Alternatives G sections, both out of scope.)
- "Static checks: none beyond Pester (the repo has no linter)" is a verifiable, concrete claim.
- No subjective quality judgments ("beautiful", "elegant", "terrible", "clean") found in scope.
- No marketing hyperbole ("flawless", "revolutionary", "fully eliminates") found in scope.
- No classic filler ("essentially", "simply", "it is important to note") found in scope.

---

## Summary

The Detailed Implementation Plan is dry, concrete, and largely well-calibrated. One Major (a double-`to` sentence in file 12 that obscures the verb's destination) is the only finding that materially blocks a clean read. The rest are Nits: an uncalibrated negative test claim, an over-broad "only code change" label, an ambiguous "ignore", an undefined metaphor ("ladder"), and minor filler/colloquialisms ("here", "walked"). No hyperbole, subjective praise, or marketing fluff was found in the audited range.
