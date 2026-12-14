# Send Heroes for Loot — Localization style guide

Game: a cozy-but-adventurous fantasy idle RPG on Roblox. The player is the new **guild master**: hires heroes, sends parties of heroes to dungeons, they bring back treasure chests full of gear; better gear → deeper dungeons. Heroes can be trained, change jobs, and be **reborn** (rebirth: level resets, stats halved, gets a bonus). Nora is the friendly guild receptionist who guides the player. Audience: 13+, worldwide Roblox players, many on phones. Tone: warm, energetic, classic fantasy (think tabletop/JRPG guild), never edgy, no slang that ages badly, no profanity.

## Hard rules
1. **Placeholders**: keep `{1}`, `{2}`, `{3}` exactly (you may reorder them to fit the grammar). Never translate or drop them. `%` signs stay. Keep `×`, `−`, `+`, `/`, `▶`, `·`, `★` and numbers as in source. Keep `\n` only where the source has it (Japanese reference may contain extra line breaks; do not copy them into other languages).
2. **Do not translate** (keep exactly in Latin letters, in every language): STR, MAG, AGI, DEX, HP, ATK, EXP, XP, Lv, Max Lv (translate "Max" only if the source is the word alone and it reads naturally — otherwise keep "Max"), Robux, OK, Zzz. Game title "Send Heroes for Loot" never translated.
3. **Length**: UI words (category ui, buttons, titles, stamps, tabs) must stay about as short as the English — buttons are at most 3 words in English; aim for ≤ 1.3× the English length. Use the shortest natural game term (e.g. German "Ausrüsten" not "Ausrüstung anlegen"). Bubble/reason lines are 1 line, ≤ ~12 English words. Stamps (CLAIMED, SOLD, REBORN, JOINED) keep ALL CAPS in Latin-script languages.
4. **Consistency**: use one term per game concept throughout your language (hero, party, guild, dungeon, chest, gear, inventory, rebirth, gift, enchant, job, roster, recruit/hire, training, quest, raid boss, merchant, floor, clear, rarity names, forecast words Safe/Fair/Hard/Hopeless). Decide the term the first time and reuse it. "Hero/Heroes" is the player's adventurers (D-434: the UI says hero, not adventurer); tutorial lines that say "adventurers" may use the same word as hero or a natural synonym.
5. Address the player informally where the language allows (tu/du/você/kamu/너…? → Korean: polite 해요체; Japanese: Nora speaks polite です・ます; UI uses short plain forms).
6. No machine-literal translation of names. Translate the *feel* (see below).

## Names (do not translate literally — adapt)
- **Unique heroes** (category uniqueName: "Old Garrett", "Stargazer Lyra", "Silver Bran", "Verdant Sylwen"): epithet + given name. Translate the epithet into an evocative fantasy title natural in the language; adapt the given name to how a fantasy name would be written/pronounced there (Japanese: 星見のライラ style — katakana name; Korean hangul; Thai, Arabic, Hindi in native script; Latin-script languages keep the name or use a local spelling if it sounds more natural, e.g. Lyra→Lira in es/it/pt/pl).
- **Random hero names** (category heroName; note says gender m = male, f = female, dem = demi-human/beastfolk, any gender): do NOT transliterate the English. Give each a *different* name that sounds like a natural fantasy-hero name for players of that language (Japanese: katakana fantasy names like ジーク・リオン, not 名前 in kanji unless it reads as a fantasy name; Korean hangul; Thai/Arabic/Hindi in native script but fantasy-flavoured, not everyday office-worker names; Latin-script languages: names that feel at home there with a fantasy touch). Keep the gender and the vibe (dem names are rough/cute monster-folk names like Grum, Popo). Rules: short (≤ 8 letters in Latin script, ≤ 5 kana), unique within your language (no two keys share a translation), not a famous real person or well-known character, no rude meaning in your language, suitable for 13+.
- **Nora** (receptionist): Japanese ノーラ, Korean 노라, native script in th/ar/hi; Latin scripts "Nora".
- **Monsters, dungeons, jobs, equipment, items, signature gear, gifts, enchant words, rarities**: use the established fantasy-RPG vocabulary of that language (what players know from local releases of fantasy RPGs/MMOs). Prefer evocative over literal ("Bone Lord" → a lordly undead title, not "lord made of bones" word salad). Keep it short enough for an item card (≈ 24 characters ideal for gear names).
- **Japanese**: a `ja_ref` value is given for most master-data names; it is the designer's own Japanese and MUST be used as-is for the `ja` column.
- **Rarities** (Common → Divine, 8 tiers): use the gacha/loot terms common in that language; tiers must read as clearly ascending.
- **Jobs**: classic RPG class names of that language (Warrior, Thief, Mage, Priest, Knight, Ninja, Sage, Bishop).

## Equipment name + enchant word (important)
The game builds item names as `{enchant word} {gear name}` in English ("Mighty Iron Sword"). A localized template row `UI.Loc.itemNameWithEnchant` (Source "{1} {2}", {1}=enchant word, {2}=gear name) lets each language reorder. So:
- Translate **enchant words** (category enchant, the `.name` rows) so that they work in that template WITHOUT gender/case agreement with the gear name. In gendered/inflected languages (es, it, pt, fr, de, nl, pl, ar, hi) render them as an invariable genitive/epithet phrase that goes AFTER the gear name ("of might"-type: fr "de puissance", es "del poder", de "der Stärke", pl "siły", nl "der kracht"; ar/hi: pick a form that needs no agreement, e.g. a noun complement after the gear name), and write the template accordingly (e.g. fr `{2} {1}` → "Épée de fer de puissance"). In ja/ko/th/vi/id decide the natural order (ja "剛力の鉄の剣" = `{1}{2}` with no space; ko `{1} {2}`; vi/id/th usually `{2} {1}`).
- Gear names should be the noun phrase that works standalone AND inside the template.

## Effect lines (desc rows like "STR +3%", "vs Undead +10%", "Raid damage +20%")
Keep stat abbreviations, numbers, signs; translate the words. "vs Undead" → natural short form ("contre Morts-vivants" may be shortened to "vs Morts-vivants" — "vs" is understood worldwide; keep "vs" unless it reads badly).

## Tutorial lines (category tutorial)
Nora's spoken lines, ≤ ~12 English words each, friendly, encouraging. Existing approved translations for es, pt, fr, de, id, ja are provided in the input as `existing` — copy them unchanged for those languages. For other languages, translate in the same warm style; keep it short (they are subtitles shown in a small bubble).

## Output
JSON object `{ "<key>": "<translation>" }` for every key in the input, nothing omitted. If the English is a word that must stay English by rule 2, output it unchanged.
