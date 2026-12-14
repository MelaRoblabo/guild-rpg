# German (de) localization notes

Informal "du" throughout. The approved tutorial text (`existing`) was copied unchanged, and its terms decided the glossary ("Gilde", "Dungeons", "Beute", "Abenteurer", "Beruf", "einstellen", "Lager").

## Glossary
| EN | DE |
|---|---|
| hero / heroes | Held / Helden (the tutorial's "adventurers" stay "Abenteurer", as approved) |
| party | Gruppe |
| guild / guild master | Gilde / Meister |
| dungeon | Dungeon (pl. Dungeons) |
| chest | Truhe |
| gear | Ausrüstung |
| inventory / storage / warehouse | Lager (one term, because approved hint_06 uses "Lager") |
| rebirth / reborn | Wiedergeburt / wiedergeboren (stamp: WIEDERGEBOREN) |
| gift | Gabe |
| enchant / enchanted | Verzauberung / verzaubert |
| job / job change | Beruf (approved tut_16 uses "Beruf", not "Klasse") |
| hire | einstellen (button "Einstellen") |
| reroll | neu würfeln / Neuwurf |
| roster | Heldenliste (slot upgrade: Heldenplatz) |
| training | Training / Trainingsplatz |
| upgrade(s) | Ausbau / ausbauen |
| quest / daily / weekly | Quest / Täglich (Dailys) / Wöchentlich (Wochenquests) |
| raid boss | Raidboss |
| merchant | Händler |
| floor | Ebene |
| clear (dungeon) | abschließen; "Clear!" = "Geschafft!"; first clear = Erstabschluss |
| rarities | Gewöhnlich < Ungewöhnlich < Selten < Episch < Legendär < Mythisch < Uralt < Göttlich |
| forecast | Safe = Sicher, Fair = Machbar, Hard = Schwer, Hopeless = Aussichtslos |
| jobs | Krieger, Dieb, Magier, Priester, Ritter, Ninja, Weiser, Bischof |
| stats | STR/MAG/AGI/DEX/HP/ATK/EXP/XP/Lv stay in English. DEF/MDEF/P.DEF/M.DEF also stay, so the enchant effect lines match the UI labels. |

## Item name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}`. Each enchant word is a fixed genitive phrase that goes after the gear name, so it never has to agree with the gear's gender or case: "der Kraft", "des Titanen", "des Drachentöters", "der Unsterblichkeit". Examples: "Eisenschwert der Kraft", "Ring der Macht des Titanen". The double genitive is normal Diablo-style German.

Gear names are compound nouns. If a compound would run past 16 letters, it gets a hyphen, for example "Orichalkum-Kriegshammer" and "Drachen-Breitschwert". Dragonscale is shortened to "Drachen-" to keep names short. The longest names are about 25 characters, such as "Orichalkum-Lamellenpanzer".

## Names
- **Unique heroes:** "Der alte Garrett", "Sternseherin Lyra", "Bran der Silberne", "Sylwen die Grüne". The given names are kept and the epithets are made German.
- **Random heroes:** old Germanic / medieval names with a fantasy feel, all different from the source and all unique.
  - Male examples: Aldo→Arnulf, Sieg→Siegbert, Dylan→Dankwart.
  - Female examples: Sophia→Swanhild, Rosalie→Roswitha, Freya→Frauke.
  - Demi-human names are rough or cute: Grum→Grumpel, Nyarun→Schnurri, Popo→Puschel, Trol→Trumm.
  - All names have 8 letters or fewer.

## Ambiguities / flags
- `UI.PartyIcon.leaderParty` "{1}'s Party" → "Gruppe {1}". German has no safe possessive for names ending in -s. Hub.luau strips "'s Party" with a pattern, so that code needs a localized fix. Also, "Gruppe {1}" for a leader name looks the same as `partyN` "Gruppe {1}" for a number.
- `UI.form` "Form": the context is unclear (look? formation?). It was kept as "Form".
- `Items.itm_old_gear` "Ancient Gear": I read it as a cog (a material, listed next to Steel Cog) → "Antikes Zahnrad". If it means old equipment, it should be "Alte Ausrüstung".
- `UI.explore.again` / `hits` / `crit`: I read "for {N}" as a damage number and rendered it as "{N} Schaden".
- `UI.reborn` → "WIEDERGEBOREN" (13 characters) and `UI.HireDone.hiredStamp` → "EINGESTELLT" (11 characters) are long for stamps. `login.joined` became "DABEI" to keep it short.
- Some long single words could overflow narrow cells: `UI.Settings.notifications` → "Mitteilungen", `UI.autoRepeat` → "Auto-Wiederholen", `UI.bulkSell` → "Massenverkauf".
- Decimal points in effect lines (×0.7, 1.5%) were kept as in the source. German would normally use a comma.
- Time and number suffixes (m/s/h, K/M) were kept as in English.
