# WEST OAKLAND GEOGRAPHIC RECREATION — ACORN & CYPRESS VILLAGE / PERALTA VILLA

**Branch:** `neon/west-oakland-acorn-cypress-geo` (isolated worktree off M2/M1 base `30c5b9a`)  
**Engine & Renderer:** Godot `4.7.2.stable` — Compatibility (`gl_compatibility` / OpenGL 3.3)  
**World Setting (LOCKED):** Modern-Day Contemporary West Oakland

---

## 1. Source Datasets & Provenance

| Dataset | Agency / Source | Endpoint / Reference | Native CRS / Datum | License / Policy |
| :--- | :--- | :--- | :--- | :--- |
| **Building Footprints, Street Network, Parking, Courtyards, Parks** | OpenStreetMap Contributors | `https://overpass-api.de/api/interpreter` (queried `2026-12-05`) | `EPSG:4326` (WGS84 decimal degrees) | ODbL (attribution required) |
| **Terrain Elevation Grid (117/117 verified points)** | U.S. Geological Survey (USGS) National Map 3DEP | `https://epqs.nationalmap.gov/v1/json` (queried `2026-12-05`) | `EPSG:4326` horizontal, **`NAVD88`** meters vertical | Public Domain (`17 U.S.C. § 105`) |

### Verified Key OSM Features Used
- **Town Center At Acorn (Acorn Redevelopment Site):** `OSM way/43919803` — Bounded by **Adeline St (W), Filbert St (E), 8th St (S), 10th St (N)** (`161` surveyed building footprints, `9` parking lots, `22` internal walkways/access roads, `50,354.7 m²`).
- **Cypress Village / Kirkham Corridor (10th–14th St):** Derived from verified OSM street intersections (`10th & Mandela`, `14th & Mandela`, `10th & Kirkham`, `12th & Kirkham`, `Kirkham Ct`) — Bounded by **Mandela Pkwy (W), Kirkham St / Union Corridor (E), 10th St (S), 14th St (N)** (`116` surveyed building footprints, `70,710.1 m²`).
- **Peralta Villa (Adjacent Housing Community):** `OSM way/28714774` — Bounded by **Mandela Pkwy (W), Union St (E), 8th St (S), 12th St (N)** (`188` surveyed building footprints, `25` parking lots, `68,543.0 m²`).
- **Cypress Freeway Memorial Park:** `OSM way/25001705` — West side of **Mandela Pkwy & 14th St** (`4,411.5 m²`).
- **Surrounding West Oakland Context:** `938` additional real OSM building footprints, `1,012` real road/sidewalk/access-road polylines, `73` parking lots, and `445` park/courtyard/green polygons across the study envelope (`37.8039–37.8116° N`, `-122.2942–-122.2828° W`).

---

## 2. Coordinate System, M1 Projection Standard & Terrain Datum

All coordinates use the **approved Phase 4 M1 `OaklandGeoProjection`** standard (`scripts/shared/oakland_geo_projection.gd`) — **zero arbitrary local origins**:
- **Approved World Origin (Candidate A — Downtown Civic Core):** `37.8045° N, -122.2714° W`, `13.0 m NAVD88` → Godot `(0, 0, 0)`.
- **Forward Projection:** Exact 64-bit GRS80 3D ECEF → Local Tangent ENU (`OaklandGeoProjection.wgs84_to_enu_meters_exact`), Godot axes `+X = East`, `-Z = North`, `+Y = elev_navd88_m - 13.0`.
- **Both `1:1` Real ENU Meters and `0.25 / 0.20` M1 Macro Coordinates** are stored in `data/world/west_oakland_acorn_cypress_geo_v1.json`:

