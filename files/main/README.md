# HOKKY V12: hardening plan and configuration reference

> **Scope:** This document records the supplied operating configuration, proposes a maintainable file layout, and sets out a security, reliability, and risk-control plan for `g.mq4`. It does not claim that those controls are implemented or independently tested. Trading systems can lose more than expected because of gaps, slippage, rejected orders, broker rules, or software faults. Use a demo account and independent review before any live deployment.

## Repository and implementation boundary

The repository currently has a single MQL4 EA, `g.mq4`, plus a root `README.md` and `conservative.set`. This document is added at `files/main/README.md` as requested; that path did not previously exist. The design below is a proposal, not a claim that the proposed files or protections already exist. Keep `g.mq4` as the authoritative runtime until any refactor has passed behavior-parity and safety tests.

MQL4 source compatibility matters: keep public `input` names and enum numeric values stable unless a migration is planned. The user-supplied values below are the known configuration baseline, not a guarantee of safe or profitable operation.

## Current known configuration

The following is the complete supplied baseline, formatted as a MetaTrader `.set` excerpt. Save it as a new, clearly named preset only after reviewing it against the exact EA build and broker. Values omitted from this list—including V12 architectural inputs—are not implied; they use the compiled source defaults when not present in the loaded set file.

```ini
InpVersionStamp=HOKKY_V10.0
InpMagicNumber=0
InpSlippage=5
InpExitSlippage=50
InpPurgeStateOnInit=false
InpStateCommand=0
InpStateCommandId=0
InpRequireBrokerSL=true
InpLeaseStaleSeconds=10
InpBlockOnNetting=true
InpUseClassicEngine=true
InpUsePendulumEngine=true
InpAllowNewBaskets=true
InpAllowAddons=true
InpLoop=10000
InpStartTrade=0
InpEndTrade=24
InpMaxSpreadPoints=60.0
InpUseSpreadATRCap=true
InpMaxSpreadATR=0.35
InpATRPeriod=14
InpDistance=3.0
InpTP=0.0
InpIndivTP=2.0
InpBasketSL_ATR=6.0
InpSL=0.0
InpHardSL_ATR=8.0
InpDbLots=1
InpLots=0.01
InpMultiplier=1.8
InpMaxLevel=8
InpMaxOrderLot=0.5
InpMaxTotalLots=1.0
InpMaxRecoveryLot=0.1
InpHaltAddonsWhenCapped=true
InpClassicMaxLevel=6
InpClassicLots=0.01
InpClassicMaxOrderLot=0.5
InpPendulumMaxLevel=6
InpPendulumLots=0.01
InpPendulumMaxOrderLot=0.5
InpMaxNotionalPerBook=150000.0
InpMaxNotionalTotal=300000.0
InpAllowBothDirections=true
InpUseHedgeOffset=true
InpUseDrawdownReduction=true
InpHedgeOffsetUnit=0
InpHedgeOffsetMinProfit=1.0
InpHedgeOffsetMaxLoss=3.0
InpHedgeOffsetCooldown=120
InpUseTrailingStop=true
InpTrailStartATR=1.5
InpTrailDistanceATR=0.8
InpTrailStepPoints=20
InpUseBasketTP=false
InpUseBasketSL=true
InpMinModifyPoints=10
InpBasketSLBufferPct=0.05
InpDDMode=1
InpMinEquity=0.0
InpMinMarginLevel=200.0
InpMaxDrawdownPct=10.0
InpMaxBasketLossMoney=35.0
InpMaxSessionDDPct=5.0
InpCloseAllOnDDStop=true
InpDDResetMode=1
InpDDCooldownMin=120
InpMaxCloseFailures=20
InpUseADXRegime=true
InpADXPeriod=14
InpADXThreshold=25.0
InpADXUseDI=true
InpUseTrendFilter=true
InpTrendFilterAddons=true
InpTrendMA_Period=9
InpTrendMA_Method=2
InpTrendTimeframe=5
InpUseQuietHours=true
InpQuietStartHour=23
InpQuietEndHour=1
InpUseDashboard=true
InpJournalEnabled=true
InpDDReductionMinProfit=5.0
InpUseRealtimeSessionDD=true
InpCheckNettingAtInit=true
```

