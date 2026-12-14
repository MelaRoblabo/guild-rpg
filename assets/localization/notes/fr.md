# French (fr) notes

## Glossary
- hero → héros (UI); tutorial `existing` lines keep "aventuriers"
- party → groupe; guild → guilde; guild master → maître
- dungeon → donjon; floor → étage; clear (verb) → terminer / (result) "Réussi !", first clear → "1re réussite"
- chest → coffre; loot → butin; gear → équipement; item → objet; materials → matériaux
- inventory / storage → Inventaire (the tutorial `existing` line hint_06 says "entrepôt"; left as approved)
- rebirth → renaissance (noun) / renaître (verb); REBORN stamp → RENAISSANCE
- gift → don; enchant → enchanter / enchanté; job → métier (matches `existing`)
- roster → effectif; hire/recruit → recruter; training → entraînement; reroll → relancer
- quest → quête (daily → quotidien, weekly → hebdo); raid boss → boss de raid; merchant → marchand
- gold → Or; P.Def / M.Def / DEF → DÉF.P / DÉF.M / DÉF (DNT stats kept in English)
- Rarities: Commun < Inhabituel < Rare < Épique < Légendaire < Mythique < Ancestral < Divin
- Jobs: Guerrier, Voleur, Mage, Prêtre, Chevalier, Ninja, Sage, Évêque
- Forecast: Safe Sûr / Fair Jouable / Hard Difficile / Hopeless Sans espoir
- Races: Mort-vivant, Démon, Bête, Automate (Construct), Plante, Esprit, Aquatique, Dragon

## Item-name template
`UI.Loc.itemNameWithEnchant` = `{2} {1}`. Enchant words are invariable "de/du/des …" complements placed after the gear name, so there is no gender agreement: "Épée en fer de puissance", "Robe en soie du vampire". Gear materials use "en …" (en fer, en acier, en mithril) or invariable adjectives (céleste, stellaire, draconique). This avoids "de … de …" chains. Enchant words were also picked so they never repeat a word already in a gear name (e.g. Titan's → "des géants" because there is a "Bastion du titan" and an "Anneau du titan"; Adamant → "de diamant" because gear is "en adamant").

## Hero names
- Unique heroes: given name kept, epithet translated in French order: Vieux Garrett, Lyra des Étoiles, Bran d'Argent, Sylwen la Verte.
- Random names: different French names with an old or medieval touch, all ≤ 8 letters and unique. m: Aldo→Aubin, Sieg→Gautier, Julius→Jehan; f: Mira→Maëlle, Freya→Gwenn, Misha→Mahaut; dem (rough or cute monster-folk): Grum→Brouk, Popo→Pipou, Trol→Trognon, Nyarun→Miaro.

## Ambiguous / for the lead
- `UI.PartyIcon.leaderParty` = "Groupe de {1}". The note says Hub.luau:1305 strips "'s Party" with a pattern, so that code breaks for French. It needs a code fix.
- `UI.chestOpen.partyGold` "From the party {1}": it is unclear whether {1} is a party name or an amount. I wrote "Du groupe : {1}", which works for both.
- `UI.form` "Form": the context is unclear. I read it as a verb (form a party) → "Former".
- `UI.faceWillChange` "Your face will change": this is the hero's face, so I wrote "Le visage va changer".
- `UI.chestResult.kindChests` "{1} Chests": if {1} is a rarity name, French cannot make it agree ("Coffres Rare").
- `UI.reborn` "RENAISSANCE" is longer than "REBORN". French has no short stamp word that works without gender.
- Number formats keep the source decimals (×0.7, 1.5%). Standard French would use a comma and a space before %. Change this with a code rule if needed.
- The approved `existing` hint_03 reads "Renaître la relève", which is grammatically odd ("La renaissance la relève" would be correct). I copied it unchanged as instructed.
