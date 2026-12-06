# PIMP-001 NPC ROSTER PROPOSAL

**Status:** Proposed design documentation (pending owner approval)
**Career scope:** Pimp (career 1 of 8)
**Branch/commit:** `kilo/location-001` @ `e348dcb`
**Revision:** R2 — three-layer architecture, visual_build_variant, full appearances
**Related:** `data/npcs/npc_builder.gd`, `data/vehicles/vehicle_roster.gd`, `data/vehicles/vehicle_builder.gd`

## 1. Purpose

Proposes a complete Pimp NPC roster and a `NpcRoster` data schema that matches the existing vehicle roster/builder architecture and satisfies the dependency expected by `data/npcs/npc_builder.gd` (`NpcRoster.NPCS`).

Revision 2 reorganizes the roster into three distinct layers (Identity/Appearance, Definition/Gameplay, Persistent State), adds an explicit `visual_build_variant` field to fix the key-based visual-build dependency, completes all ten NPC appearances with valid Godot Color values, and separates skills from attributes and potential from current ability.

This document is **design only**. No runtime code is created or modified. `npc_builder.gd` is intentionally left unchanged. All NPC values herein are **proposed and pending owner approval**; none are approved.

## 2. Status legend

- `[ESTABLISHED]` — Verified in the audited repository state at `e348dcb` or fixed by assignment constraint. Not invented here.
- `[PROPOSED]` — Draft content requiring owner approval before implementation.

## 3. Established dependencies

### 3.1 What `npc_builder.gd` expects `[ESTABLISHED]`

`data/npcs/npc_builder.gd` (`class_name NpcBuilder`, extends `Node`) reads:

```
NpcRoster.NPCS : Dictionary
NpcRoster.NPCS.has(npc_key)          # key existence check
NpcRoster.NPCS[npc_key]              # returns a Dictionary
```

Each entry must supply, at minimum, the fields `npc_builder.gd` actually reads:

| Field | Type | Used by npc_builder | Notes |
|---|---|---|---|
| `display_name` | String | Yes | `npc.name = data["display_name"].replace(" ", "_")` |
| `height_m` | float | Yes | Capsule height |
| `colors` | Dictionary | Yes | `colors["skin"]`, `colors["hair"]`, `colors["jewelry_metal"]`, plus variant-specific keys |

`npc_builder.gd` branches on `npc_key == "boss_female_01"` to choose the dress build vs the standard blazer build. **This is the key-based dependency that R2 corrects** by introducing `visual_build_variant`. The roster now declares the variant explicitly; the required `npc_builder.gd` implementation change (branch on `visual_build_variant` instead of key) is identified for Ziva in Section 4.2 but not made here.

### 3.2 Reference architecture: `VehicleRoster` `[ESTABLISHED]`

`data/vehicles/vehicle_roster.gd` (`class_name VehicleRoster`, extends `RefCounted`):

```gd
class_name VehicleRoster
extends RefCounted

const VEHICLES: Dictionary = {
    "<snake_case_key>": {
        "id": "<string>",
        "display_name": "<string>",
        ...typed sub-dictionaries...
    },
    ...
}
```

Conventions mirrored for `NpcRoster`:
- `class_name NpcRoster`, extends `RefCounted`.
- `const NPCS: Dictionary` keyed by stable snake_case NPC ID.
- Each value is a Dictionary with an `id` field matching its key.
- Nested typed sub-dictionaries for related data.
- Godot-native types: `String`, `float`, `int`, `bool`, `Vector3`, `Color`, `Array`, `Dictionary`.

### 3.3 Broken dependency `[ESTABLISHED]`

`data/npcs/npc_roster.gd` does **not** exist. Only `npc_roster.gd.uid` (`uid://bdu70ow4nawfv`) is present. `npc_builder.gd` asserts `NpcRoster.NPCS.has(npc_key)`, so any spawn attempt currently fails. This assignment proposes the roster data structure; implementation is deferred to owner approval.

## 4. Three-layer roster schema `[PROPOSED]`

The `NPCS` dictionary contains Layer 1 (identity/appearance) and Layer 2 (definition/gameplay) as static data. Layer 3 (persistent state) is stored separately in Gateway persistence and is **not** part of `NPCS`.

### 4.1 Top-level