### Compatibility and configuration cautions

- The source default for `InpLeaseStaleSeconds` is `15`; this supplied baseline sets it to `10`. The baseline takes effect only if that set file is actually loaded. A short stale timeout can increase duplicate-owner/split-brain risk during terminal stalls; do not lower it as a general hardening measure without testing lease renewal and failover.
- `InpDbLots=1` maps to the source enum `LOT_MULTIPLIER`; this is geometric lot sizing, not a fixed-lot mode. `InpDDMode=1` maps to EA-floating drawdown, `InpDDResetMode=1` to cooldown reset, and `InpHedgeOffsetUnit=0` to deposit-currency money. Confirm enum mappings against the exact source before using another build.
- `InpTrendMA_Method=2` maps to `MODE_SMMA`; `InpTrendTimeframe=5` maps to `PERIOD_M5` in the MT4 timeframe constants.
- The supplied baseline does not include V12 inputs `InpRoundLotsNearest`, `InpUseOrderCloseBy`, `InpStrictMagicMatch`, `InpAltGateMode`, `InpBasketSLBufferDir`, and `InpPostHarvestHoldSec`. Their compiled defaults apply unless explicitly included in the set file.
- The source default `InpVersionStamp="HOKKY_V10.0"` is a persistence compatibility marker. Do not change it casually: a changed stamp while orders are active can cause a version mismatch. Do not enable state purge to bypass that mismatch while positions may remain open.
- `InpMaxTotalLots`, per-book caps, notional caps, basket-loss limits, and DD thresholds are only safety controls if every entry path enforces them using the same account-wide exposure snapshot. Confirm enforcement in source and runtime tests.

## Weaknesses to address and risk mitigations

| Concern | Recommended control | Acceptance evidence |
|---|---|---|
| Martingale/recovery tail risk | Prefer fixed sizing for testing; calculate worst-case cumulative volume for every configured level before an order is sent; enforce order, per-book, account-wide lot, and notional caps centrally. Block the entry if inputs or exposure cannot be validated. | Unit tests for each lot mode and boundary; tests show no order can exceed any cap, including simultaneous books and existing manual/other-EA exposure where policy requires it. |
| Risk checks spread across code paths | One pre-trade gate for initial entries, add-ons, recovery, and re-entry. Require valid quotes, fresh indicators, acceptable spread, adequate margin, active lease, valid account mode, and confirmed protection policy. | Negative tests prove every entry path blocks on each failed precondition. |
| Invalid/stale ATR or ADX | Fail closed for new entries when required data is absent, zero, stale, or insufficient. Do not silently allow both regimes on invalid ADX. Keep position management and protective exits active while entry is blocked. | Missing-history, disconnected-feed, zero-indicator, and stale-data tests. |
| Broker protection is not guaranteed | Verify accepted SL/TP after sending/modifying; handle stop/freeze levels and gaps; retry only safe transient failures with bounded backoff; raise a persistent protection fault and block new exposure if required protection cannot be confirmed. | Simulated rejected modify, freeze-level, requote, partial-close, and disconnect tests; reconciliation confirms actual ticket SL/TP. |
| Account mode / hedging assumption | Detect unsupported account behavior at startup and refuse new trades. Do not infer hedging support solely from a user setting; verify the broker/account configuration and make the requirement visible. | Demo tests on supported account type; explicit startup rejection on unsupported type. |
| Lease race and stale ownership | Treat a lease as coordination, not a security boundary. Use a unique owner identity plus monotonic generation/fencing value; verify ownership immediately before each trade operation; stop all new orders immediately on loss. Choose stale duration with stall/recovery tests rather than an arbitrary small value. | Two-instance contention, terminal pause, crash, restart, and takeover tests; prove no new trade is sent by a stale owner. |
| Persistent-state corruption or crash window | Validate loaded values and schema; fail closed on invalid state; reconcile persisted state against live broker orders on startup and after uncertain trade results. Make transitions idempotent and flush important risk-state changes. | Restart at every send/close/state-write boundary; altered/deleted GV tests; no duplicate orders or reset of an active risk latch. |
| Non-atomic order and state updates | Treat broker order state as authoritative after uncertain API responses; query by exact symbol/magic/ticket/comment policy before retrying. Never blindly resend after timeout. | Timeout-after-acceptance test demonstrates a single order, not a duplicate. |
| Exposure and notional conversion | Use validated broker contract/tick metadata and account-currency conversion. Reject unknown or non-finite values; recalculate open plus proposed exposure across books before entry. Document what “notional” means for each supported symbol. | Broker/symbol test matrix (FX, metals, CFDs as supported); compare calculated values against broker contract specifications. |
| Lease/state Global Variables can be changed locally | Validate ranges and ownership on read; use namespacing to avoid accidental collisions, but do not describe predictable hashes as authentication. Alert and fail closed on unexpected state changes. | Tamper tests for owner, heartbeat, version, DD latch, and recovery values. |
| Trading-hour and quiet-hour ambiguity | Document that `TimeCurrent()` is broker/server time; validate hour inputs; test overnight intervals and DST transitions. Separate entry-hours policy from emergency management and close logic. | Boundary tests at start/end hour, midnight, server-time change, and quiet-hours overlap. |
| Unbounded retry/close failure | Use bounded, error-specific retries and backoff; track close failures per ticket and escalate to persistent operator alert. Continue retrying/monitoring protective exits without opening new exposure. | Inject each relevant trade error and verify the resulting state and alert. |
| Logging is not an immutable audit record | Log request, result/error, ticket, requested and filled lots, quote/context, state transition, and timestamps. Handle file errors explicitly. State that local CSV can be edited and is not tamper-proof. | Log assertions for success, failure, partial execution, restart, and failed file open/write. |
| Backtest/live divergence | Keep tester-specific behavior explicit; test with realistic ticks, variable spread, commissions, swaps, slippage, gaps, and broker constraints. Treat backtest results as research, not a safety guarantee. | Repeatable test reports with EA build, set-file hash, symbol, timeframe, broker conditions, and test data assumptions. |

