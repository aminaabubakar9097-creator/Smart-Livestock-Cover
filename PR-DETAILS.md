Title: Add NDVI oracle and THI trigger contracts

Summary
- Introduces two independent Clarity contracts for Smart-Livestock-Cover.
- No traits or cross-contract calls; pure parameterized logic with strict input validation.

Contracts
1) ndvi-oracle
   - Submit scaled NDVI readings per day.
   - Validates within [min,max] bounds; sets drought flag if <= threshold.
   - Admin can set bounds/threshold and pause submissions.
   - Read-only helpers: get-day, is-drought-day, get-last-day, get-summary, get-config.

2) heat-stress-trigger
   - Submit THI readings per day.
   - Maintains consecutive hot-day streaks; opens a trigger window when streak >= min-duration.
   - Admin can set bounds, threshold, duration and pause submissions.
   - Read-only helpers: get-day, get-streak, is-triggered, get-last-trigger, get-summary, get-config.

Usage notes
- Days are uint identifiers (e.g., ordinal/POSIX day). Readings use fixed-point scaling (e.g., THI*100, NDVI*10_000).
- Admin is unset until first configured via set-admin; thereafter only admin may update parameters or pause.
- Contracts avoid recursion and external calls for determinism and auditability.

Checks
- clarinet check passes locally for both contracts.

Follow-ups
- Add property-based tests for edge cases (duplicate days, boundary values, streak resets).
- Integrate off-chain pipelines to submit canonical NDVI/THI feeds.