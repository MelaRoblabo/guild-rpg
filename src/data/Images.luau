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
		-- 大型ダンジョン（D-441。2026-12-15）。時空の歪みは地獄のような景色
		gdg_azure_tomb = "rbxassetid://135774094621656",
		gdg_cursed_world_tree = "rbxassetid://85779328839061",
		gdg_fallen_angel_tower = "rbxassetid://129631470679681",
		gdg_rift_of_time = "rbxassetid://71308512278030",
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
		itm_forge_stone = "rbxassetid://105974647075611", -- 強化石（D-486）
		itm_training_ticket = "rbxassetid://91277418782270", -- D-458（2026-12-17）
		itm_potion_job_warrior = "rbxassetid://74561967837530",
		itm_potion_job_thief = "rbxassetid://135064669592432",
		itm_potion_job_mage = "rbxassetid://122718877170276",
		itm_potion_job_priest = "rbxassetid://115723933221678",
		itm_potion_job_knight = "rbxassetid://96108439073315",
		itm_potion_job_ninja = "rbxassetid://136157177681945",
		itm_potion_job_sage = "rbxassetid://109242448973900",
		itm_potion_job_bishop = "rbxassetid://115016596279433",
		itm_potion_job_guardian = "rbxassetid://71026517446158",
		itm_potion_job_assassin = "rbxassetid://105921768035915",
		itm_potion_job_archmage = "rbxassetid://92178867282602",
		itm_potion_job_saint = "rbxassetid://118234852446001",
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
	-- 装備の見た目（EquipmentLooks の id：D-254・D-426）。384×384・256色の PNG（D-426）
	equipment = {
		eq_wpn_iron_sword = "rbxassetid://76855877783872",
		eq_wpn_iron_falchion = "rbxassetid://123205258308821",
		eq_wpn_iron_broadsword = "rbxassetid://91364500545569",
		eq_wpn_steel_sword = "rbxassetid://75602643114333",
		eq_wpn_steel_falchion = "rbxassetid://98000958802679",
		eq_wpn_steel_broadsword = "rbxassetid://94448437795284",
		eq_wpn_mithril_sword = "rbxassetid://104401094850968",
		eq_wpn_mithril_falchion = "rbxassetid://126059722863536",
		eq_wpn_mithril_broadsword = "rbxassetid://107418368030154",
		eq_wpn_adamant_sword = "rbxassetid://110393674343683",
		eq_wpn_adamant_falchion = "rbxassetid://135424124718694",
		eq_wpn_adamant_broadsword = "rbxassetid://136371258330895",
		eq_wpn_dragonscale_sword = "rbxassetid://79437006806187",
		eq_wpn_dragonscale_falchion = "rbxassetid://97501582037286",
		eq_wpn_dragonscale_broadsword = "rbxassetid://111833411816240",
		eq_wpn_celestial_sword = "rbxassetid://133565232033312",
		eq_wpn_celestial_falchion = "rbxassetid://103291142721219",
		eq_wpn_celestial_broadsword = "rbxassetid://75056214817776",
		eq_wpn_orichalcum_sword = "rbxassetid://106542199973194",
		eq_wpn_orichalcum_falchion = "rbxassetid://88677859882905",
		eq_wpn_orichalcum_broadsword = "rbxassetid://100916125127409",
		eq_wpn_starforged_sword = "rbxassetid://71779518874012",
		eq_wpn_starforged_falchion = "rbxassetid://121745795704282",
		eq_wpn_starforged_broadsword = "rbxassetid://83230771002020",
		eq_wpn_iron_dagger = "rbxassetid://82009477802606",
		eq_wpn_iron_kris = "rbxassetid://134563713916747",
		eq_wpn_iron_stiletto = "rbxassetid://133241038853778",
		eq_wpn_steel_dagger = "rbxassetid://131305326410457",
		eq_wpn_steel_kris = "rbxassetid://79855129583981",
		eq_wpn_steel_stiletto = "rbxassetid://116318101710558",
		eq_wpn_mithril_dagger = "rbxassetid://137069072893212",
		eq_wpn_mithril_kris = "rbxassetid://121664094326834",
		eq_wpn_mithril_stiletto = "rbxassetid://117644726361112",
		eq_wpn_adamant_dagger = "rbxassetid://114180012517053",
		eq_wpn_adamant_kris = "rbxassetid://139498126961205",
		eq_wpn_adamant_stiletto = "rbxassetid://73652810464191",
		eq_wpn_dragonscale_dagger = "rbxassetid://94415970356039",
		eq_wpn_dragonscale_kris = "rbxassetid://111646566900969",
		eq_wpn_dragonscale_stiletto = "rbxassetid://117375929373274",
		eq_wpn_celestial_dagger = "rbxassetid://79987499237153",
		eq_wpn_celestial_kris = "rbxassetid://70688249556686",
		eq_wpn_celestial_stiletto = "rbxassetid://115238498970885",
		eq_wpn_orichalcum_dagger = "rbxassetid://91362446175304",
		eq_wpn_orichalcum_kris = "rbxassetid://83744763189686",
		eq_wpn_orichalcum_stiletto = "rbxassetid://84934609604127",
		eq_wpn_starforged_dagger = "rbxassetid://104061270738212",
		eq_wpn_starforged_kris = "rbxassetid://84856686508205",
		eq_wpn_starforged_stiletto = "rbxassetid://78753366846009",
		eq_wpn_oak_staff = "rbxassetid://70496697179477",
		eq_wpn_oak_rod = "rbxassetid://80624463505936",
		eq_wpn_oak_scepter = "rbxassetid://100675648986089",
		eq_wpn_yew_staff = "rbxassetid://91202096898685",
		eq_wpn_yew_rod = "rbxassetid://80937760969892",
		eq_wpn_yew_scepter = "rbxassetid://133066213776913",
		eq_wpn_crystal_staff = "rbxassetid://102489937865496",
		eq_wpn_crystal_rod = "rbxassetid://88143790439334",
		eq_wpn_crystal_scepter = "rbxassetid://121900823005923",
		eq_wpn_ebony_staff = "rbxassetid://123450412985283",
		eq_wpn_ebony_rod = "rbxassetid://82006633940579",
		eq_wpn_ebony_scepter = "rbxassetid://139456399677640",
		eq_wpn_dragonbone_staff = "rbxassetid://103261282747492",
		eq_wpn_dragonbone_rod = "rbxassetid://128737421081713",
		eq_wpn_dragonbone_scepter = "rbxassetid://115969438635230",
		eq_wpn_celestial_staff = "rbxassetid://123017488892536",
		eq_wpn_celestial_rod = "rbxassetid://91894052229925",
		eq_wpn_celestial_scepter = "rbxassetid://100434748326151",
		eq_wpn_world_tree_staff = "rbxassetid://131817638107331",
		eq_wpn_world_tree_rod = "rbxassetid://91744374758890",
		eq_wpn_world_tree_scepter = "rbxassetid://92732803116203",
		eq_wpn_starforged_staff = "rbxassetid://127638451920094",
		eq_wpn_starforged_rod = "rbxassetid://88444268583952",
		eq_wpn_starforged_scepter = "rbxassetid://128438289876111",
		eq_wpn_iron_mace = "rbxassetid://118645477727594",
		eq_wpn_iron_morningstar = "rbxassetid://131943282086667",
		eq_wpn_iron_warhammer = "rbxassetid://102774983022530",
		eq_wpn_steel_mace = "rbxassetid://121483570266404",
		eq_wpn_steel_morningstar = "rbxassetid://104328249515826",
		eq_wpn_steel_warhammer = "rbxassetid://74970635165532",
		eq_wpn_mithril_mace = "rbxassetid://135383900041266",
		eq_wpn_mithril_morningstar = "rbxassetid://85401324686383",
		eq_wpn_mithril_warhammer = "rbxassetid://87750031418795",
		eq_wpn_adamant_mace = "rbxassetid://135184591017722",
		eq_wpn_adamant_morningstar = "rbxassetid://108082356622216",
		eq_wpn_adamant_warhammer = "rbxassetid://102820503330571",
		eq_wpn_dragonscale_mace = "rbxassetid://96940058156545",
		eq_wpn_dragonscale_morningstar = "rbxassetid://86564719378465",
		eq_wpn_dragonscale_warhammer = "rbxassetid://78656215219536",
		eq_wpn_celestial_mace = "rbxassetid://90451988468118",
		eq_wpn_celestial_morningstar = "rbxassetid://70543020191906",
		eq_wpn_celestial_warhammer = "rbxassetid://88841355663923",
		eq_wpn_orichalcum_mace = "rbxassetid://102729207739710",
		eq_wpn_orichalcum_morningstar = "rbxassetid://126827394135998",
		eq_wpn_orichalcum_warhammer = "rbxassetid://114600074962810",
		eq_wpn_starforged_mace = "rbxassetid://139294479009278",
		eq_wpn_starforged_morningstar = "rbxassetid://123254232775306",
		eq_wpn_starforged_warhammer = "rbxassetid://128781808853478",
		eq_arm_chainmail = "rbxassetid://120732169114968",
		eq_arm_iron_cuirass = "rbxassetid://71382253526405",
		eq_arm_iron_lamellar = "rbxassetid://80211442336788",
		eq_arm_steel_plate = "rbxassetid://72553236425519",
		eq_arm_steel_cuirass = "rbxassetid://113386373897296",
		eq_arm_steel_lamellar = "rbxassetid://77552895398085",
		eq_arm_mithril_plate = "rbxassetid://98907716645995",
		eq_arm_mithril_cuirass = "rbxassetid://122021660303544",
		eq_arm_mithril_lamellar = "rbxassetid://98341551295551",
		eq_arm_adamant_plate = "rbxassetid://93214609871704",
		eq_arm_adamant_cuirass = "rbxassetid://82118880842822",
		eq_arm_adamant_lamellar = "rbxassetid://99000585215828",
		eq_arm_dragonscale_plate = "rbxassetid://132988801182813",
		eq_arm_dragonscale_cuirass = "rbxassetid://73667314116421",
		eq_arm_dragonscale_lamellar = "rbxassetid://106177889302924",
		eq_arm_celestial_plate = "rbxassetid://100618489502708",
		eq_arm_celestial_cuirass = "rbxassetid://101550167943443",
		eq_arm_celestial_lamellar = "rbxassetid://117589282971530",
		eq_arm_orichalcum_plate = "rbxassetid://94942133516986",
		eq_arm_orichalcum_cuirass = "rbxassetid://110777713397958",
		eq_arm_orichalcum_lamellar = "rbxassetid://96638582606671",
		eq_arm_starforged_plate = "rbxassetid://75933683543816",
		eq_arm_starforged_cuirass = "rbxassetid://102525006035777",
		eq_arm_starforged_lamellar = "rbxassetid://74555801582063",
		eq_arm_leather_armor = "rbxassetid://98242321354464",
		eq_arm_leather_vest = "rbxassetid://131958489743496",
		eq_arm_leather_coat = "rbxassetid://119826783275651",
		eq_arm_studded_leather = "rbxassetid://72233134197814",
		eq_arm_studded_vest = "rbxassetid://85103519728000",
		eq_arm_studded_coat = "rbxassetid://111260433058872",
		eq_arm_mithril_jerkin = "rbxassetid://114293576171138",
		eq_arm_mithril_vest = "rbxassetid://134551491983349",
		eq_arm_mithril_coat = "rbxassetid://107737450041285",
		eq_arm_beasthide_armor = "rbxassetid://123846429888857",
		eq_arm_beasthide_vest = "rbxassetid://87689687294607",
		eq_arm_beasthide_coat = "rbxassetid://127216420494814",
		eq_arm_dragonhide_armor = "rbxassetid://79284583983278",
		eq_arm_dragonhide_vest = "rbxassetid://71532473433616",
		eq_arm_dragonhide_coat = "rbxassetid://85754528249096",
		eq_arm_celestial_garb = "rbxassetid://98456507938295",
		eq_arm_celestial_vest = "rbxassetid://85266947080774",
		eq_arm_celestial_coat = "rbxassetid://80199404576720",
		eq_arm_behemoth_armor = "rbxassetid://90195696333764",
		eq_arm_behemoth_vest = "rbxassetid://127226717141606",
		eq_arm_behemoth_coat = "rbxassetid://78294725978785",
		eq_arm_starweave_garb = "rbxassetid://121895748778366",
		eq_arm_starweave_vest = "rbxassetid://128544945782994",
		eq_arm_starweave_coat = "rbxassetid://124257702221130",
		eq_arm_linen_robe = "rbxassetid://74393253570045",
		eq_arm_linen_cloak = "rbxassetid://103082532471311",
		eq_arm_linen_mantle = "rbxassetid://112469532102150",
		eq_arm_silk_robe = "rbxassetid://108092527220088",
		eq_arm_silk_cloak = "rbxassetid://86642585914191",
		eq_arm_silk_mantle = "rbxassetid://71336927791285",
		eq_arm_spellthread_robe = "rbxassetid://94560006858594",
		eq_arm_spellthread_cloak = "rbxassetid://84332266876908",
		eq_arm_spellthread_mantle = "rbxassetid://100108531499718",
		eq_arm_moonsilk_robe = "rbxassetid://132854051276504",
		eq_arm_moonsilk_cloak = "rbxassetid://71926882704845",
		eq_arm_moonsilk_mantle = "rbxassetid://73535792391027",
		eq_arm_dragonsilk_robe = "rbxassetid://92315883369022",
		eq_arm_dragonsilk_cloak = "rbxassetid://109015014771079",
		eq_arm_dragonsilk_mantle = "rbxassetid://76873544409595",
		eq_arm_celestial_robe = "rbxassetid://139288360075500",
		eq_arm_celestial_cloak = "rbxassetid://111164156685632",
		eq_arm_celestial_mantle = "rbxassetid://97693826212880",
		eq_arm_sunweave_robe = "rbxassetid://92387851060013",
		eq_arm_sunweave_cloak = "rbxassetid://71602114330229",
		eq_arm_sunweave_mantle = "rbxassetid://125462587204946",
		eq_arm_starweave_robe = "rbxassetid://93101104985032",
		eq_arm_starweave_cloak = "rbxassetid://111704184273367",
		eq_arm_starweave_mantle = "rbxassetid://115835236468232",
		eq_arm_linen_vestment = "rbxassetid://107925133579421",
		eq_arm_linen_cassock = "rbxassetid://98380913579167",
		eq_arm_linen_habit = "rbxassetid://115075347872795",
		eq_arm_white_silk_vestment = "rbxassetid://111637134347420",
		eq_arm_white_silk_cassock = "rbxassetid://71054920798849",
		eq_arm_white_silk_habit = "rbxassetid://126502474264124",
		eq_arm_silverthread_vestment = "rbxassetid://110876878808047",
		eq_arm_silverthread_cassock = "rbxassetid://80780113420454",
		eq_arm_silverthread_habit = "rbxassetid://119530125575161",
		eq_arm_sacred_vestment = "rbxassetid://79908104641160",
		eq_arm_sacred_cassock = "rbxassetid://131889403160739",
		eq_arm_sacred_habit = "rbxassetid://78757935057240",
		eq_arm_dragonsilk_vestment = "rbxassetid://82770397353879",
		eq_arm_dragonsilk_cassock = "rbxassetid://124798230523872",
		eq_arm_dragonsilk_habit = "rbxassetid://73771214814185",
		eq_arm_celestial_vestment = "rbxassetid://90799862412601",
		eq_arm_celestial_cassock = "rbxassetid://132451652834684",
		eq_arm_celestial_habit = "rbxassetid://102238632970835",
		eq_arm_sunweave_vestment = "rbxassetid://138661100364819",
		eq_arm_sunweave_cassock = "rbxassetid://132504355469683",
		eq_arm_sunweave_habit = "rbxassetid://135428466644063",
		eq_arm_starweave_vestment = "rbxassetid://99649478109922",
		eq_arm_starweave_cassock = "rbxassetid://122065561865623",
		eq_arm_starweave_habit = "rbxassetid://102408452863189",
		eq_sub_buckler = "rbxassetid://76088933920910",
		eq_sub_iron_tower_shield = "rbxassetid://72098297361623",
		eq_sub_iron_round_shield = "rbxassetid://109950454889062",
		eq_sub_steel_shield = "rbxassetid://115826725342711",
		eq_sub_steel_tower_shield = "rbxassetid://112731446417280",
		eq_sub_steel_round_shield = "rbxassetid://130185833253928",
		eq_sub_mithril_shield = "rbxassetid://86467375854577",
		eq_sub_mithril_tower_shield = "rbxassetid://111215077865383",
		eq_sub_mithril_round_shield = "rbxassetid://98608449990743",
		eq_sub_adamant_shield = "rbxassetid://78809877627693",
		eq_sub_adamant_tower_shield = "rbxassetid://78230194950116",
		eq_sub_adamant_round_shield = "rbxassetid://96625545785314",
		eq_sub_dragonscale_shield = "rbxassetid://119086075462299",
		eq_sub_dragonscale_tower_shield = "rbxassetid://110644010546636",
		eq_sub_dragonscale_round_shield = "rbxassetid://110743477612463",
		eq_sub_celestial_shield = "rbxassetid://71267399801359",
		eq_sub_celestial_tower_shield = "rbxassetid://92859558361450",
		eq_sub_celestial_round_shield = "rbxassetid://82413793206294",
		eq_sub_orichalcum_shield = "rbxassetid://105576926647557",
		eq_sub_orichalcum_tower_shield = "rbxassetid://128523812340050",
		eq_sub_orichalcum_round_shield = "rbxassetid://95571418066346",
		eq_sub_starforged_shield = "rbxassetid://127332872866774",
		eq_sub_starforged_tower_shield = "rbxassetid://107408821038135",
		eq_sub_starforged_round_shield = "rbxassetid://107811642120400",
		eq_sub_amulet_learning = "rbxassetid://115569788145154",
		eq_sub_pendant_learning = "rbxassetid://73216214118912",
		eq_sub_talisman_learning = "rbxassetid://116303805591279",
		eq_sub_amulet_mastery = "rbxassetid://114822303645499",
		eq_sub_pendant_mastery = "rbxassetid://95488951758664",
		eq_sub_talisman_mastery = "rbxassetid://85596072672754",
		eq_sub_amulet_enlightenment = "rbxassetid://120813102238973",
		eq_sub_pendant_enlightenment = "rbxassetid://108409902202846",
		eq_sub_talisman_enlightenment = "rbxassetid://139317168313773",
		eq_sub_amulet_ascension = "rbxassetid://133072773106272",
		eq_sub_pendant_ascension = "rbxassetid://95772703407101",
		eq_sub_talisman_ascension = "rbxassetid://106864859316442",
		eq_sub_ring_power = "rbxassetid://124487279505280",
		eq_sub_band_power = "rbxassetid://107635906498026",
		eq_sub_signet_power = "rbxassetid://94891824196039",
		eq_sub_ring_might = "rbxassetid://73420303944383",
		eq_sub_band_might = "rbxassetid://139023020215712",
		eq_sub_signet_might = "rbxassetid://78652308322425",
		eq_sub_ring_conqueror = "rbxassetid://94773686004012",
		eq_sub_band_conqueror = "rbxassetid://70479915148101",
		eq_sub_signet_conqueror = "rbxassetid://117485491060709",
		eq_sub_ring_titan = "rbxassetid://76961413524780",
		eq_sub_band_titan = "rbxassetid://97035828153529",
		eq_sub_signet_titan = "rbxassetid://140100261416146",
		eq_sub_ring_wind = "rbxassetid://71775182488493",
		eq_sub_band_wind = "rbxassetid://75145874774192",
		eq_sub_signet_wind = "rbxassetid://115174015257229",
		eq_sub_ring_gales = "rbxassetid://104009346237935",
		eq_sub_band_gales = "rbxassetid://105220784720541",
		eq_sub_signet_gales = "rbxassetid://94377055603903",
		eq_sub_ring_tempest = "rbxassetid://109305772376093",
		eq_sub_band_tempest = "rbxassetid://78057563827883",
		eq_sub_signet_tempest = "rbxassetid://114936689403446",
		eq_sub_ring_skies = "rbxassetid://71014738602882",
		eq_sub_band_skies = "rbxassetid://101617030358500",
		eq_sub_signet_skies = "rbxassetid://78418992119133",
		eq_sub_ring_wisdom = "rbxassetid://78753028568467",
		eq_sub_band_wisdom = "rbxassetid://70794806682443",
		eq_sub_signet_wisdom = "rbxassetid://103655686592125",
		eq_sub_ring_sagacity = "rbxassetid://116128041139329",
		eq_sub_band_sagacity = "rbxassetid://119342810125666",
		eq_sub_signet_sagacity = "rbxassetid://115477526794809",
		eq_sub_ring_archmage = "rbxassetid://79852189476561",
		eq_sub_band_archmage = "rbxassetid://93809908126813",
		eq_sub_signet_archmage = "rbxassetid://119396663597398",
		eq_sub_ring_oracle = "rbxassetid://121711218617153",
		eq_sub_band_oracle = "rbxassetid://92375553394570",
		eq_sub_signet_oracle = "rbxassetid://138996667622896",
		eq_wpn_wolffang = "rbxassetid://74317091515132",
		eq_wpn_tuskcleaver = "rbxassetid://97257369676812",
		eq_wpn_hawkwing = "rbxassetid://138740086206397",
		eq_wpn_crimson_flame = "rbxassetid://139138191016581",
		eq_wpn_emberfang = "rbxassetid://122695591418188",
		eq_wpn_blazeheart = "rbxassetid://87580569526586",
		eq_wpn_azure_thunder = "rbxassetid://86921092050129",
		eq_wpn_stormcaller = "rbxassetid://88410408689128",
		eq_wpn_frostbite = "rbxassetid://106247105255206",
		eq_wpn_netherblade = "rbxassetid://129022740357625",
		eq_wpn_duskreaver = "rbxassetid://106778627620928",
		eq_wpn_grimshade = "rbxassetid://98629884525478",
		eq_wpn_dragonbane = "rbxassetid://108970575646798",
		eq_wpn_wyrmfang = "rbxassetid://74176135144886",
		eq_wpn_scalebreaker = "rbxassetid://88209618523211",
		eq_wpn_godslayer = "rbxassetid://122305274360007",
		eq_wpn_seraphs_edge = "rbxassetid://115913176813289",
		eq_wpn_halo_breaker = "rbxassetid://94108958372844",
		eq_wpn_dawnbringer = "rbxassetid://78578766663020",
		eq_wpn_helios = "rbxassetid://120987110043854",
		eq_wpn_kingsoath = "rbxassetid://103263089294323",
		eq_wpn_starfall = "rbxassetid://139801260200116",
		eq_wpn_polaris = "rbxassetid://114992569658737",
		eq_wpn_nova_edge = "rbxassetid://83337186661399",
		eq_wpn_vipers_fang = "rbxassetid://90256596927452",
		eq_wpn_foxtail = "rbxassetid://113373850781996",
		eq_wpn_hornets_sting = "rbxassetid://106834208998770",
		eq_wpn_frostfang = "rbxassetid://116357954973288",
		eq_wpn_ember_needle = "rbxassetid://121155921405209",
		eq_wpn_salamander = "rbxassetid://80594065372990",
		eq_wpn_whirlwind_edge = "rbxassetid://107807119076677",
		eq_wpn_sparkfang = "rbxassetid://78436352454211",
		eq_wpn_galecutter = "rbxassetid://72801950900406",
		eq_wpn_shadowstitch = "rbxassetid://123742575961136",
		eq_wpn_moonless = "rbxassetid://125189554684387",
		eq_wpn_spiders_veil = "rbxassetid://88307729024993",
		eq_wpn_dragonclaw = "rbxassetid://111599653417873",
		eq_wpn_wyverns_sting = "rbxassetid://129634214920923",
		eq_wpn_drakeheart = "rbxassetid://75693862479621",
		eq_wpn_voidrender = "rbxassetid://113641921363880",
		eq_wpn_angels_feather = "rbxassetid://133843068508373",
		eq_wpn_sanctuary_thorn = "rbxassetid://120331292107922",
		eq_wpn_sunspike = "rbxassetid://94657199999526",
		eq_wpn_scarab_fang = "rbxassetid://99685397538905",
		eq_wpn_solstice = "rbxassetid://129103949072019",
		eq_wpn_comet_tail = "rbxassetid://107877872756679",
		eq_wpn_meteor_shard = "rbxassetid://108275182750560",
		eq_wpn_eclipse = "rbxassetid://94976474349219",
		eq_wpn_owls_eye = "rbxassetid://85585470270007",
		eq_wpn_stagcrown = "rbxassetid://128498986306798",
		eq_wpn_serpent_root = "rbxassetid://118803187226288",
		eq_wpn_inferno_staff = "rbxassetid://108452858734408",
		eq_wpn_phoenix_perch = "rbxassetid://81862507923423",
		eq_wpn_magma_rod = "rbxassetid://87410211178171",
		eq_wpn_stargazer = "rbxassetid://81914433028608",
		eq_wpn_thunder_pillar = "rbxassetid://130545250880103",
		eq_wpn_rimeheart = "rbxassetid://122238993383351",
		eq_wpn_abyssal_staff = "rbxassetid://108063091029224",
		eq_wpn_lichs_grasp = "rbxassetid://129915170625449",
		eq_wpn_witchwood = "rbxassetid://94023192242099",
		eq_wpn_dragon_king_staff = "rbxassetid://136384747267848",
		eq_wpn_wyrm_spine = "rbxassetid://117703623420291",
		eq_wpn_dragon_breath = "rbxassetid://123237055586169",
		eq_wpn_genesis = "rbxassetid://135831269043380",
		eq_wpn_celestine = "rbxassetid://76148918727282",
		eq_wpn_archangel = "rbxassetid://100206657680403",
		eq_wpn_solaris = "rbxassetid://112852020092846",
		eq_wpn_sunpriests_crook = "rbxassetid://114837402786588",
		eq_wpn_empress_bloom = "rbxassetid://123992239611423",
		eq_wpn_astrolabe = "rbxassetid://121140110632520",
		eq_wpn_nebula = "rbxassetid://132820547337364",
		eq_wpn_starweaver = "rbxassetid://117365784635721",
		eq_wpn_bearbreaker = "rbxassetid://90138037223687",
		eq_wpn_ramhorn = "rbxassetid://127463338575765",
		eq_wpn_stonejaw = "rbxassetid://104851680414604",
		eq_wpn_sunburst = "rbxassetid://99725519332090",
		eq_wpn_forgefire = "rbxassetid://103844692463075",
		eq_wpn_cerberus = "rbxassetid://71030925773591",
		eq_wpn_judgment = "rbxassetid://70552960687078",
		eq_wpn_thunderclap = "rbxassetid://89196726355341",
		eq_wpn_glacier = "rbxassetid://111873012278431",
		eq_wpn_requiem = "rbxassetid://129158229257234",
		eq_wpn_night_terror = "rbxassetid://124042161883653",
		eq_wpn_skullcrusher = "rbxassetid://100421533972997",
		eq_wpn_holy_dragon = "rbxassetid://122987885055832",
		eq_wpn_wyrmhead = "rbxassetid://133911300766831",
		eq_wpn_dragonheart_maul = "rbxassetid://118243370948462",
		eq_wpn_divine_wrath = "rbxassetid://94745067551037",
		eq_wpn_archon = "rbxassetid://132965066937280",
		eq_wpn_heavens_bell = "rbxassetid://128372044074947",
		eq_wpn_sunhammer = "rbxassetid://137570277649939",
		eq_wpn_colossus = "rbxassetid://84771818372233",
		eq_wpn_goldcrown = "rbxassetid://98789806294356",
		eq_wpn_meteorfall = "rbxassetid://118366363991663",
		eq_wpn_gravity = "rbxassetid://108159565618805",
		eq_wpn_supernova = "rbxassetid://81596850184616",
		eq_arm_lionheart_plate = "rbxassetid://79007680781187",
		eq_arm_bearhide_plate = "rbxassetid://85002219591265",
		eq_arm_boar_warlord_plate = "rbxassetid://120431516335671",
		eq_arm_magmaforged_plate = "rbxassetid://86008105434945",
		eq_arm_salamander_plate = "rbxassetid://84914491457233",
		eq_arm_ember_bastion = "rbxassetid://111064600422817",
		eq_arm_stormlord_plate = "rbxassetid://77774833356624",
		eq_arm_glacier_plate = "rbxassetid://92688570812183",
		eq_arm_thunder_guard = "rbxassetid://88329796644456",
		eq_arm_black_knight_plate = "rbxassetid://96642282614364",
		eq_arm_dread_knights_plate = "rbxassetid://100622424691914",
		eq_arm_grave_wardens_plate = "rbxassetid://90379901968501",
		eq_arm_dragon_emperor_plate = "rbxassetid://92353048453575",
		eq_arm_wyrmguard_plate = "rbxassetid://99796907782693",
		eq_arm_dragonheart_plate = "rbxassetid://115484608729000",
		eq_arm_heavens_bastion = "rbxassetid://133003514711214",
		eq_arm_archangel_plate = "rbxassetid://115302818443122",
		eq_arm_paladins_oath = "rbxassetid://82809588626572",
		eq_arm_sun_emperors_plate = "rbxassetid://131129248574503",
		eq_arm_golden_lion_plate = "rbxassetid://108863149725852",
		eq_arm_titans_bastion = "rbxassetid://117175879633353",
		eq_arm_starlords_plate = "rbxassetid://71847518706629",
		eq_arm_eclipse_plate = "rbxassetid://81568321720649",
		eq_arm_cosmos_bastion = "rbxassetid://98254977098155",
		eq_arm_panther_hide = "rbxassetid://115836208658342",
		eq_arm_fox_hide = "rbxassetid://76603327400316",
		eq_arm_owlfeather_garb = "rbxassetid://71578349128791",
		eq_arm_rime_garb = "rbxassetid://106852956237712",
		eq_arm_ash_garb = "rbxassetid://121273900111388",
		eq_arm_firebird_garb = "rbxassetid://108558294519530",
		eq_arm_gale_garb = "rbxassetid://104666272873682",
		eq_arm_thunderhawk_garb = "rbxassetid://72151153398395",
		eq_arm_snow_leopard_hide = "rbxassetid://111225990686117",
		eq_arm_shadowveil = "rbxassetid://140491445212671",
		eq_arm_nightstalker = "rbxassetid://128554206869306",
		eq_arm_batwing_garb = "rbxassetid://107123530598331",
		eq_arm_black_dragon_garb = "rbxassetid://136916951695691",
		eq_arm_wyvern_hide = "rbxassetid://76265214446641",
		eq_arm_dragonshade_garb = "rbxassetid://107381692550671",
		eq_arm_void_mantle = "rbxassetid://116625102981396",
		eq_arm_feathered_raiment = "rbxassetid://80023851042378",
		eq_arm_zephyr_garb = "rbxassetid://126695393460103",
		eq_arm_sunstrider = "rbxassetid://94087215357850",
		eq_arm_desert_kings_garb = "rbxassetid://76319451883430",
		eq_arm_golden_jackal = "rbxassetid://132545799986206",
		eq_arm_moonwalker = "rbxassetid://81170203439468",
		eq_arm_starshroud = "rbxassetid://114047870686819",
		eq_arm_comet_runner = "rbxassetid://121930211730253",
		eq_arm_raven_robe = "rbxassetid://138245650652980",
		eq_arm_hermits_robe = "rbxassetid://131646539491006",
		eq_arm_toadstone_robe = "rbxassetid://103250024233590",
		eq_arm_frost_crystal_robe = "rbxassetid://86984061275431",
		eq_arm_ember_robe = "rbxassetid://86358104012866",
		eq_arm_pyromancers_robe = "rbxassetid://130415407233623",
		eq_arm_moonshadow_robe = "rbxassetid://75619189297328",
		eq_arm_stormweaver_robe = "rbxassetid://116703434491911",
		eq_arm_snowfall_robe = "rbxassetid://97327313431863",
		eq_arm_evil_eye_robe = "rbxassetid://102976241809108",
		eq_arm_necromancers_robe = "rbxassetid://111138500746493",
		eq_arm_witchs_robe = "rbxassetid://88101254812063",
		eq_arm_dragons_eye_robe = "rbxassetid://77786933261954",
		eq_arm_dragon_priest_robe = "rbxassetid://105965106382231",
		eq_arm_flamewyrm_robe = "rbxassetid://109353658320762",
		eq_arm_robe_of_the_end = "rbxassetid://128662959110332",
		eq_arm_angelweave_robe = "rbxassetid://134591160013592",
		eq_arm_prophets_robe = "rbxassetid://89494886066602",
		eq_arm_sun_mage_robe = "rbxassetid://113746560562679",
		eq_arm_dune_sorcerer_robe = "rbxassetid://111157694227231",
		eq_arm_solar_crown_robe = "rbxassetid://99835854695181",
		eq_arm_astromancers_robe = "rbxassetid://124946919135285",
		eq_arm_galaxy_robe = "rbxassetid://126925163716326",
		eq_arm_eternity_robe = "rbxassetid://71115020298972",
		eq_arm_white_stag_vestment = "rbxassetid://126361524540805",
		eq_arm_shepherds_vestment = "rbxassetid://77395484726523",
		eq_arm_lily_vestment = "rbxassetid://81335724806517",
		eq_arm_dawn_vestment = "rbxassetid://89145016022130",
		eq_arm_hearthfire_vestment = "rbxassetid://136498476131089",
		eq_arm_vermilion_vestment = "rbxassetid://87740169896081",
		eq_arm_hymn_vestment = "rbxassetid://134525788857223",
		eq_arm_rainbringer_vestment = "rbxassetid://89773602073771",
		eq_arm_snow_saint_vestment = "rbxassetid://101482229404808",
		eq_arm_martyrs_vestment = "rbxassetid://76757109779477",
		eq_arm_penitents_vestment = "rbxassetid://136138554425023",
		eq_arm_exorcists_vestment = "rbxassetid://95710632835500",
		eq_arm_white_dragon_vestment = "rbxassetid://117104549435065",
		eq_arm_dragon_shrine_vestment = "rbxassetid://75347762583969",
		eq_arm_jade_dragon_vestment = "rbxassetid://94805125146248",
		eq_arm_seraph_vestment = "rbxassetid://122600078741318",
		eq_arm_archbishops_vestment = "rbxassetid://85401879599880",
		eq_arm_halo_vestment = "rbxassetid://81151380780276",
		eq_arm_sun_priest_vestment = "rbxassetid://77414755050578",
		eq_arm_temple_warden_vestment = "rbxassetid://99583317452546",
		eq_arm_solar_saint_vestment = "rbxassetid://130975094202651",
		eq_arm_constellation_vestment = "rbxassetid://101522584173755",
		eq_arm_moonsaint_vestment = "rbxassetid://79722277337957",
		eq_arm_starchild_vestment = "rbxassetid://109018706696120",
		eq_sub_eagle_shield = "rbxassetid://94692423871566",
		eq_sub_wolfhead_shield = "rbxassetid://139378581967070",
		eq_sub_oakheart_shield = "rbxassetid://85185678126652",
		eq_sub_flamewall = "rbxassetid://115025046963837",
		eq_sub_furnace_shield = "rbxassetid://135511729674009",
		eq_sub_firebird_crest = "rbxassetid://102190029119094",
		eq_sub_tempest_shield = "rbxassetid://138381277904907",
		eq_sub_glacier_wall = "rbxassetid://136222752203332",
		eq_sub_lightning_ward = "rbxassetid://88773477281957",
		eq_sub_hades_shield = "rbxassetid://128944759964468",
		eq_sub_gorgon_shield = "rbxassetid://71878204637012",
		eq_sub_gravestone_shield = "rbxassetid://97087058134794",
		eq_sub_dragonwing_aegis = "rbxassetid://112085317205888",
		eq_sub_wyrmshell = "rbxassetid://108531437978439",
		eq_sub_dragon_eye_shield = "rbxassetid://81007057985457",
		eq_sub_aegis = "rbxassetid://123461309907367",
		eq_sub_sanctuary = "rbxassetid://136796188833856",
		eq_sub_seraph_wing_shield = "rbxassetid://108222301498130",
		eq_sub_sun_disc_shield = "rbxassetid://127492819141718",
		eq_sub_lion_kings_shield = "rbxassetid://125449688858364",
		eq_sub_titan_wall = "rbxassetid://126162027067774",
		eq_sub_starguard = "rbxassetid://115386413655747",
		eq_sub_moonshield = "rbxassetid://125902174437219",
		eq_sub_orbit_shield = "rbxassetid://78969694669146",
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
		lightband = "rbxassetid://93770220844901", -- 光の帯（柔らかい縁。最大の開封演出「光の大草原」）
		cumulus = "rbxassetid://139744839829147", -- 入道雲（同上。色つき）
		petal = "rbxassetid://76228263307156", -- 桜の花びら（2×2 の4種。色つき。最大の開封演出「世界樹」）
		clouds = "rbxassetid://118254505032049", -- 雲2種（上下に1つずつ。色つき。世界樹）
		cloudsea = "rbxassetid://124027318688904", -- 上から見た雲海（つなげて敷く。世界樹）
		ocean_temple = "rbxassetid://137924803885560", -- 海底の神殿（800×550。最大の開封演出「部屋が海に沈む」）
		ocean_spray = "rbxassetid://137668517942410", -- 海しぶき16種（4×4。粒で飛ばす。同上）
		ocean_bubbles = "rbxassetid://122792266151657", -- 水中の泡16種（4×4。同上）
		chest_color = "rbxassetid://101457425459200", -- 3D の宝箱（FxAssets.Chest）の表面：色・凹凸・ざらつき。模型に付けた番号と同じにする
		chest_normal = "rbxassetid://107804199099189",
		chest_rough = "rbxassetid://98324556781208",
		ocean_sheet = "rbxassetid://137607710868838", -- 魚の群れ・海草・泡（896×896 の 2×2。右下は空。同上）
		caustic = "rbxassetid://139329781756107", -- 水底にゆれる光（つなげて敷く。同上）
		clock_line = "rbxassetid://119002084670178", -- 歯車の光の線（512×512 が横に2つ。最大の開封演出「からくり宝箱」）
		clock_color = "rbxassetid://98713095088018", -- からくりの城の表面：色・凹凸・ざらつき。worlds/looks/clock と同じにする
		clock_normal = "rbxassetid://123718174083303",
		clock_rough = "rbxassetid://134440766436045",
		pillar_night = "rbxassetid://136094048139706", -- 夜空（天球に横3周で貼る。最大の開封演出「天を貫く光の柱」）
		rainbow_ring = "rbxassetid://110285615468072", -- 七色の輪（輪の太さの真ん中は、絵の半分の 80% の所。同上）
		rainbow_pillar = "rbxassetid://139771183300409", -- 七色の柱（横に流れてつながる。横倒しの板に貼る。同上）
		forge_color = "rbxassetid://71798635054672", -- 金床と岩の表面：色・凹凸・ざらつき・光る割れ目。worlds/looks/forge と同じにする（最大の開封演出「星の鍛冶場」）
		forge_normal = "rbxassetid://88855094239631",
		forge_rough = "rbxassetid://114344676817281",
		forge_glow = "rbxassetid://130529335580891",
		lava = "rbxassetid://131738831210419", -- 溶岩（つなげて敷く。同上）
		spark_ring = "rbxassetid://77634709313429", -- 火花の輪（輪の太さの真ん中は、絵の半分の 70% の所。同上）
		galaxy = "rbxassetid://122340462201590", -- 天の川の帯（同上）
		dragon_color = "rbxassetid://91464192120337", -- 竜の表面：色・凹凸・ざらつき。worlds/looks/dragon と同じにする（最大の開封演出「竜の宝」）
		dragon_normal = "rbxassetid://103475730345467",
		dragon_rough = "rbxassetid://88410147917121",
		dragon_wing = "rbxassetid://127699946810442", -- 竜の翼の色（同上）
		dragon_eye = "rbxassetid://117767987069356", -- 竜の目（左 256×256）とひとみ（右 256×256。同上）
		hoard_color = "rbxassetid://140643151224778", -- 金貨の山の表面：色・凹凸。worlds/looks/hoard と同じにする（同上）
		hoard_normal = "rbxassetid://106094955863862",
		coin_spin_4x4 = "rbxassetid://82918692473410", -- 回る金貨のコマ（同上）
		fire_burst_4x4 = "rbxassetid://72036248032122", -- 燃え上がって消える炎のコマ（同上）
		warp_space = "rbxassetid://87894380827217", -- 亜空間の空と、割れた破片の表面（上下左右につながる。最大の開封演出「異空間ワープ」）
		warp_rift = "rbxassetid://136586959350702", -- 裂け目の光（縦長 1:2。同上）
		warp_flow = "rbxassetid://103400979745401", -- 流れる光の線（横につながる。同上）
		warp_smoke_4x4 = "rbxassetid://110451830463580", -- 黒いオーラのコマ（同上）
		warp_gate_color = "rbxassetid://136678718735417", -- 門の表面：色・凹凸（大型ダンジョン4の模型と同じ絵）。worlds/looks/warp_gate と同じにする（同上）
		warp_gate_normal = "rbxassetid://83030416489637",
		warp_book_color = "rbxassetid://98321596368912", -- 本の表面：色・凹凸（地図の部屋の本と同じ絵）。worlds/looks/warp_book と同じにする（同上）
		warp_book_normal = "rbxassetid://113298369713707",
		-- ジョブチェンジの演出「紋章の門」（D-454）。roblox-vfx スキルの絵（白黒。職の色で塗る）。_4x4・_8x8 はコマ送り
		jc_gate_sigil = "rbxassetid://138326569882717", -- 空の門の裏で回る魔法陣
		jc_floor_sigil = "rbxassetid://117942050872278", -- 台座の床の魔法陣
		jc_dash_ring = "rbxassetid://122383490844497", -- 点線の輪
		jc_charge_in_4x4 = "rbxassetid://99809058597280", -- 吸い込まれる光
		jc_impact_4x4 = "rbxassetid://73367643009542", -- 閃光
		jc_shatter_4x4 = "rbxassetid://134005935658322", -- 砕ける破片
		jc_shock_spiked_4x4 = "rbxassetid://71907438276135", -- とげの衝撃波
		jc_shockwave_4x4 = "rbxassetid://97336842485418", -- 衝撃波
		jc_energy_beam = "rbxassetid://94487958617244", -- 光の尾（Beam）
		jc_flare = "rbxassetid://100528140143355", -- 横長の光
		jc_sparks_8x8 = "rbxassetid://83154830970326", -- 火花
	},
	-- 開封演出の模型（元は assets/fx/mesh）：mesh＝形、look＝表面（src/client/chest/worlds/looks/<名前>.model.json）
	meshes = {
		bark = { mesh = "rbxassetid://79810850863327", look = "bark" }, -- 枝の節（世界樹）
		blossom = { mesh = "rbxassetid://96483400203302", look = "foliage" }, -- 桜の房（世界樹）
		leaf = { mesh = "rbxassetid://131272377858236", look = "foliage" }, -- 若葉の茂み（世界樹）
		bud = { mesh = "rbxassetid://79304485917461", look = "foliage" }, -- つぼみの小枝（世界樹）
		whale = { mesh = "rbxassetid://131371559271888", look = "whale" }, -- くじら（骨は worlds/Whale.luau が付ける。部屋が海に沈む）
		night_dome = { mesh = "rbxassetid://85396455124892", texture = "rbxassetid://136094048139706" }, -- 夜の天球。内側の面だけ（天を貫く光の柱）
		clock_gear_l = { mesh = "rbxassetid://104379616278118", look = "clock" }, -- 歯車 大（からくり宝箱）
		clock_gear_s = { mesh = "rbxassetid://125540891999836", look = "clock" }, -- 歯車 小（からくり宝箱）
		clock_wall = { mesh = "rbxassetid://100386520200365", look = "clock" }, -- 壁（からくり宝箱）
		clock_tower = { mesh = "rbxassetid://137088263472342", look = "clock" }, -- 塔（からくり宝箱）
		clock_gate = { mesh = "rbxassetid://84663437855618", look = "clock" }, -- 門（からくり宝箱）
		clock_door = { mesh = "rbxassetid://137021309150851", look = "clock" }, -- 扉の片側（からくり宝箱）
		clock_spring = { mesh = "rbxassetid://87095328300096", look = "clock" }, -- ばね（からくり宝箱）
		clock_flag = { mesh = "rbxassetid://129786773166955", look = "clock" }, -- 旗（からくり宝箱）
		clock_banner = { mesh = "rbxassetid://103466688163714", look = "clock" }, -- 垂れ幕（からくり宝箱）
		forge_anvil = { mesh = "rbxassetid://129760397006182", look = "forge" }, -- 金床（星の鍛冶場）
		forge_base = { mesh = "rbxassetid://131664626494605", look = "forge" }, -- 金床の下の岩（星の鍛冶場）
		forge_crag_a = { mesh = "rbxassetid://93652838048499", look = "forge" }, -- 岩山（星の鍛冶場）
		forge_crag_b = { mesh = "rbxassetid://125503220280478", look = "forge" }, -- 岩山（星の鍛冶場）
		forge_hammer = { mesh = "rbxassetid://83880509042809", texture = "rbxassetid://136094048139706" }, -- 星の槌。夜空の絵を貼る（星の鍛冶場）
		dragon = { mesh = "rbxassetid://135866727457700", look = "dragon" }, -- 竜の頭と首（骨は worlds/Dragon.luau が付ける。竜の宝）
		dragon_wings = { mesh = "rbxassetid://97900480834353", texture = "rbxassetid://127699946810442" }, -- 竜の翼（骨は同上。竜の宝）
		dragon_coin = { mesh = "rbxassetid://94316134057170", texture = "rbxassetid://140643151224778" }, -- 金貨1枚（竜の宝）
		dragon_hoard = { mesh = "rbxassetid://110588192861736", look = "hoard" }, -- 金貨の床（竜の宝）
		dragon_mound = { mesh = "rbxassetid://102233514321842", look = "hoard" }, -- 金貨の山（竜の宝）
		warp_gate = { mesh = "rbxassetid://129074936426454", look = "warp_gate" }, -- 門（大型ダンジョン4と同じ模型。異空間ワープ）
		warp_pane = { mesh = "rbxassetid://77643343600737", texture = "rbxassetid://87894380827217" }, -- 割れる空間の面。破片ごとに骨1本（骨は worlds/Warp.luau が付ける。同上）
		warp_edge = { mesh = "rbxassetid://95774026117652", texture = "rbxassetid://87894380827217" }, -- 破片のふち。骨は面と同じ（絵は使うときに外して光らせる。同上）
		warp_rock = { mesh = "rbxassetid://114715228304741", texture = "rbxassetid://87894380827217" }, -- 漂う岩（絵は使うときに外して岩肌にする。同上）
		warp_book = { mesh = "rbxassetid://72786258998991", look = "warp_book" }, -- 本1冊（同上）
		warp_paper = { mesh = "rbxassetid://120204207700203", texture = "rbxassetid://87894380827217" }, -- 紙1枚（絵は使うときに外す。同上）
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
		shop = "rbxassetid://84293612786376", -- ショップ（D-459。旅の商人の屋台。1024×683）
	},
	-- ショップの品の絵（D-459：ショップはアイコンでなく絵で見せる。512×512 透過）。道具は items、ゲームパスと入口はここ
	shop = {
		pass_speed2x = "rbxassetid://115001796803650", -- 羽の付いた車輪
		pass_vip = "rbxassetid://109536037319584", -- 王冠
		entry = "rbxassetid://90773117734467", -- メイン画面のショップの入口（金貨と宝石の袋）
	},
	-- NPC（受付嬢・旅の商人。680×800 透過）
	npcs = {
		npc_smith = "rbxassetid://94004407181813", -- 伝説の鍛冶屋（D-484。寡黙な名匠）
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
		anvil = "rbxassetid://88840343091978", -- 伝説の鍛冶屋（D-484）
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