```gd
class_name NpcRoster
extends RefCounted

const NPCS: Dictionary = {
    "<npc_id>": {
        # Layer 1 — Identity and Appearance (read by npc_builder.gd)
        "id": "<string>",
        "display_name": "<string>",
        "height_m": <float>,
        "visual_build_variant": "<string>",   # "standard" or "dress"
        "colors": { ... },                     # see 4.2

        # Layer 2 — Definition and Gameplay (static, shared)
        "category": "<string>",
        "role": "<string>",
        "district": "<string>",
        "primary_location": "<string>",
        "secondary_location": "<string> or null",
        "personality": "<string>",
        "behavior": "<string>",
        "skills": { ... },                     # current ability, 0..100
        "attributes": { ... },                 # traits, 0..100
        "potential": { ... },                  # growth ceiling, 0..100
        "dialogue_personality": "<string>",
        "conversation_opportunities": [ ... ],
        "recruitment_eligibility": { ... },
        "recruitment_requirements": { ... },
        "side_objectives": [ ... ],
        "relationship_progression": { ... },
        "decline_reasons": [ ... ],
        "leave_conditions": [ ... ],
        "schedule": { ... },
        "availability": "<string>",
        "persistence": "<string>",             # "persistent" or "ambient"
        "multiplayer_behavior": "<string>",    # "server_owned_shared" or "player_specific"
    },
    ...
}
```

### 4.2 Layer 1 — Identity and Appearance `[PROPOSED]`

`colors` sub-dictionary matches what `npc_builder.gd` reads:

| Key | Type | Required | Notes |
|---|---|---|---|
| `skin` | Color | Yes | Required |
| `hair` | Color | Yes | Required |
| `jewelry_metal` | Color | Yes | Required |
| `dress` | Color | For `"dress"` variant | Required for dress build |
| `blazer` | Color | For `"standard"` variant | Required for standard build |
| `blazer_embroidery` | Color | For `"standard"` variant | Standard build |
| `fur_collar` | Color | For `"standard"` variant | Standard build |
| `shirt` | Color | For `"standard"` variant | Standard build |
| `trousers` | Color | For `"standard"` variant | Standard build |
| `beard` | Color | For `"standard"` variant | Standard build |

`visual_build_variant` values: `"standard"` or `"dress"`.

**Visual-build dependency fix:** The roster declares `visual_build_variant` explicitly. `performer_lola_01` uses `"dress"`; all others use `"standard"`. Because `npc_builder.gd` currently branches on `npc_key == "boss_female_01"`, Lola's key (`performer_lola_01`) would NOT trigger the dress build under the current code. Ziva must change `npc_builder.gd` to branch on `data["visual_build_variant"]` instead of the key. This required implementation change is documented in Section 8 but not implemented here.

### 4.3 Layer 2 — Definition and Gameplay `[PROPOSED]`

#### Skills (current ability, 0..100)

`skills`: `{ "game": int, "mouthpiece": int, "negotiation": int, "networking": int, "leadership": int }`

These are the NPC's **present** skill levels. Distinct from player skills (which live on the player character, not the NPC).

#### Attributes (traits, 0..100)

`attributes`: `{ "charisma": int, "reliability": int, "discretion": int, "nerve": int }`

Distinct from skills; used as flavor and gate inputs.

#### Potential (growth ceiling, 0..100)

`potential`: `{ "game": int, "mouthpiece": int, "negotiation": int, "networking": int, "leadership": int }`

Long-term capability / growth ceiling. Distinct from current `skills`.

### 4.4 `schedule` `[PROPOSED]`

```gd
{
    0: { "early_morning": "loc_x", "morning": "loc_x", ..., "overnight": null },  # Monday
    1: { ... },
    ...
    6: { ... }   # Sunday
}
```
Time blocks: `early_morning`, `morning`, `midday`, `afternoon`, `early_evening`, `evening`, `late_night`, `overnight`. Value is a location ID or `null` (off-duty).

### 4.5 `recruitment_requirements` `[PROPOSED]`

| Field | Type | Description |
|---|---|---|
| `min_game` | int | Minimum player Game |
| `min_mouthpiece` | int | Minimum player Mouthpiece |
| `min_reputation` | int | Minimum player reputation |
| `min_relationship` | int | Minimum player-NPC relationship |
| `required_availability` | String | e.g. `scheduled` |
| `circumstances` | Array[String] | Required situation flags |