### Operational risk limits

The current configuration uses `LOT_MULTIPLIER`, multiplier `1.8`, and up to eight global levels. This is a material exposure-escalation risk. Before any run, calculate the complete cumulative lots for the actual per-book level rules and include both engines and existing account positions. Do not assume a `0.01` initial lot makes the basket low risk. A stop-loss, equity latch, or close-all request cannot guarantee execution at its trigger price, especially during a gap or disconnection.

Set an independent account-level loss budget outside the EA as well. Keep the EA on demo until order rejection, close failure, partial execution, restart, and lost-connection handling are observed. Never regard an EA setting as a substitute for broker-side risk limits or supervision.

## Proposed file set

Split only after behavior-parity tests are in place. MQL4 `.mqh` files are compile-time includes; the deliverable remains one compiled `.ex4` EA. Keep public input declarations and enum values in a stable compatibility layer.

```text
.
├── README.md                         # Project overview and links to this plan
├── g.mq4                              # Existing entry point; retain during migration
├── files/
│   └── main/
│       └── README.md                 # This hardening/configuration plan
├── include/
│   └── hokky/
│       ├── HokkyInputs.mqh           # Inputs, enums, validation, compatibility notes
│       ├── HokkyTypes.mqh            # States, order snapshots, result types
│       ├── HokkyMarketContext.mqh    # ATR/ADX/MA, quote freshness, spread, symbol rules
│       ├── HokkyRiskManager.mqh      # Central entry gate, sizing, caps, DD/session limits
│       ├── HokkyOrderManager.mqh     # Send/modify/close, retry policy, reconciliation
│       ├── HokkyPersistence.mqh      # Schema, validation, lease, migration and recovery
│       ├── HokkyLogger.mqh           # Structured journal and error reporting
│       ├── HokkyDashboard.mqh        # Display only; no risk decisions
│       └── HokkyEngines.mqh          # Classic/Pendulum strategy decisions
├── presets/
│   ├── baseline-known.set            # Exact supplied baseline; only after validation
│   └── demo-test.set                 # Deliberately constrained demo test profile
├── tests/
│   ├── README.md                     # Manual/automated test instructions and assumptions
│   ├── test-matrix.md                # Failure injection and broker compatibility matrix
│   └── fixtures/                     # Inputs/expected outcomes, not live credentials
├── docs/
│   ├── risk-controls.md              # Control definitions, limits, and known gaps
│   ├── state-schema.md               # GV key schema, migrations, recovery procedure
│   └── operations.md                 # Install, demo rollout, halt and recovery procedures
└── .github/
    └── workflows/                    # Optional lint/build checks if a compatible toolchain exists
```

