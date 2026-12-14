# Italian (it) — translator notes

## Glossary
- hero → eroe / eroi (tutorial "adventurers" also → eroi)
- party → gruppo · guild → gilda · guild master → maestro (Nora: "Maestro")
- dungeon → dungeon · floor → piano · clear → completare / completamento · first clear → primo completamento
- chest → forziere · gear → equipaggiamento · inventory/storage/warehouse → inventario
- rebirth → rinascita (stamp REBORN → RINATO) · gift → dono · enchant → incantamento (enchanted → incantato)
- job → classe · quest → missione (daily/weekly → giornaliere/settimanali) · raid boss → boss del raid
- roster → rosa · hire → assumere · training → addestramento · merchant → mercante · gold → oro · reroll → rilanciare
- Rarities: Comune < Non comune < Raro < Epico < Leggendario < Mitico < Antico < Divino
- Jobs: Guerriero, Ladro, Mago, Sacerdote, Cavaliere, Ninja, Saggio, Vescovo
- Forecast: Safe Sicuro / Fair Fattibile / Hard Difficile / Hopeless Disperato
- Stat abbreviations kept in English (STR MAG AGI DEX HP ATK EXP XP Lv, plus DEF/MDEF/P.DEF/M.DEF and P.Def/M.Def in effect lines for consistency).
- Stamps: VENDUTO, RISCOSSO, ARRIVATO, ASSUNTO, RINATO, NUOVO.

## Item name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}` → "Spada di ferro della forza" (Mighty Iron Sword).
Enchant words are invariable genitive phrases ("della forza", "del titano", "dell'arcimago", "delle rune") so no gender agreement with the gear noun is needed. Three exceptions are adjectives that are gender-invariable in the singular: "antidrago", "antidemone", "letale". Gear names are noun + material phrase ("Spada di ferro", "Pavese d'acciaio"); dragonscale gear uses "draconico/draconica" agreeing with the noun (fixed per item, not affected by the template).

## Names
- Unique heroes: Vecchio Gherardo (Old Garrett), Lira Scrutastelle (Stargazer Lyra), Brando d'Argento (Silver Bran), Silvenna la Verde (Verdant Sylwen).
- Random heroes: Italian names with a medieval/chivalric feel, not transliterations. m: Aldo→Alarico, Roland→Orlando, Sieg→Rinaldo; f: Mira→Bianca, Celes→Fiamma, Freya→Rosmunda; dem (beastfolk, rough/cute word-names): Grum→Gromo, Nyarun→Micio, Nemu→Ghiro, Brock→Macigno. All 90 unique, ≤ 8 letters. Avoided Popo (in Italian "popò" = poop) and famous characters (Pippo, Pimpa, Zagor).
- Nora stays "Nora".

## Ambiguities / notes for the lead
- `Items.itm_old_gear` "Ancient Gear": read as a mechanical cog (next to Steel Cog) → "Ingranaggio antico". If it means old equipment, change to "Equipaggiamento antico".
- `UI.PartyIcon.leaderParty` → "Gruppo di {1}". The source note says Hub.luau strips "'s Party" by pattern; that will not match in Italian.
- `UI.inbox` and `UI.post.title` both → "Posta".
- `UI.plusGear` "Plus (+1~)" kept as is (unclear meaning; looks like a filter label).
- `UI.explore.*` combat lines reordered as "{1} colpisce {2}: {3} danni" (placeholders kept).
- "Deep X" dungeons → "X profondo/profonda" (e.g. "Fortezza di ferro profonda").
- Decimal points in numbers kept as in source (×0.7, 1.5%) even though Italian normally uses a comma.
