return {
    CommonConfig = {
        BaseInitialSlots = 4,
        BaseSlotsPerFloor = 10,
        BaseMaxFloors = 3,
        SwordInitialIncome = 10,
        SwordIncomePerLevel = 5,
        SwordUpgradePricePerLevel = 25,
        MiningRefreshInterval = 300,
        MiningSpawnCount = 8,
        MiningRockHits = 3,
        MiningSpawnProbability = 0.8,
        MiningOrePerHit = 1,
        MiningOreItemId = 20010,
        FurnaceOreCost = 1,
        SwordBlankItemId = 1002,
        SwordSellIncomeSeconds = 60,
        OfflineMaxSeconds = 10800,
        GiftDistance = 15,
        SwordIncomeCoefficient = 1.2,
        OfflineDoubleClaimDiamondCost = 380,
        DailyFreeGiftCount = 2,
        GiftDiamondCost = 5,
        FriendIncomeBonusPerPlayer = 0.25,
        FriendIncomeBonusMaxPlayers = 4,
        MiningDropSeconds = 30,
        PaidMultiplierMaxTier = 8,
        OfflineClaimMultiplier = 2,
        SmeltSweepSeconds = 2
    },
    BaseSlotData = {
        [1] = {
            SlotId = 1,
            BaseSkin = nil
        },
        [2] = {
            SlotId = 2,
            BaseSkin = nil
        },
        [3] = {
            SlotId = 3,
            BaseSkin = nil
        },
        [4] = {
            SlotId = 4,
            BaseSkin = nil
        },
        [5] = {
            SlotId = 5,
            BaseSkin = nil
        },
        [6] = {
            SlotId = 6,
            BaseSkin = nil
        },
        [7] = {
            SlotId = 7,
            BaseSkin = nil
        },
        [8] = {
            SlotId = 8,
            BaseSkin = nil
        },
        [9] = {
            SlotId = 9,
            BaseSkin = nil
        },
        [10] = {
            SlotId = 10,
            BaseSkin = [[Jade]]
        },
        [11] = {
            SlotId = 11,
            BaseSkin = nil
        },
        [12] = {
            SlotId = 12,
            BaseSkin = nil
        },
        [13] = {
            SlotId = 13,
            BaseSkin = nil
        },
        [14] = {
            SlotId = 14,
            BaseSkin = nil
        },
        [15] = {
            SlotId = 15,
            BaseSkin = [[Glacier]]
        },
        [16] = {
            SlotId = 16,
            BaseSkin = nil
        },
        [17] = {
            SlotId = 17,
            BaseSkin = nil
        },
        [18] = {
            SlotId = 18,
            BaseSkin = nil
        },
        [19] = {
            SlotId = 19,
            BaseSkin = nil
        },
        [20] = {
            SlotId = 20,
            BaseSkin = [[Sakura]]
        },
        [21] = {
            SlotId = 21,
            BaseSkin = nil
        },
        [22] = {
            SlotId = 22,
            BaseSkin = nil
        },
        [23] = {
            SlotId = 23,
            BaseSkin = nil
        },
        [24] = {
            SlotId = 24,
            BaseSkin = nil
        },
        [25] = {
            SlotId = 25,
            BaseSkin = [[Eclipse]]
        },
        [26] = {
            SlotId = 26,
            BaseSkin = nil
        },
        [27] = {
            SlotId = 27,
            BaseSkin = nil
        },
        [28] = {
            SlotId = 28,
            BaseSkin = nil
        },
        [29] = {
            SlotId = 29,
            BaseSkin = nil
        },
        [30] = {
            SlotId = 30,
            BaseSkin = [[Inferno]]
        }
    },
    MiningRockData = {
        [1] = {
            Id = 1,
            Name = [[Gray]],
            ModelScale = 0.4375,
            SpawnWeight = 5509,
            MutationId = [[Normal]],
            MutationName = [[Normal]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = nil,
            mutationMultiplier = 1,
            OreEffectPath = nil,
            OreMutationName = [[No Mutation]],
            OreIconId = nil
        },
        [2] = {
            Id = 2,
            Name = [[Silver]],
            ModelScale = 0.4375,
            SpawnWeight = 2479,
            MutationId = [[Silver]],
            MutationName = [[Poison]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = [[rbxassetid://73943238782407]],
            mutationMultiplier = 1.5,
            OreEffectPath = [[Assets.Decorations.OreMutationEffects.Poison]],
            OreMutationName = [[Poison]],
            OreIconId = [[rbxassetid://82654871547747]]
        },
        [3] = {
            Id = 3,
            Name = [[Gold]],
            ModelScale = 0.4375,
            SpawnWeight = 1116,
            MutationId = [[Flame]],
            MutationName = [[Flame]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = [[rbxassetid://135316051778860]],
            mutationMultiplier = 2,
            OreEffectPath = [[Assets.Decorations.OreMutationEffects.Flame]],
            OreMutationName = [[Flame]],
            OreIconId = [[rbxassetid://135316051778860]]
        },
        [4] = {
            Id = 4,
            Name = [[Blue]],
            ModelScale = 0.4375,
            SpawnWeight = 502,
            MutationId = [[Frost]],
            MutationName = [[Frostbite]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = [[rbxassetid://106224256982724]],
            mutationMultiplier = 3,
            OreEffectPath = [[Assets.Decorations.OreMutationEffects.Frostbite]],
            OreMutationName = [[Frostbite]],
            OreIconId = [[rbxassetid://74291867447858]]
        },
        [5] = {
            Id = 5,
            Name = [[Red]],
            ModelScale = 0.4375,
            SpawnWeight = 226,
            MutationId = [[Inferno]],
            MutationName = [[Thunderstorm]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = [[rbxassetid://131760910444430]],
            mutationMultiplier = 5,
            OreEffectPath = [[Assets.Decorations.OreMutationEffects.Thunderstorm]],
            OreMutationName = [[Thunderstorm]],
            OreIconId = [[rbxassetid://100580763193644]]
        },
        [6] = {
            Id = 6,
            Name = [[Astral]],
            ModelScale = 0.4375,
            SpawnWeight = 102,
            MutationId = [[Astral]],
            MutationName = [[Rainbow]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = [[rbxassetid://73900159742590]],
            mutationMultiplier = 8,
            OreEffectPath = [[Assets.Decorations.OreMutationEffects.Rainbow]],
            OreMutationName = [[Rainbow]],
            OreIconId = [[rbxassetid://101455415103241]]
        },
        [7] = {
            Id = 7,
            Name = [[Diamond]],
            ModelScale = 0.4375,
            SpawnWeight = 46,
            MutationId = [[Diamond]],
            MutationName = [[Starlight]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = [[rbxassetid://105211433135609]],
            mutationMultiplier = 15,
            OreEffectPath = [[Assets.Decorations.OreMutationEffects.Starlight]],
            OreMutationName = [[Starlight]],
            OreIconId = [[rbxassetid://111616851412146]]
        },
        [8] = {
            Id = 8,
            Name = [[Rainbow]],
            ModelScale = 0.4375,
            SpawnWeight = 20,
            MutationId = [[Rainbow]],
            MutationName = [[Dark Corrosion]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = [[rbxassetid://72403336030668]],
            mutationMultiplier = 20,
            OreEffectPath = [[Assets.Decorations.OreMutationEffects.DarkCorrosion]],
            OreMutationName = [[Dark Corrosion]],
            OreIconId = [[rbxassetid://118182815368293]]
        },
        [10] = {
            Id = 10,
            Name = [[Orange]],
            ModelScale = 0.4375,
            SpawnWeight = 0,
            MutationId = [[Storm]],
            MutationName = [[Storm]],
            EffectPath = nil,
            OreCountMultiplier = 1,
            HitsMultiplier = 1,
            IconId = [[rbxassetid://120733919890929]],
            mutationMultiplier = 1,
            OreEffectPath = nil,
            OreMutationName = [[Storm]],
            OreIconId = nil
        }
    },
    WeaponData = {
        [1] = {
            Quality = 1,
            Name = [[Wooden Practice Sword]],
            ModelPath = [[Assets.WeaponList.01_WoodenPracticeSword]],
            IconId = [[rbxassetid://130937278026319]],
            BlankIconId = [[rbxassetid://90650060089804]],
            CollectionCashReward = 1
        },
        [2] = {
            Quality = 2,
            Name = [[Stone Shortsword]],
            ModelPath = [[Assets.WeaponList.02_StoneShortsword]],
            IconId = [[rbxassetid://108597490544442]],
            BlankIconId = [[rbxassetid://90650060089804]],
            CollectionCashReward = 2
        },
        [3] = {
            Quality = 3,
            Name = [[Novice Iron Sword]],
            ModelPath = [[Assets.WeaponList.03_NoviceIronSword]],
            IconId = [[rbxassetid://72237625079956]],
            BlankIconId = [[rbxassetid://90650060089804]],
            CollectionCashReward = 3
        },
        [4] = {
            Quality = 4,
            Name = [[Patched Blunt Sword]],
            ModelPath = [[Assets.WeaponList.04_PatchedBluntSword]],
            IconId = [[rbxassetid://125830210960773]],
            BlankIconId = [[rbxassetid://90650060089804]],
            CollectionCashReward = 4
        },
        [5] = {
            Quality = 5,
            Name = [[Giltguard Sword]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P01]],
            IconId = [[rbxassetid://114775621255293]],
            BlankIconId = [[rbxassetid://91290498384303]],
            CollectionCashReward = 5
        },
        [6] = {
            Quality = 6,
            Name = [[Militia Longsword]],
            ModelPath = [[Assets.WeaponList.05_MilitiaLongsword]],
            IconId = [[rbxassetid://114045323972770]],
            BlankIconId = [[rbxassetid://91290498384303]],
            CollectionCashReward = 6
        },
        [7] = {
            Quality = 7,
            Name = [[Bronze Shortblade]],
            ModelPath = [[Assets.WeaponList.06_BronzeShortblade]],
            IconId = [[rbxassetid://99330775612862]],
            BlankIconId = [[rbxassetid://91290498384303]],
            CollectionCashReward = 7
        },
        [8] = {
            Quality = 8,
            Name = [[Riveted Iron Sword]],
            ModelPath = [[Assets.WeaponList.07_RivetedIronSword]],
            IconId = [[rbxassetid://131868171969550]],
            BlankIconId = [[rbxassetid://91290498384303]],
            CollectionCashReward = 8
        },
        [9] = {
            Quality = 9,
            Name = [[Refined Steel Sword]],
            ModelPath = [[Assets.WeaponList.08_RefinedSteelSword]],
            IconId = [[rbxassetid://116034100288426]],
            BlankIconId = [[rbxassetid://86099941301828]],
            CollectionCashReward = 9
        },
        [10] = {
            Quality = 10,
            Name = [[Silverleaf Sword]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P02]],
            IconId = [[rbxassetid://85268750236209]],
            BlankIconId = [[rbxassetid://86099941301828]],
            CollectionCashReward = 10
        },
        [11] = {
            Quality = 11,
            Name = [[Hunters Curved Blade]],
            ModelPath = [[Assets.WeaponList.09_HuntersCurvedBlade]],
            IconId = [[rbxassetid://135969773394825]],
            BlankIconId = [[rbxassetid://86099941301828]],
            CollectionCashReward = 11
        },
        [12] = {
            Quality = 12,
            Name = [[Rangers Sword]],
            ModelPath = [[Assets.WeaponList.10_RangersSword]],
            IconId = [[rbxassetid://125283606330778]],
            BlankIconId = [[rbxassetid://86099941301828]],
            CollectionCashReward = 12
        },
        [13] = {
            Quality = 13,
            Name = [[Kingdom Standard Sword]],
            ModelPath = [[Assets.WeaponList.11_KingdomStandardSword]],
            IconId = [[rbxassetid://108326404150386]],
            BlankIconId = [[rbxassetid://112658339245183]],
            CollectionCashReward = 13
        },
        [14] = {
            Quality = 14,
            Name = [[Clockwork Sword]],
            ModelPath = [[Assets.WeaponList.12_ClockworkSword]],
            IconId = [[rbxassetid://103953466062807]],
            BlankIconId = [[rbxassetid://112658339245183]],
            CollectionCashReward = 14
        },
        [15] = {
            Quality = 15,
            Name = [[Crescent Saber]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P03]],
            IconId = [[rbxassetid://91524584890428]],
            BlankIconId = [[rbxassetid://112658339245183]],
            CollectionCashReward = 15
        },
        [16] = {
            Quality = 16,
            Name = [[Knights Oath Sword]],
            ModelPath = [[Assets.WeaponList.13_KnightsOathSword]],
            IconId = [[rbxassetid://96537449126562]],
            BlankIconId = [[rbxassetid://112658339245183]],
            CollectionCashReward = 16
        },
        [17] = {
            Quality = 17,
            Name = [[Silvermoon Rapier]],
            ModelPath = [[Assets.WeaponList.14_SilvermoonRapier]],
            IconId = [[rbxassetid://122953578656643]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 17
        },
        [18] = {
            Quality = 18,
            Name = [[Coral Tide Sword]],
            ModelPath = [[Assets.WeaponList.15_CoralTideSword]],
            IconId = [[rbxassetid://102131029134524]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 18
        },
        [19] = {
            Quality = 19,
            Name = [[Forest Guardian Sword]],
            ModelPath = [[Assets.WeaponList.16_ForestGuardianSword]],
            IconId = [[rbxassetid://117235351346762]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 19
        },
        [20] = {
            Quality = 20,
            Name = [[Crimson Sigil Sword]],
            ModelPath = [[Assets.WeaponList.17_CrimsonSigilSword]],
            IconId = [[rbxassetid://98478818025954]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 20
        },
        [21] = {
            Quality = 21,
            Name = [[Crimson Thorn]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P04]],
            IconId = [[rbxassetid://107575930669539]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 21
        },
        [22] = {
            Quality = 22,
            Name = [[Amber Honeycomb Sword]],
            ModelPath = [[Assets.WeaponList.18_AmberHoneycombSword]],
            IconId = [[rbxassetid://77482879723436]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 22
        },
        [23] = {
            Quality = 23,
            Name = [[Dune Scimitar]],
            ModelPath = [[Assets.WeaponList.19_DuneScimitar]],
            IconId = [[rbxassetid://112295423717119]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 23
        },
        [24] = {
            Quality = 24,
            Name = [[Peacock Brocade Sword]],
            ModelPath = [[Assets.WeaponList.20_PeacockBrocadeSword]],
            IconId = [[rbxassetid://134249709704975]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 24
        },
        [25] = {
            Quality = 25,
            Name = [[Frostblade]],
            ModelPath = [[Assets.WeaponList.21_Frostblade]],
            IconId = [[rbxassetid://101055048406495]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 25
        },
        [26] = {
            Quality = 26,
            Name = [[Emberleaf Blade]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P07]],
            IconId = [[rbxassetid://98704297336707]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 26
        },
        [27] = {
            Quality = 27,
            Name = [[Thunder Knight Sword]],
            ModelPath = [[Assets.WeaponList.22_ThunderKnightSword]],
            IconId = [[rbxassetid://121825748470994]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 27
        },
        [28] = {
            Quality = 28,
            Name = [[Red Lion Greatsword]],
            ModelPath = [[Assets.WeaponList.23_RedLionGreatsword]],
            IconId = [[rbxassetid://106748583820642]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 28
        },
        [29] = {
            Quality = 29,
            Name = [[Molten Warblade]],
            ModelPath = [[Assets.WeaponList.24_MoltenWarblade]],
            IconId = [[rbxassetid://98047870388881]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 29
        },
        [30] = {
            Quality = 30,
            Name = [[Starfall Crystal Blade]],
            ModelPath = [[Assets.WeaponList.25_StarfallCrystalBlade]],
            IconId = [[rbxassetid://86151138671766]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 30
        },
        [31] = {
            Quality = 31,
            Name = [[Gilded Spiral]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P06]],
            IconId = [[rbxassetid://70740598357945]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 31
        },
        [32] = {
            Quality = 32,
            Name = [[Rift Sword]],
            ModelPath = [[Assets.WeaponList.26_RiftSword]],
            IconId = [[rbxassetid://111554858232315]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 32
        },
        [33] = {
            Quality = 33,
            Name = [[Iron Fortress Siegebreaker]],
            ModelPath = [[Assets.WeaponList.27_IronFortressSiegebreaker]],
            IconId = [[rbxassetid://76092898026896]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 33
        },
        [34] = {
            Quality = 34,
            Name = [[White Fang Earthsplitter]],
            ModelPath = [[Assets.WeaponList.28_WhiteFangEarthsplitter]],
            IconId = [[rbxassetid://103414728704722]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 34
        },
        [35] = {
            Quality = 35,
            Name = [[Venomfang Blade]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P08]],
            IconId = [[rbxassetid://115268486533745]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 35
        },
        [36] = {
            Quality = 36,
            Name = [[Obsidian Dragonslayer]],
            ModelPath = [[Assets.WeaponList.29_ObsidianDragonslayer]],
            IconId = [[rbxassetid://87879843381923]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 36
        },
        [37] = {
            Quality = 37,
            Name = [[Radiant Judgment Sword]],
            ModelPath = [[Assets.WeaponList.30_RadiantJudgmentSword]],
            IconId = [[rbxassetid://103588504050882]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 37
        },
        [38] = {
            Quality = 38,
            Name = [[Crucible Reforged Sword]],
            ModelPath = [[Assets.WeaponList.31_CrucibleReforgedSword]],
            IconId = [[rbxassetid://109926671801450]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 38
        },
        [39] = {
            Quality = 39,
            Name = [[Glacier Shard]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P09]],
            IconId = [[rbxassetid://72303289492490]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 39
        },
        [40] = {
            Quality = 40,
            Name = [[Emerald Beetle King Sword]],
            ModelPath = [[Assets.WeaponList.32_EmeraldBeetleKingSword]],
            IconId = [[rbxassetid://88511767540141]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 40
        },
        [41] = {
            Quality = 41,
            Name = [[Abyssal King Sword]],
            ModelPath = [[Assets.WeaponList.33_AbyssalKingSword]],
            IconId = [[rbxassetid://136604115713990]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 41
        },
        [42] = {
            Quality = 42,
            Name = [[Dragon Emperors Inferno]],
            ModelPath = [[Assets.WeaponList.34_DragonEmperorsInferno]],
            IconId = [[rbxassetid://120990344165085]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 42
        },
        [43] = {
            Quality = 43,
            Name = [[Deepsea Anchor Greatsword]],
            ModelPath = [[Assets.WeaponList.35_DeepseaAnchorGreatsword]],
            IconId = [[rbxassetid://95601433702588]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 43
        },
        [44] = {
            Quality = 44,
            Name = [[Dawnflare Sword]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P05]],
            IconId = [[rbxassetid://81899743693172]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 44
        },
        [45] = {
            Quality = 45,
            Name = [[Sun And Moon Sword]],
            ModelPath = [[Assets.WeaponList.36_SunAndMoonSword]],
            IconId = [[rbxassetid://92493992558823]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 45
        },
        [46] = {
            Quality = 46,
            Name = [[Crimson Jade Mountain Sword]],
            ModelPath = [[Assets.WeaponList.37_CrimsonJadeMountainSword]],
            IconId = [[rbxassetid://70846185851636]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 46
        },
        [47] = {
            Quality = 47,
            Name = [[Genesis Throne Sword]],
            ModelPath = [[Assets.WeaponList.38_GenesisThroneSword]],
            IconId = [[rbxassetid://95727474697037]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 47
        },
        [48] = {
            Quality = 48,
            Name = [[Eclipse Greatsword]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P10]],
            IconId = [[rbxassetid://130895044273854]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 48
        },
        [49] = {
            Quality = 49,
            Name = [[Titan Crusher]],
            ModelPath = [[Assets.WeaponList.39_TitanCrusher]],
            IconId = [[rbxassetid://72675675283734]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 49
        },
        [50] = {
            Quality = 50,
            Name = [[Worldsend Greatsword]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P35]],
            IconId = [[rbxassetid://126093643550265]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 50
        },
        [51] = {
            Quality = 51,
            Name = [[Rift Crystal Blade]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P32]],
            IconId = [[rbxassetid://80881898048856]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 51
        },
        [52] = {
            Quality = 52,
            Name = [[Suncrest Greatsword]],
            ModelPath = [[Assets.Decorations.PurchasedSwordPack.P31]],
            IconId = [[rbxassetid://111661461356073]],
            BlankIconId = [[rbxassetid://75766964265120]],
            CollectionCashReward = 52
        }
    },
    MineLevelOreData = {
        [1] = {
            LevelId = 1,
            ZonePath = [[BlockMeshs.mine.Level1.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Quartz]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_01_Quartz]]
        },
        [2] = {
            LevelId = 2,
            ZonePath = [[BlockMeshs.mine.Level2.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Copper]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_02_Copper]]
        },
        [3] = {
            LevelId = 3,
            ZonePath = [[BlockMeshs.mine.Level3.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Iron]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_03_Iron]]
        },
        [4] = {
            LevelId = 4,
            ZonePath = [[BlockMeshs.mine.Level4.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Jade]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_04_Jade]]
        },
        [5] = {
            LevelId = 5,
            ZonePath = [[BlockMeshs.mine.Level5.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Blue Crystal]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_05_BlueCrystal]]
        },
        [6] = {
            LevelId = 6,
            ZonePath = [[BlockMeshs.mine.Level6.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Amethyst]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_06_Amethyst]]
        },
        [7] = {
            LevelId = 7,
            ZonePath = [[BlockMeshs.mine.Level7.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Topaz]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_07_Topaz]]
        },
        [8] = {
            LevelId = 8,
            ZonePath = [[BlockMeshs.mine.Level8.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Rose Quartz]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_08_RoseQuartz]]
        },
        [9] = {
            LevelId = 9,
            ZonePath = [[BlockMeshs.mine.Level9.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Obsidian]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_09_Obsidian]]
        },
        [10] = {
            LevelId = 10,
            ZonePath = [[BlockMeshs.mine.Level10.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Silver]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_10_Silver]]
        },
        [11] = {
            LevelId = 11,
            ZonePath = [[BlockMeshs.mine.Level11.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Gold]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_11_Gold]]
        },
        [12] = {
            LevelId = 12,
            ZonePath = [[BlockMeshs.mine.Level12.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Diamond]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_12_Diamond]]
        },
        [13] = {
            LevelId = 13,
            ZonePath = [[BlockMeshs.mine.Level13.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Frost]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_13_Frost]]
        },
        [14] = {
            LevelId = 14,
            ZonePath = [[BlockMeshs.mine.Level14.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Flame]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_14_Flame]]
        },
        [15] = {
            LevelId = 15,
            ZonePath = [[BlockMeshs.mine.Level15.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Thunder]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_15_Thunder]]
        },
        [16] = {
            LevelId = 16,
            ZonePath = [[BlockMeshs.mine.Level16.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Starlight]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_16_Starlight]]
        },
        [17] = {
            LevelId = 17,
            ZonePath = [[BlockMeshs.mine.Level17.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Neon]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_17_Neon]]
        },
        [18] = {
            LevelId = 18,
            ZonePath = [[BlockMeshs.mine.Level18.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Eclipse]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_18_Eclipse]]
        },
        [19] = {
            LevelId = 19,
            ZonePath = [[BlockMeshs.mine.Level19.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Abyss]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_19_Abyss]]
        },
        [20] = {
            LevelId = 20,
            ZonePath = [[BlockMeshs.mine.Level20.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Rainbow]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_20_Rainbow]]
        },
        [21] = {
            LevelId = 21,
            ZonePath = [[BlockMeshs.mine.Level21.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Astral]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_21_Astral]]
        },
        [22] = {
            LevelId = 22,
            ZonePath = [[BlockMeshs.mine.Level22.CaveFloor.OreSpawnZone]],
            RefreshSeconds = 180,
            SpawnCount = 10,
            RockPool = {
                [1] = {
                    RockId = 1,
                    Weight = 1e+7
                },
                [2] = {
                    RockId = 2,
                    Weight = 3e+6
                },
                [3] = {
                    RockId = 3,
                    Weight = 900000
                },
                [4] = {
                    RockId = 4,
                    Weight = 270000
                },
                [5] = {
                    RockId = 5,
                    Weight = 81000
                },
                [6] = {
                    RockId = 6,
                    Weight = 24300
                },
                [7] = {
                    RockId = 7,
                    Weight = 7290
                },
                [8] = {
                    RockId = 8,
                    Weight = 2187
                },
            },
            OreName = [[Divine]],
            OreModelPath = [[Assets.Decorations.OreVisualBases.Ore_22_Divine]]
        }
    },
    MineLevelData = {
        [1] = {
            LevelId = 1,
            GateHealth = 0,
            GateTemplate = nil,
            DoorwayPath = nil,
            GateMaterial = nil,
            GateColor = nil
        },
        [2] = {
            LevelId = 2,
            GateHealth = 150,
            GateTemplate = [[Zone02]],
            DoorwayPath = [[Level2.FrontConnection.ConnectionBeam]],
            GateMaterial = [[WoodPlanks]],
            GateColor = [[E9AC60]]
        },
        [3] = {
            LevelId = 3,
            GateHealth = 300,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level2.RearConnection.ConnectionBeam]],
            GateMaterial = [[Wood]],
            GateColor = [[A86232]]
        },
        [4] = {
            LevelId = 4,
            GateHealth = 450,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level3.RearConnection.ConnectionBeam]],
            GateMaterial = [[Brick]],
            GateColor = [[D85A40]]
        },
        [5] = {
            LevelId = 5,
            GateHealth = 600,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level4.RearConnection.ConnectionBeam]],
            GateMaterial = [[Cobblestone]],
            GateColor = [[B49B85]]
        },
        [6] = {
            LevelId = 6,
            GateHealth = 750,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level5.RearConnection.ConnectionBeam]],
            GateMaterial = [[Sandstone]],
            GateColor = [[F1C574]]
        },
        [7] = {
            LevelId = 7,
            GateHealth = 900,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level6.RearConnection.ConnectionBeam]],
            GateMaterial = [[Concrete]],
            GateColor = [[ACB3BC]]
        },
        [8] = {
            LevelId = 8,
            GateHealth = 1050,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level7.RearConnection.ConnectionBeam]],
            GateMaterial = [[Limestone]],
            GateColor = [[EDE2AC]]
        },
        [9] = {
            LevelId = 9,
            GateHealth = 1200,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level8.RearConnection.ConnectionBeam]],
            GateMaterial = [[Pavement]],
            GateColor = [[626477]]
        },
        [10] = {
            LevelId = 10,
            GateHealth = 1350,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level9.RearConnection.ConnectionBeam]],
            GateMaterial = [[Rock]],
            GateColor = [[956E58]]
        },
        [11] = {
            LevelId = 11,
            GateHealth = 1500,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level10.RearConnection.ConnectionBeam]],
            GateMaterial = [[Slate]],
            GateColor = [[557B92]]
        },
        [12] = {
            LevelId = 12,
            GateHealth = 1650,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level11.RearConnection.ConnectionBeam]],
            GateMaterial = [[Basalt]],
            GateColor = [[443A52]]
        },
        [13] = {
            LevelId = 13,
            GateHealth = 1800,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level12.RearConnection.ConnectionBeam]],
            GateMaterial = [[Granite]],
            GateColor = [[B87676]]
        },
        [14] = {
            LevelId = 14,
            GateHealth = 1950,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level13.RearConnection.ConnectionBeam]],
            GateMaterial = [[Marble]],
            GateColor = [[F3F2EB]]
        },
        [15] = {
            LevelId = 15,
            GateHealth = 2100,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level14.RearConnection.ConnectionBeam]],
            GateMaterial = [[CrackedLava]],
            GateColor = [[FF5420]]
        },
        [16] = {
            LevelId = 16,
            GateHealth = 2250,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level15.RearConnection.ConnectionBeam]],
            GateMaterial = [[Glacier]],
            GateColor = [[50C5E8]]
        },
        [17] = {
            LevelId = 17,
            GateHealth = 2400,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level16.RearConnection.ConnectionBeam]],
            GateMaterial = [[Ice]],
            GateColor = [[A4F6FE]]
        },
        [18] = {
            LevelId = 18,
            GateHealth = 2550,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level17.RearConnection.ConnectionBeam]],
            GateMaterial = [[CorrodedMetal]],
            GateColor = [[C46032]]
        },
        [19] = {
            LevelId = 19,
            GateHealth = 2700,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level18.RearConnection.ConnectionBeam]],
            GateMaterial = [[DiamondPlate]],
            GateColor = [[8291A9]]
        },
        [20] = {
            LevelId = 20,
            GateHealth = 2850,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level19.RearConnection.ConnectionBeam]],
            GateMaterial = [[Metal]],
            GateColor = [[B6C9D6]]
        },
        [21] = {
            LevelId = 21,
            GateHealth = 3000,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level20.RearConnection.ConnectionBeam]],
            GateMaterial = [[Foil]],
            GateColor = [[F1BC48]]
        },
        [22] = {
            LevelId = 22,
            GateHealth = 3150,
            GateTemplate = [[Zone03]],
            DoorwayPath = [[Level21.RearConnection.ConnectionBeam]],
            GateMaterial = [[Neon]],
            GateColor = [[B046FF]]
        }
    },
    MinecartSkinData = {
        [1] = [[Minecart_Lv01]],
        [5] = [[Minecart_Lv02]],
        [12] = [[Minecart_Lv03]],
        [25] = [[Minecart_Lv04]],
        [45] = [[Minecart_Lv05]],
        [75] = [[Minecart_Lv06]],
        [115] = [[Minecart_Lv07]],
        [165] = [[Minecart_Lv08]],
        [230] = [[Minecart_Lv09]],
        [300] = [[Minecart_Lv10]]
    },
    MultiForgeData = {
        [2] = {
            Gain = 2,
            Chance = {
                [1] = 0,
                [2] = 20,
                [3] = 30,
                [4] = 25,
                [5] = 25,
            },
            Style = [[Echo]],
            Name = [[Forge Echo]],
            Duration = 1,
            Color = {
                x = 255,
                y = 192,
                z = 47
            },
            HammerScale = 1,
            Fov = 40
        },
        [4] = {
            Gain = 4,
            Chance = {
                [1] = 0,
                [2] = 0,
                [3] = 0,
                [4] = 10,
                [5] = 12,
            },
            Style = [[Twin]],
            Name = [[Phantom Hammers]],
            Duration = 1,
            Color = {
                x = 64,
                y = 198,
                z = 255
            },
            HammerScale = 1.05,
            Fov = 43
        },
        [6] = {
            Gain = 6,
            Chance = {
                [1] = 0,
                [2] = 0,
                [3] = 0,
                [4] = 5,
                [5] = 7,
            },
            Style = [[Thunder]],
            Name = [[Thunder Tempering]],
            Duration = 1,
            Color = {
                x = 183,
                y = 95,
                z = 255
            },
            HammerScale = 0,
            Fov = 46
        },
        [8] = {
            Gain = 8,
            Chance = {
                [1] = 0,
                [2] = 0,
                [3] = 0,
                [4] = 0,
                [5] = 4,
            },
            Style = [[Divine]],
            Name = [[Divine Hammer]],
            Duration = 1.2,
            Color = {
                x = 255,
                y = 171,
                z = 34
            },
            HammerScale = 1.75,
            Fov = 50
        },
        [10] = {
            Gain = 10,
            Chance = {
                [1] = 0,
                [2] = 0,
                [3] = 0,
                [4] = 0,
                [5] = 2,
            },
            Style = [[Deity]],
            Name = [[God of the Forge]],
            Duration = 1.6,
            Color = {
                x = 255,
                y = 196,
                z = 42
            },
            HammerScale = 2.1,
            Fov = 56
        }
    },
    WeaponStealData = {
        [1] = {
            MinLevel = 1,
            Price = 20
        },
        [5] = {
            MinLevel = 5,
            Price = 180
        },
        [10] = {
            MinLevel = 10,
            Price = 680
        },
        [15] = {
            MinLevel = 15,
            Price = 1680
        },
        [20] = {
            MinLevel = 20,
            Price = 3880
        },
        [32] = {
            MinLevel = 32,
            Price = 6888
        }
    },
    SmeltZoneData = {
        [1] = {
            Index = 1,
            Weight = 55,
            MinSize = 100,
            MaxSize = 149
        },
        [2] = {
            Index = 2,
            Weight = 28,
            MinSize = 150,
            MaxSize = 199
        },
        [3] = {
            Index = 3,
            Weight = 12,
            MinSize = 200,
            MaxSize = 249
        },
        [4] = {
            Index = 4,
            Weight = 5,
            MinSize = 250,
            MaxSize = 300
        }
    }
}