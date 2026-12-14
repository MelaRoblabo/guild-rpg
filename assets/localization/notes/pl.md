# Polish (pl) — translator notes

Informal "ty" throughout. Nora speaks as a woman ("pracuję", "pomogę"). I avoided gendered past tense for the player (e.g. tut_01 "Od dziś to ty prowadzisz tę gildię", tut_18 "gdy ci się spodobają").

## Glossary
| EN | PL |
|---|---|
| hero / heroes (adventurers) | bohater / bohaterowie |
| party | drużyna |
| guild / guild master | gildia / mistrz gildii ("Mistrzu" as address) |
| dungeon / floor | loch (pl. lochy) / piętro |
| clear (a dungeon) | przejść (loch), "Pierwsze przejście"; "Clear!" stamp = "Sukces!" |
| chest / rare chest | skrzynia / rzadka skrzynia |
| gear | sprzęt |
| Inventory (warehouse) / Storage | Magazyn (kept separate from "sprzęt" because "ekwipunek" means both gear and inventory in Polish) |
| roster | skład |
| hire / recruit | zatrudnić |
| training / Training Grounds | trening / Plac treningowy |
| rebirth / reborn | odrodzenie; stamp REBORN = "ODRODZENIE" |
| gift (innate perk) | dar |
| enchant / enchanted | zaklęcie / zaklęty |
| job / job change | klasa ("Klasa" button) |
| quest / daily / weekly | zadanie / dzienne / tygodniowe |
| raid boss / raid | boss rajdowy / rajd |
| merchant | kupiec |
| Inbox / Post | Poczta |
| reroll | losuj / przelosować |
| Rarities | Pospolity < Niepospolity < Rzadki < Epicki < Legendarny < Mityczny < Starożytny < Boski |
| Forecast | Safe "Bezpiecznie", Fair "Możliwe", Hard "Trudno", Hopeless "Beznadziejnie" |
| Jobs | Wojownik, Złodziej, Mag, Kapłan, Rycerz, Ninja, Mędrzec, Biskup |

Stat abbreviations STR/MAG/AGI/DEX/HP/ATK/EXP/XP/Lv stay. I also kept DEF/MDEF/P.DEF/M.DEF (and "P.Def"/"M.Def" in effect lines) in English, so they match ATK. Polish alternatives would be OBR/OBR.M. Compact numbers stay as K/M to fit tight cells (Polish would normally write "tys."/"mln").

## Item-name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}`. Every enchant word is an invariable genitive phrase, so the gear's gender doesn't matter. For example "Żelazny miecz siły" (Mighty Iron Sword), "Smocza rondasza smokobójcy", "Pierścień mocy wampira". The 59 enchant words are all different from each other. I chose them so they don't repeat the ring/amulet "of X" words, e.g. str_3 = "olbrzymów" rather than "tytana", because "Ring of the Titan" is already "Pierścień tytana". Generic gear uses a material adjective that agrees with the noun's gender (żelazny/żelazna/żelazne). Where an adjective doesn't work I used an invariable phrase after the noun ("Kostur ze smoczej kości", "Kostur z Drzewa Świata").

Gear nouns I used: lamellar = karacena (Polish historical scale armour), plate = pancerz, round shield = rondasza, tower shield = pawęż, stiletto = mizerykordia, falchion = tasak, broadsword = pałasz, mantle = opończa. Dragonscale and dragonsilk are both shortened to "smoczy/smocza". This causes no duplicates, because each material is used in a different gear category. Unique gear names are capitalised as proper names ("Wilczy Kieł", "Kieł Żmii"), and generic gear names use sentence case.

## Names
- Unique heroes: Old Garrett = "Stary Garret", Stargazer Lyra = "Gwiazdooka Lira" ("star-eyed"), Silver Bran = "Srebrny Bran", Verdant Sylwen = "Leśna Sylwen".
- Random heroes: Old-Slavic fantasy names, at most 8 letters and all unique.
  - Male examples: Aldo→Radomir, Sieg→Ratibor, Kai→Dobran.
  - Female examples: Mira→Mirela, Iris→Iskra, Freya→Marzanna.
  - Demi-human names are cute or rough nicknames, e.g. Grum→Grom, Popo→Kropka, Ogg→Kudłak. Some are fae-like, e.g. Sylphy→Rosiczka.
  - I avoided famous characters (Witcher names, Treebeard's Polish name "Drzewiec"). For the same reason Treant = "Leszy" (a Slavic forest spirit) and Raid boss = "Bies cienia".

## Ambiguities / issues for the lead
- `UI.PartyIcon.leaderParty` = "Drużyna: {1}" (this avoids putting the name in the genitive). **The note says Hub.luau:1305 strips "'s Party" with a pattern. That code will not match the Polish string.**
- `Items.itm_old_gear` "Ancient Gear": I assumed it means a cog or mechanism, not equipment, and translated it as "Prastary mechanizm".
- `UI.form` "Form": the context is unclear. I assumed it means formation and used "Szyk".
- `UI.chestOpen.partyGold` "From the party {1}", `UI.chestOpen.stronger` "Stronger for {1}" and `UI.chestResult.kindChests` "{1} Chests": it is unclear what goes into {1}. I used the "Label: {1}" form so any value fits.
- Plurals: Polish has 3 plural forms. Lines with counts are written as "Label: {1}" to avoid wrong agreement (e.g. "Pozostało dni: {1}", "Sprzedane przedmioty: {1}"). "{1} dni" and "{1} razy" are correct for every count ≥2. `UI.chestResult.oneSold` assumes {1}=1.
- Combat log lines `explore.hits`/`explore.crit` use an arrow ("{1} → {2}: {3}") because the target name would otherwise need the accusative case.