### 4.6 `relationship_progression` `[PROPOSED]`

Tiers keyed by relationship range with unlocks (conversation topics, side objectives, recruitment eligibility, access).

## 5. Complete NPC appearances `[PROPOSED - all values pending approval]`

All ten NPCs have complete `height_m` and `colors` palettes using valid Godot `Color("#RRGGBB")` values. No appearance field is left TBD.

### 5.1 `madam_rosalie_01` — Rosalie DuVall

- **visual_build_variant:** `standard`
- **height_m:** `1.68`
- **colors:**
  - `skin`: `Color("#E3CFA8")`
  - `hair`: `Color("#3D2B1F")`
  - `jewelry_metal`: `Color("#D4AF37")`
  - `blazer`: `Color("#4A121E")`
  - `blazer_embroidery`: `Color("#D4AF37")`
  - `fur_collar`: `Color("#E8DEC8")`
  - `shirt`: `Color("#F5F5F0")`
  - `trousers`: `Color("#2E3842")`
  - `beard`: `Color("#E3CFA8")`

### 5.2 `bartender_sam_01` — Sam "Two-Bottle" Callahan

- **visual_build_variant:** `standard`
- **height_m:** `1.80`
- **colors:**
  - `skin`: `Color("#F5E6D3")`
  - `hair`: `Color("#8B7355")`
  - `jewelry_metal`: `Color("#C0C0C0")`
  - `blazer`: `Color("#2E3842")`
  - `blazer_embroidery`: `Color("#C0C0C0")`
  - `fur_collar`: `Color("#000000")`
  - `shirt`: `Color("#D3E0F0")`
  - `trousers`: `Color("#B8A980")`
  - `beard`: `Color("#6E685C")`

### 5.3 `performer_lola_01` — Lola Monroe

- **visual_build_variant:** `dress`
- **height_m:** `1.70`
- **colors:**
  - `skin`: `Color("#F0E6E8")`
  - `hair`: `Color("#1A1A1A")`
  - `jewelry_metal`: `Color("#D4AF37")`
  - `dress`: `Color("#1E5B3E")`

### 5.4 `informant_miles_01` — Miles Crowe

- **visual_build_variant:** `standard`
- **height_m:** `1.75`
- **colors:**
  - `skin`: `Color("#D2B48C")`
  - `hair`: `Color("#1A1A1A")`
  - `jewelry_metal`: `Color("#CD7F32")`
  - `blazer`: `Color("#2E2E2E")`
  - `blazer_embroidery`: `Color("#CD7F32")`
  - `fur_collar`: `Color("#000000")`
  - `shirt`: `Color("#808080")`
  - `trousers`: `Color("#1E1E1E")`
  - `beard`: `Color("#1A1A1A")`

### 5.5 `business_contact_dora_01` — Dora Vance

- **visual_build_variant:** `standard`
- **height_m:** `1.72`
- **colors:**
  - `skin`: `Color("#CFA07E")`
  - `hair`: `Color("#4A3728")`
  - `jewelry_metal`: `Color("#C0C0C0")`
  - `blazer`: `Color("#708090")`
  - `blazer_embroidery`: `Color("#C0C0C0")`
  - `fur_collar`: `Color("#000000")`
  - `shirt`: `Color("#FFFDD0")`
  - `trousers`: `Color("#2E3842")`
  - `beard`: `Color("#CFA07E")`

### 5.6 `restaurant_owner_tony_01` — Tony Rinaldi

- **visual_build_variant:** `standard`
- **height_m:** `1.78`
- **colors:**
  - `skin`: `Color("#DEA574")`
  - `hair`: `Color("#6E685C")`
  - `jewelry_metal`: `Color("#D4AF37")`
  - `blazer`: `Color("#FFFFFF")`
  - `blazer_embroidery`: `Color("#D4AF37")`
  - `fur_collar`: `Color("#000000")`
  - `shirt`: `Color("#FFFFFF")`
  - `trousers`: `Color("#000000")`
  - `beard`: `Color("#6E685C")`

### 5.7 `rival_pimp_deacon_01` — Deacon

- **visual_build_variant:** `standard`
- **height_m:** `1.85`
- **colors:**
  - `skin`: `Color("#F5E6D3")`
  - `hair`: `Color("#000000")`
  - `jewelry_metal`: `Color("#D4AF37")`
  - `blazer`: `Color("#000000")`
  - `blazer_embroidery`: `Color("#D4AF37")`
  - `fur_collar`: `Color("#000000")`
  - `shirt`: `Color("#FFFFFF")`
  - `trousers`: `Color("#2E3842")`
  - `beard`: `Color("#000000")`

