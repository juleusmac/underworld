# 1929 GAME ST. — THE UNDERWORLD

Clean Godot 4.7.2 foundation for **1929 GAME ST.** (world identity: **THE UNDERWORLD**), an authoritative-server online open-world RPGMMO launching with **2 official shards** (100 players/shard target, each hosting both **Oakland** and **Chicago**) backed by a centralized **Authentication and Persistence Gateway** (single-writer SQLite) and low-spec Compatibility renderer support.

## Environment

- **Engine:** Godot `4.7.2.stable` (Compatibility renderer: `gl_compatibility`)
- **Project Root:** `C:\Users\shatt\OneDrive\Desktop\1929_game_st_phase1`

## Directory Structure

- `scenes/boot/` — Minimal bootstrap entry scene (`main.tscn`)
- `scenes/ui/` — Client UI scenes (auth, character creation, HUD) *(reserved)*
- `scenes/world/` — Launch city and interior scenes (Oakland, Chicago) *(reserved)*
- `scripts/autoload/` — Minimal global runtime services *(reserved)*
- `scripts/client/` — Client presentation, input, and camera controllers *(reserved)*
- `scripts/server/` — Authoritative shard loop, RPC validation, and persistence adapters *(reserved)*
- `scripts/shared/` — Shared protocol contracts, schemas, and deterministic rules *(reserved)*
- `scripts/systems/` — Domain systems (careers, missions, side hustles, Influence Engine, NPCs, economy, city progression) *(reserved)*
- `data/` — Declarative game and city definitions *(reserved)*
- `assets/` — Low-spec friendly art, fonts, audio, and themes *(reserved)*
- `addons/` — External extensions/plugins *(reserved)*
- `tests/` — Automated headless tests *(reserved)*
- `tools/` — Validation and developer scripts
- `docs/` — Architecture and design preservation records

## Headless Validation

Run from PowerShell:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\validate_headless.ps1
```

## Development Workflow

1. Inspect
2. Plan
3. Implement
4. Run Godot validation
5. Run relevant tests
6. Report results
7. Obtain approval before moving to the next major milestone