| Site | WGS84 Center (`lat, lon`) | USGS 3DEP Elevation (NAVD88) | Exact `1:1` ENU Meters (`X, Y, Z`) | M1 Macro (`0.25 / 0.20`) |
| :--- | :---: | :---: | :---: | :---: |
| **Acorn (`Town Center At Acorn`)** | `37.805375, -122.285889` | `7.956 m` | `(-1276.17, -5.04, -97.12)` | `(-319.04, -1.01, -24.28)` |
| **Cypress Village (`10th–14th St`)** | `37.809131, -122.290923` | `6.481 m` | `(-1718.57, -6.52, -514.22)` | `(-429.64, -1.30, -128.55)` |
| **Peralta Villa (`way/28714774`)** | `37.807291, -122.291167` | `6.514 m` | `(-1740.31, -6.49, -309.94)` | `(-435.08, -1.30, -77.49)` |
| **Cypress Freeway Memorial Park** | `37.810427, -122.292524` | `5.803 m` | `(-1859.07, -7.20, -657.98)` | `(-464.77, -1.44, -164.49)` |

- **Verified West Oakland Terrain Relief (`117/117` USGS 3DEP NAVD88 points):** Ranges from **`3.013 m`** (western bay-plain edge) to **`11.757 m`** (eastern Adeline/Market side), sloping naturally downward from Acorn (`7.96 m`) → Peralta Villa (`6.51 m`) → Cypress Village (`6.48 m`) → Cypress Freeway Memorial Park (`5.80 m`). No invented hills; no artificial flattening.

---

## 3. Historic Cypress Freeway Corridor vs. Present-Day Mandela Parkway

- **Present-Day Roadway (Modeled):** **Mandela Parkway** is modeled strictly as its modern-day divided surface boulevard (separate northbound and southbound asphalt carriageways flanking a wide landscaped central greenway median, bordered by **Cypress Freeway Memorial Park** at 14th St).
- **Historic Cypress Street Viaduct (I-880, 1957–1989):** Collapsed in the 1989 Loma Prieta earthquake and was replaced by modern Mandela Parkway. Its historical alignment is documented exclusively as non-intrusive metadata in `west_oakland_acorn_cypress_geo_v1.json` (`historic_vs_modern_corridor`) and is **never** rendered as an elevated freeway.

---

## 4. Documented Uncertainties & Limitations

1. **NAD83 vs. WGS84 Horizontal Realization Offset (`~1.1–1.4 m`):** OSM vectors are `EPSG:4326` (WGS84) while USGS 3DEP/State Plane references `NAD83`. Consistent with M1's documented datum policy, this `~1.1–1.4 m` regional offset is acknowledged and not hidden behind a fabricated constant shift.
2. **Building Height Provenance:** While all **`1,403` building footprints** come directly from real OSM polygons (`0` invented footprints), OSM explicitly tags `height` on `257` buildings and `building:levels` on `8` buildings in the study area. The remaining footprints (`161` in Acorn, `52` in Cypress/Peralta, `925` context) use clearly tagged residential defaults (`8.8 m` Acorn 2–3 story townhouses, `8.2 m` Cypress/Peralta 2–3 story housing, `7.6 m` context) recorded in each building's `height_source` field so future LiDAR DSM/nDSM height ingestion can replace defaults cleanly.
3. **Northern 12th–14th St Block Classification:** Between 12th and 14th St east of Mandela Parkway, OSM includes large commercial/school/industrial footprints alongside Kirkham Ct / Cypress Village residential parcels; the boundary polygon captures the full owner-specified `10th–14th St, Kirkham–Mandela Pkwy` study envelope for owner inspection prior to parcel-level architectural detailing.
4. **Architectural Detailing Deferred Pending Geographic Approval:** Footprints are intentionally rendered as clean, color-coded massing extrusions (`Acorn` terracotta/orange outline, `Cypress Village` blue-slate/cyan outline, `Peralta Villa` sand/gold outline, `Context` neutral gray) so street relationships, courtyards, parking, and footprints can be verified first per owner instructions.

---

## 5. Gameplay Requirement Addendum — Design Principles & Data Separation

