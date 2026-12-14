# Spanish (es) localization notes

Neutral Spanish, tú. Approved tutorial lines (`existing`) copied unchanged; their terms set the glossary.

## Glossary
- hero: héroe(s) (tutorial's "adventurers" stay "aventureros" in approved lines; UI "regular adventurers" became "héroes normales")
- party: grupo · guild: gremio · guild master: maestro · dungeon: mazmorra · chest: cofre · loot: botín
- gear: equipo · item: objeto · inventory: Inventario (storage-size upgrade row "Storage" = Almacén, as the approved hint_06 says "almacén")
- rebirth: renacer (verb and noun: "Bonus de renacer", "Renacer {1}"); stamp REBORN = RENACIDO
- gift: don · enchant: Encanto / Encantado · job: oficio (from tutorial) · stats: atributos · reroll: repetir
- quest: misión · daily/weekly: diarias/semanales · raid boss: Jefe de raid · raid: raid
- roster: plantilla · hire: contratar · candidate: candidato · training: entrenamiento · merchant: mercader
- floor: Piso · clear (a dungeon): superar ("¡Superada!", "1.ª superación") · boss: jefe · gold: oro · bonus: Bonus
- Rarities: Común < Poco común < Raro < Épico < Legendario < Mítico < Ancestral < Divino
- Forecast: Seguro / Parejo / Difícil / Imposible
- Def. stats: P.Def = Def.F, M.Def = Def.M (UI tags DEF.F / DEF.M, MDEF = DEFM); Aggro = Amenaza; Lifesteal = Robo de vida
- Races: No muerto, Demonio, Bestia, Constructo, Planta, Espíritu, Acuático, Dragón

## Item-name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}` (gear name, then enchant word): "Espada de hierro de fuerza".
Enchant words are all gender/number invariant: either a "de/del ..." complement ("de fuerza", "del titán"... ) or an adjective with one form for both genders ("aplastante", "letal", "doble", "magistral", "inmortal", "antidragón"). They were picked so they do not repeat a gear name's own complement (e.g. str_3 = "de los titanes" because there is "Anillo del titán"; agi_2 = "de la brisa" vs "Anillo de los vendavales"; mag_3 = "del gran hechicero" vs "Anillo del archimago"; dex_3 = "magistral" vs "Amuleto de la maestría").
Gear names: material adjectives agree with the noun where needed (Vestidura sagrada / Hábito sagrado; Espada dracónica / Mandoble dracónico for Dragonscale).

## Names
- Unique heroes: Viejo Garret (Old Garrett), Lira de las Estrellas (Stargazer Lyra), Bran de Plata (Silver Bran), Silwen la Verde (Verdant Sylwen).
- Random heroes: Spanish/medieval-Iberian fantasy names, all different from the English: m Aldo→Rodrigo, Sieg→Tristán, Victor→Pelayo; f Mira→Jimena, Aria→Brianda, Lily→Mencía; dem Grum→Grumo, Nyarun→Michí, Popo→Pompón (English "Popo" reads as "poop" in Spanish), Nemu→Siesta. All 90 unique, ≤ 8 letters.
- Treant = "Árbol viviente" (avoided Tolkien's "Ent"). "Lion King's Shield" = "Escudo del rey de los leones" (avoids Disney's "El Rey León"). "Celestine" = "Celestita" (mineral; "Celestina" is a famous literary procuress).

## Ambiguous source strings
- UI.login.button "Login": rendered "Diario" (opens the daily login bonus); title = "Bonus diario".
- UI.clear "Clear!": assumed a dungeon ("¡Superada!", feminine).
- UI.rareMirror "May drop" → "Puede soltar" (assumed: rare dungeon may drop a Mirror).
- UI.PartyIcon.leaderParty: translated "Grupo de {1}". The code note says Hub.luau strips "'s Party" by pattern; that will break for every language and needs a code fix.
- UI.chestOpen.stronger "Stronger for {1}" → "Mejora a {1}" (assumed {1} = hero name).
- UI.explore.* combat lines use "{1} golpea a {2}: {3}" because Spanish has no neat "for N" damage phrasing.
- Numbers keep the source decimal point (×0.7, 1.5%) per the style guide, even though Spanish normally uses a comma.
- "Deep X" dungeons = "X profundo/a" (Fortaleza de hierro profunda, Trono celeste profundo).