### 5.8 `client_eleanor_01` — Eleanor Whitmore

- **visual_build_variant:** `standard`
- **height_m:** `1.65`
- **colors:**
  - `skin`: `Color("#F5E6D3")`
  - `hair`: `Color("#8B4513")`
  - `jewelry_metal`: `Color("#C0C0C0")`
  - `blazer`: `Color("#2E3842")`
  - `blazer_embroidery`: `Color("#C0C0C0")`
  - `fur_collar`: `Color("#000000")`
  - `shirt`: `Color("#FFFDD0")`
  - `trousers`: `Color("#2E3842")`
  - `beard`: `Color("#F5E6D3")`

### 5.9 `apartment_landlord_01` — Harold Greer

- **visual_build_variant:** `standard`
- **height_m:** `1.70`
- **colors:**
  - `skin`: `Color("#E09070")`
  - `hair`: `Color("#8B7355")`
  - `jewelry_metal`: `Color("#CD7F32")`
  - `blazer`: `Color("#6E5B4E")`
  - `blazer_embroidery`: `Color("#CD7F32")`
  - `fur_collar`: `Color("#000000")`
  - `shirt`: `Color("#FFFFFF")`
  - `trousers`: `Color("#5C4033")`
  - `beard`: `Color("#E09070")`

### 5.10 `recruit_jessie_01` — Jessie

- **visual_build_variant:** `standard`
- **height_m:** `1.62`
- **colors:**
  - `skin`: `Color("#F8E8E0")`
  - `hair`: `Color("#A07040")`
  - `jewelry_metal`: `Color("#C0C0C0")`
  - `blazer`: `Color("#4A6FA5")`
  - `blazer_embroidery`: `Color("#C0C0C0")`
  - `fur_collar`: `Color("#000000")`
  - `shirt`: `Color("#FFFFFF")`
  - `trousers`: `Color("#4A6FA5")`
  - `beard`: `Color("#F8E8E0")`

## 6. Full roster entries `[PROPOSED - all values pending approval]`

### 6.1 `madam_rosalie_01` — Rosalie DuVall

- **Category:** `club_owner_manager`
- **Role:** Club owner / manager
- **District:** `downtown` (Hydro-valid)
- **Primary location:** `loc_club_velvet_rail`
- **Secondary location:** `loc_venue_grand_orpheum`
- **Personality/Behavior:** Shrewd, protective of her house, evaluates players before dealing. Warms up only after demonstrated discretion.
- **Skills:** game 40, mouthpiece 70, negotiation 55, networking 65, leadership 50
- **Attributes:** charisma 75, reliability 60, discretion 85, nerve 50
- **Potential:** game 55, mouthpiece 80, negotiation 70, networking 80, leadership 65
- **Game/Mouthpiece potential:** game 55, mouthpiece 80
- **Starting relationship:** 10
- **Trust/Loyalty/Morale/Reputation:** trust 30, loyalty 50, morale 70, reputation 65
- **Schedule:** Mon–Sat afternoon..evening at club; Sunday off-duty
- **Availability:** `appointment`
- **Dialogue:** measured, business-leaning, indirect
- **Conversation opportunities:** club access, recruitment referrals, crew management, venue bookings, discretion favors
- **Recruitment eligibility:** Conditional
- **Recruitment requirements:** trust ≥ 50, relationship ≥ 40, reputation ≥ 15, mouthpiece ≥ 40
- **Side objectives:** `obj_madam_access`, `obj_venue_booking`, `obj_crew_earnings`
- **Relationship progression:** +25 → booking referrals; +50 → conditional recruitment conversation; +75 → priority access
- **Decline reasons:** insufficient trust, player too reckless, house already committed
- **Ask for time:** needs to consult her staff before committing
- **Leave conditions:** N/A (not a crew member unless conditionally recruited)
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.2 `bartender_sam_01` — Sam Callahan