**Status:** Design Specification for Owner Review (no production mission logic, networking, Gateway, or persistence systems modified).

1. **Strict Separation of Real Geography vs. Fictional Gameplay Layer:**
   - All surveyed OSM building footprints, road centerlines, parking lots, and USGS 3DEP terrain remain **unmodified (`osm_verified_structure`)**.
   - All fictional businesses, storefronts, mission triggers, NPC spawn markers, and interior portals are authored strictly as a separate overlay (`fictional_gameplay_overlay`) fitted *inside* existing verified commercial/ground-floor footprints or public plazas — never by reshaping real residential footprints.
2. **Authentic Community Portrayal & Tone:**
   - Acorn, Cypress Village, and Peralta Villa are real West Oakland residential communities. The majority of ambient NPCs represent ordinary neighborhood life (commuters, families, elders, shopkeepers, delivery drivers, joggers on Mandela Parkway).
   - Career storylines focus on fictional characters, interpersonal trust, business/supplier relationships, territory diplomacy, and protection contracts — never portraying every resident as criminal and never including real-world criminal operating instructions.

---

## 6. Proposed Mission Locations (Drug Dealer, Enforcer & Shared Storylines)

All proposed locations reference verified real street corridors and exact `1:1` ENU coordinates from `west_oakland_acorn_cypress_geo_v1.json`:

| Location ID (`fictional_gameplay_overlay`) | Geographic Anchor (Real Street / Site) | Approx. ENU (`X, Z`) | Career Focus | Role & Gameplay Function |
| :--- | :--- | :---: | :--- | :--- |
| **`loc_acorn_adeline_corner_bodega`** | Adeline St & 8th St (SW corner of Acorn retail frontage) | `(-1445, -38)` | **Shared (Both)** | Fictional corner market (*"Adeline Corner Market"*). Daytime neighborhood grocery; evening NPC introduction point for both Drug Dealer contacts and Enforcer shop-protection contracts. |
| **`loc_acorn_central_courtyard_bench`** | Town Center At Acorn central X-walkway plaza (`way/43919803`) | `(-1276, -97)` | **Drug Dealer / Shared** | High-visibility daytime community square; quiet evening rendezvous for reputation check-ins, abstract network introductions, and multi-stage dialogue beats. |
| **`loc_acorn_filbert_parking_court`** | Filbert St & 9th/10th St edge parking lot (Acorn east side) | `(-1140, -145)` | **Enforcer / Drug Dealer** | Vehicle-accessible off-street parking court for discreet supplier handoff cutscenes, vehicle escort staging, or crew dispute mediation away from residential doorways. |
| **`loc_peralta_union_service_bay`** | Union St & 10th St corridor (between Peralta Villa & Acorn) | `(-1585, -290)` | **Enforcer / Shared** | Fictional auto/tire shop (*"Union Tire & Alignment"*). Neutral buffer-zone hub for vehicle recovery missions, protection negotiations, and cross-community broker meetings. |
| **`loc_cypress_kirkham_breezeway`** | Cypress Village / Kirkham Ct (`10th–12th St` courtyard spine) | `(-1718, -460)` | **Drug Dealer / Enforcer** | Pedestrian-only courtyard network supporting foot-based contact tracking, abstract territory influence events, and lookout/escort objectives. |
| **`loc_mandela_12th_greenway_crossing`** | Mandela Pkwy & 12th St divided boulevard median | `(-1825, -515)` | **Enforcer** | High-visibility arterial checkpoint for VIP escort arrivals, rival faction standoff parleys, and vehicle intercept/blockade story events. |
| **`loc_memorial_park_reflection_plaza`** | Cypress Freeway Memorial Park (`way/25001705`, 14th & Mandela) | `(-1859, -658)` | **Shared (Neutral Ground)** | Designated neutral community truce ground for tense multi-faction mediation, storyline turning points, and character backstory scenes (strictly non-combat truce zone by narrative convention). |

