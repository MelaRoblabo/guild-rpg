--!strict
-- チュートリアル（D-372〜D-380。叩き案 docs/reports/Tutorial_plot_draft.md）
-- 見捨てられた洞窟はダンジョンの一覧（Dungeons.luau・master.dungeonList）に入れない。ID の表（master.dungeons）でだけ引ける（D-373）。
-- 洞窟の結果は回ごとのボスの倍率で確実にする（D-374）。セリフは6言語の文と、事前に TTS で作った声（D-377）。

return {
	-- 見捨てられた洞窟（D-373）。項目は Dungeons.luau と同じ形。宝箱は古い墓地の山に入れる（chestPile）
	dungeon = {
		id = "dng_tutorial_cave",
		name = "見捨てられた洞窟",
		nameEn = "Abandoned Cave",
		tier = 1, -- 装備のアイテムレベル（宝箱の中身は chestPile の山の表で決まる）
		floors = 5, -- 奇数（D-001）
		travelSeconds = 10, -- 片道を固定（俊敏・ギフト・日替わりで変えない。D-343 の例外）
		distance = 1, -- 使わない（travelSeconds が優先）。形をそろえるため
		refAgi = 20,
		terrainTags = { "indoor" },
		base = { hp = 316, atk = 11.2, pdef = 9, mdef = 9 }, -- 古い墓地の1体目の HP×0.5
		monsters = { { id = "mon_giant_rat", weight = 1 } },
		bosses = { { id = "mon_ghoul", weight = 1 } },
		floorEvents = { [2] = "chest", [4] = "chest" }, -- 共通の eventWeights を使わない（D-373 ②）
		trapLevel = 1,
		chestRarityWeights = { 78, 12, 10 }, -- 古い墓地と同じ
		battleReward = { exp = 227, gold = 60 }, -- gold は初期の所持金と合わせて雇用費に届く値（D-374 ②）
		rewardGoldBase = 100,
		sellableItems = { { id = "itm_bone_fragment", weight = 1 } },
		jobPotionTargets = {},
		chestPile = "dng_graveyard", -- 宝箱は古い墓地の山に入れる（D-373 ④）
	},
	-- 回ごとの強さ（D-374）。3回目以降は最後の行を使う。partySize はその回に出発できる人数の下限
	attempts = {
		{ bossMult = 3.0, partySize = 3 }, -- 1回目：初期の3人では必ず負ける
		{ bossMult = 1.0, partySize = 4 }, -- 2回目：雇える一番弱い人を入れても必ず勝つ
	},
	-- 章（D-372 ②）：0 着任〜9 締め。doneChapter はすべて済んだ印
	doneChapter = 10,
	-- 雇う前にスキップしたらギルドに戻ってくる4人目（D-376 ③）。D-376 の前は初期の戦士だった人
	skipReinforcement = {
		name = "Aldo",
		gender = "m",
		appearanceId = "chr_m_nor_phy_01",
		jobId = "job_warrior",
		baseStats = { str = 28, mag = 8, agi = 22, dex = 22, hp = 60 },
		giftIds = { "gift_sturdy" },
		equipment = { weapon = "eq_wpn_sword", armor = "eq_arm_chainmail", sub = "eq_sub_buckler" },
	},
	-- 文の言語（D-137・D-377）。ここにない言語のプレイヤーには en を出す
	languages = { "en", "es", "pt", "fr", "de", "ja" },
	maxEnglishWords = 12, -- D-264
	-- 本編のセリフ（D-372 ③）。face：normal / smile / surprise（D-380）。advance：tap / action / auto
	lines = {
		{ id = "tut_01", chapter = 0, face = "smile", advance = "tap" },
		{ id = "tut_02", chapter = 0, face = "smile", advance = "tap" },
		{ id = "tut_03", chapter = 0, face = "normal", advance = "tap" },
		{ id = "tut_04", chapter = 0, face = "normal", advance = "tap" },
		{ id = "tut_05", chapter = 0, face = "normal", advance = "tap" },
		{ id = "tut_06", chapter = 1, face = "surprise", advance = "tap" },
		{ id = "tut_07", chapter = 1, face = "smile", advance = "action" },
		{ id = "tut_08", chapter = 2, face = "normal", advance = "auto" },
		{ id = "tut_09", chapter = 3, face = "surprise", advance = "tap" },
		{ id = "tut_10", chapter = 3, face = "normal", advance = "tap" },
		{ id = "tut_11", chapter = 3, face = "smile", advance = "action" },
		{ id = "tut_12", chapter = 4, face = "smile", advance = "action" },
		{ id = "tut_13", chapter = 4, face = "normal", advance = "action" },
		{ id = "tut_14", chapter = 5, face = "normal", advance = "tap" },
		{ id = "tut_15", chapter = 5, face = "smile", advance = "action" },
		{ id = "tut_16", chapter = 5, face = "smile", advance = "auto" },
		{ id = "tut_17", chapter = 5, face = "normal", advance = "tap" },
		{ id = "tut_18", chapter = 5, face = "smile", advance = "action" },
		{ id = "tut_19", chapter = 5, face = "smile", advance = "action" },
		{ id = "tut_20", chapter = 6, face = "smile", advance = "action" },
		{ id = "tut_21", chapter = 8, face = "surprise", advance = "tap" },
		{ id = "tut_22", chapter = 8, face = "smile", advance = "tap" },
		{ id = "tut_23", chapter = 9, face = "normal", advance = "action" },
		{ id = "tut_24", chapter = 9, face = "smile", advance = "tap" },
	},
	-- あとの案内（D-379）。それぞれ1回だけ。状態で決まるきっかけは Tutorial.stateTriggers、ほかは画面が見る。
	-- hint_02（Lv の上限）は D-383 で hint_03（転生）にまとめた（上限を上げるのは転生だけ）。ID は使い回さない
	hints = {
		{ id = "hint_01", trigger = "partySlotAvailable", face = "smile" },
		{ id = "hint_03", trigger = "rebirthReady", face = "normal" }, -- 顔が変わる注意を含むので笑顔にしない
		{ id = "hint_04", trigger = "mapEventAppeared", face = "surprise" },
		{ id = "hint_05", trigger = "riskyForecast", face = "normal" },
		{ id = "hint_06", trigger = "warehouseNearlyFull", face = "normal" },
	},
	hintWarehouseRatio = 0.9, -- 倉庫の使用がこの割合以上で hint_06（D-383）
	-- 画面の語（声なし。D-375・D-376）
	uiWords = { "tut_ui_skip", "tut_ui_skip_confirm", "tut_ui_locked", "tut_ui_need_four" },
	-- 文：[行ID] = { [言語] = 文 }。声には変わる語・数字（人数を除く）・ボタンの名前を入れない（D-377 ③）
	text = {
		tut_01 = {
			en = "Welcome! You're the new master of this guild.",
			es = "¡Bienvenido! Eres el nuevo maestro de este gremio.",
			pt = "Bem-vindo! Você é o novo mestre desta guilda.",
			fr = "Bienvenue ! Tu es le nouveau maître de cette guilde.",
			de = "Willkommen! Du bist der neue Meister dieser Gilde.",
			ja = "ようこそ！あなたが、このギルドの新しいマスターですね。",
		},
		tut_02 = {
			en = "I'm Nora, the guild's staff. I'm here to help you!",
			es = "Soy Nora, del personal del gremio. ¡Estoy aquí para ayudarte!",
			pt = "Sou Nora, da equipe da guilda. Estou aqui para ajudar!",
			fr = "Je suis Nora, du personnel de la guilde. Je suis là pour t'aider !",
			de = "Ich bin Nora vom Gildenpersonal. Ich helfe dir gern!",
			ja = "私はギルドのスタッフ、ノーラです。\nマスターのお手伝いをします。よろしくお願いします！",
		},
		tut_03 = {
			en = "A master sends adventurers into dungeons to bring back loot.",
			es = "Un maestro envía aventureros a las mazmorras para traer botín.",
			pt = "Um mestre envia aventureiros às masmorras para trazer tesouros.",
			fr = "Un maître envoie des aventuriers au donjon pour rapporter du butin.",
			de = "Ein Meister schickt Abenteurer in Dungeons, um Beute zu holen.",
			ja = "マスターのお仕事は、冒険者をダンジョンへ送り出して、\nお宝を持ち帰ってもらうことです。",
		},
		tut_04 = {
			en = "Better loot makes them stronger, so they can go deeper.",
			es = "Mejor botín los hace más fuertes y pueden llegar más lejos.",
			pt = "Tesouros melhores os deixam mais fortes para irem mais fundo.",
			fr = "Un meilleur butin les rend plus forts pour aller plus loin.",
			de = "Bessere Beute macht sie stärker, damit sie tiefer vordringen.",
			ja = "お宝で装備が良くなると強くなって、\nもっと奥のダンジョンへ行けるようになります。",
		},
		tut_05 = {
			en = "But our guild is small. Just three adventurers for now.",
			es = "Pero nuestro gremio es pequeño. Por ahora, solo tres aventureros.",
			pt = "Mas nossa guilda é pequena. Por enquanto, só três aventureiros.",
			fr = "Mais notre guilde est petite. Seulement trois aventuriers pour l'instant.",
			de = "Aber unsere Gilde ist klein. Bisher nur drei Abenteurer.",
			ja = "でも、うちはまだ小さくて、冒険者は3人だけなんです。",
		},
		tut_06 = {
			en = "Oh no! Monsters took over a cave near town!",
			es = "¡Oh, no! ¡Unos monstruos ocuparon una cueva cerca del pueblo!",
			pt = "Ah, não! Monstros tomaram uma caverna perto da cidade!",
			fr = "Oh non ! Des monstres ont envahi une grotte près de la ville !",
			de = "Oh nein! Monster haben eine Höhle nahe der Stadt besetzt!",
			ja = "大変！街のそばの洞窟に、魔物が住みついてしまいました！",
		},
		tut_07 = {
			en = "Let's send our three to clear it!",
			es = "¡Enviemos a nuestros tres a limpiarla!",
			pt = "Vamos enviar nossos três para limpá-la!",
			fr = "Envoyons nos trois la nettoyer !",
			de = "Schicken wir unsere drei los, um sie zu säubern!",
			ja = "3人を送り出して、片付けてもらいましょう！",
		},
		tut_08 = {
			en = "They fight on their own. You just wait for them.",
			es = "Luchan por su cuenta. Tú solo espera su regreso.",
			pt = "Eles lutam sozinhos. Você só espera a volta deles.",
			fr = "Ils se battent seuls. Tu n'as qu'à attendre leur retour.",
			de = "Sie kämpfen selbstständig. Du wartest nur auf ihre Rückkehr.",
			ja = "戦いは冒険者にお任せ。\nマスターは帰りを待つだけで大丈夫です。",
		},
		tut_09 = {
			en = "They retreated! The boss was too strong.",
			es = "¡Se retiraron! El jefe era demasiado fuerte.",
			pt = "Eles recuaram! O chefe era forte demais.",
			fr = "Ils ont battu en retraite ! Le boss était trop fort.",
			de = "Sie haben sich zurückgezogen! Der Boss war zu stark.",
			ja = "引き返してきました！ボスが強すぎたみたいです。",
		},
		tut_10 = {
			en = "Even after a retreat, they keep what they found.",
			es = "Aunque se retiren, conservan lo que encontraron.",
			pt = "Mesmo recuando, eles ficam com o que encontraram.",
			fr = "Même en retraite, ils gardent ce qu'ils ont trouvé.",
			de = "Auch nach einem Rückzug behalten sie ihre Funde.",
			ja = "途中で引き返しても、\n見つけたお宝とゴールドは持ち帰れます。",
		},
		tut_11 = {
			en = "They brought chests, too. Let's open them!",
			es = "También trajeron cofres. ¡Abrámoslos!",
			pt = "Também trouxeram baús. Vamos abri-los!",
			fr = "Ils ont aussi rapporté des coffres. Ouvrons-les !",
			de = "Sie haben auch Truhen mitgebracht. Öffnen wir sie!",
			ja = "宝箱もありますね。開けてみましょう！",
		},
		tut_12 = {
			en = "That beats their gear! Let's equip it.",
			es = "¡Es mejor que su equipo! Equipémoslo.",
			pt = "É melhor que o equipamento deles! Vamos equipar.",
			fr = "C'est mieux que leur équipement ! Équipons-le.",
			de = "Das ist besser als ihre Ausrüstung! Rüsten wir es aus.",
			ja = "今の装備より強いですね！\n着せてあげましょう。",
		},
		tut_13 = {
			en = "Green shows how much stronger they get. Pick who wears it.",
			es = "El verde muestra cuánto mejoran. Elige quién lo lleva.",
			pt = "O verde mostra quanto melhoram. Escolha quem vai usar.",
			fr = "Le vert montre le gain de force. Choisis qui le porte.",
			de = "Grün zeigt, wie viel stärker sie werden. Wähle den Träger.",
			ja = "緑の数字が、強くなる分です。\n着せる人を選びましょう！",
		},
		tut_14 = {
			en = "Three wasn't enough. Strong bosses need a bigger party.",
			es = "Tres no bastaron. Los jefes fuertes piden un grupo mayor.",
			pt = "Três não bastaram. Chefes fortes pedem um grupo maior.",
			fr = "Trois, ce n'était pas assez. Un boss fort demande un plus grand groupe.",
			de = "Drei reichten nicht. Starke Bosse brauchen eine größere Gruppe.",
			ja = "3人では足りませんでした。\n強いボスには、仲間をそろえて挑みましょう。",
		},
		tut_15 = {
			en = "Let's hire one new adventurer at the guild!",
			es = "¡Contratemos a un nuevo aventurero en el gremio!",
			pt = "Vamos contratar um novo aventureiro na guilda!",
			fr = "Recrutons un nouvel aventurier à la guilde !",
			de = "Stellen wir in der Gilde einen neuen Abenteurer ein!",
			ja = "ギルドで、新しい冒険者を1人雇いましょう！",
		},
		tut_16 = {
			en = "Pick anyone you like. Each job fights differently.",
			es = "Elige a quien quieras. Cada oficio lucha distinto.",
			pt = "Escolha quem quiser. Cada classe luta de um jeito.",
			fr = "Choisis qui tu veux. Chaque métier se bat différemment.",
			de = "Wähle, wen du magst. Jeder Beruf kämpft anders.",
			ja = "好きな人を選んでくださいね。\n職業ごとに戦い方が違います。",
		},
		tut_17 = {
			en = "Their stats are decided here. You can reroll them, too.",
			es = "Aquí se deciden sus atributos. También puedes repetirlos.",
			pt = "Aqui os atributos são definidos. Você também pode refazer.",
			fr = "Ses stats se décident ici. Tu peux aussi les relancer.",
			de = "Hier werden die Werte festgelegt. Du kannst sie neu würfeln.",
			ja = "ここで、雇う冒険者の能力が決まります。\nやり直しもできますよ。",
		},
		tut_18 = {
			en = "Aim for strong stats, then choose when you're happy!",
			es = "Busca buenos atributos y elige cuando te gusten.",
			pt = "Busque bons atributos e escolha quando gostar!",
			fr = "Vise de bonnes stats, puis choisis quand ça te plaît !",
			de = "Ziele auf starke Werte und wähle, wenn sie dir gefallen!",
			ja = "より強い能力を目指して、\n気に入ったら決めましょう！",
		},
		tut_19 = {
			en = "A new member! Let's add them to the party.",
			es = "¡Un nuevo miembro! Agreguémoslo al grupo.",
			pt = "Um novo membro! Vamos colocá-lo no grupo.",
			fr = "Un nouveau membre ! Ajoutons-le au groupe.",
			de = "Ein neues Mitglied! Nehmen wir es in die Gruppe auf.",
			ja = "仲間が増えました！パーティに入れましょう。",
		},
		tut_20 = {
			en = "Much safer with four. Send them again!",
			es = "Con cuatro es mucho más seguro. ¡Envíalos otra vez!",
			pt = "Com quatro é bem mais seguro. Envie de novo!",
			fr = "À quatre, c'est bien plus sûr. Renvoie-les !",
			de = "Zu viert ist es viel sicherer. Schick sie noch einmal!",
			ja = "4人なら安心です。もう一度送り出しましょう！",
		},
		tut_21 = {
			en = "The cave is clear! The town is safe.",
			es = "¡La cueva está limpia! El pueblo está a salvo.",
			pt = "A caverna está limpa! A cidade está segura.",
			fr = "La grotte est nettoyée ! La ville est sauve.",
			de = "Die Höhle ist gesäubert! Die Stadt ist sicher.",
			ja = "洞窟は片付きました！これで街も安心です。",
		},
		tut_22 = {
			en = "A new dungeon is open! Deeper dungeons hold better loot.",
			es = "¡Se abrió una nueva mazmorra! Las más profundas tienen mejor botín.",
			pt = "Uma nova masmorra abriu! As mais fundas têm tesouros melhores.",
			fr = "Un nouveau donjon est ouvert ! Plus il est profond, meilleur est le butin.",
			de = "Ein neuer Dungeon ist offen! Tiefere Dungeons haben bessere Beute.",
			ja = "新しいダンジョンが開きました！\n奥のダンジョンほど、良いお宝が眠っています。",
		},
		tut_23 = {
			en = "Quests give extra rewards. Check them anytime.",
			es = "Las misiones dan recompensas extra. Revísalas cuando quieras.",
			pt = "Missões dão recompensas extras. Confira quando quiser.",
			fr = "Les quêtes donnent des récompenses en plus. Consulte-les quand tu veux.",
			de = "Quests geben Extra-Belohnungen. Schau jederzeit nach.",
			ja = "クエストをこなすと、報酬がもらえます。\nいつでも見てくださいね。",
		},
		tut_24 = {
			en = "The guild is in your hands, Master. I'll be here to help!",
			es = "El gremio está en tus manos, maestro. ¡Aquí estaré para ayudar!",
			pt = "A guilda está em suas mãos, mestre. Estarei aqui para ajudar!",
			fr = "La guilde est entre tes mains, maître. Je serai là pour t'aider !",
			de = "Die Gilde liegt in deinen Händen, Meister. Ich helfe dir weiter!",
			ja = "ここからは、マスターにお任せします。\n困ったときは、私が声をかけますね！",
		},
		hint_01 = {
			en = "A second party is ready! Unlock the slot at the guild.",
			es = "¡Ya puedes formar un segundo grupo! Desbloquéalo en el gremio.",
			pt = "Já dá para formar um segundo grupo! Libere a vaga na guilda.",
			fr = "Un deuxième groupe est possible ! Débloque la place à la guilde.",
			de = "Eine zweite Gruppe ist möglich! Schalte den Platz in der Gilde frei.",
			ja = "2つ目のパーティを組めます！\nギルドで新しい枠を開けましょう。",
		},
		hint_03 = {
			en = "Growth limit reached! Rebirth raises it, but their face will change.",
			es = "¡Límite alcanzado! Renacer lo sube, pero su cara cambiará.",
			pt = "Limite atingido! Renascer o aumenta, mas o rosto vai mudar.",
			fr = "Limite atteinte ! Renaître la relève, mais son visage changera.",
			de = "Limit erreicht! Wiedergeburt hebt es, aber das Gesicht ändert sich.",
			ja = "成長の限界に届いた人がいます！\n転生で限界は伸びますが、顔が変わります。",
		},
		hint_04 = {
			en = "Something's near town! Send a party before it leaves.",
			es = "¡Algo apareció cerca del pueblo! Envía un grupo antes de que se vaya.",
			pt = "Algo apareceu perto da cidade! Envie um grupo antes que vá embora.",
			fr = "Quelque chose est près de la ville ! Envoie un groupe avant son départ.",
			de = "Etwas ist nahe der Stadt! Schick eine Gruppe, bevor es weg ist.",
			ja = "街の近くに何か来ています！\nいなくなる前にパーティを送りましょう。",
		},
		hint_05 = {
			en = "This may be too risky for them. Get stronger first.",
			es = "Puede ser muy arriesgado para ellos. Fortalécete primero.",
			pt = "Pode ser arriscado demais para eles. Fique mais forte antes.",
			fr = "C'est peut-être trop risqué pour eux. Renforce-toi d'abord.",
			de = "Das ist für sie vielleicht zu riskant. Werdet zuerst stärker.",
			ja = "このパーティにはまだ危ないかも。\n強くなってから挑みましょう。",
		},
		hint_06 = {
			en = "The storage is almost full! Sell gear you don't need.",
			es = "¡El almacén está casi lleno! Vende el equipo que no necesites.",
			pt = "O armazém está quase cheio! Venda o equipamento que não precisa.",
			fr = "L'entrepôt est presque plein ! Vends l'équipement inutile.",
			de = "Das Lager ist fast voll! Verkaufe Ausrüstung, die du nicht brauchst.",
			ja = "倉庫がもうすぐいっぱいです！\nいらない装備は売りましょう。",
		},
		tut_ui_skip = {
			en = "Skip",
			es = "Omitir",
			pt = "Pular",
			fr = "Passer",
			de = "Überspringen",
			ja = "スキップ",
		},
		tut_ui_skip_confirm = {
			en = "Skip the tutorial?",
			es = "¿Omitir el tutorial?",
			pt = "Pular o tutorial?",
			fr = "Passer le tutoriel ?",
			de = "Tutorial überspringen?",
			ja = "チュートリアルを飛ばしますか？",
		},
		tut_ui_locked = {
			en = "Finish the tutorial first",
			es = "Primero termina el tutorial",
			pt = "Termine o tutorial primeiro",
			fr = "Termine d'abord le tutoriel",
			de = "Beende zuerst das Tutorial",
			ja = "先にチュートリアルを終えましょう",
		},
		tut_ui_need_four = {
			en = "Add a fourth member first",
			es = "Primero agrega un cuarto miembro",
			pt = "Adicione um quarto membro primeiro",
			fr = "Ajoute d'abord un quatrième membre",
			de = "Füge zuerst ein viertes Mitglied hinzu",
			ja = "先に4人目を入れましょう",
		},
	},
	-- 声：[行ID] = { [言語] = "rbxassetid://…" }。録ってから入れる（D-377 ⑥。上げる前に1本ずつ許可を取る）。ない言語は en の声
	voice = {},
}