- **Category:** `bartender`
- **Role:** Bartender / informant
- **District:** `west_oakland` (Hydro-valid)
- **Primary location:** `loc_bar_the_rusty_nail`
- **Secondary location:** `loc_gathering_the_stoop`
- **Personality/Behavior:** Loquacious, trades information for drinks and favors, knows everyone's business, neutral but observant.
- **Skills:** game 30, mouthpiece 60, negotiation 40, networking 70, leadership 35
- **Attributes:** charisma 65, reliability 45, discretion 50, nerve 55
- **Potential:** game 45, mouthpiece 70, negotiation 55, networking 80, leadership 50
- **Game/Mouthpiece potential:** game 45, mouthpiece 70
- **Starting relationship:** 0
- **Trust/Loyalty/Morale/Reputation:** trust 20, loyalty 40, morale 60, reputation 45
- **Schedule:** daily morning..late_night at the bar
- **Availability:** `always`
- **Dialogue:** chatty, rumor-mongering, friendly but guarded on sources
- **Conversation opportunities:** street intelligence, rival movements, local gossip, drink favors
- **Recruitment eligibility:** No
- **Side objectives:** `obj_informant_tip`, `obj_rival_watch`
- **Relationship progression:** +20 → better tips; +40 → exclusive information
- **Decline reasons:** N/A (not recruited)
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.3 `performer_lola_01` — Lola Monroe

- **Category:** `potential_recruit`
- **Role:** Club performer
- **District:** `downtown` (Hydro-valid)
- **Primary location:** `loc_venue_grand_orpheum`
- **Secondary location:** `loc_club_velvet_rail`
- **Personality/Behavior:** Ambitious, proud of her act, wants a bigger stage, skeptical of promises, responds to respect and clear terms.
- **Skills:** game 55, mouthpiece 45, negotiation 60, networking 50, leadership 40
- **Attributes:** charisma 80, reliability 55, discretion 40, nerve 65
- **Potential:** game 70, mouthpiece 60, negotiation 75, networking 65, leadership 60
- **Game/Mouthpiece potential:** game 70, mouthpiece 60
- **Starting relationship:** 5
- **Trust/Loyalty/Morale/Reputation:** trust 25, loyalty 30, morale 65, reputation 55
- **Schedule:** Thu–Sat early_evening..late_night on stage; other days off-duty
- **Availability:** `scheduled`
- **Dialogue:** warm but direct, performance-focused, ambitious
- **Conversation opportunities:** her act, booking negotiations, recruitment, crew performer role
- **Recruitment eligibility:** Yes
- **Recruitment requirements:** relationship ≥ 25, reputation ≥ 10, game ≥ 20 or mouthpiece ≥ 30, present at venue (evening)
- **Side objectives:** `obj_recruit_lola`
- **Relationship progression:** +25 → recruitment conversation unlocked; +50 → priority booking; +75 → crew lead performer
- **Decline reasons:** terms not respectful, player reputation too low, better offer elsewhere
- **Ask for time:** wants to think over the offer after her set
- **Leave conditions:** morale ≤ 20, relationship ≤ -40, rival poaching with better terms
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.4 `informant_miles_01` — Miles Crowe

- **Category:** `informant`
- **Role:** Street informant
- **District:** `west_oakland` (Hydro-valid)
- **Primary location:** `loc_gathering_the_stoop`
- **Secondary location:** `loc_bar_the_rusty_nail`
- **Personality/Behavior:** Cautious, street-smart, sells information not loyalty, disappears when heat rises.
- **Skills:** game 35, mouthpiece 50, negotiation 45, networking 60, leadership 30
- **Attributes:** charisma 50, reliability 40, discretion 75, nerve 60
- **Potential:** game 50, mouthpiece 60, negotiation 60, networking 75, leadership 45
- **Game/Mouthpiece potential:** game 50, mouthpiece 60
- **Starting relationship:** -5
- **Trust/Loyalty/Morale/Reputation:** trust 10, loyalty 20, morale 55, reputation 30
- **Schedule:** day..evening at the stoop; late_night off-duty
- **Availability:** `rare`
- **Dialogue:** guarded, transactional, speaks in hints
- **Conversation opportunities:** street intelligence, heat levels, safe meeting spots, tip trades
- **Recruitment eligibility:** No
- **Side objectives:** `obj_informant_tip`
- **Relationship progression:** +15 → regular tips; +30 → exclusive intel
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.5 `business_contact_dora_01` — Dora Vance

