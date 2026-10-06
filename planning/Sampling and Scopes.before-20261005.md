# Sampling and Scopes

Status: Working design draft. Decisions below come from the planning conversation; open items are deliberately marked. No implementation is authorized by this document.

## Purpose

Build one reusable sampling module for ChickMark. Each station or panel supplies a configuration of permitted scopes and its own measurement form; the shared module owns sampling mode, sample identities, scope hierarchy, codes, active-sample selection, validation, and add/remove behavior. State is isolated by audit session and panel. The current app on `main` still uses station-specific sampling controls and flat panel rows; the abandoned Sampling Plan implementation is not the implementation baseline.

## Confirmed scope vocabulary

Physical order: House → Setter → Hatcher → Trolley → Tray. A panel exposes only its relevant scopes. The user selects the scopes used to separate comparison samples. Every available but unselected scope is Pooled: it requires no number and contributes no segment to the sample code. The next selected scope attaches to the nearest selected ancestor. Scope labels do not generate identity by themselves.

| Panel | Confirmed permitted scopes | Notes |
| --- | --- | --- |
| Egg Storage | None | Pooled only. |
| Egg Quality | House | Default Pooled; House comparison uses houses registered to the flock. |
| Chick Quality | Setter + Hatcher together | Both come from machines registered to the hatchery; one sample per setter–hatcher pair within the panel/session, per current decision. |
| Chick Weights | House | Independent of Chick Quality; House comes from the flock. |
| Fresh Egg Breakout | House | No machine, trolley, or tray scope. |
| Candled Egg Breakout | House, Setter, Trolley, Tray | No Hatcher before transfer; Setter comes from hatchery machines. |
| Residue / day-21 Breakout | House, Setter, Hatcher, Trolley, Tray | Setter and Hatcher from hatchery machines. |
| Setter Optimizing / Hatcher Optimizing | Open | Inspect current workflow and agree exact use of shared module. |

## Identity and displayed code

Every sample has an immutable internal Sample ID, the parent audit Session ID, a panel key, a visible serial Sample Number (`SA1`, `SA2`, etc.), and its own measurement row. The number is never reused within the same session and panel after a sample is deleted. Sample ID is the database relationship key; the displayed code is a human-readable, regenerable label.

The displayed code order is Customer code (three user-entered letters) → Hatchery code (three user-entered letters) → Farm code (three user-entered letters on the current Flock record; farm and flock are one entity in the current schema) → Breed abbreviation (maintained by the app, e.g. `RS`) → selected scope segments in physical order → Sample Number. Example: `ORG-HAT-FRM-RS-H1-S2-HT3-TR2-T1-SA1`. Proposed segment abbreviations: H House, S Setter, HT Hatcher, TR Trolley, T Tray. With only House and Tray selected: `ORG-HAT-FRM-RS-H1-T1-SA1`. All scopes Pooled: `ORG-HAT-FRM-RS-SA1`.

Codes are generated from registered scope identities and the user-entered trolley/tray numbers. A Pooled scope has neither a number nor a code segment. Correcting a code or scope number must preserve the Sample ID and measurements. Existing customers/hatcheries/flocks do not yet have the requested three-letter codes; migration and onboarding for existing records remain to design.

## Samples, rows, and mode

Pooled and Comparison are mode/segmentation choices, not database primary keys. The latest UI decision is that choosing Pooled initially presents one sample. Comparison exposes a tree of the selected scopes; users add and remove nodes as needed. A sample with measured results gets its own row in its panel's result table, linked to its immutable Sample ID and session/panel. Parent scope nodes provide hierarchy and do not create measurement rows merely because they exist. Multiple physical samples can share a selected scope path when their Sample Numbers differ, except station-specific uniqueness rules such as the confirmed single Chick Quality sample per setter–hatcher pair.

Changing the active sample loads that sample's measurements. Save/reopen and offline sync must restore the mode, scope selection, hierarchy, Sample IDs, serials, and measurements without crossing panels or sessions. The existing panel result tables remain the starting persistence path; any schema changes must be migration-safe.

## Editing and removal

Selecting Comparison for Egg Quality opens the registered-house picker; no placeholder sample is created before a house is selected. Already used houses are hidden in a picker for another Egg Quality sample within the same session/panel, and duplicates are rejected again when saving. Editing a sample's House to another available House retains its measurements after a confirmation describing the move. Removing a node removes its selected subtree and measurements only after a localized confirmation states what is affected; cancellation changes nothing. The rest of the tree remains intact.

Earlier discussion assumed that moving to Pooled deletes comparison samples; that assumption was withdrawn. The design must resolve conversion explicitly and preserve actual measurements until the user chooses a conversion action. A proposed exceptional Comparison → Pooled flow offers either choosing one existing sample or producing one Pooled sample from the arithmetic mean of comparable sample-level results. The user explicitly requested an average rather than summing counts. The precise per-measurement transformation, storage of the source samples, benchmark context, photos, and notes are still open and must be defined before implementation. No generic averaging of all fields is approved.

Removing one selected scope while retaining others can change display codes but should preserve Sample IDs and actual measurements. `SA` disambiguates resulting codes. Pooled → Comparison with existing measurements requires explicit assignment to selected scope identities; the app must not guess. These conversions need preview and validation, especially where station-specific uniqueness rules apply.

## UX

One reusable Sampling card should show mode, selected scopes, active sample, its displayed code, and add/edit/remove actions. Each panel owns measurement fields. Feedback and confirmations follow the app's current language. Avoid two independently active old/new sampling controls on the same panel.

## Separate work

Correcting a flock's age should identify affected sessions before confirmation and recompute derived benchmark ages/comparisons throughout the app while preserving entered actual measurements. It is important but separate from the sampling module.

A global audit-history module for tracking who changed saved data, when, and from/to values is desired later. Its design and implementation are deferred; it is not a prerequisite for the sampling module. The active rows and dashboard should reflect current identity, not a stale scope retained for history.

## Open design and verification items

1. Resolve exact Comparison → Pooled math for each station/measurement type and the fate of source rows, photos, notes, and benchmark snapshots. The arithmetic mean requirement is recorded, but it must not be confused with summing raw quantities.
2. Define whether initial Pooled has a hard maximum of one active sample, or only starts with one; the latest statement confirms one initially but does not yet establish an unconditional maximum.
3. Confirm station-specific source-of-truth/configuration for Setter/Hatcher Optimizing and whether any other panels invoke the shared module.
4. Inspect existing machine registries, breed catalog, current row uniqueness, sync ordering, and legacy audit reconstruction. Add a migration/compatibility plan for existing records without customer/hatchery/farm codes.
5. Write acceptance journeys for Pooled, each breakout type, repeated visible numbers under distinct selected parents, skipped Pooled levels, add/remove subtree, scope changes, save/reopen, offline sync, and dashboard retrieval.

This is a working record for user review, not an implementation plan or completed feature claim.
