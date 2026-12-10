# PixDog: instructions for AI coding agents

## Core principle (read first, applies to every change)

PixDog uses **Client-Trusted Architecture**. The client does as much game logic and computation as it reasonably can. The server applies reported results, maintains shared state, and runs only autonomous or inherently shared systems.

Do not add server-side processing or validation without first:
- weighing its server-load cost
- checking whether the client can do the work instead
- recording that justification

Full rules: `docs/CORE-PRINCIPLE-CLIENT-TRUSTED-ARCHITECTURE.md`. Review it before any architectural change, and state in your plan how the change keeps to it.

## Then read

1. `README.md`
2. `docs/00-WORKSPACE-AND-AI-RULES.txt`
3. `docs/01-TARGET-ARCHITECTURE.txt`
