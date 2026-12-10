# PixDog batch distribution and the 100-player retest

2026-12-01 · PD-TEC-010/PD-TEC-002 · Windows single-machine loopback

Implementation of the shared fields in the same batch, the byte-for-byte equivalence check, and the later 100-player comparison are in [shared-field reuse appendix](11-snapshot-sharing-100.md).

## Implementation

- **Batch distribution.** Multiple views share a recipient-queue index built by identity. Each identity's queue is still processed in the original registration order, and each send is still attempted in the existing broadcast order. A full queue still returns the original full-resync notice. A disconnected queue is still ignored by the existing path. An immediate reply for a single view still matches every connection for that identity directly. Regression covers two connections for the same identity, order, the full-queue notice, an absent identity, and a disconnected queue. [Distribution implementation](../../server/src/dev_link.rs)
- **Windows load reads.** Winsock 997 enters a bounded wait only on the read side and keeps a partial frame that was already received. New load actions are not written during the wait. Reading continues after data arrives. No progress for 250 ms is recorded as a timeout. A connection reset terminates immediately. Two fixtures cover recovery after a partial frame, the wait cap, and a real reset. [Load reads](../../server/src/bin/load_client.rs) · [Winsock error definitions](https://learn.microsoft.com/en-us/windows/win32/winsock/windows-sockets-error-codes-2)
- **Stage timing.** `--distribution-metrics` records periodic publish, per-view fill, and batch enqueue time while receiving connections exist. It prints P50/P99/max, the view entry count, and the count of periodic full-queue notices. The whole loop keeps the existing timing boundary. Enqueue statistics are taken independently outside the lock. A single command's immediate acknowledgment, real socket writes, activity advancement, and client rendering need their own samples. [Isolated orchestration](../../tools/run_capacity_sample.py) · [Previous timing boundary](09-distribution-baseline.md)

## Measured results

Both rounds were 100 headless movement clients on the fixed 100×100 development map, with no bots and spread spawns. Each worker had 15 seconds. The connect ramp was 12 ms. The server limit was 24 seconds. Both rounds used the same load client and sampling code. Linear lookup ran first, then the batch index. Both rounds had 100 identities enter, write actions, and receive at least one exact echo. The server wrote a checkpoint of 1,439 ticks and 100 players in both cases. The test ran on an independent loopback port, a temporary save, and a Release binary.

- **Linear lookup, port 65469.** Simultaneous-presence peak 100. Cumulative full-house overlap 9.707 seconds. 10,884/10,922 exact echoes. P50/P95/P99/max 41/64/149/213 ms. 3 native read waits, 0 transport terminations. Clients received 267,167,957 body bytes. 525 periodic samples sent 41,027 views, with 56 full-queue notices. [Structured evidence](evidence/distribution-100-linear/summary.json) · [Client record](evidence/distribution-100-linear/load.txt) · [Server record](evidence/distribution-100-linear/server.txt)
- **Batch index, port 49209.** Simultaneous-presence peak 100. Cumulative full-house overlap 9.506 seconds. 10,831/10,867 exact echoes. P50/P95/P99/max 41/63/84/171 ms. 1 native read wait, 0 transport terminations. Clients received 253,307,742 body bytes. 494 periodic samples sent 38,907 views, with 48 full-queue notices. [Structured evidence](evidence/distribution-100-indexed/summary.json) · [Client record](evidence/distribution-100-indexed/load.txt) · [Server record](evidence/distribution-100-indexed/server.txt)

Workers that saw 997 in both samples ran until the original planned limit. The 100-player overlap comes from presence intervals each client observed on its own. The duration includes packet-scheduling effects at both ends. Stage sample counts differ. Exact-echo and full-queue differences in a single round still need a repeated comparison.

## Server time

- **Periodic enqueue.** From linear to indexed, P50 fell from 85.3 to 74.7 μs and P99 from 263.9 to 200.2 μs, about 12% and 24% on this round. The maximum rose from 348.1 to 459.4 μs.
- **Periodic publish and fill.** Publish P99 was 32.269/34.218 ms. Fill P99 was 8.741/8.489 ms. Whole-loop P99 was 42.214 ms on the indexed round and 39.886 ms on the linear round. Loops over 16.67 ms were 219/1,439 and 238/1,439. Pure simulation P99 was 0.2515/0.2479 ms, and neither round had a simulation step over budget. This round's index gain is concentrated in enqueue. Publish is still the stage to locate first.
- **Isolated enqueue measurement.** The same in-process queues of capacity 1 alternated the two lookups. Each side took 200 batches of 4 KiB messages and checked one copy per queue. For 100 recipients, linear/indexed P50 was 39.2/10.4 μs and P99 was 98.5/60.5 μs. For 200 recipients, P50 was 133.1/26.1 μs and P99 was 262.1/151.0 μs. That measurement covers only recipient lookup and enqueue. [Raw timing](evidence/distribution-recipient-bench.txt)

## Reproduction and the next bar

On the same Windows host, prepare a linear baseline and the current indexed binary that both include the same stage sampling, and place each with the same `load-client.exe` in two directories. Create a new output directory for each group and run the orchestration in order. Temporary ports, process duration, binary SHA-256, and each stage are included in the structured evidence.

```powershell
python win/tools/run_capacity_sample.py --bin-dir $linearBuild --output win/run/distribution-linear --clients 100 --mode move --seconds 15 --stagger-ms 12 --spawn-layout spread --distribution-metrics
python win/tools/run_capacity_sample.py --bin-dir $indexedBuild --output win/run/distribution-indexed --clients 100 --mode move --seconds 15 --stagger-ms 12 --spawn-layout spread --distribution-metrics
cargo test --release --locked --offline --manifest-path win/server/Cargo.toml --lib dev_link::tests::measure_batch_recipient_lookup -- --ignored --exact --nocapture
```

The next in-module test should split `publish` into movement and terrain input updates, each view's visible set, the delta, and core encoding, then fill in data by the same-match full-snapshot share and queue congestion. The 200 real-worker tier should continue on a dedicated environment. The two local 100-player rounds were already over budget and still had full send queues. The prepared 200 tier is `--clients 200 --mode move --seconds 16 --stagger-ms 20 --spawn-layout spread --distribution-metrics`. This round completed a short 100-player period online together and the send diagnosis. Formal capacity still needs sustained fire, slow readers, and rendered clients. [Original capacity acceptance](04-world-flow-technical.md#pd-tec-002--a-valid-capacity-trial-with-500-actual-participants)

## Next check for the per-view fill

Each view currently parses the core JSON once, writes shared and private fields, and encodes again. A low-risk trial can convert the same batch's `shops` and optional `ActivityView` once, then write them into each view under the existing field rules. Cloning `Value` keeps the deep-copy cost. Measure conversion, clone, and final encoding separately. A single-view command reply can keep the current direct path. [Fill path](../../server/src/dev_link.rs#L661)

Resource tiles and pending detonations are shared only among observers for whom the existing `show_world_without_fog` returns true. The condition is no fog, the identity exists, and the player is outside a shop. It also covers the outdoor selection phase. Other views still compute server line of sight separately. Keep each character's private shop interaction, loot box, input acknowledgment, inventory, and owned projectiles. Fill in only characters the original view already contained. `cells` on the source view are tile ids. After the fill they are an object array, and the single-key replacement should continue. [Resource visibility rule](../../server/src/slice.rs#L2704) · [Core view fields](../../server/src/interest.rs#L399)

The snapshot fixture compares decoded values of the current output and the proposed optimized output from the same batch of inputs. It covers fog occlusion, indoor and outdoor, a player who is selecting, activity present or absent, private player receipts, and full-to-delta. It also times core parse, shared-field conversion, and final encoding. The 100-player retest keeps the same client, map, and sampling settings.
