# POLICE PERCEPTION & SCANNER — IMPLEMENTATION BREAKDOWN (provisional)

## 1. Dependencies

| System | Direction | Notes |
|--------|-----------|-------|
| `PoliceHeatManager` | In/Out | Heat ↔ perception linkage; heat increases on witnessed crimes |
| `PoliceAIController` | Out | Receives detection events, dispatches orders |
| `VehicleCustomization` | In | Scanner installation validation (ownership check) |
| `AudioSystem` | Out | Scanner radio audio, vehicle interior bus |
| `SpatialGrid` | In/Out | 200m grid for officer/entity bucketing |
| `SoundPropagation` | In | Sound events → officer hearing |
| `Gateway/Persistence` | Out | OfficerMemory, ScannerInstallation, DispatchQueue |
| `NpcWorldState` | In | Officer positions, schedules, states |

## 2. Scripts to Create/Modify

### New server scripts
- `scripts/server/police/PolicePerceptionManager.gd` — spatial grid, detection loops, tick rates
- `scripts/server/police/PoliceDispatchManager.gd` — incident queue, prioritization, unit assignment
- `scripts/server/police/OfficerMemory.gd` — witness descriptions, TTL, correction, conflict resolution
- `scripts/server/police/PoliceScannerManager.gd` — installation validation, persistence, audio broadcasts
- `scripts/server/police/PoliceArrestValidator.gd` — evidence thresholds, arrest/detain/pursuit logic

### New shared scripts
- `scripts/shared/police/PoliceTypes.gd` — enums, data classes, config structs

### Modify existing
- `PoliceAIController.gd` — integrate perception events, replace proximity checks
- `PoliceHeatManager.gd` — heat increases on witnessed crimes
- `VehicleCustomization.gd` — scanner installation ownership check

## 3. Server Responsibilities

| Responsibility | Module | Authority |
|----------------|--------|-----------|
| Spatial grid maintenance | PerceptionManager | Server only |
| Visual detection (LOS/FOV) | PerceptionManager | Server only |
| Auditory detection (sound propagation) | PerceptionManager | Server only |
| Witness memory lifecycle | OfficerMemory | Server only |
| Description correction/invalidation | OfficerMemory | Server only |
| Dispatch queue & unit assignment | DispatchManager | Server only |
| Arrest/detain/pursuit validation | ArrestValidator | Server only |
| Scanner install/removal validation | ScannerManager | Server only |
| Scanner audio broadcast | ScannerManager + AudioSystem | Server only |
| Persistence (memory, scanner, dispatch) | Gateway | Server only |

## 4. Testing Requirements

| Test | Type | Success Criteria |
|------|------|------------------|
| Two officers witness same crime | Integration | Both record description; both can act |
| Officer hears gunshot, no visual | Integration | Investigates source; no auto-ID |
| Suspect flees visual range | Integration | Officers search last-known; no tracking |
| Scanner install owned vehicle | Unit | Success; persists after restart |
| Scanner install stolen vehicle | Unit | Rejected; no installation |
| Dispatch assigns nearest unit | Integration | Correct unit assigned; broadcast received |
| Cross-officer description conflict | Integration | Both marked conflicted; confidence reduced |
| 100-player load | Performance | ≤2ms frame, ≤50MB mem, ≤50KB/s/player |
| Arrest threshold enforcement | Unit | 70% detain, 90% arrest, no auditory-only |
| Description decay over time | Unit | Confidence decays per TTL/curve |

## 5. Implementation Milestones

| Milestone | Scope | Depends on |
|-----------|-------|------------|
| M1: Spatial grid + detection loops | PerceptionManager core | — |
| M2: Witness memory + descriptions | OfficerMemory | M1 |
| M3: Dispatch + unit assignment | DispatchManager | M2 |
| M4: Arrest/detain/pursuit logic | ArrestValidator | M3 |
| M5: Scanner install + persistence | ScannerManager | VehicleCustomization |
| M6: Scanner audio integration | ScannerManager + AudioSystem | M5 |
| M7: Integration + multiplayer test | Full system | M1–M6 |
| M8: Performance tuning | All | M7 |
| M9: Owner review + approval | Documentation | M8 |

## 6. Configurable Values (all require owner approval)

All thresholds, rates, TTLs, weights, and limits from the technical specification are exposed as `ConfigFile` entries or `ProjectSettings` with proposed defaults. No hardcoded values.

## 7. Rollback Strategy

- Each milestone behind feature flag (`police_perception_enabled`, `police_scanner_enabled`).
- Feature flags default OFF in production.
- Can disable individual modules without affecting others.
- Database migrations additive only (new tables: `officer_memory`, `scanner_installation`, `dispatch_queue`).

## 8. Decisions Requiring Owner Approval

1. All proposed defaults (TTL, thresholds, rates, priorities).
2. Spatial grid cell size (200m proposed).
3. Tick rate ranges and defaults.
3. Arrest confidence thresholds (70%/90%).
4. Dispatch reassignment timeout (30s).
5. Scanner signal falloff distance.
6. Performance target thresholds.

No runtime implementation started. Documentation only. Awaiting owner approval to begin M1.
(End of file)
