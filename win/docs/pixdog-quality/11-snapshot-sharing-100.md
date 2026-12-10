# PixDog shared snapshot fields and the 100-player comparison

2026-12-01 · PD-TEC-010/PD-TEC-002 · Windows single-machine loopback

## Implementation and equivalence

Multiple views in the same batch encode the existing `shops` and the optional `activity` only once. Outdoor resource tiles and pending detonations keep the server's original checks: no fog, the character exists, and the player has not entered a shop. Views that pass that check share the batch's pre-encoded value. Other views are computed separately. Verified JSON is embedded with the existing serde_json RawValue feature and is still written in the original key order. A single-view immediate packet still uses direct encoding. A view's private state, input echo, visible characters, and event sequence are still generated from the original fields. [Fill implementation](../../server/src/dev_link.rs#L664) · [Resource authorization check](../../server/src/slice.rs#L2704)

Two equivalence regressions compare the direct output and the reused output byte for byte. The real cases include fog and no fog, selection inside and outside a shop, an invisible character, activity present or absent, a different balance and input echo on each end, and full snapshots and deltas. Boundary fixtures cover a bad root node, a single-key replacement of the original array, and keeping the original field when there is no new activity. [Equivalence tests](../../server/src/dev_link.rs)

## 100-player comparison on the same client

Both rounds used the same load binary. 100 headless movement clients ran for 15 seconds each, with a 12 ms connect ramp, the fixed 100×100 map, spread spawns, no bots, and a 24-second server limit. The server ran direct encoding first and the same-batch reuse build second, each on its own actively assigned loopback port and temporary save. Both groups completed 1,439 server ticks, and both ending checkpoints had 100 players. Raw logs and both binary SHA-256 values are archived with the samples. [Reproduction tool](../../tools/run_capacity_sample.py)

- **Direct encoding, port 49947.** 100 players entered, sent actions, and each had an exact echo. Cumulative time with everyone present was 9.531 seconds. 10,822/10,888 exact echoes. P50/P95/P99/max 41/63/148/173 ms. 2 short read waits, 0 transport terminations, 0 invalid frames. 492 periodic samples, 39,066 views, 44 periodic full-queue notices. Clients recorded 3 view-sequence gaps. [Structured evidence](evidence/stamp-100-original/summary.json) · [Client log](evidence/stamp-100-original/load.txt) · [Server log](evidence/stamp-100-original/server.txt)
- **Same-batch reuse, port 50135.** 100 players entered, sent actions, and each had an exact echo. Cumulative full house was 9.775 seconds. 10,917/10,951 exact echoes. P50/P95/P99/max 41/63/127/212 ms. 0 transport terminations, 0 invalid frames. 529 periodic samples, 41,502 views, 66 periodic full-queue notices. Clients recorded 1 view-sequence gap. [Structured evidence](evidence/stamp-100-shared/summary.json) · [Client log](evidence/stamp-100-shared/load.txt) · [Server log](evidence/stamp-100-shared/server.txt)

## Server time

- **Per-view fill.** P50 fell from 4.1733 ms to 1.0187 ms, about 75.6%. P99 fell from 8.4941 ms to 4.3913 ms, about 48.3%. Maximum 8.9047 ms → 5.1690 ms.
- **Publish and the whole loop.** Publish P99 was 33.7118 ms → 34.5369 ms. Periodic enqueue P99 was 0.2769 ms on both rounds. Whole-loop P99 was 41.9381 ms → 38.2411 ms. Loops over 16.67 ms were 226 → 235. Simulation P99 was 0.2881 ms → 0.2711 ms. Simulation over the limit was 0 in both cases.
- **What this explains.** Each group is one round. Periodic snapshot counts, full-queue counts, and the echo tail all move with concurrent scheduling. The evidence supports reporting the one-shot fill-time comparison and the whole loop separately. The current scope times periodic publish and fill. Activity advancement, immediate command replies, client decode, and frame rendering have other measurement boundaries. [Timing scope](09-distribution-baseline.md)

## Reproduction and the next tier

Put the two Release copies of `dev-server.exe` with the same `load-client.exe` into two temporary directories, create new output paths, and run them in order. Orchestration keeps every session on local loopback and creates a fresh temporary save.

```powershell
python win/tools/run_capacity_sample.py --bin-dir $directBuild --output win/run/stamp-direct --clients 100 --mode move --seconds 15 --stagger-ms 12 --spawn-layout spread --distribution-metrics
python win/tools/run_capacity_sample.py --bin-dir $sharedBuild --output win/run/stamp-shared --clients 100 --mode move --seconds 15 --stagger-ms 12 --spawn-layout spread --distribution-metrics
```

Whole-loop P99 at 100 players is still over the design budget. The 200-player and 500-player network tiers were not run. The next round should first add four samples to periodic publish: terrain and dynamic interest input, each view's set, the delta, and core JSON. Combine that with the terrain path every sixth tick and the movement path to locate tail latency. The prepared 200 parameters stay with wave 10. Formal capacity still has to be finished under sustained fire, mixed slow readers, and two rendered tiers. [Wave 10 distribution baseline and the 200 parameters](10-distribution-100.md) · [Original acceptance bar](04-world-flow-technical.md#pd-tec-010--activity-replication-view-distribution-and-slow-connection-backpressure)
