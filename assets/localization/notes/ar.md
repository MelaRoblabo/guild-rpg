# Arabic (ar) localization notes

## Core glossary
| EN | AR |
|---|---|
| hero / heroes (also tutorial "adventurers") | بطل / أبطال |
| party | فريق (Party 2 = الفريق 2; Mira's Party = فريق {1}) |
| guild / guild master | النقابة / سيّد النقابة (Nora says "يا سيّدي") |
| dungeon | زنزانة / زنزانات (the usual Arabic gaming term) |
| chest / treasure chest | صندوق / صندوق كنز |
| gear | عتاد |
| inventory / storage | المخزن |
| rebirth / reborn | الانبعاث / مُنبعِث |
| gift (innate perk) | موهبة |
| enchant / enchanted | سحر / مسحور |
| job | مهنة |
| stats | القدرات |
| quest / daily / weekly | مهمة / يومي / أسبوعي |
| raid boss | زعيم الغارة |
| roster | السجل |
| hire | توظيف (imperative وظّف) |
| training | التدريب |
| merchant | التاجر |
| floor | الطابق |
| clear (a dungeon) | اجتياز (imperative اجتز) |
| reroll | أعِد الرمي / إعادة الرمي |
| Rarities | عادي < غير شائع < نادر < ملحمي < أسطوري < خرافي < عتيق < سماوي |
| Forecast | Safe آمن · Fair متكافئ · Hard صعب · Hopeless ميؤوس |
| Jobs | محارب، لص، ساحر، كاهن، فارس، نينجا، حكيم، أسقف |
| Shield / mechanical gear | ترس = shield only; a cog/gear is مُسنَّنة, so the two never clash |

STR/MAG/AGI/DEX/HP/ATK/EXP/XP/Lv/Max Lv/Robux/OK/Zzz stay in Latin letters. DEF, MDEF, P.DEF and M.DEF are not on the do-not-translate list, so I translated them (دفاع / دفاع سحري / دفاع جسدي).

## Item name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}` (gear name first, then the enchant word). Each enchant word is a phrase that starts with the preposition لـ ("of/for the …"). It never has to agree in gender, number or case with the gear name, so it works after any gear name: "سيف حديدي للأقوياء" (Mighty Iron Sword), "عباءة حريرية للحكماء", "ناب الذئب لقاتلي التنانين". Tiers stay clearly ordered, for example للأقوياء → للأشدّاء → للجبابرة, and لصيّادي → لقاهري → لقاتلي التنانين. Gear names are noun phrases that also work alone. Material adjectives agree with each base noun's gender (سيف حديدي / صدرية حديدية).

## Names
- Unique heroes use an epithet and an adapted name: الشيخ غاريت (Old Garrett), ليرا راصدة النجوم (Stargazer Lyra), بران الفضّي, سيلوين الخضراء.
- Random heroes get new Arabic-script names with an epic/classical feel, not transliterations. Male names are heroic classical words, e.g. Aldo→رعد ("thunder"), Hal→ضرغام ("lion"), Baldo→صمصام ("sharp sword"). Female names are poetic, e.g. Sophia→ثُريّا ("Pleiades"), Lin→لُجين ("silver"). Demi-human names are cute or rough creature-like coinages, e.g. Grum→غُرغُر, Faran→فَنَك ("fennec"), Nemu→نُعاس ("sleepy"). All 90 are unique, have at most 7 letters, and are not famous people or characters.
- Nora = نورا.

## Cultural adaptations (lead may want to review)
- Divine rarity = سماوي ("heavenly"), not إلهي, to avoid "godly" wording for Arabic audiences. Because of this, the Celestial gear material is فلكي ("astral") so the two don't clash.
- I adapted god- and prophet-related names: Godslayer→قاهر الأساطير ("vanquisher of legends"), Prophet's Robe→رداء العرّاف ("seer's robe"), Martyr's Vestment→حُلّة الفداء ("sacrifice"), Requiem→المرثية ("elegy"), Judgment→الحُكم ("verdict"), Divine Wrath→غضب السماء ("wrath of the heavens"), Godspeed enchant→للبرق ("lightning"). Bishop/Archbishop/Saint stay أسقف/أساقفة/قدّيس as classic fantasy classes.
- Rod = عصا قصيرة ("short staff") because قضيب has an unwanted meaning.

## Ambiguous source strings
- `UI.form` "Form": unclear whether it means formation or a form screen. I used التشكيل ("formation").
- `UI.rareMirror` "May drop": I wrote قد تسقط (feminine, assuming an item or chest is the subject).
- `UI.faceWillChange` "Your face will change": the face is the hero's, so I wrote سيتغيّر الوجه ("the face will change").
- `UI.PartyIcon.leaderParty`: Arabic puts the name after the noun (فريق {1}). The "'s Party" pattern strip in Hub.luau:1305 will not work for Arabic.
- `UI.HubState.thousands/millions`: I kept K/M for tight cells.
- Time units: {1}د minutes, {1}ث seconds, {1}س hours.
- Arabic UI text is right-to-left. Mixed Latin tokens (ATK, Lv, XP) and numbers will need bidi-safe rendering in Roblox TextLabels.
