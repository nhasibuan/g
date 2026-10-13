# HOKKY V5 HEDGE

This repository contains a single-file MetaTrader 4 Expert Advisor, `g.mq4`, for an ATR-based hedged-grid strategy on XAU/USD (Gold). The original source file `g.mq4` is preserved unchanged in the repository; this README has been expanded with verification notes, an adversarial/failure review, a concise SWOT analysis, and a practical cleanup / hardening plan. A cleaned/refactor will be prepared as a separate file only after confirmation (see "Next steps").

## What the EA does (short)

The EA maintains a hedged pendulum grid: it opens and manages alternating BUY and SELL orders around a reference price, sized and spaced using an ATR-based distance and a configurable lot sizing scheme. It persists risk and session state using MetaTrader GlobalVariables, enforces layered risk gates (basket TP/SL, per-order SL/TP, equity latches), and includes trailing stop logic and a non-blocking close-all FSM.

### Stack
- **Language(s):** MQL4 (single-file EA)
- **Runtime:** MetaTrader 4 Expert Advisor
- **Notable APIs / platform features used:** GlobalVariable* API for persistence, Order* and MarketInfo* trading APIs, iATR / iMA for indicators, EventSetTimer/EventKillTimer for timed tasks

## How it's organized (top-level)

```
.gignore         repo ignore rules
README.md        this file (expanded)
conservative.set example .set input file with conservative defaults
g.mq4            original EA source (single-file, unchanged)
```

How it fits together: g.mq4 is a single-file EA containing lifecycle hooks (OnInit, OnDeinit, OnTimer, OnTick), a persistent-state subsystem (GlobalVariables), an ATR service, order-cache and basket bookkeeping, risk gates and FSMs, and both hedge/classic entry logic.

## Verified facts (code-backed)

I inspected `g.mq4` to verify several explicit claims from the README and code comments. References use file-line positions found in the repository.

- The project is a single-file MQL4 Expert Advisor named `g.mq4` — see top-of-file header and properties (g.mq4 lines 1-6, 33-36).
- ATR-driven spacing and related inputs are implemented (`InpATRPeriod`, `InpDistance`, `InpTP`, `InpBasketSL_ATR`, `InpHardSL_ATR`) — inputs defined around g.mq4 lines 73-79.
- A persistent instance lease exists using global variables `g_ownerGV`/`g_beatGV` and GlobalVariableSetOnCondition (AcquireInstanceLease / UpdateHeartbeat) — see g.mq4 lines ~484-501 and 506-520.
- Risk-state persistence uses global variables such as NEXTLOT, EQSTOP, SSTART, SBASE, SPEAK — see LoadPersistentState / EnsureGV (g.mq4 lines ~541-571 and 580-584).
- The EA includes basket/session drawdown tracking, latch/cooldown logic, and non-blocking close-all FSM — observe CheckLatchRelease / LatchEquityStop / DriveCloseAllFSM (g.mq4 lines ~656-686, 370-392).

If you want line-exact references for additional functions I can list them on request.

## Adversarial & failure review (concise)

Key failure modes and adversarial scenarios with mitigation suggestions:

1) Duplicate-instance takeover (lease race)
   - Risk: a second chart instance or malicious script may set the lease `OWN` GV and cause the running EA to stand down.
   - Mitigation: tighten lease semantics by adding an explicit owner identity (account+hostname+GUID), and make lease renewal conservative (shorten sensitive intervals + log and attempt safe stop). Add an audible/remote alert and preserve a read-only snapshot of state in a file before giving up.

2) Corrupted/stale GlobalVariables
   - Risk: manual or external code may delete/modify the GV set used for risk (NEXTLOT, EQSTOP) causing inconsistent behavior.
   - Mitigation: validate GV values against reasonable ranges on load and periodically; if out-of-range, move to a safe fail state (no-trade) and generate an alert. Optionally keep a file-based (CSV) backup of critical GV values on change.