### Career-Specific & Shared Branching Opportunities
- **Drug Dealer Career Support:**
  - *Contacts & Network Progression:* Players earn trust through recurring fictional brokers along the Adeline St and Kirkham Ct corridors via abstract reputation milestones, supplier introductions, and territory-influence dialogues (zero real-world operational instructions).
  - *Fictional Territory Competition:* Competing fictional crews contest influence across the Union St / 10th St buffer separating Acorn and Cypress Village; players can negotiate splits, out-network rivals, or lose standing if community heat rises.
- **Enforcer / Gun for Hire Career Support:**
  - *Protection & Security Contracts:* Local fictional storefronts (*Adeline Corner Market*, *Union Tire & Alignment*) hire Enforcers to deter harassment, escort supply vans along Mandela Parkway, or recover stolen commercial property.
  - *Crew Disputes & Mediation:* Multi-stage encounters where Enforcers can resolve tension between rival crews through intimidation, paid mediation at Cypress Freeway Memorial Park, or direct confrontation in off-street parking courts.
- **Shared Cross-Career Storyline Example (*"The 10th Street Supply Dispute"*):**
  - A fictional neighborhood wholesaler operating near 10th & Union faces pressure from an outside crew.
  - **Active Drug Dealer** receives a mission to protect their supplier relationship, negotiate distribution terms, and keep the corridor calm.
  - **Active Enforcer** is hired by the shopkeeper or broker to run security along Mandela Parkway, mediate the standoff, or escort a shipment safely to Adeline St.
  - Both paths share the same recurring NPCs and update persistent neighborhood reputation.

---

## 7. Recurring Named NPC Interaction Locations

Original fictional characters designed with daily schedules, distinct personalities, and memory of player decisions (balanced alongside ordinary non-criminal residents):

| Fictional NPC | Home Anchor & Daily Schedule | Personality & Memory Hooks | Career Connections |
| :--- | :--- | :--- | :--- |
| **Marcus "Mac" Vance** *(Shopkeeper / Community Elder)* | *Adeline Corner Market* (07:00–19:00); Acorn courtyard bench (19:00–21:00) | Protective of Acorn families, skeptical of loud trouble. Remembers whether the player kept violence away from the courtyard. | Introduces **Enforcer** protection contracts; gates **Drug Dealer** neighborhood reputation penalties if player causes disruption. |
| **Dante Reyes** *(Neighborhood Broker)* | Acorn Filbert parking court (14:00–18:00); *Union Tire* back office (19:00–01:00) | Pragmatic, soft-spoken dealmaker who prefers quiet business over turf wars. Tracks player reliability and debt/favor ledger. | Primary **Drug Dealer** contact & supplier introducer; hires **Enforcers** for discreet escort/recovery jobs. |
| **Tasha "T" Morales** *(Security Coordinator / Former Boxer)* | *Union Tire & Alignment* (09:00–17:00); Mandela & 12th greenway (18:00–22:00) | Direct, disciplined, values keeping promises. Reacts strongly if the player betrays a contract or harms bystanders. | Primary **Enforcer** mission giver (security, mediation, recovery); interacts with **Drug Dealers** when territory disputes spill onto Union St. |
| **Devon Brooks** *(Kirkham Corridor Liaison)* | Cypress Village Kirkham Ct lobby (11:00–16:00); Cypress Freeway Memorial Park (17:30–20:30) | Observant, ambitious young organizer caught between community loyalty and street politics. Remembers whether the player chose mediation or force. | Bridges **Acorn ↔ Cypress Village** multi-stage storylines for both careers. |

---

## 8. Suggested Public-Space Activity Areas (Ordinary Community Life)

