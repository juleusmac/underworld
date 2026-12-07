# POLICE PERCEPTION & VEHICLE SCANNER (revised, provisional)

## Detection vs identification
Detection (sound/visual) != identification. Hearing a gunshot never auto-identifies shooter. Directly witnessing a crime may justify immediate intervention. Evidence-based suspect identification preserved.

## Visual perception
FOV cone + line-of-sight raycast. Lighting/weather/distance/visibility affect identification. Officers lose sight when target leaves FOV/LOS; no tracking through buildings/solid obstacles. On loss of sight: investigate last known area, not track.

## Auditory perception
Sound events with propagation (distance, walls, doors, environmental noise). Hearing != locating source. Officers investigate estimated source area. No automatic offender knowledge.

## Immediate intervention
Directly witnessed crimes trigger immediate reaction (investigate/approach/command/detain/arrest/pursue/escalate) without heat accumulation. Not every detected disturbance = automatic arrest.

## Vehicle scanner (owned only)
Requires player-owned vehicle + authorized customization access. Reject stolen/borrowed/unowned. Persist installation to correct vehicle. No unauthorized install/modification. Broadcasts don't reveal hidden police positions or private records. No heat reduction/erasure.

## Multiplayer/performance
Server-authoritative detection/identification/dispatch/scanner auth/persistence. Spatial partitioning + update scheduling to reduce checks. Multiple simultaneous incidents handled. Measurable performance validation for 100-player target.

## Ten-scenario test matrix
1. Crime witnessed within visual range → immediate intervention.
2. Crime outside visual but within hearing → investigate sound source.
3. Gunshot heard without shooter ID → no auto-identification.
4. Solid building blocks visual → no visual detection.
5. Environmental conditions reduce visibility → reduced/lost identification.
6. Suspect disappears from sight → investigate last known area.
7. Officers investigate estimated sound source → no auto-offender knowledge.
8. Scanner install in owned vehicle → success + persist.
9. Scanner install in unowned/stolen vehicle → rejected.
10. Scanner broadcasts + persistence after reconnect → verified.

Documentation only. No production code. Provisional tuning (visual 40-60m, gunshot 100-150m, loud 40-80m). Awaiting owner approval.
