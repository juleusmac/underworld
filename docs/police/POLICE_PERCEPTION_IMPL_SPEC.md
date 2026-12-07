# POLICE PERCEPTION & SCANNER — TECHNICAL IMPLEMENTATION SPECIFICATION (provisional)

## 1. Witness Memory TTL and Session Persistence

### Configurable defaults
| Parameter | Default | Range | Owner approval |
|-----------|---------|-------|----------------|
| `memory_ttl_seconds` | 300 (5 min) | 60–3600 | Yes |
| `memory_decay_curve` | linear | linear/exponential | Yes |
| `cross_session_persistence` | true | true/false | Yes |
| `max_descriptions_per_officer` | 10 | 5–50 | Yes |

### Behavior
- Officers store descriptions with timestamp.
- Description confidence decays per `memory_decay_curve` (linear: 100% → 0% over TTL; exponential: faster initial decay).
- On server restart: if `cross_session_persistence=true`, descriptions persist in `OfficerMemory` table; else cleared.
- Descriptions beyond `max_descriptions_per_officer` drop oldest.

## 2. Spatial Partitioning and Update Rates

### Architecture
- **Spatial grid**: 2D uniform grid covering playable area (e.g., 200m × 200m cells).
- **Officer bucket assignment**: Each officer registered in current cell + 8 neighbors for detection.
- **Player/NPC bucket assignment**: Same grid.

### Configurable update rates
| Rate | Default | Range | Owner approval |
|------|---------|-------|----------------|
| `visual_detection_tick_hz` | 5 Hz | 2–20 | Yes |
| `auditory_detection_tick_hz` | 10 Hz | 5–30 | Yes |
| `sound_propagation_tick_hz` | 20 Hz | 10–60 | Yes |
| `officer_bucket_update_tick_hz` | 2 Hz | 1–10 | Yes |

### Detection loops
- Visual: iterate officers → for each, query nearby entities in relevant cells → LOS + FOV + distance check.
- Auditory: iterate sound events → propagate through spatial audio engine (distance, occlusion, noise) → notify officers in range.
- Update rates staggered to avoid frame spikes.

## 3. Dispatch Authority and Incident Management

### Incident prioritization (configurable weights)
| Incident type | Base priority | Modifier factors |
|---------------|---------------|------------------|
| Directly witnessed crime | 100 | Officer rank, severity |
| Gunshot heard | 80 | Time since, multiple reports |
| Loud disturbance | 60 | Time, location sensitivity |
| Suspicious noise | 30 | Time, repeat reports |

### Dispatch behavior
- Receives incident reports from officers (witnessed) and sound system (heard).
- Prioritizes queue by `(priority × (1 + time_waiting_seconds / 300))`.
- Assigns nearest available units (patrol, detective, SWAT) based on incident type.
- Broadcasts to assigned units with: type, location, priority, known descriptions, assigned units.
- Units acknowledge; non-response within 30s escalates to next nearest.

### Configurable
| Parameter | Default | Owner approval |
|-----------|---------|----------------|
| `dispatch_reassignment_timeout_s` | 30 | Yes |
| `max_units_per_incident` | 4 | Yes |

## 4. Evidence-Based Arrest and Detention Conditions

### Arrest triggers (ALL must be satisfied for given tier)
| Tier | Required evidence |
|------|-------------------|
| Detain/question | Officer personal observation of suspicious behavior OR matching dispatch description (confidence ≥ 70%) |
| Arrest | Officer personal witnessing of crime OR matching dispatch description (confidence ≥ 90%) + suspect in visual range |
| Pursuit | Suspect flees after valid arrest trigger OR directly witnessed fleeing from crime scene |

### Configurable
| Parameter | Default | Owner approval |
|-----------|---------|----------------|
| `detain_confidence_threshold` | 0.7 | Yes |
| `arrest_confidence_threshold` | 0.9 | Yes |
| `pursuit_duration_limit_s` | 120 | Yes |

### Guardrails
- No arrest from auditory detection alone.
- No arrest from unverified dispatch report without officer visual confirmation.
- Description confidence = `(time_since_observation / memory_ttl) × witness_reliability × completeness`.

## 5. Description Correction and Invalidation

### Mechanisms
1. **Officer self-correction**: Officer re-observes suspect → updates description, resets TTL.
2. **Cross-officer conflict**: If two officers observe different suspects matching same description → both descriptions marked `conflicted`, confidence reduced by 30%.
3. **Dispatch invalidation**: If suspect detained but cleared → dispatch broadcasts "description invalidated", all officers mark description `invalidated`.
4. **Time decay**: Confidence naturally decays per `memory_decay_curve`.

### Configurable
| Parameter | Default | Owner approval |
|-----------|---------|----------------|
| `conflict_confidence_penalty` | 0.3 | Yes |
| `invalidation_broadcast_immediate` | true | Yes |

## 6. Direct Witness Definition

### What constitutes "directly witnessing"
- **Visual**: Officer LOS + FOV + distance ≤ `visual_range` + target committing defined crime action (attack, theft, etc.) in animation/state.
- **Auditory + visual**: Officer hears sound (gunshot) THEN visually confirms suspect with weapon/crime evidence within 10s AND within visual range.
- **Never**: Auditory alone, dispatch report alone, proximity alone.

### Configurable
| Parameter | Default | Owner approval |
|-----------|---------|----------------|
| `direct_witness_confirmation_window_s` | 10 | Yes |

## 7. Vehicle Scanner Audio and Information Categories

### Audio integration
- Scanner audio routed to vehicle's interior audio bus.
- Volume controlled by vehicle audio settings.
- Radio static layer blended per signal quality (distance to dispatch source).

### Authorized broadcast categories (configurable whitelist)
| Category | Included | Excluded |
|----------|----------|----------|
| Dispatch broadcasts | Active incidents, descriptions, assignments | Hidden unit positions, undercover ops |
| Pursuit alerts | Pursuit status, suspect vehicle, direction | Officer identities, tactical plans |
| Emergency notifications | Shots fired, officer down, major incidents | Investigative details, suspect identities pre-arrest |
| District activity | General heat level, patrol patterns | Specific player locations |

### Configurable
| Parameter | Default | Owner approval |
|-----------|---------|----------------|
| `scanner_signal_quality_falloff_m` | 5000 | Yes |

## 8. Performance Targets (100-player server)

### Measurable targets
| Metric | Target | Measurement |
|--------|--------|-------------|
| Per-frame detection CPU | ≤ 2 ms | Avg over 60s |
| Memory for perception data | ≤ 50 MB | Peak |
| Spatial grid update | ≤ 0.5 ms | Per tick |
| Sound propagation | ≤ 1 ms | Per tick |
| Dispatch queue processing | ≤ 0.2 ms | Per incident |
| Network bandwidth (perception sync) | ≤ 50 KB/s/player | Avg |

### Validation procedure
- Benchmark with 100 simulated players, 50 officers, active incidents.
- Run 5× 60s trials; report p50, p95, p99.
- Separate client rendering benchmarks from server perception benchmarks.

## Summary: Proposed vs Configurable

| Setting | Proposed default | Configurable? | Requires owner approval |
|---------|------------------|---------------|------------------------|
| All TTL, thresholds, rates, weights | As above | Yes | Yes |

No runtime code modified. Documentation only. Awaiting owner approval for implementation.
(End of file)
