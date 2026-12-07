# POLICE PERCEPTION & VEHICLE SCANNER (design, provisional)

## Visual detection
Configurable range 40-60m, FOV cone, line-of-sight raycast, obstacles block, lighting affects. Officers witness crimes and identify suspects.

## Auditory detection
Sound events for gunshots/criminal activity. Hearing ranges: gunshots 100-150m, loud disturbances 40-80m, conversation shorter. Walls/doors/distance/noise affect propagation. Hearing doesn't auto-identify offender.

## Immediate intervention
Officers react immediately to witnessed/detected crime: investigate, approach, command, detain/arrest, pursue, escalate. No heat-level accumulation needed for witnessed crimes.

## Police scanner (owned vehicles only)
Purchasable/installable upgrade. Requires player-owned vehicle + authorized customization access. Persists across reconnects/server transitions. Functions: dispatch broadcasts, incidents, pursuit alerts, emergency notifications, district activity, escalation. Restrictions: no stolen/borrowed/unowned vehicles, no portable scanner, no heat reduction, no hidden police positions, no private investigative records.

## Radio audio
Dispatch voice, static, incident notifications, pursuit updates, district-specific.

## Multiplayer
Server-authoritative. No client manipulation. Optimize perception (spatial partitioning, not per-frame full checks). 100-player target. Persistent scanner ownership/installation.

## Testing
10 listed scenarios. All provisional tuning targets.

Documentation only. No production code.