Do not create all these files as empty scaffolding. Add each module only when its API, ownership, failure behavior, and test coverage are defined. Avoid duplicated input declarations and avoid include-file side effects during initialization.

## Implementation sequence and done criteria

1. **Baseline and compatibility:** tag/record the current EA, enumerate all public inputs and enum values, record current behavior, and save the exact supplied set separately. Do not change the original source during documentation work.
2. **Input validation:** validate ranges, enum values, periods, hours, lot settings, and finite numeric values at startup. Invalid configuration means no new trades and a clear diagnostic; do not silently clamp risk settings unless the clamp is explicit and logged.
3. **Fail-closed entry gate:** centralize data freshness, quote/spread, lease, account mode, protection, margin, drawdown, and exposure checks. Preserve management of open positions if entries are blocked.
4. **Risk sizing and aggregate caps:** calculate proposed plus current exposure across both engines and apply the strictest cap before `OrderSend`. Prefer flooring to broker lot step rather than rounding up when enforcing a maximum. Reject uncomputable notional.
5. **Execution/reconciliation:** make sends and closes idempotent across timeouts; verify actual broker state after every uncertain result. Verify required SL/TP on the actual order and block new exposure when protection is unresolved.
6. **Persistence and lease hardening:** add schema validation and explicit migration; test takeover and restart. Never purge risk state just to get past a mismatch while relevant positions exist.
7. **Tests before refactor:** cover lot arithmetic, cap boundaries, state transitions, overnight hours, missing data, invalid GV values, simultaneous instances, rejected/partial order operations, disconnects, and restart at uncertain points.
8. **Modular refactor:** extract one module at a time, keeping source-compatible inputs and comparing trade decisions/results against the baseline on fixed test scenarios. Review behavior-changing risk fixes separately from mechanical extraction.
9. **Demo rollout:** run a staged demo, inspect journal versus broker history, rehearse stop/close and recovery procedures, then obtain independent review. There is no claim of profitability or guaranteed maximum loss.

### Release checklist

- [ ] MetaEditor strict compile succeeds with no errors; warnings reviewed.
- [ ] Every public input and enum numeric value is documented and compatibility-checked.
- [ ] Invalid/stale indicators block entries rather than enabling both books.
- [ ] Aggregate caps include both books and proposed order volume.
- [ ] Timeout-after-acceptance does not create duplicate orders.
- [ ] Required broker SL is verified on each actual ticket; unresolved protection blocks entries and alerts.
- [ ] Unsupported account mode fails startup safely.
- [ ] Lease-loss handling stops new trade operations immediately.
- [ ] Restart, GV corruption, version mismatch, and partial-close tests pass.
- [ ] Demo tests cover spread spikes, gaps, stop/freeze restrictions, and disconnection.
- [ ] Set-file values are compared with the compiled inputs; omitted V12 inputs are recorded.
- [ ] Operator has a tested manual stop, close, and recovery process.

## Summary

The best-practice direction is to keep the current EA and its public configuration stable while adding centralized fail-closed checks, account-wide exposure enforcement, broker-state reconciliation, and failure-injection tests. The known set uses multiplier sizing, so its exposure profile deserves special scrutiny. The proposed modular layout is a staged refactor plan; none of its modules should be represented as implemented until code, compilation, and tests demonstrate that fact.
