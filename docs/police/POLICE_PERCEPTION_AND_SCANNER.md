# POLICE PERCEPTION & VEHICLE SCANNER (revised R7, provisional)

## Detection vs identification
Detection (sound/visual) != identification. Hearing a gunshot never auto-identifies shooter. Directly witnessing a crime may justify immediate intervention. Evidence-based suspect identification preserved.

## Visual perception
FOV cone + line-of-sight raycast. Lighting/weather/distance/visibility affect identification. Officers lose sight when target leaves FOV/LOS; no tracking through buildings/solid obstacles. On loss of sight: investigate last known area, not track. Configurable ranges: visual 40-60m.

## Auditory perception
Sound events with propagation (distance, walls, doors, environmental noise). Hearing != locating source. Officers investigate estimated source area. No automatic offender knowledge. Configurable ranges: gunshot 100-150m, loud disturbances 40-80m.

## Immediate intervention
Directly witnessed crimes trigger immediate reaction (investigate/approach/command/detain/arrest/pursue/escalate) without heat accumulation. Not every detected disturbance = automatic arrest.

## Vehicle scanner (owned only)
Requires player-owned vehicle + authorized customization access. Reject stolen/borrowed/unowned. Persist installation to correct vehicle. No unauthorized install/modification. Broadcasts don't reveal hidden police positions or private records. No heat reduction/erasure.

## Multiplayer/performance
Server-authoritative detection/identification/dispatch/scanner auth/persistence. Spatial partitioning + update scheduling to reduce checks. Multiple simultaneous incidents handled. Measurable performance validation for 100-player target.

## A. Witness memory and suspect descriptions
Officers remember what they actually observed:
- Clothing and colors
- Approximate height and build
- Vehicle make, color, distinguishing features
- Direction of travel
- Whether face was seen
Officer who sees red hoodie but no face doesn't magically know identity.

## B. Multiple officers sharing information
Realistic coordination:
- Officers share confirmed suspect descriptions
- Dispatch distributes incident information
- Nearby patrol units respond to assistance requests
- Officers distinguish reported info from personal observations
- Incomplete/incorrect descriptions don't become guaranteed identification

## C. Different police response levels
Situation | Response
--- | ---
Suspicious noise | Investigate
Gunshot heard | Investigate estimated source
Crime witnessed | Immediate intervention
Suspect identified | Pursuit or detention
Suspect escapes | Search last-known area
Serious ongoing threat | Escalation and backup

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

## Additional tests (witness memory, coordination)
11. Officer observes suspect (red hoodie, no face) → description recorded, identity unknown.
12. Witnessing officer shares description → nearby unit receives it, treats as reported not personal.
13. Second officer sees different suspect matching partial description → does not auto-identify.
14. Dispatch broadcasts description → all patrol units receive, coordinate search.
15. Suspect escapes visual range → officers search last-known area, no magical tracking.

Documentation only. No production code. Provisional tuning ranges. Awaiting owner approval for implementation.
