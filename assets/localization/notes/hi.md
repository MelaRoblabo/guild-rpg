# Hindi (hi) notes

## Core glossary
| EN | HI |
|---|---|
| hero / heroes / adventurers | हीरो |
| party | पार्टी |
| guild / guild master | गिल्ड / मास्टर |
| dungeon | डंजन |
| chest | चेस्ट |
| gear | गियर |
| inventory / storage | इन्वेंटरी |
| rebirth / reborn | पुनर्जन्म |
| gift (innate perk) | खूबी (avoids "gift = present") |
| enchant / enchanted | एनचैंट / एनचैंटेड |
| job | क्लास (Indian gamers say "class") |
| quest / daily / weekly | क्वेस्ट / डेली / वीकली |
| raid boss | रेड बॉस |
| roster | रोस्टर |
| hire | भर्ती |
| training / train | ट्रेनिंग / ट्रेन |
| merchant | व्यापारी |
| floor | मंज़िल |
| clear | क्लियर |
| equip / unequip | पहनाओ / उतारो |
| unique (hero) | ख़ास |
| job posting | नोटिस |
| Rarities | कॉमन < अनकॉमन < रेयर < एपिक < लेजेंडरी < मिथिक < एंशिएंट < डिवाइन (English loot loanwords, as in BGMI/Free Fire) |
| Forecast | Safe सुरक्षित / Fair बराबरी / Hard मुश्किल / Hopeless नामुमकिन |
| Races | अनडेड, दानव, पशु, यंत्र (construct), वनस्पति, आत्मा, जलचर, ड्रैगन |

Stat abbreviations kept in Latin: STR MAG AGI DEX HP ATK EXP XP Lv Max, and also DEF / MDEF / P.DEF / M.DEF (used in enchant effect lines too). Lifesteal = लाइफ़स्टील, Aggro = एग्रो, Thorns = पलटवार, Crit Dmg = क्रिट डैमेज.

## Item name template
`UI.Loc.itemNameWithEnchant` = `{1} {2}` (enchant word first, normal Hindi adjective order: "शक्तिशाली लोहे की तलवार").
Hindi adjectives ending in -आ inflect for gender, so every enchant word is an **invariant** adjective/epithet (endings -ई, -ी, -दार, -शाली, -रोधी, -घाती, -संहारी, or a noun used appositively like छाया, पशुराज, रक्तराज, संजीवनी). No genitive का/की/के is used, so no agreement with the gear noun is needed. Gear names themselves may contain an internal genitive (लोहे की तलवार / लोहे का खंजर) which was chosen per noun gender.

## Names
- Unique heroes: epithet translated + name transliterated: Old Garrett → बूढ़ा गैरेट, Stargazer Lyra → तारादर्शी लायरा, Silver Bran → रजत ब्रान, Verdant Sylwen → हरित सिल्वेन. Nora → नोरा.
- Random heroes: new Indian-fantasy names with an epic/Sanskritic ring, avoiding famous mythological characters and celebrities. m: Aldo → वीरेन, Sieg → अर्णव, Baldo → वज्रेश. f: Mira → अनिका, Luna → निहारिका, Freya → विद्युता. dem (rough/cute folk names): Grum → गुर्रा, Popo → पुपु, Nyarun → म्याँरू. All 90 unique.

## Ambiguities / flags for the lead
- `UI.form` "Form": translated as formation (फ़ॉर्मेशन), based on src/client/ui/Words.luau context (party formation screen).
- `UI.PartyIcon.leaderParty` → "{1} की पार्टी". As the source note says, Hub.luau strips "'s Party" by pattern; that will not match Hindi.
- Stamps (CLAIMED/SOLD/REBORN/HIRED/NEW/JOINED): Devanagari has no caps; short words used (लिया, बिका, पुनर्जन्म!, भर्ती!, नया, जुड़ा).
- `UI.backIn` / `UI.leavesIn` / `UI.arrivesIn` / `UI.login.nextIn` are labels followed by a separate clock; translated as noun-like labels (वापसी, जाएगा, पहुँचेगा, अगला). Check that they read well with the time placed after them.
- Item "Ancient Gear" was read as a machine cog (प्राचीन कलपुर्ज़ा), not as equipment.
- Duration units: मि. / से. / घं. (Hindi abbreviations) instead of m/s/h.
