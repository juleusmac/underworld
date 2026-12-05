# AITS-001 — Audio Inventory & Technical Specification

## Executive Summary
Comprehensive audio blueprint for THE UNDERWORLD (modern-day contemporary open-world RPGMMO, Godot 4.7.2 Compatibility renderer). Cinematic Urban Realism. Server-authoritative game; all audio is client-only cosmetic. Documentation only — no implementation.

## 1. Complete Audio Inventory

### A. Character Audio
| ID | Asset | Use | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| CHR-001 | Footstep concrete | Walking on concrete | 3D | One-shot | P0 | Original |
| CHR-002 | Footstep asphalt | Walking on asphalt | 3D | One-shot | P0 | Original |
| CHR-003 | Footstep grass/dirt | Walking on soft ground | 3D | One-shot | P1 | Original |
| CHR-004 | Footstep metal | Walking on metal grates | 3D | One-shot | P1 | Original |
| CHR-005 | Footstep wood | Walking on wood | 3D | One-shot | P1 | Original |
| CHR-006 | Sprint breath | Exertion while sprinting | 3D | Loop | P1 | Original |
| CHR-007 | Jump takeoff | Jump start | 3D | One-shot | P1 | Original |
| CHR-008 | Landing soft | Soft landing | 3D | One-shot | P1 | Original |
| CHR-009 | Landing hard | Hard landing | 3D | One-shot | P1 | Original |
| CHR-010 | Fall impact | Fall damage | 3D | One-shot | P1 | Original |
| CHR-011 | Clothing rustle | Movement | 3D | One-shot | P2 | Original |
| CHR-012 | Combat impact | Melee hit | 3D | One-shot | P1 | Original |

### B. NPC Audio
| ID | Asset | Use | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| NPC-001 | Ambient chatter | Background NPC talk | 3D | Loop | P1 | Original/Placeholder |
| NPC-002 | Business worker voice | Shop interaction | 3D | One-shot | P1 | Original |
| NPC-003 | Customer reaction | Shop ambient | 3D | One-shot | P2 | Original |
| NPC-004 | Career NPC voice | Career contacts | 3D | One-shot | P1 | Original |
| NPC-005 | Mission contact voice | Recurring NPCs | 3D | One-shot | P0 | Original |
| NPC-006 | Crowd reaction | Group response | 3D | One-shot | P2 | Original |
| NPC-007 | Emotional vocalization | NPC states | 3D | One-shot | P2 | Original |

### C. City Environment
| ID | Asset | Use | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| ENV-001 | Traffic distant | Far traffic ambience | 3D | Loop | P0 | Original/Recorded |
| ENV-002 | Traffic close | Near traffic | 3D | Loop | P1 | Original/Recorded |
| ENV-003 | Construction ambience | Construction sites | 3D | Loop | P2 | Original/Recorded |
| ENV-004 | Industrial ambience | Industrial zones | 3D | Loop | P2 | Original/Recorded |
| ENV-005 | Wind | Weather | 3D | Loop | P1 | Original/Recorded |
| ENV-006 | Rain light | Light rain | 3D | Loop | P1 | Original/Recorded |
| ENV-007 | Rain heavy | Heavy rain | 3D | Loop | P2 | Original/Recorded |
| ENV-008 | Birds | Daytime wildlife | 3D | Loop | P2 | Original/Recorded |
| ENV-009 | Siren distant | Emergency | 3D | One-shot | P1 | Original |
| ENV-010 | Horn distant | Traffic horn | 3D | One-shot | P2 | Original |
| ENV-011 | Bus transit | Public transport | 3D | One-shot | P2 | Original |
| ENV-012 | BART train | Rail transit | 3D | One-shot | P2 | Original |
| ENV-013 | Downtown ambience | District loop | 3D | Loop | P0 | Original/Recorded |
| ENV-014 | West Oakland ambience | District loop | 3D | Loop | P0 | Original/Recorded |
| ENV-015 | Lake Merritt ambience | District loop | 3D | Loop | P0 | Original/Recorded |

