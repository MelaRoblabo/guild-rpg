# Indonesian (id) localization notes

## Core glossary
| EN | ID |
|---|---|
| hero / heroes | Hero (UI). Tutorial "adventurers" = petualang (approved text) |
| party | Tim (matches approved tutorial) |
| guild / dungeon | guild / dungeon (kept, as in tutorial) |
| chest | Peti |
| gear | Perlengkapan |
| inventory / storage | Gudang |
| rebirth / reborn | Lahir Kembali (stamp: LAHIR KEMBALI) |
| gift | Bakat |
| enchant | Enchant (Ber-enchant = enchanted) |
| job | Kelas (matches tutorial "Tiap kelas") |
| quest | Misi |
| raid boss | Bos Raid |
| hire / recruit | Rekrut |
| roster | Daftar hero |
| training / Training Grounds | Latihan / Tempat Latihan |
| merchant / floor / clear | Pedagang / Lantai / Tuntas (Tuntaskan) |
| upgrade | Upgrade |
| gold | Gold |
| Rarities | Biasa < Tak Biasa < Langka < Epik < Legendaris < Mitis < Kuno < Ilahi |
| Forecast | Safe Aman / Fair Imbang / Hard Sulit / Hopeless Mustahil |
| Jobs | Prajurit, Pencuri, Penyihir, Pendeta, Ksatria, Ninja, Resi (Sage), Uskup (Bishop) |
| Races | Mayat Hidup, Iblis, Buas, Konstruk, Tumbuhan, Roh, Akuatik, Naga |

## Item-name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}` (Indonesian modifiers follow the noun): "Pedang Besi Perkasa" = Mighty Iron Sword.
Enchant words are written as post-noun epithets/agent nouns that need no agreement: adjectives (Perkasa, Lincah, Tajam, Mematikan), agent nouns (Pemburu Naga, Penakluk Iblis, Pembasmi Naga, Penolak Bala) or plain nouns (Titan, Rune, Vampir, Raja Rimba). Tiers ascend, e.g. dragon: Pemburu Naga < Penakluk Naga < Pembasmi Naga. Gear names are head-first noun phrases (base + material: Pedang Besi, Zirah Pelat Mithril, Busana Suci Linen), so the enchant word appends cleanly.

## Names
- Unique heroes: epithet adapted, name respelled: Pak Tua Garet (Old Garrett), Lira Penatap Bintang (Stargazer Lyra), Bran Si Perak, Silwen Sang Rimba.
- Random heroes: new Indonesian/Javanese-flavoured fantasy names, not transliterations; avoided famous wayang/epic heroes (Arjuna, Bima, Sinta) and deity names. Examples: m Aldo→Arya, Sieg→Dewangga; f Mira→Sekar, Sophia→Kirana; dem Grum→Gembul, Ogg→Ompong, Nyarun→Meongi (cat-folk). All 90 unique, ≤8 letters.

## Ambiguous / for the lead
- `UI.form` "Form" — unclear (formation? appearance?). Translated as "Formasi"; please confirm.
- `UI.PartyIcon.leaderParty` → "Tim {1}" (leader name after). The source note says Hub.luau:1305 strips "'s Party" by pattern — that code will not match the Indonesian string; it needs a template-based fix. Also identical in shape to `partyN` "Tim {1}".
- `UI.upgrade` and `UI.upgrades` are both "Upgrade" (Indonesian has no plural form); `UI.adventurers` = "Hero".
- `UI.dismiss` = "Lepaskan" (release a hero; softer than "pecat").
- Time units: {1}m (menit), {1}d (detik), {1}j (jam). Number suffixes K/M kept.
- Some gear names reach 25–26 chars (e.g. "Perisai Menara Orichalcum", "Busana Suci Pembawa Hujan").
