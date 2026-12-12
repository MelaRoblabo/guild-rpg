--!strict
-- 画像のアセットID（15章 §4）。アセット制作リストの「RobloxアセットID」から取り込む（2026-11-25）。
-- 冒険者のバストアップは Appearances の imageId。ここは装備・道具・宝箱・モンスター・背景・ユニーク・NPC・マップ・ギフト・UIアイコン。

return {
	-- モンスターの絵の1辺の px（どれも正方形でこの大きさ。探索の面で左右を反転して出すのに使う）
	monsterPx = 512,
	-- モンスター（mon_*）
	monsters = {
		mon_skeleton = "rbxassetid://70895292822751",
		mon_ghost = "rbxassetid://127652797507722",
		mon_ghoul = "rbxassetid://137819372250281",
		mon_giant_rat = "rbxassetid://94522193051855",
		mon_bone_lord = "rbxassetid://136308554286782",
		mon_ruin_wolf = "rbxassetid://136570456203369",
		mon_clay_golem = "rbxassetid://109091011769317",
		mon_imp = "rbxassetid://121213431061418",
		mon_stone_guardian = "rbxassetid://128304899402253",
		mon_wisp = "rbxassetid://86476585243326",
		mon_gargoyle = "rbxassetid://106340688706805",
		mon_shade_sorcerer = "rbxassetid://79496012632828",
		mon_sealed_archmage = "rbxassetid://133191642144043",
		mon_cursed_knight = "rbxassetid://88729764542145",
		mon_armored_hound = "rbxassetid://116460761642692",
		mon_dark_chaplain = "rbxassetid://135598905748694",
		mon_fallen_lord = "rbxassetid://123319274150764",
		mon_merfolk_raider = "rbxassetid://88928205613323",
		mon_drowned_sailor = "rbxassetid://118855041872234",
		mon_sea_witch = "rbxassetid://134170500488116",
		mon_tide_priestess = "rbxassetid://99594585144537",
		mon_dire_wolf = "rbxassetid://98853055794426",
		mon_treant = "rbxassetid://118583970652528",
		mon_mist_sprite = "rbxassetid://118734177375727",
		mon_ancient_bear = "rbxassetid://95916074007013",
		mon_labyrinth_bull = "rbxassetid://72283524902952",
		mon_mimic = "rbxassetid://71659674227083",
		mon_deep_sorcerer = "rbxassetid://112920526109725",
		mon_raid_boss = "rbxassetid://116699711242086", -- レイドボス（D-423）
		mon_labyrinth_warden = "rbxassetid://134752605677244",
		mon_fallen_monk = "rbxassetid://116407191612354",
		mon_wraith = "rbxassetid://108297965659171",
		mon_abbot_lich = "rbxassetid://133090811829751",
		mon_iron_golem = "rbxassetid://125795144490200",
		mon_clockwork_soldier = "rbxassetid://128373185751876",
		mon_arcane_turret = "rbxassetid://88381824812152",
		mon_fortress_colossus = "rbxassetid://118495170094583",
		mon_drake = "rbxassetid://131658065299145",
		mon_wyvern = "rbxassetid://129156371726051",
		mon_dragon_cultist = "rbxassetid://123698628850990",
		mon_elder_dragon = "rbxassetid://92978633266951",
		mon_demon_knight = "rbxassetid://135234552977151",
		mon_hellhound = "rbxassetid://96434007629013",
		mon_abyss_caster = "rbxassetid://90893321929168",
		mon_gate_keeper = "rbxassetid://73462663131819",
		mon_sky_sentinel = "rbxassetid://102679511371190",
		mon_storm_spirit = "rbxassetid://133531601999897",
		mon_fallen_seraph = "rbxassetid://87380318457988",
		mon_sky_tyrant = "rbxassetid://133693647708663",
	},
	-- ダンジョンの背景（bg_<ダンジョン> をダンジョンのIDで引く）
	backgrounds = {
		dng_graveyard = "rbxassetid://87116361877568",
		dng_ruins = "rbxassetid://85988673587033",
		dng_tower = "rbxassetid://108323563959909",
		dng_castle = "rbxassetid://129498252771298",
		dng_sunken_temple = "rbxassetid://116666367592823",
		dng_mist_forest = "rbxassetid://126781856143277",
		dng_labyrinth = "rbxassetid://140678396115863",
		dng_abbey = "rbxassetid://74170339923849",
		dng_iron_fortress = "rbxassetid://85921528811443",
		dng_dragon_nest = "rbxassetid://129162073594071",
		dng_demon_gate = "rbxassetid://104702951721651",
		dng_sky_throne = "rbxassetid://119623597906581",
		dng_tutorial_cave = "rbxassetid://130405270737437", -- 見捨てられた洞窟（チュートリアル：D-373）
	},
	-- 宝箱（レアリティの rank の順。open は開いた箱：D-253。ファイル名は Q-032 と一緒に決める）
	chests = {
		{ closed = "rbxassetid://97298554974684", open = "rbxassetid://107858159424549" }, -- chest_common
		{ closed = "rbxassetid://111231256905208", open = "rbxassetid://133655449928036" }, -- chest_uncommon
		{ closed = "rbxassetid://75750160324921", open = "rbxassetid://72984000419093" }, -- chest_rare
		{ closed = "rbxassetid://80379110604709", open = "rbxassetid://133217394407838" }, -- chest_epic
		{ closed = "rbxassetid://110121652153651", open = "rbxassetid://99842470421798" }, -- chest_legend
		{ closed = "rbxassetid://126845255984948", open = "rbxassetid://100413704341256" }, -- chest_mythic
	},
	-- 道具（マスターデータの ID で引く。指南書・手鏡・ロケットの絵：D-255）
	items = {
		itm_slot_ticket = "rbxassetid://103837214503737",
		itm_potion_appearance_change = "rbxassetid://80853842880796",
		itm_potion_appearance_keep = "rbxassetid://108186654659545",
		itm_potion_job_warrior = "rbxassetid://74561967837530",
		itm_potion_job_thief = "rbxassetid://135064669592432",
		itm_potion_job_mage = "rbxassetid://122718877170276",
		itm_potion_job_priest = "rbxassetid://115723933221678",
		itm_potion_job_knight = "rbxassetid://96108439073315",
		itm_potion_job_ninja = "rbxassetid://136157177681945",
		itm_potion_job_sage = "rbxassetid://109242448973900",
		itm_potion_job_bishop = "rbxassetid://115016596279433",
		itm_bone_fragment = "rbxassetid://127711225357403",
		itm_old_gear = "rbxassetid://106301955823603",
		itm_magic_shard = "rbxassetid://91381704799229",
		itm_knight_crest = "rbxassetid://74379928678527",
		itm_tide_pearl = "rbxassetid://115724658007927",
		itm_amber_sap = "rbxassetid://139387439111837",
		itm_labyrinth_coin = "rbxassetid://134218311353416",
		itm_holy_relic = "rbxassetid://132935794364574",
		itm_steel_cog = "rbxassetid://110057261114546",
		itm_dragon_scale = "rbxassetid://82262266509209",
		itm_demon_horn = "rbxassetid://106136003366400",
		itm_sky_feather = "rbxassetid://114876895326859",
	},
	-- 装備の見た目（EquipmentLooks の id：D-254）
	equipment = {
		eq_wpn_iron_sword = "rbxassetid://107053647160521",
		eq_wpn_steel_sword = "rbxassetid://71126519586288",
		eq_wpn_mithril_sword = "rbxassetid://89302766672525",
		eq_wpn_adamant_sword = "rbxassetid://88877578378433",
		eq_wpn_dragonscale_sword = "rbxassetid://109151571149337",
		eq_wpn_celestial_sword = "rbxassetid://89956565556218",
		eq_wpn_iron_dagger = "rbxassetid://83231176206863",
		eq_wpn_steel_dagger = "rbxassetid://74747031753452",
		eq_wpn_mithril_dagger = "rbxassetid://126310493086392",
		eq_wpn_adamant_dagger = "rbxassetid://102505279519580",
		eq_wpn_dragonscale_dagger = "rbxassetid://90257324640832",
		eq_wpn_celestial_dagger = "rbxassetid://82956377306794",
		eq_wpn_oak_staff = "rbxassetid://123559230218395",
		eq_wpn_yew_staff = "rbxassetid://115451733003547",
		eq_wpn_crystal_staff = "rbxassetid://106414085889564",
		eq_wpn_ebony_staff = "rbxassetid://107256664038370",
		eq_wpn_dragonbone_staff = "rbxassetid://104501269347866",
		eq_wpn_celestial_staff = "rbxassetid://132185249923959",
		eq_wpn_iron_mace = "rbxassetid://118502097251716",
		eq_wpn_steel_mace = "rbxassetid://118260732872341",
		eq_wpn_mithril_mace = "rbxassetid://90048926164845",
		eq_wpn_adamant_mace = "rbxassetid://99282597854049",
		eq_wpn_dragonscale_mace = "rbxassetid://70381482240394",
		eq_wpn_celestial_mace = "rbxassetid://130399098648199",
		eq_arm_chainmail = "rbxassetid://96915246273145",
		eq_arm_steel_plate = "rbxassetid://118507894461977",
		eq_arm_mithril_plate = "rbxassetid://138894888057946",
		eq_arm_adamant_plate = "rbxassetid://118023668400356",
		eq_arm_dragonscale_plate = "rbxassetid://115389110591624",
		eq_arm_celestial_plate = "rbxassetid://83853070561185",
		eq_arm_leather_armor = "rbxassetid://94766976319722",
		eq_arm_studded_leather = "rbxassetid://115652329425818",
		eq_arm_mithril_jerkin = "rbxassetid://132237234484353",
		eq_arm_beasthide_armor = "rbxassetid://100673835338704",
		eq_arm_dragonhide_armor = "rbxassetid://70946744142061",
		eq_arm_celestial_garb = "rbxassetid://122952684388506",
		eq_arm_linen_robe = "rbxassetid://128170210001942",
		eq_arm_silk_robe = "rbxassetid://85323877903731",
		eq_arm_spellthread_robe = "rbxassetid://133326847447209",
		eq_arm_moonsilk_robe = "rbxassetid://114834218336428",
		eq_arm_dragonsilk_robe = "rbxassetid://85402118890436",
		eq_arm_celestial_robe = "rbxassetid://95837197204731",
		eq_arm_linen_vestment = "rbxassetid://126188446961626",
		eq_arm_white_silk_vestment = "rbxassetid://98219453908785",
		eq_arm_silverthread_vestment = "rbxassetid://72422117611561",
		eq_arm_sacred_vestment = "rbxassetid://91604126917086",
		eq_arm_dragonsilk_vestment = "rbxassetid://127759292088890",
		eq_arm_celestial_vestment = "rbxassetid://136692368464299",
		eq_sub_buckler = "rbxassetid://96617799133025",
		eq_sub_steel_shield = "rbxassetid://93152964360972",
		eq_sub_mithril_shield = "rbxassetid://98339896329735",
		eq_sub_adamant_shield = "rbxassetid://102821084650710",
		eq_sub_dragonscale_shield = "rbxassetid://119988840904913",
		eq_sub_celestial_shield = "rbxassetid://95330278695913",
		eq_sub_ring_power = "rbxassetid://71972406788808",
		eq_sub_ring_might = "rbxassetid://91656484179910",
		eq_sub_ring_conqueror = "rbxassetid://107780903825478",
		eq_sub_ring_wisdom = "rbxassetid://114055210232426",
		eq_sub_ring_sagacity = "rbxassetid://115586971279235",
		eq_sub_ring_archmage = "rbxassetid://108155070069912",
		eq_sub_ring_wind = "rbxassetid://128161621869999",
		eq_sub_ring_gales = "rbxassetid://111352660515962",
		eq_sub_ring_tempest = "rbxassetid://102460859927885",
		eq_sub_amulet_learning = "rbxassetid://83699198550309",
		eq_sub_amulet_mastery = "rbxassetid://90321635551391",
		eq_sub_amulet_enlightenment = "rbxassetid://98177561192131",
		eq_wpn_wolffang = "rbxassetid://89484994921836",
		eq_wpn_crimson_flame = "rbxassetid://118459822389328",
		eq_wpn_azure_thunder = "rbxassetid://78362867277881",
		eq_wpn_netherblade = "rbxassetid://132373086643616",
		eq_wpn_dragonbane = "rbxassetid://100298997846198",
		eq_wpn_godslayer = "rbxassetid://111190451571073",
		eq_wpn_vipers_fang = "rbxassetid://112109800828955",
		eq_wpn_frostfang = "rbxassetid://129269080258819",
		eq_wpn_whirlwind_edge = "rbxassetid://132882845846628",
		eq_wpn_shadowstitch = "rbxassetid://120561148937281",
		eq_wpn_dragonclaw = "rbxassetid://90417895964774",
		eq_wpn_voidrender = "rbxassetid://130532608250016",
		eq_wpn_owls_eye = "rbxassetid://123019429095117",
		eq_wpn_inferno_staff = "rbxassetid://91089325653478",
		eq_wpn_stargazer = "rbxassetid://135284904319515",
		eq_wpn_abyssal_staff = "rbxassetid://89981122306636",
		eq_wpn_dragon_king_staff = "rbxassetid://73124552841529",
		eq_wpn_genesis = "rbxassetid://123624302988311",
		eq_wpn_bearbreaker = "rbxassetid://79661041281361",
		eq_wpn_sunburst = "rbxassetid://96216058455348",
		eq_wpn_judgment = "rbxassetid://105042061518573",
		eq_wpn_requiem = "rbxassetid://123070038446718",
		eq_wpn_holy_dragon = "rbxassetid://88342031949447",
		eq_wpn_divine_wrath = "rbxassetid://78489486052011",
		eq_arm_lionheart_plate = "rbxassetid://109673135136614",
		eq_arm_magmaforged_plate = "rbxassetid://73372935821804",
		eq_arm_stormlord_plate = "rbxassetid://87795114802305",
		eq_arm_black_knight_plate = "rbxassetid://115864191306344",
		eq_arm_dragon_emperor_plate = "rbxassetid://111012912383479",
		eq_arm_heavens_bastion = "rbxassetid://120466357436249",
		eq_arm_panther_hide = "rbxassetid://98457755793050",
		eq_arm_rime_garb = "rbxassetid://134364233681161",
		eq_arm_gale_garb = "rbxassetid://103896445424228",
		eq_arm_shadowveil = "rbxassetid://71866921661724",
		eq_arm_black_dragon_garb = "rbxassetid://76744168850723",
		eq_arm_void_mantle = "rbxassetid://103288409861750",
		eq_arm_raven_robe = "rbxassetid://105655322626768",
		eq_arm_frost_crystal_robe = "rbxassetid://76240166121413",
		eq_arm_moonshadow_robe = "rbxassetid://98585699095097",
		eq_arm_evil_eye_robe = "rbxassetid://129547984298113",
		eq_arm_dragons_eye_robe = "rbxassetid://110839213520390",
		eq_arm_robe_of_the_end = "rbxassetid://75174685155568",
		eq_arm_white_stag_vestment = "rbxassetid://113330267509387",
		eq_arm_dawn_vestment = "rbxassetid://104155094195681",
		eq_arm_hymn_vestment = "rbxassetid://74916712192966",
		eq_arm_martyrs_vestment = "rbxassetid://109952972330696",
		eq_arm_white_dragon_vestment = "rbxassetid://76518108125573",
		eq_arm_seraph_vestment = "rbxassetid://121102710030378",
		eq_sub_eagle_shield = "rbxassetid://103008759419589",
		eq_sub_flamewall = "rbxassetid://136415774574216",
		eq_sub_tempest_shield = "rbxassetid://93724309242235",
		eq_sub_hades_shield = "rbxassetid://84758677786290",
		eq_sub_dragonwing_aegis = "rbxassetid://125151561008872",
		eq_sub_aegis = "rbxassetid://119979966860627",
	},
	-- ユニークのバストアップ（Uniques の appearanceId で引く：D-055）
	uniques = {
		uni_garrett = "rbxassetid://116245654257109",
		uni_lyra = "rbxassetid://125742582734845",
		uni_bran = "rbxassetid://109404262602838",
		uni_sylwen = "rbxassetid://130056393604477", -- ログインボーナス7日目（D-332）。他のユニークより描き込んだ絵（D-334 で D-261 の例外）
	},
	-- マップイベントの中の背景（1024×512。レアダンジョンは相当するダンジョンの絵でなく専用の絵：D-304。
	-- レイドボス・旅の商人は行き先の一覧と面の絵：D-309）
	-- 開封演出のエフェクトの絵（D-321）。元の絵は assets/fx/fx_<鍵>.png（白と透明度だけ。色は演出の側で付ける）。
	-- Studio に上げたら rbxassetid をここに書く。書いていない鍵は、Roblox の標準の絵で代わりに出すか、出さない
	fx = {
		flare = "rbxassetid://106657686986790", -- 星の光
		ring = "rbxassetid://127428513791044", -- 衝撃波の輪
		rays = "rbxassetid://102929691085498", -- 光の筋
		rune = "rbxassetid://73151582452549", -- 魔法陣
		feather = "rbxassetid://115987743375426", -- 羽根
		speed = "rbxassetid://114935063294927", -- 集中線
		smoke = "rbxassetid://79142159238711", -- 煙
		beam = "rbxassetid://117833645058728", -- 光の柱・光線
		crack = "rbxassetid://96350726260895", -- 地割れ
		sparkle = "rbxassetid://83152281260298", -- 小さな星
		orb = "rbxassetid://113999891686520", -- 光の玉
		impact = "rbxassetid://131117414495478", -- 衝撃の閃き（格闘ゲーム風）
		lightning = "rbxassetid://96387038521119", -- 稲妻（Beam）
		streak = "rbxassetid://80288855476021", -- 火花の筋
		wisp = "rbxassetid://137515044928044", -- 気の揺らぎ（立ちのぼる光）
		cardback = "rbxassetid://138714891940748", -- カードの裏（色つき）
		cardframe = "rbxassetid://83536451730712", -- カードの表の枠（白。レアリティの色で塗る）
	},
	eventBackgrounds = {
		rareDungeon = "rbxassetid://125938020114153",
		raid = "rbxassetid://74103593764431",
		merchant = "rbxassetid://113673682899427",
	},
	-- ハンコの絵（D-269。白1色の透過。ImageColor3 で塗る）。キーはハンコの語の英字だけを小文字にしたもの。splat は押したときに飛ぶインク
	-- 探索のイベントの絵（床に馴染む絵。ダンジョンの中の探索の面：D-336）
	events = {
		trap = "rbxassetid://136184013787875",
		fountain = "rbxassetid://108218243762787",
	},
	-- 報酬の絵（道具の表にないもの）。ゴールドの山はログインボーナスのゴールドの日（D-335）
	rewards = {
		gold = "rbxassetid://123373120834688",
	},
	stamps = {
		clear = "rbxassetid://76687591749546",
		fail = "rbxassetid://76187107257610",
		hired = "rbxassetid://81034600001120",
		reborn = "rbxassetid://116518253733442",
		unlocked = "rbxassetid://119069065409136",
		great = "rbxassetid://130693072459690",
		amazing = "rbxassetid://95653578378853",
		splat = "rbxassetid://90061612931618",
	},
	-- 画面いっぱいの場面の背景（1024×576）。front は同じ絵の手前だけを切り抜いた透過の層（人物を奥に立たせる）
	scenes = {
		guild_hall = "rbxassetid://120343560929396", -- ギルドの受付（カウンター越し）
		guild_hall_front = "rbxassetid://86158320573689", -- 受付のカウンター（手前の層）
	},
	-- NPC（受付嬢・旅の商人。680×800 透過）
	npcs = {
		npc_receptionist = "rbxassetid://95271683081881",
		-- 受付嬢 Nora の表情（D-380・D-385）。顔の位置は4枚とも同じで、手や体の動きも表情ごとに変える
		npc_receptionist_normal = "rbxassetid://96821255277174",
		npc_receptionist_smile = "rbxassetid://107768488811115",
		npc_receptionist_surprise = "rbxassetid://116736389495128",
		npc_receptionist_worried = "rbxassetid://128587358433212",
		npc_merchant = "rbxassetid://102909439254093",
	},
	-- ワールドマップ（1024×720 を左から順につなぐ：15章 §9）とマップのギルド
	map = {
		tiles = {
			"rbxassetid://109670804134199",
			"rbxassetid://125875652423505",
			"rbxassetid://110494669321541",
			"rbxassetid://71787184749894",
			"rbxassetid://121671614777779",
		},
		guild = "rbxassetid://125266182479466",
	},
	-- UIアイコン（白1色。ImageColor3 で塗る：Guild UI のアイコン一覧・D-149）。sheet は 8×8 にまとめた1枚（この順）
	ui = {
		stat_str = "rbxassetid://114730981455737",
		stat_mag = "rbxassetid://93383755435525",
		stat_agi = "rbxassetid://118927484793421",
		stat_dex = "rbxassetid://97769859419205",
		stat_hp = "rbxassetid://105956545348535",
		attack = "rbxassetid://74237968873167",
		pdef = "rbxassetid://104129910273421",
		mdef = "rbxassetid://99299067972770",
		job_physical = "rbxassetid://111963906084792",
		job_magic = "rbxassetid://95743624365537",
		slot_weapon = "rbxassetid://128080070145974",
		slot_armor = "rbxassetid://112839350257871",
		slot_sub = "rbxassetid://100167037899978",
		unknown = "rbxassetid://114016395473947",
		up = "rbxassetid://90478067179239",
		down = "rbxassetid://89700430792428",
		locked = "rbxassetid://131257695488036",
		pin = "rbxassetid://81837069014473",
		inherit = "rbxassetid://139099235591782",
		reroll = "rbxassetid://85333069035598",
		chest = "rbxassetid://83666334557895",
		chest_open = "rbxassetid://123332469656245",
		special = "rbxassetid://108849657898781",
		warehouse = "rbxassetid://116799710511848",
		party = "rbxassetid://100402317870776",
		roster = "rbxassetid://91953537033894",
		gold = "rbxassetid://135340849606563",
		ticket = "rbxassetid://98442854856620",
		auto_redispatch = "rbxassetid://111837295746570",
		time = "rbxassetid://98646868576655",
		rebirth = "rbxassetid://79070825612878",
		train = "rbxassetid://78380667053664",
		look_keep = "rbxassetid://133986653781196",
		look_change = "rbxassetid://123650326126610",
		vanish = "rbxassetid://115261960378157",
		pinch = "rbxassetid://138336672702262",
		cart_moving = "rbxassetid://73437847555519",
		cart_exploring = "rbxassetid://140262413965136",
		cart_returning = "rbxassetid://85533862657837",
		cart_waiting = "rbxassetid://123892055888364",
		guild = "rbxassetid://94326280448635",
		shop = "rbxassetid://119775534531575",
		settings = "rbxassetid://83513256427091",
		rest = "rbxassetid://110408738075873",
		daily = "rbxassetid://71320995719532",
		inbox = "rbxassetid://121783858861324",
		friend = "rbxassetid://70383444847951",
		map = "rbxassetid://108953608672271",
		cart = "rbxassetid://79727896084177",
		rare_dungeon = "rbxassetid://130087820436125",
		raid = "rbxassetid://124101557773295",
		merchant = "rbxassetid://136872254762330",
		quest = "rbxassetid://74482376333719",
		login = "rbxassetid://90441578134373",
		-- D-258 の24個（今の54個と同じ規格：白1色・透明の地。鍵と形は D-258 ①。元の絵は assets/ui_icons2）
		check = "rbxassetid://90516278288578", -- 決定・済み＝チェック
		next = "rbxassetid://131367078866341", -- 進む＝右向きの三角
		back = "rbxassetid://131907899744274", -- 戻す＝左向きの曲がった矢印
		close = "rbxassetid://89425058091653", -- 閉じる＝×
		warning = "rbxassetid://134598981597540", -- 警告＝！の入った三角
		add = "rbxassetid://120307220536387", -- 足す＝＋
		sort = "rbxassetid://115052444327811", -- 並べ替え＝上下の矢印
		rename = "rbxassetid://106458054742768", -- 名前の変更＝羽ペン
		dismiss = "rbxassetid://128961374392468", -- 解雇＝開いた扉
		call = "rbxassetid://81551466093065", -- 雇う・呼ぶ・通知＝呼び鈴
		job_change = "rbxassetid://71757061359079", -- 転職＝本（指南書）
		auto_equip = "rbxassetid://88406811567897", -- 自動装備＝鎧と回る矢印
		modifier = "rbxassetid://137629717956627", -- 修飾語＝刻印の入った宝玉
		gift = "rbxassetid://87014766836934", -- ギフト＝リボンのメダル
		expand = "rbxassetid://78538352987319", -- 拡張＝金づち
		candidates = "rbxassetid://103530265615647", -- 求人の数＝貼り紙
		dungeon = "rbxassetid://87527083042691", -- ダンジョン＝石の門
		male = "rbxassetid://102421887921588", -- ♂
		female = "rbxassetid://107580986485400", -- ♀
		music = "rbxassetid://96722570244826", -- 音楽＝音符
		sound = "rbxassetid://85410062254497", -- 効果音＝スピーカー
		alert = "rbxassetid://106320448498994", -- 帰還の知らせ＝吹き出し
		flash = "rbxassetid://105693253176613", -- 点滅を減らす＝稲妻
		pointer = "rbxassetid://122235832051987", -- 初回の誘導＝指さす手
		battle = "rbxassetid://78626019050535", -- 戦闘のフロア＝角の生えた魔物の顔（D-394。元の絵は assets/ui_icons2/battle.png）
	},
	uiSheet = "rbxassetid://112602887860207",
	-- 面の質感の部品（9スライス。元の絵は assets/ui_skin、描き直しは tools/skin/make_skin.py → skin.json の数値をここへ写す）。
	-- 絵は表示の 2 倍の大きさ。slice は画像の px の {左, 上, 右, 下}（SliceCenter）、scale は SliceScale。
	-- 縁の絵は真ん中が透明で、面の色は inset だけ内側に角の丸み radius で下に敷く。
	-- pill は高さで角を変える部品（designH の高さで描いた。ほかの高さでは scale・inset・radius をその比で縮める）
	skin = {
		frame = {
			image = "rbxassetid://118112470181816",
			size = { 192, 192 },
			slice = { 64, 64, 128, 128 },
			scale = 0.5,
			inset = 14,
			radius = 4,
		},
		plate = {
			image = "rbxassetid://94172221381623",
			size = { 128, 128 },
			slice = { 40, 40, 88, 88 },
			scale = 0.5,
			inset = 4,
			radius = 4,
		},
		card = {
			image = "rbxassetid://127321344850469",
			size = { 96, 96 },
			slice = { 32, 32, 64, 64 },
			scale = 0.5,
			inset = 3,
			radius = 6,
		},
		well = {
			image = "rbxassetid://132423985417943",
			size = { 96, 96 },
			slice = { 32, 32, 64, 64 },
			scale = 0.5,
			inset = 0,
			radius = 8,
		},
		pill = {
			image = "rbxassetid://108641077908264",
			size = { 192, 132 },
			slice = { 66, 64, 126, 68 },
			scale = 0.5,
			inset = 3,
			radius = 30,
			designH = 66,
		},
		tray = {
			image = "rbxassetid://86624871877543",
			size = { 192, 148 },
			slice = { 74, 72, 118, 76 },
			scale = 0.5,
			inset = 3,
			radius = 34,
			designH = 74,
		},
		round = { image = "rbxassetid://91063830399437", size = { 132, 132 }, inset = 6, radius = 27 },
		shadow = {
			image = "rbxassetid://106462356625826",
			size = { 192, 192 },
			slice = { 80, 80, 112, 112 },
			scale = 0.5,
			pad = 24,
		},
		grain = { image = "rbxassetid://88753825115505", size = { 512, 512 }, tile = 256 },
	},
}