- **Category:** `business_contact`
- **Role:** Business owner / supplier
- **District:** `west_oakland` (Hydro-valid)
- **Primary location:** `loc_storefront_vance_goods`
- **Secondary location:** `loc_office_vance_holdings`
- **Personality/Behavior:** Pragmatic, profit-driven, respects punctuality and clear contracts, dislikes drama in her shop.
- **Skills:** game 45, mouthpiece 55, negotiation 70, networking 60, leadership 55
- **Attributes:** charisma 60, reliability 75, discretion 60, nerve 50
- **Potential:** game 60, mouthpiece 70, negotiation 80, networking 75, leadership 70
- **Game/Mouthpiece potential:** game 60, mouthpiece 70
- **Starting relationship:** 0
- **Trust/Loyalty/Morale/Reputation:** trust 25, loyalty 50, morale 70, reputation 50
- **Schedule:** Mon–Fri morning..afternoon; weekends off-duty
- **Availability:** `appointment`
- **Dialogue:** direct, businesslike, contract-focused
- **Conversation opportunities:** supply terms, business development, crew operations, legitimate cover
- **Recruitment eligibility:** No
- **Side objectives:** `obj_business_supply`
- **Relationship progression:** +25 → better terms; +50 → priority supply
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.6 `restaurant_owner_tony_01` — Tony Rinaldi

- **Category:** `business_contact`
- **Role:** Restaurant owner
- **District:** `lake_merritt` (Hydro-valid)
- **Primary location:** `loc_restaurant_fiori`
- **Secondary location:** null
- **Personality/Behavior:** Hospitable, proud of his kitchen, values regulars, turns away trouble, discreet about back-room meetings.
- **Skills:** game 40, mouthpiece 50, negotiation 55, networking 65, leadership 60
- **Attributes:** charisma 70, reliability 70, discretion 65, nerve 45
- **Potential:** game 55, mouthpiece 65, negotiation 70, networking 80, leadership 75
- **Game/Mouthpiece potential:** game 55, mouthpiece 65
- **Starting relationship:** 0
- **Trust/Loyalty/Morale/Reputation:** trust 30, loyalty 60, morale 75, reputation 55
- **Schedule:** daily midday..late_night; closed overnight
- **Availability:** `always`
- **Dialogue:** welcoming, hospitable, quietly observant
- **Conversation opportunities:** client dinners, private meetings, neighborhood news, favors
- **Recruitment eligibility:** No
- **Side objectives:** `obj_client_dinner`
- **Relationship progression:** +20 → regular table; +40 → private room access
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.7 `rival_pimp_deacon_01` — Deacon

- **Category:** `rival`
- **Role:** Competing operator
- **District:** `downtown` (Hydro-valid)
- **Primary location:** `loc_hotel_marlowe`
- **Secondary location:** `loc_venue_grand_orpheum`
- **Personality/Behavior:** Confident, territorial, polite to your face while working your crew, probes for weakness.
- **Skills:** game 65, mouthpiece 75, negotiation 70, networking 80, leadership 75
- **Attributes:** charisma 80, reliability 40, discretion 55, nerve 80
- **Potential:** game 80, mouthpiece 85, negotiation 80, networking 85, leadership 80
- **Game/Mouthpiece potential:** game 80, mouthpiece 85
- **Starting relationship:** -25
- **Trust/Loyalty/Morale/Reputation:** trust 0, loyalty 0, morale 80, reputation 70
- **Schedule:** rotating; evenings at the hotel or venue
- **Availability:** `rare`
- **Dialogue:** smooth, competitive, probing
- **Conversation opportunities:** rivalry, crew poaching attempts, territory, threats (non-explicit, non-coercive posturing)
- **Recruitment eligibility:** No (antagonist, never a recruit)
- **Side objectives:** `obj_rival_watch`
- **Relationship progression:** negative only; relationship can worsen through conflict
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.8 `client_eleanor_01` — Eleanor Whitmore