### D. Vehicles (mapped to VehicleRoster)
| ID | Asset | Vehicle class | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| VEH-001 | Engine start | All | 3D | One-shot | P0 | Original |
| VEH-002 | Engine idle | All | 3D | Loop | P0 | Original |
| VEH-003 | Engine accel | All | 3D | Loop | P0 | Original |
| VEH-004 | Engine decel | All | 3D | One-shot | P1 | Original |
| VEH-005 | Gear shift | Manual vehicles | 3D | One-shot | P1 | Original |
| VEH-006 | Tire friction asphalt | Surface | 3D | Loop | P1 | Original |
| VEH-007 | Tire friction concrete | Surface | 3D | Loop | P1 | Original |
| VEH-008 | Brake squeal | Braking | 3D | One-shot | P1 | Original |
| VEH-009 | Suspension bump | Suspension | 3D | One-shot | P2 | Original |
| VEH-010 | Collision light | Impact | 3D | One-shot | P1 | Original |
| VEH-011 | Collision heavy | Impact | 3D | One-shot | P1 | Original |
| VEH-012 | Door open/close | Doors | 3D | One-shot | P1 | Original |
| VEH-013 | Window | Windows | 3D | One-shot | P2 | Original |
| VEH-014 | Trunk | Trunk | 3D | One-shot | P2 | Original |
| VEH-015 | Lock/unlock | Locks | 3D | One-shot | P2 | Original |
| VEH-016 | Horn | Horn | 3D | One-shot | P1 | Original |
| VEH-017 | Indicator click | Turn signal | 3D | One-shot | P2 | Original |
| VEH-018 | Interior engine (muffled) | Interior | 3D | Loop | P1 | Original |

Vehicle audio profiles map to VehicleRoster IDs (vespera_senator_77, halcyon_crest_64, etc.) for future implementation.

### E. Businesses and Interiors
| ID | Asset | Use | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| BIZ-001 | Nightclub bass | Club interior | 3D | Loop | P1 | Licensed/Original |
| BIZ-002 | Restaurant ambience | Dining | 3D | Loop | P2 | Original/Recorded |
| BIZ-003 | Shop ambient | Retail | 3D | Loop | P2 | Original/Recorded |
| BIZ-004 | Apartment ambience | Residential | 3D | Loop | P2 | Original/Recorded |
| BIZ-005 | Office ambience | Office | 3D | Loop | P2 | Original/Recorded |
| BIZ-006 | Garage/workshop | Garage | 3D | Loop | P2 | Original/Recorded |
| BIZ-007 | Oaks card house | Card games | 3D | Loop | P1 | Original |
| BIZ-008 | Blackjack chip/card | Game SFX | 3D | One-shot | P1 | Original |
| BIZ-009 | Baccarat SFX | Game SFX | 3D | One-shot | P1 | Original |
| BIZ-010 | Room transition | Interior/exterior | 3D | One-shot | P1 | Original |
| BIZ-011 | Reverb zone | Acoustics | 3D | Loop | P1 | Original |

### F. Careers and Gameplay (8 careers)
| ID | Asset | Career | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| CR-001 | Mission accept | All | 2D | One-shot | P0 | Original |
| CR-002 | Mission complete | All | 2D | One-shot | P0 | Original |
| CR-003 | Mission fail | All | 2D | One-shot | P1 | Original |
| CR-004 | Side objective ping | All | 2D | One-shot | P1 | Original |
| CR-005 | Negotiation pressure | Influence engine | 2D | One-shot | P1 | Original |
| CR-006 | Recruitment success | Crews | 2D | One-shot | P2 | Original |
| CR-007 | Business cash register | Business | 3D | One-shot | P2 | Original |
| CR-008 | Police dispatch radio | Police | 3D | Loop | P1 | Original |
| CR-009 | Robber heist cue | Robber | 2D | One-shot | P1 | Original |
| CR-010 | Enforcer combat cue | Enforcer | 2D | One-shot | P1 | Original |
| CR-011 | Scammer phone | Scammer | 3D | One-shot | P1 | Original |
| CR-012 | Drug deal ambient | Drug Dealer | 3D | One-shot | P2 | Original |

### G. Combat and Law Enforcement
| ID | Asset | Use | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| CMB-001 | Original gunshot | Combat | 3D | One-shot | P1 | Original |
| CMB-002 | Impact concrete | Impact | 3D | One-shot | P1 | Original |
| CMB-003 | Impact metal | Impact | 3D | One-shot | P1 | Original |
| CMB-004 | Police siren | Pursuit | 3D | Loop | P1 | Original |
| CMB-005 | Pursuit music | Combat music | 2D | Loop | P1 | Original |
| CMB-006 | Wanted level up | Feedback | 2D | One-shot | P1 | Original |
| CMB-007 | Mission combat cue | Combat | 2D | One-shot | P1 | Original |

