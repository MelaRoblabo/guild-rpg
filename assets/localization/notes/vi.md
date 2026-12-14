# Vietnamese (vi) localization notes

## Core glossary
- hero / heroes: anh hùng (tutorial "adventurers" also = anh hùng)
- party: đội (party leader: đội trưởng; "Mira's Party" = "Đội của {1}")
- guild: bang hội; guild master: hội trưởng (Nora calls the player "bạn" / "Hội trưởng", herself "mình")
- dungeon: hầm ngục; floor: tầng; clear: chinh phục (stamp "Chinh phục!")
- chest: rương (Rare Chest = Rương Hiếm); loot: chiến lợi phẩm
- gear: trang bị (spoken "đồ"); item: vật phẩm; materials: nguyên liệu
- inventory / storage / warehouse: Kho đồ
- rebirth: chuyển sinh (stamp REBORN = CHUYỂN SINH)
- gift: thiên phú
- enchant: phù phép (enchanted = đã phù phép)
- job: nghề (job change button "Nghề"; manuals "Bí Kíp …")
- hire / recruit: tuyển; roster: danh sách; training: huấn luyện; reroll: đổ lại
- quest: nhiệm vụ (daily/weekly = hằng ngày/hằng tuần)
- raid boss: Boss Raid; merchant: thương nhân; Gold: Vàng
- rarities: Thường < Tốt < Hiếm < Sử Thi < Huyền Thoại < Thần Thoại < Thái Cổ < Thần Thánh
- forecast: Safe An toàn / Fair Vừa sức / Hard Khó / Hopeless Vô vọng
- jobs: Chiến Binh, Đạo Tặc, Pháp Sư, Mục Sư, Hiệp Sĩ, Ninja, Hiền Giả, Giám Mục
- races: Bất Tử (Undead), Ác Ma, Dã Thú, Khôi Lỗi (Construct), Thực Vật, Tinh Linh, Thủy Tộc, Rồng
- Kept in English: STR MAG AGI DEX HP ATK EXP XP Lv Max Lv OK Zzz Robux, plus DEF/MDEF/P.DEF/M.DEF/P.Def/M.Def (to pair with ATK; Vietnamese players know them), "Boss", "Raid", "vs".

## Item-name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}` (Vietnamese puts modifiers after the noun): "Kiếm Sắt Cường Lực" (Mighty Iron Sword).
Gear names are noun + material ("Kiếm Sắt", "Pháp Bào Lụa Trăng"). Enchant words are invariable Hán-Việt/Vietnamese adjective or genitive-like tags that read naturally after any noun (Cường Lực, Thần Tốc, Đồ Long, Huyết Vương, Titan, Đại Pháp Sư). No agreement issues in Vietnamese. I avoided gear names that repeat an enchant word (e.g. Dragonbane weapon = "Trảm Long", not "Khắc Long"; Exorcist's Vestment = "Lễ Phục Khu Ma", not "Trừ Tà").

## Names
- Unique heroes: "Lão Garrett" (Old), "Lira Ngắm Sao" (Stargazer), "Bran Ánh Bạc" (Silver), "Sylwen Lục Diệp" (Verdant = green leaf). Name + Vietnamese epithet, or "Lão" prefix as is natural.
- Random m/f heroes: different Western-fantasy names that are short and easy to read for Vietnamese players (Vietnamese RPGs with a European setting keep Latin fantasy names; Vietnamese/Hán-Việt names would feel wuxia). e.g. Aldo→Kael, Roland→Alaric, Mira→Elara, Sophia→Selene.
- Demi-humans: rough beastfolk names (Grum→Grok, Varg→Vorn) plus a few cute Vietnamese pet-style nicknames for local charm: Nyarun→Mướp (tabby cat), Mimi→Bông, Esty→Sóc, Nemu→Cốm, Tuka→Tũn. All 90 are unique.

## Ambiguities / flags for the lead
- `UI.PartyIcon.leaderParty` → "Đội của {1}". The note says Hub.luau:1305 strips "'s Party" by pattern; that will not match the Vietnamese string.
- `UI.form` ("Form"): no context; translated as "Đội hình" (formation). If it means looks/appearance, it should be "Ngoại hình".
- `Items.itm_old_gear.name` "Ancient Gear": read as a cog/mechanism (material, next to Steel Cog) → "Bánh Răng Cổ". If it means old equipment, use "Trang Bị Cổ".
- `UI.chanceEach` "{1}% each": rendered "{1}% mỗi món" (per item). Adjust if "each" means per posting/per hero.
- `UI.dismiss` = "Cho nghỉ" (fire a hero), softer than "Sa thải".
- Undying enchant = "Bất Diệt" to keep it apart from the Undead race "Bất Tử".
- Playtime units: {1}p (phút), {1}s, {1}h, {1}h {2}p; K/M kept.