To keep West Oakland grounded, alive, and authentically residential:
- **Acorn Central Courtyard Plaza (`way/43919803`):** Daytime neighbors conversing on benches, kids/pedestrians walking the X-shaped concrete paths, delivery couriers, and community bulletin board interactions.
- **Mandela Parkway Greenway Trail:** Joggers, dog walkers, cyclists, and commuters crossing at 8th, 10th, 12th, and 14th St traffic intersections.
- **Cypress Freeway Memorial Park (`way/25001705`):** Quiet daytime reflection plaza, memorial signage, benches, and neighborhood gathering spot.
- **Peralta Villa & Cypress Village Courtyard Walkways:** Everyday residential foot traffic, mail-room stops, parked commuter vehicles, and evening stoop conversations.
- **Adeline St & 8th–10th St Streetfront:** Bus stops, corner-store foot traffic, and local pedestrian commerce.

---

## 9. Potential Interior Access Locations (Tier-0 Enterable Candidates)

Fitted strictly inside existing verified OSM footprints (zero footprint distortion) and stream-culled via portal triggers per `VISUAL-001` performance budgets:

1. **Adeline Corner Market (`loc_acorn_adeline_corner_bodega`):** Small enterable street-corner bodega (`~10m × 8m`) with counter, aisles, and a back-door delivery vestibule (supports both everyday shopping and private NPC mission briefings).
2. **Acorn Ground-Floor Community Lobby (`way/43919803`):** Enterable resident common lobby / mailroom opening onto the central courtyard (public daytime space + recurring NPC interaction anchor).
3. **Union Tire & Alignment Service Bay (`loc_peralta_union_service_bay`):** Open-bay drive-in garage (`~14m × 10m`) + glass-walled side office along the Union/10th buffer (supports vehicle inspection, Enforcer contracts, and broker meetings).
4. **Cypress Village Through-Lobby & Leasing Hall (`10th–12th St` Kirkham/Mandela frontage):** Walkable ground-floor breezeway connecting the street directly into the residential courtyard (seamless public traversal + NPC contact point).

---

## 10. Geographic Constraints Affecting Mission Design

Derived directly from our verified OSM + USGS 3DEP reconstruction:
1. **Pedestrian-Only Courtyards vs. Perimeter Vehicle Streets:** Inside Acorn (`way/43919803`), Peralta Villa (`way/28714774`), and Cypress Village, internal circulation is predominantly narrow `2.2m` walkways and dead-end parking courts. **Design impact:** Vehicle pursuits and escorts must stay on perimeter/connecting streets (`Adeline`, `Filbert`, `8th`, `10th`, `12th`, `14th`, `Union`, `Mandela Pkwy`), while interior courtyards naturally create on-foot navigation, line-of-sight breaks, and low-speed stealth/meeting zones.
2. **Real Inter-Community Buffer (`510–608 m`):** Acorn's center sits `510.6 m` east of Peralta Villa and `608.0 m` southeast of Cypress Village across residential blocks along Union/Adeline. **Design impact:** Missions connecting both communities naturally require multi-block foot or vehicle transit rather than instant line-of-sight combat between the two sites.
3. **Divided Mandela Parkway Median:** Modern Mandela Parkway has separate northbound and southbound carriageways split by a wide greenway median with signalized crossings at 8th, 10th, 12th, and 14th St. **Design impact:** Escort/chase routes must respect real median turn pockets rather than assuming a single undivided road.
4. **Rotated `~15.5°` Street Grid & Gentle `~2.1 m` Elevation Slope:** Streets run at ~15.5° off cardinal axes and slope gently downward east→west (`7.96 m` at Acorn → `6.48 m` at Cypress Village → `5.80 m` at Memorial Park). **Design impact:** Long east-west avenues (`8th`, `10th`, `12th`, `14th`) offer clean straight sightlines for vehicle arrivals and lookouts while retaining subtle real-world bay-plain grading.
5. **Compatibility Performance & 100-Player Streaming Constraints:** Per `VISUAL-001`, active interiors must portal-cull when players are outside trigger range, ambient community NPCs must use `MultiMesh` / distance-LOD budgets (`> 90m` culled), and no mission may require rendering all neighborhood interiors simultaneously.
