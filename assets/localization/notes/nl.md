# Dutch (nl) — translator notes

## Core glossary
| EN | NL |
| --- | --- |
| hero / adventurer | held (pl. helden) |
| party | groep ("Groep van {1}", "Groep {1}") |
| guild / guild master | gilde / meester |
| dungeon | kerker |
| chest / treasure chest | kist / schatkist |
| gear | uitrusting; Equip = Uitrusten, Unequip = Afdoen |
| inventory / storage | inventaris (both concepts, one word) |
| rebirth / reborn | wedergeboorte / HERBOREN |
| gift | gave |
| enchant / enchanted | betovering / betoverd |
| job | klasse (also the Job button) |
| quest / daily / weekly | quest / dagquest / weekquest |
| raid boss / boss | raidbaas / baas |
| roster | ledenlijst; members = leden |
| hire / reroll | inhuren / herrollen (button "Herrol") |
| merchant | handelaar |
| floor | verdieping |
| clear (a dungeon) | voltooien ("Voltooid!", "Eerste voltooiing") |
| posting (hire desk) | vacature |
| Rarities | Gewoon < Ongewoon < Zeldzaam < Episch < Legendarisch < Mythisch < Oeroud < Goddelijk |
| Jobs | Krijger, Dief, Magiër, Priester, Ridder, Ninja, Wijze, Bisschop |
| Forecast | Safe Veilig / Fair Haalbaar / Hard Zwaar / Hopeless Kansloos |
| P.Def / M.Def | F.Def (fysiek) / M.Def; DEF/MDEF kept |

## Item name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}`. Enchant words are invariable archaic-genitive phrases placed after the gear name, almost all "der …" (one "des doods", one "van adamant"), e.g. "IJzeren zwaard der kracht", "Mithrildolk der drakendoders". No gender/case agreement needed.
Gear names: sentence case; material adjectives agree with the noun gender when standalone (het: "Hemels zwaard", de: "Hemelse dolk"); other materials are compounds ("Mithrilzwaard", "Drakenschubharnas").

## Names
- Unique heroes: Old Garrett → Ouwe Gerrit; Stargazer Lyra → Sterrenkijkster Lyra; Silver Bran → Zilveren Bram; Verdant Sylwen → Woudgroene Sylwen.
- Random heroes: old Dutch/Frisian/medieval names. m: Aldo→Aldert, Victor→Walewein, Roland→Radboud; f: Mira→Merel, Luna→Liedewij, Freya→Yfke; dem (cute/rough sound words): Grum→Grom, Nyarun→Mauwke, Nemu→Dommel, Trol→Knoest. All 90 unique.

## Ambiguities / flags
- `UI.PartyIcon.leaderParty` → "Groep van {1}": the note says Hub.luau strips "'s Party" with a pattern; this Dutch form will not match it.
- `UI.form` ("Form") — unclear meaning; translated as "Formatie".
- `UI.chestResult.kindChests` ("{1} Chests") — unknown what {1} is (kind name vs number); used "{1} kisten".
- `UI.xpEach` / `UI.xpEachGain` — "each" assumed to mean each hero; used "elk".
- `UI.rareMirror` ("May drop") → "Mogelijke buit".
- `Items.itm_old_gear` ("Ancient Gear") read as a cog (material) → "Oeroud tandwiel".
- Decimal points kept as in source (×0.7, 1.5%) per style guide, though Dutch normally uses a comma.
- A few grid gear names exceed 24 chars (max 27: "Stergesmeed lamellenpantser", "Zegelring van de veroveraar").