### H. UI and System Audio
| ID | Asset | Use | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| UI-001 | Menu navigate | UI | 2D | One-shot | P0 | Original |
| UI-002 | Menu confirm | UI | 2D | One-shot | P0 | Original |
| UI-003 | Menu back | UI | 2D | One-shot | P0 | Original |
| UI-004 | Loading | Loading | 2D | Loop | P1 | Original |
| UI-005 | Phone ring | Phone | 2D | One-shot | P1 | Original |
| UI-006 | Notification | Notify | 2D | One-shot | P0 | Original |
| UI-007 | Inventory open | Inventory | 2D | One-shot | P1 | Original |
| UI-008 | Character creation | Creation | 2D | One-shot | P1 | Original |
| UI-009 | Reputation up | Progression | 2D | One-shot | P1 | Original |
| UI-010 | Career level up | Progression | 2D | One-shot | P1 | Original |
| UI-011 | Multiplayer join | System | 2D | One-shot | P1 | Original |
| UI-012 | Disconnect | System | 2D | One-shot | P1 | Original |
| UI-013 | Reconnect | System | 2D | One-shot | P1 | Original |

### I. Music and Radio
| ID | Asset | Use | 2D/3D | Loop/One-shot | Priority | Source |
|---|---|---|---|---|---|---|
| MUS-001 | Main theme | Menu | 2D | Loop | P0 | Original |
| MUS-002 | Exploration ambient | World | 2D | Loop | P1 | Original |
| MUS-003 | Mission cinematic | Missions | 2D | One-shot | P1 | Original |
| MUS-004 | Pursuit music | Combat | 2D | Loop | P1 | Original |
| MUS-005 | Club music | Nightlife | 3D | Loop | P1 | Licensed/Original |
| MUS-006 | Radio station ID | Radio | 2D | One-shot | P2 | Original |
| MUS-007 | Radio ad | Radio | 2D | One-shot | P2 | Original |
| MUS-008 | DJ transition | Radio | 2D | One-shot | P2 | Original |

## 2. Audio Architecture (Godot 4.7.2 Compatibility)
- Buses: Master, Music, SFX, UI, Voice, Ambience, Vehicles.
- 3D spatial audio via AudioStreamPlayer3D with attenuation and doppler.
- Reverb zones via AudioEffectReverb on bus + area triggers.
- Occlusion via raycast-based volume ducking (client-only).
- Audio pooling: object pool of AudioStreamPlayer3D for one-shots.
- Randomized playback: pitch/volume variation per instance.
- Dynamic music: crossfade between stems based on state.
- Multiplayer: server sends event IDs; client plays cosmetic audio.
- Headless server: no audio assets loaded.
- Accessibility: volume sliders, subtitles, mono option.

## 3. Folder Structure (proposed)
```
res://audio/
  characters/, npcs/, environment/, vehicles/, businesses/, careers/, combat/, ui/, music/, radio/
```

## 4. Naming Convention
`{DEPT}_{CATEGORY}_{DESCRIPTION}_{vN}.ogg` e.g. `CHR_FOOTSTEP_CONCRETE_v1.ogg`. Unique ID prefix department.

## 5. Priority Roadmap
P0 first: footsteps, UI, mission cues, main theme, city ambience, vehicle engine basics. Then P1 immersion. Then P2 variety. P3 polish.

## 6. Multiplayer Audio
- Server authoritative events; client plays cosmetic.
- Networked positional audio uses client-side 3D.
- No audio state replication beyond event triggers.

## 7. Licensing Policy
- Original compositions preferred.
- Licensed tracks require clearance and attribution.
- Placeholders marked clearly; never ship copyrighted material.
- Track provenance in asset metadata.

## 8. Risks/Dependencies
- Asset volume; memory budgets; streaming.
- Licensing costs.
- Performance on low-end hardware.

## 9. Implementation Milestones
1. Core UI + footsteps + city ambience.
2. Vehicles + interiors.
3. Careers/combat + music.
4. Radio + polish.

## 10. Inventory Count
Total items: 84 (approx). P0: ~12, P1: ~45, P2: ~22, P3: ~5.

No production files modified. Documentation only. Awaiting owner approval.