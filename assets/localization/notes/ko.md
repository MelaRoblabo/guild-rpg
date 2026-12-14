# Korean (ko) localization notes

## Core glossary
| EN | KO |
|---|---|
| hero / adventurer | 영웅 |
| party | 파티 |
| guild / guild master | 길드 / 마스터 |
| dungeon / floor / clear | 던전 / 층 / 클리어 |
| chest / treasure chest | 상자 / 보물상자 |
| gear | 장비 (weapon 무기, armor 방어구, accessory 장신구) |
| inventory (storage) | 창고 |
| rebirth / reborn | 환생 |
| gift (innate perk) | 재능 |
| enchant | 인챈트 (tiers 하급/중급/상급) |
| job | 직업 (전사, 도적, 마법사, 사제, 기사, 닌자, 현자, 비숍) |
| roster | 명단 |
| hire / training | 고용 / 훈련 (Training Grounds 훈련장) |
| upgrade(s) (guild) | 확장 |
| quest / daily / weekly | 퀘스트 / 일일 / 주간 |
| raid boss | 레이드 보스 |
| merchant | 상인 |
| inbox / post | 우편함 / 우편 |
| reroll | 재추첨 |
| rarities | 일반 < 고급 < 희귀 < 에픽 < 전설 < 신화 < 고대 < 신성 |
| forecast Safe/Fair/Hard/Hopeless | 안전 / 적정 / 위험 / 무리 |
| P.Def / M.Def / DEF / MDEF | 물리 방어 / 마법 방어 (effect lines); 물방 / 마방 / 방어 / 마방 (tiny labels) |
| Lifesteal / Double Hit / Crit Dmg / Aggro / Thorns | 흡혈 / 연속 공격 / 치명타 피해 / 어그로 / 피해 반사 |

Epic = 에픽 (not 영웅) on purpose, because 영웅 is the word for hero.
STR/MAG/AGI/DEX/HP/ATK/EXP/XP/Lv/Max Lv/Robux/OK/Zzz kept in Latin. "vs" kept in effect lines ("vs 언데드 +4%").
Nora speaks polite 해요체. Item descriptions, guild tips, and reasons also use short 해요체. Buttons and labels are nouns.

## Item name template
`UI.Loc.itemNameWithEnchant` = `{1} {2}` (enchant word first, with a space). Enchant words are attributive forms that need no agreement: adjectives in -한/-ㄴ (강력한, 날렵한, 치명적인) or genitive nouns in -의 (거인의, 멸룡의, 대마법사의). Two are bare noun prefixes (함정막이, 액막이). Examples: 강력한 철검, 멸룡의 용비늘 단검, 액막이 리넨 법의.
Gear names are material + base noun (철검, 미스릴 단검, 세계수 지팡이, 별철 판금 갑옷). Iron and steel swords are written closed up (철검, 강철검).

## Names
- Unique heroes: the epithet is translated, and the given name is written in hangul: 노장 가렛 (Old Garrett), 별지기 라이라 (Stargazer Lyra), 은빛 브란, 신록의 실웬.
- Random heroes use new names that sound fantasy-Western and are 2–4 hangul syllables. They are not transliterations of the English and all 90 are unique. Examples: Aldo→벨록, Mira→엘리시아, and the demi-human names Grum→그로크, Nyarun→냐냐, Popo→포코.
- Nora → 노라.

## Ambiguous sources / things for the lead
- `Items.itm_old_gear` "Ancient Gear": I read this as a cog (material next to Steel Cog) and wrote 고대 톱니바퀴. If it means equipment, it should be 고대 장비.
- `UI.PartyIcon.leaderParty` → "{1}의 파티". The note says Hub.luau strips "'s Party" with a pattern, so the Korean suffix " 의 파티" will not match. Code needs a fix.
- `Items.itm_potion_appearance_keep` "Keepsake Locket" → 추억의 목걸이. "로켓" was avoided because it reads as rocket.
- `UI.upgrade` and `UI.upgrades` are both 확장 (button and screen title).
- `UI.HubState.thousands/millions` kept as K/M, because the number is already divided upstream and Korean 천/만 grouping would not match.
- Stamps (SOLD, REBORN, HIRED, CLAIMED, JOINED) have no capitals in Korean: 판매 / 환생! / 고용! / 수령 완료 / 합류!
- The Japanese line breaks were not copied.