- **Category:** `recurring_client`
- **Role:** Recurring client
- **District:** `lake_merritt` (Hydro-valid)
- **Primary location:** `loc_private_whisper_room`
- **Secondary location:** `loc_restaurant_fiori`
- **Personality/Behavior:** Discreet, wealthy, values privacy and punctuality, pays well for reliability, hard to earn trust.
- **Skills:** game 50, mouthpiece 60, negotiation 65, networking 55, leadership 45
- **Attributes:** charisma 65, reliability 80, discretion 90, nerve 35
- **Potential:** game 60, mouthpiece 70, negotiation 75, networking 65, leadership 55
- **Game/Mouthpiece potential:** game 60, mouthpiece 70
- **Starting relationship:** 10
- **Trust/Loyalty/Morale/Reputation:** trust 20, loyalty 40, morale 70, reputation 60
- **Schedule:** by appointment; evenings
- **Availability:** `appointment`
- **Dialogue:** reserved, precise, discreet
- **Conversation opportunities:** private meetings, client needs, discretion, feedback
- **Recruitment eligibility:** No (clients are not crew)
- **Side objectives:** `obj_client_dinner`, `obj_private_meet`
- **Relationship progression:** +25 → standing appointment; +50 → private trust
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.9 `apartment_landlord_01` — Harold Greer

- **Category:** `business_contact`
- **Role:** Landlord / property manager
- **District:** `west_oakland` (Hydro-valid)
- **Primary location:** `loc_apartment_block_oak`
- **Secondary location:** null
- **Personality/Behavior:** Gruff, rent-focused, tolerant of quiet tenants, quick to evict trouble, not easily impressed.
- **Skills:** game 35, mouthpiece 40, negotiation 45, networking 35, leadership 40
- **Attributes:** charisma 40, reliability 65, discretion 45, nerve 50
- **Potential:** game 50, mouthpiece 55, negotiation 60, networking 50, leadership 55
- **Game/Mouthpiece potential:** game 50, mouthpiece 55
- **Starting relationship:** -10
- **Trust/Loyalty/Morale/Reputation:** trust 15, loyalty 30, morale 55, reputation 35
- **Schedule:** Mon–Sat morning..afternoon; evenings off-duty
- **Availability:** `appointment`
- **Dialogue:** blunt, impatient, property-focused
- **Conversation opportunities:** apartment access, tenant issues, rent, quiet arrangements
- **Recruitment eligibility:** No
- **Side objectives:** none (environmental contact)
- **Relationship progression:** +15 → lenient on noise; +30 → after-hours access
- **Decline reasons:** N/A
- **Leave conditions:** N/A
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

### 6.10 `recruit_jessie_01` — Jessie

- **Category:** `potential_recruit`
- **Role:** Potential recruit
- **District:** `downtown` (Hydro-valid)
- **Primary location:** `loc_club_velvet_rail`
- **Secondary location:** `loc_gathering_the_stoop`
- **Personality/Behavior:** Cautious, new to the city, wants steady work and protection, loyal once trust is earned, easily spooked by heavy-handedness.
- **Skills:** game 25, mouthpiece 35, negotiation 30, networking 40, leadership 20
- **Attributes:** charisma 55, reliability 50, discretion 50, nerve 30
- **Potential:** game 60, mouthpiece 65, negotiation 60, networking 70, leadership 55
- **Game/Mouthpiece potential:** game 60, mouthpiece 65
- **Starting relationship:** 0
- **Trust/Loyalty/Morale/Reputation:** trust 15, loyalty 35, morale 60, reputation 20
- **Schedule:** day..early_evening at the club or stoop; late_night off-duty
- **Availability:** `scheduled`
- **Dialogue:** earnest, nervous, hopeful, direct
- **Conversation opportunities:** steady work, safety, crew role, what the player offers
- **Recruitment eligibility:** Yes
- **Recruitment requirements:** relationship ≥ 15, reputation ≥ 5, game ≥ 15 or mouthpiece ≥ 20, not pressured
- **Side objectives:** `obj_recruit_jessie`
- **Relationship progression:** +25 → recruitment conversation; +50 → crew earner; +75 → trusted associate
- **Decline reasons:** player too aggressive, insufficient protection offered, needs more time
- **Ask for time:** wants to sleep on it and talk to someone she trusts first
- **Leave conditions:** morale ≤ 20, relationship ≤ -40, feeling unsafe or disrespected
- **Persistence/multiplayer:** `persistent`, `server_owned_shared`

## 7. Recruitment system summary `[PROPOSED]`

