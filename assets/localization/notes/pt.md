# pt-BR localization notes

## Glossary (core terms)
- hero: herói / heróis (UI "Heroes" = "Heróis"; the approved tutorial uses "aventureiro", kept as-is; HireDesk.oddsNote also uses "aventureiros comuns")
- party: grupo · guild: guilda · guild master: mestre · dungeon: masmorra · chest: baú · treasure/loot: tesouros
- gear: equipamento · inventory: Inventário · storage (upgrade row / tutorial): Armazém
- rebirth: renascimento (verb Renascer; stamp RENASCIDO) · gift: Dom (pl. Dons) · enchant: Encantar / Encantado
- job: classe (matches the approved tutorial) · quest: missão (daily = diárias, weekly = semanais) · raid / raid boss: Reide / Chefe de Reide (same spelling as Pokémon GO pt-BR)
- roster: Elenco · hire: Contratar · training: Treino / Campo de Treino · merchant: Mercador · floor: Andar · clear: Concluir / Concluído! · gold: Ouro · reroll: Refazer · stats: Atributos
- Rarities: Comum < Incomum < Raro < Épico < Lendário < Mítico < Ancestral < Divino
- Forecast: Safe = Seguro, Fair = Médio, Hard = Difícil, Hopeless = Sem chance
- Defense tags: DEF (physical), DEF F / DEF M in the chest window; effect lines say "Def. Física" / "Def. Mágica". STR/MAG/AGI/DEX/HP/ATK/EXP/XP/Lv/Max Lv/Aggro are kept in English.
- Stamps: VENDIDO, COLETADO, RENASCIDO, ENTROU, CONTRATADO, NOVO

## Item-name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}`. Enchant words are fixed genitive phrases placed after the noun, so they never need gender agreement: "Espada de Ferro da Força", "Túnica de Seda do Grão-Mago", "Couraça de Aço dos Titãs". Each tier has its own noun: Força/Gigante/Titãs, Sábio/Arcanos/Grão-Mago, Exorcismo/Purificação/Luz Sagrada, Caça-Dracos/Ruína Dracônica/Mata-Dragões, etc. I changed the wording of enchants that were the same as ring, vestment or shield names: "Grão-Mago" because there is a "Anel do Arquimago", "Exorcismo" because there is a "Paramento do Exorcista", and "Procela" in the Tempest ring and shield because the enchant is "da Tempestade". Gear names agree internally (Espada Dracônica / Falcião Dracônico), and most are 26 characters or shorter.

## Names
- Unique heroes: Velho Garrett, Lira das Estrelas (Lyra → Lira), Bran de Prata, Sylwen Verdejante.
- Random heroes: Portuguese names with an old-world, knightly flavor. m: Aldo→Álvaro, Sieg→Vasco, Gail→Tristão. f: Mira→Iara (Brazilian legend), Yuri→Jaci, Helena→Guiomar. dem: cute or rough nicknames: Popo→Pipoca, Grum→Grunho, Trol→Trasgo (Portuguese goblin), Pipin→Bolota. All 90 are unique and 8 letters or fewer.

## Ambiguous / for the lead
- `UI.PartyIcon.leaderParty` is translated as "Grupo de {1}", so the name comes AFTER the fixed text. According to the note, Hub.luau:1305 strips "'s Party" with a pattern. That pattern will not match in pt, so the code needs to change.
- `UI.chestResult.kindChests` ("{1} Chests"): Words.luau shows that {1} is the source name (Quest, Raid, ...), so it is "Baús de {1}".
- `UI.ready` ("{1} ready"): the subject is unknown, so it uses the masculine singular "{1} pronto".
- `UI.chestOpen.stronger` ("Stronger for {1}"): translated as "Melhora {1}", assuming {1} is a hero name.
- `UI.explore.hits/heals/crit/again`: written as "{1} acerta {2}: {3}" so the number sits at the end without a preposition.
- `UI.PlaytimeFlow.minutes` uses "{1}min" (pt abbreviation); seconds and hours stay "{1}s" / "{1}h". K/M suffixes are kept.
- `UI.HireDone.hiredStamp` "CONTRATADO" is twice the length of HIRED. If the stamp is too narrow, "ADMITIDO" would also work.
