# PixDog core principle: Client-Trusted Architecture

**This is the most important architectural principle of PixDog.** It is a core design rule, not an optional optimisation. Every developer and every AI coding agent must read it before changing code. Every new feature, system, refactor and technical decision must be checked against it.

## The principle

The client handles as much game logic and computation as it reasonably can. The server is kept as light as possible. Do not move processing to the server, and do not give the server responsibility for work the client can do.

Why: a low server workload means low resource use, and it keeps PixDog scalable as the number of concurrent players grows.

## What this means in practice

**The client computes and decides.** For player-controlled gameplay, including a structure a player is controlling, the client owns:
- movement and movement collisions
- aiming and the shot origin and direction (including each shotgun pellet's direction)
- projectile flight and collision on the shooter's side, occlusion and range checks
- melee targets, hits and damage

The client then reports the results.

**The server applies and relays.** It applies the reported results to shared state in order, broadcasts them, and keeps only what is inherently shared or autonomous:
- spawning and life state
- ammunition and cooldowns
- shops, drops and resource regeneration
- world persistence
- autonomous simulation (Bots, automatic turrets)
- protocol format and message-size validation

**No re-adjudication.** The server does not re-check hits against its own geometry or old snapshots. It does not recompute spread, trajectories or collisions the client has already decided. It does not add anti-cheat or plausibility checks. The current decision is no server-side validation of player shots or poses.

## Rules for every change

1. **Default to the client.** Before adding any server-side processing or validation, write down why the client cannot reasonably do it, and what it costs the server per player per tick.
2. **New server work needs a reason on record.** Put the justification and the load estimate in the milestone record and in the PR or commit description. "It is more secure" or "it is simpler" is not enough on its own.
3. **Moving work toward the client is welcome. Moving work toward the server is the exception.** If you find server code doing something the client already knows, such as re-deriving a direction the client could send, prefer moving it to the client.
4. **Keep protocol changes consistent.** Any change to what the client reports goes to `win/shared/`, the server and the client together.
5. **Review before architectural changes.** Re-read this document and state in your plan how the change keeps to it.

## Where this principle is linked

- `win/README.md` (top)
- `win/docs/00-WORKSPACE-AND-AI-RULES.txt` (first rule)
- `win/docs/01-TARGET-ARCHITECTURE.txt` (first section)
- `.cursor/rules/dev-conventions.mdc` (always applied)
- `win/CLAUDE.md` and `win/AGENTS.md` (loaded automatically by coding agents)

Keep these links when you edit or reorganise documentation. Every new developer and agent must be able to find this principle from any entry point.
