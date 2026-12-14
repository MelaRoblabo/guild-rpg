# Thai (th) localization notes

## Core glossary
| EN | TH |
|---|---|
| hero / adventurer | ฮีโร่ |
| party | ปาร์ตี้ |
| guild / guild master | กิลด์ / หัวหน้ากิลด์ |
| dungeon | ดันเจี้ยน |
| chest | หีบสมบัติ (short UI form: หีบ) |
| gear | อุปกรณ์ |
| inventory / storage | คลัง |
| rebirth / reborn | จุติ / จุติแล้ว |
| gift (innate perk) | พรสวรรค์ |
| enchant | เอนชานต์ |
| job | อาชีพ |
| quest / daily / weekly | เควส / รายวัน (เดลี่ in quest names) / รายสัปดาห์ |
| raid boss | เรดบอส |
| roster | สมาชิก |
| hire | จ้าง |
| training / training grounds | ฝึก, ฝึกฝน / ลานฝึก |
| merchant | พ่อค้า |
| floor / clear | ชั้น / เคลียร์ |
| gold | ทอง |
| rarities | ธรรมดา < ดี < หายาก < เอพิค < ตำนาน < มิธิค < บรรพกาล < เทพ |
| forecast | Safe ปลอดภัย / Fair พอไหว / Hard ยาก / Hopeless สิ้นหวัง |
| jobs | นักรบ, โจร, จอมเวท, นักบวช, อัศวิน, นินจา, ปราชญ์, บิชอป |
| Nora | โนรา |

Stat abbreviations (STR, MAG, AGI, DEX, HP, ATK, EXP, XP, Lv, Max Lv, DEF, MDEF, P.DEF, M.DEF) kept in Latin. In effect lines, "P.Def" and "M.Def" are written in Thai as ป้องกันกายภาพ and ป้องกันเวท. "vs" is kept.

## Item-name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}`. In Thai, modifiers go after the noun, for example "ดาบเหล็ก ทรงพลัง" (Mighty Iron Sword) or "ดาบเหล็ก แห่งไททัน" (Titan's Iron Sword). Each enchant word is either a plain Thai adjective or verb phrase (ทรงพลัง, กำยำ, ปราบมังกร) or an "แห่ง…" (of …) epithet, so no agreement is needed. I kept a space on purpose. Roblox only wraps text at spaces, and Thai has none between words, so the space gives a break point and shows where the enchant word starts. Gear names are noun + material, for example ดาบเหล็ก, เกราะเพลทมิธริล or แหวนแห่งพลัง. Each one works on its own and inside the template.

## Hero names
- **Unique heroes:** the Thai name comes first, then a Thai epithet: การ์เร็ตผู้เฒ่า (Old Garrett), ไลราผู้อ่านดวงดาว (Stargazer Lyra), แบรนแสงเงิน (Silver Bran, "silver light"), ซิลเวนแห่งพงไพร (Verdant Sylwen, "of the greenwood").
- **Random heroes:** each one has a new name in Thai script. The names mix Western-fantasy sounds with Thai or Sanskrit-flavoured heroic words.
  - Male: Hal → ภูผา ("mountain"), Gail → อัคนี ("fire"), Leon → ลีออส.
  - Female: Luna → จันทรา ("moon"), Nadia → นภา ("sky"), Elena → เอลวีร่า.
  - Demi-human (cute or rough): Mimi → ปุยปุย, Nyarun → เหมียวริน, Grum → กรุก.
  - All 90 names are unique.

## Ambiguities and flags for the lead
1. **`UI.PartyIcon.leaderParty`**: the Thai is "ปาร์ตี้ของ{1}". The note says Hub.luau:1305 removes "'s Party" with a pattern. That will break for Thai, as for every language.
2. **Wrapping:** long Thai lines (tutorial, statHelp, item descs) have spaces between phrases, but Roblox may still overflow or break mid-word in narrow labels. Check this in Studio.
3. **`Items.itm_old_gear` "Ancient Gear"**: I read this as a mechanical cog (เฟืองโบราณ), next to Steel Cog. If it means old equipment, change it to อุปกรณ์โบราณ.
4. **`UI.chestResult.kindChests` "{1} Chests"**: it is unclear whether {1} is a count or a chest kind. I used "หีบ {1}", which works for both.
5. **`UI.form` "Form"**: I read this as party formation (จัดทัพ).
6. **`UI.plusGear` "Plus (+1~)"**: I used ตีบวก, the common Thai gamer word for +N gear.
7. **Religious terms avoided on purpose**:
   - Fallen Monk → นักพรต, not พระ.
   - Lich Abbot → ลิชอธิการ, not เจ้าอาวาส.
   - Cassock → เสื้อนักบวช, not จีวร.
8. **Nora → โนรา** is also the name of a southern Thai dance. The association is harmless.
9. **Time units**: {1} นาที / {1} วิ / {1} ชม.; K/M are kept.