- Pimp players may approach eligible adult NPCs (`potential_recruit`, conditionally `club_owner_manager`).
- Recruitment depends on player Game, Mouthpiece, reputation, relationship, and circumstances — never automatic.
- NPCs may `accept`, `decline`, or `ask_for_time`.
- Recruited NPCs voluntarily join the crew and can become earners.
- Each recruited NPC tracks individual loyalty, morale, preferences, skills, and progression.
- NPCs can leave if relationships deteriorate.
- Recruitment ownership is server-enforced (see `PIMP_001_RECRUITMENT_OWNERSHIP_RULES.md`).
- All interactions adult, voluntary, consensual, non-explicit. No trafficking, coercion, forced recruitment, underage characters.

## 8. Required Ziva implementation change `[PROPOSED - not implemented here]`

The current `npc_builder.gd` branches on `npc_key == "boss_female_01"`:

```gd
if npc_key == "boss_female_01":
    # dress build (uses colors["dress"])
else:
    # standard build (uses colors["blazer"], ...)
```

Lola's ID is `performer_lola_01`, not `boss_female_01`, yet she is assigned the `dress` visual build variant. Under the current code, Lola would receive the standard build. **Ziva must change `npc_builder.gd` to branch on `data["visual_build_variant"]` instead of the NPC key:**

```gd
if data["visual_build_variant"] == "dress":
    # dress build
else:
    # standard build
```

This change is **required** for the roster to be visually correct but is **not implemented** in this assignment (no production code changes permitted).

## 9. Compatibility findings `[PROPOSED]`

| Concern | Finding |
|---|---|
| `npc_builder.gd` reads `NpcRoster.NPCS` | Satisfied: proposed `const NPCS: Dictionary` on `class_name NpcRoster extends RefCounted`. |
| `npc_builder.gd` reads `display_name`, `height_m`, `colors` | Satisfied: all three are required Layer 1 fields. |
| `npc_builder.gd` branches on `npc_key == "boss_female_01"` | Incompatible with explicit `visual_build_variant`. Requires Ziva change (Section 8). |
| Vehicle roster convention mirrored | Yes: `class_name NpcRoster extends RefCounted`, `const NPCS: Dictionary`. |
| `test_vehicle_roster.gd` pattern | A future `test_npc_roster.gd` can validate `NPCS.has(k)` and required Layer 1 fields. |
| Gameplay data (skills, relationships, schedules) | Stored in Layer 2 of `NPCS`; Layer 3 persistent state stored separately in Gateway persistence. `npc_builder.gd` does not read them. |
| NPC vs player skills | NPC `skills`/`potential` are NPC-owned current ability and ceiling. Player skills live on the player character and are distinct. |

## 10. Information missing from the current NPC design `[PROPOSED]`

- No `npc_roster.gd` exists at all (only `.uid`).
- No owner-approved NPC values (all values in Section 6 are proposed).
- `visual_build_variant` requires the `npc_builder.gd` implementation change (Section 8) to take effect visually.

## 11. Assumptions requiring owner approval `[PROPOSED]`

All roster entries and schema values in this document are proposed. Specifically requiring approval:

1. Creation of `data/npcs/npc_roster.gd` and its exact schema/fields.
2. The three-layer architecture and the separation of Layer 3 persistent state from `NPCS`.
3. The `visual_build_variant` field and the required `npc_builder.gd` implementation change.
4. Every NPC name, ID, role, district, location, skill, attribute, potential, relationship, trust, loyalty, morale, reputation value.
5. Every `colors` palette and `height_m`.
6. Every schedule block and availability class.
7. Every recruitment threshold and outcome rule.
8. Every side objective, decline reason, and leave condition.
9. Every `relationship_progression` tier.
10. The persistent/ambient and multiplayer_behavior classification per NPC.
11. Whether gameplay data lives in `NPCS` Layer 2 or a separate structure.

## 12. What is NOT approved

- No NPC value in this document is approved.
- No runtime code is implemented.
- `npc_builder.gd` is not modified.
- The dependency `npc_builder.gd` → `NpcRoster.NPCS` remains broken until `npc_roster.gd` is created post-approval.

## 13. Open questions for owner

- Should `NpcRoster.NPCS` hold only visual fields (Layer 1) with gameplay data in a separate registry, or the combined Layer 1+2 structure as proposed?
- Is conditional recruitment of `madam_rosalie_01` acceptable, or should she never be a crew member?
- Should `rival_pimp_deacon_01` ever be recruitable under any circumstance? (Proposed: never.)
- Should Ziva's `npc_builder.gd` change (branch on `visual_build_variant`) be approved for a follow-up implementation task?
