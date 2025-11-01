# Smart-Livestock-Cover

Parametric insurance for livestock using pasture NDVI and temperature stress indices.

Overview
- NDVI Oracle: Stores pasture NDVI observations on-chain and exposes simple drought anomaly calculations (rolling average vs. baseline) without external calls.
- Heat Stress Trigger: Tracks Temperature-Humidity Index (THI) submissions and opens payout windows when thresholds are exceeded.

Key ideas
- Pure Clarity, no cross-contract calls or traits.
- Deterministic anomaly detection: submit observations, compute scores, and record events.
- Policy-neutral: contracts focus on data and trigger signals; payout logic can be off-chain or in higher-level flows.

Modules
1) ndvi-oracle
   - Submit NDVI observations keyed by day (uint). Values are scaled integers (e.g., NDVI*10_000).
   - Maintains rolling stats and exposes drought flags based on configured thresholds.
   - Admin-configurable bounds to reject outliers and pause submissions.

2) heat-stress-trigger
   - Accept THI readings keyed by day.
   - When THI crosses configured thresholds for configured durations, a trigger flag is opened for that day.
   - Maintains per-day aggregate stats and exposes the latest trigger epoch.

Data model (simplified)
- Days are uint (e.g., POSIX day or ordinal). Submitters decide the calendar; consistency is their responsibility.
- Readings are uint scaled integers to avoid floats.

Workflows
- NDVI
  1. Admin sets limits (min/max, anomaly threshold).
  2. Anyone submits NDVI for a day.
  3. Consumers query anomaly flags/rolling averages.

- Heat Stress
  1. Admin sets THI threshold and min-duration.
  2. Anyone submits THI for a day.
  3. Contract updates counters and marks trigger windows when criteria are met.

Security and assumptions
- No privileged transfers; admin only affects parameters and pause state.
- All inputs validated against configured ranges.
- No oracle integrations or off-chain verifications here.

Development
- Build and check: `clarinet check`
- Add new contracts: `clarinet contract new <name>`
- Tests scaffolded by Clarinet under `tests/`.

License
- MIT