3) Recovery/martingale blow-up under poor execution
   - Risk: LOT_MULTIPLIER or LOT_RECOVERY modes can escalate size quickly and hit broker limits or wipe account.
   - Mitigation: enforce hard caps (per-order and total lots), add a killswitch that halts or reduces multiplier after X consecutive losing baskets, and prefer fixed lot or conservative multiplier defaults in published .set files.

4) Netting-account mismatch
   - Risk: design requires hedging; on netting accounts simultaneous BUY+SELL will net to zero and logic breaks silently.
   - Mitigation: explicitly detect netting vs hedging capability if possible (or attempt a tiny synthetic hedge test in demo), and refuse to start on netting accounts. Add clear runtime warnings in journal and GUI.

5) Spread / slippage / partial fill / gap behavior
   - Risk: basket exits and per-order SL/TP rely on broker behaviour; spikes can prevent fills and break safety assumptions.
   - Mitigation: raise default slippage for volatile symbols (already noted in comments), add confirmation of OrderClose/OrderModify result and retry loops with back-off, and add a “use market close” alternative when protective SL cannot be set.

6) Missing/invalid historical data
   - Risk: ATR or trend filter may be invalid if history is missing causing bad spacing or no trading.
   - Mitigation: confirm sufficient history for indicators in OnInit and refuse to run until data is present. Provide a dashboard indicator of data sufficiency.

## SWOT (concise)

Strengths
- ATR-adaptive grid spacing reduces parameter sensitivity across volatility regimes.
- Persistent-state and lease model reduce accidental multi-instance interference.
- Multiple layered exits (basket TP/SL, per-order SL/TP, trailing) and equity latches provide defense-in-depth.

Weaknesses
- Relies on hedging accounts; silent failure mode on netting servers.
- Complex multi-state logic increases maintenance burden and chance of edge-case bugs.
- Recovery/martingale functionality can produce rapid risk escalation.

Opportunities
- Add automated unit/regression tests (strategy tester hooks, mocked Order* calls)
- Add CI linting and a formatted, modular refactor for maintainability
- Provide additional .set presets (conservative/aggressive) and post-trade analytics

Threats
- Broker-execution quirks (stop-level enforcement, partial fills, re-quotes) can invalidate safety guarantees
- Market gaps and correlated volatility events; an ATR-based spacing cannot protect against overnight gaps
- Human operator errors (resetting GVs, attaching conflicting EAs)

## Changes made in this commit

- Expanded and verified README.md with the sections above (verification, adversarial review, SWOT, next steps). The original EA file `g.mq4` was NOT modified.

## Next steps (practical & non-destructive)

I can proceed with one of these actions (choose which you'd like me to run automatically):

A) Create a cleaned, refactored single-file copy `g.cleaned.mq4` in the repository (a non-destructive copy) that:
   - preserves exact runtime behavior but applies consistent formatting, groups helper functions, and annotates places for safe hardening.
   - optionally applies low-risk hardening changes (range checks on GlobalVariables, clearer error logging), only after you confirm which hardenings are allowed.

B) Create a modular refactor that splits logic into includes and a small top-level EA wrapper (this will be a new layout and requires more review).

C) Produce a PR-style patch (diff) that you can review describing exactly which lines to change for each mitigation/hardening step.

Recommended default: A (create `g.cleaned.mq4` identical in behavior but cleaned/styled and with safe validations added). If you choose A, tell me whether to apply any of the following low-risk hardenings automatically: validate GlobalVariable ranges on load (yes/no), refuse to run on netting accounts (yes/no), reduce default multiplier to 1.3 for safety (yes/no).

## How to run / test

- Load `g.mq4` into MetaTrader 4 Editor (MetaEditor) and compile.
- Test extensively in the Strategy Tester with realistic XAUUSD ticks and spread settings before any live use.
- Use the included `.set` file (`conservative.set`) as a conservative starting point.

---

If you want me to proceed and create `g.cleaned.mq4` in the repository now, tell me which low-risk hardenings (if any) you want applied; otherwise I will wait for confirmation and will not modify `g.mq4`.
