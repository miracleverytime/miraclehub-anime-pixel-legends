-- ======================================================================
-- Miracle Hub — core.lua  [ANIME PIXEL LEGENDS v3.0]
-- Lean, zero-redundancy, endgame-ready foundation (Lv 1 to Lv 200+).
-- ======================================================================

return function(ctx)
    -- ====================== SERVICES ======================
    local Players           = game:GetService("Players")
    local TweenService      = game:GetService("TweenService")
    local UserInputService  = game:GetService("UserInputService")
    local RunService        = game:GetService("RunService")
    local CollectionService = game:GetService("CollectionService")
    local ReplicatedStorage = game:GetService("ReplicatedStorage")
    local TeleportService   = game:GetService("TeleportService")
    local HttpService       = game:GetService("HttpService")

    ctx.Players           = Players
    ctx.TweenService      = TweenService
    ctx.UserInputService  = UserInputService
    ctx.RunService        = RunService
    ctx.CollectionService = CollectionService
    ctx.ReplicatedStorage = ReplicatedStorage
    ctx.TeleportService   = TeleportService
    ctx.HttpService       = HttpService

    -- ====================== PLATFORM DETECTION ======================
    ctx.isMobile = _G._MiracleHubIsMobile
    if ctx.isMobile == nil then
        ctx.isMobile = UserInputService.TouchEnabled
        _G._MiracleHubIsMobile = ctx.isMobile
    end

    -- ====================== PLAYER REFS (NON-BLOCKING FOR 2D UI GAME) ======================
    local player    = Players.LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui")
    local character = player.Character
    local humanoid  = character and character:FindFirstChildOfClass("Humanoid") or nil

    ctx.player    = player
    ctx.playerGui = playerGui
    ctx.character = character
    ctx.humanoid  = humanoid

    -- ====================== SESSION GUARD ======================
    _G._MiracleHubSession = (_G._MiracleHubSession or 0) + 1
    ctx.SESSION = _G._MiracleHubSession

    local existingGui = playerGui:FindFirstChild("MiracleHub")
    if existingGui then existingGui:Destroy() end

    -- ====================== COLORS (NEO DEFAULT) ======================
    ctx.Colors = {
        Background        = Color3.fromRGB(12, 12, 14),
        BackgroundLight   = Color3.fromRGB(20, 20, 24),
        BackgroundLighter = Color3.fromRGB(30, 30, 36),
        Surface           = Color3.fromRGB(40, 40, 48),
        SurfaceLight      = Color3.fromRGB(55, 55, 65),
        Border            = Color3.fromRGB(60, 60, 72),
        BorderLight       = Color3.fromRGB(80, 80, 95),
        TextPrimary       = Color3.fromRGB(255, 255, 255),
        TextSecondary     = Color3.fromRGB(180, 180, 190),
        TextMuted         = Color3.fromRGB(120, 120, 135),
        Accent            = Color3.fromRGB(200, 200, 210),
        AccentHover       = Color3.fromRGB(220, 220, 230),
        ToggleOn          = Color3.fromRGB(80, 200, 120),
        ToggleOnDark      = Color3.fromRGB(40, 100, 60),
        ToggleOff         = Color3.fromRGB(40, 40, 48),
        ToggleKnob        = Color3.fromRGB(255, 255, 255),
        SliderTrack       = Color3.fromRGB(40, 40, 48),
        SliderFill        = Color3.fromRGB(200, 200, 210),
        Success           = Color3.fromRGB(50, 255, 100),
        Error             = Color3.fromRGB(180, 80, 80),
        Warning           = Color3.fromRGB(255, 200, 60),
        Gold              = Color3.fromRGB(255, 215, 0),
        Electric          = Color3.fromRGB(80, 160, 255),
        Rainbow           = Color3.fromRGB(255, 100, 200),
        Frozen            = Color3.fromRGB(100, 210, 255),
        BadgeRare         = Color3.fromRGB(60, 120, 255),
        BadgeLegend       = Color3.fromRGB(200, 100, 255),
    }

    -- ====================== HUB & GAME METADATA ======================
    ctx.GAME_NAME  = "Anime Pixel Legends"
    ctx.HubVersion = "v3.0.0"

    -- ====================== NAVIGATION DEFINITION (4 FOCUSED TABS) ======================
    ctx.PAGES_CONFIG = {
        { name = "Combat",   icon = "rbxassetid://94453083847569",  unicode = "\226\154\153", section = "MAIN" },
        { name = "Story",    icon = "rbxassetid://119728161663428", unicode = "\226\151\142", section = "MAIN" },
        { name = "AFK Farm", icon = "rbxassetid://132085929213539", unicode = "\226\151\143", section = "MAIN" },
        { name = "Settings", icon = "rbxassetid://70852659887126",  unicode = "\226\154\153", section = "MISC" },
    }

    -- ====================== SEARCH KEYWORDS ======================
    ctx.SEARCH_ITEMS = {
        {"target", "Combat"}, {"focus", "Combat"}, {"revive", "Combat"}, {"retry", "Combat"},
        {"dungeon", "Combat"}, {"dodge", "Combat"}, {"crit", "Combat"}, {"arena", "Combat"}, {"pvp", "Combat"},
        {"boss", "Combat"}, {"world", "Combat"}, {"rush", "Combat"}, {"elem", "Combat"}, {"guild", "Combat"},
        {"story", "Story"}, {"push", "Story"}, {"stage", "Story"}, {"chapter", "Story"},
        {"team", "AFK Farm"}, {"equip", "AFK Farm"}, {"gear", "AFK Farm"}, {"pet", "AFK Farm"}, {"fuse", "AFK Farm"},
        {"tavern", "AFK Farm"}, {"claim", "AFK Farm"}, {"shop", "AFK Farm"}, {"token", "AFK Farm"},
        {"bag", "AFK Farm"}, {"egg", "AFK Farm"}, {"ramen", "AFK Farm"},
        {"afk", "Settings"}, {"resync", "Settings"}, {"ultralow", "Settings"}, {"settings", "Settings"},
    }

    -- ====================== ACTIVE LOOPS TRACKING ======================
    ctx.ACTIVE_LOOP_KEYS = {
        "autoFocusTarget", "autoInstantRetry", "autoDungeon",
        "autoWorldBoss", "autoGuildBoss", "autoBossRush", "autoElemRush", "autoArena",
        "autoStory",
        "autoSmartEquip", "autoBestPet", "autoFusePets",
        "autoClaim", "autoTavern", "autoTokenShop", "autoOpenBags", "autoHatchEggs",
        "antiAfk",
    }
    ctx.ACTIVE_LOOP_LABELS = {
        autoFocusTarget  = "Smart Focus Target",
        autoInstantRetry = "Auto Retry/Revive",
        autoDungeon      = "Full Auto Dungeon",
        autoWorldBoss    = "Auto World Boss",
        autoGuildBoss    = "Auto Guild Boss",
        autoBossRush     = "Auto Boss Rush",
        autoElemRush     = "Auto Elem Rush",
        autoArena        = "Auto Arena PvP",
        autoStory        = "Fast Smart Story",
        autoSmartEquip   = "Auto Smart Equip",
        autoBestPet      = "Auto Best Pet",
        autoFusePets     = "Auto Fuse Pets",
        autoClaim        = "Auto Claim All",
        autoTavern       = "Auto Tavern",
        autoTokenShop    = "Auto Token Shop",
        autoOpenBags     = "Auto Open Bags",
        autoHatchEggs    = "Auto Hatch Eggs",
        antiAfk          = "Anti AFK",
    }

    -- ====================== GAME DATA (VERIFIED VIA MCP) ======================
    local Data = {}

    Data.STORY_MODES = {
        "Auto Push Next Unclear",
        "Farm Highest Unlocked Boss",
        "Farm Selected Stage",
    }

    Data.TARGET_PRIORITIES = {
        "Lowest HP",
        "Highest Energy",
        "Boss / Elite First",
    }

    Data.RETRY_MODES = {
        "Instant Retry (Free)",
        "Use Revive Token First",
    }

    Data.EQUIP_PROFILES = {
        "Balanced (Role-Aware)",
        "Full DPS (Speed / Boss)",
        "Survival (High Wave / Abyss)",
    }

    Data.DIFFICULTIES = {
        "Normal",
        "Hard",
        "Nightmare",
        "Abyss",
    }
    Data.DIFF_ID = {
        Normal    = 1,
        Hard      = 2,
        Nightmare = 3,
        Abyss     = 4,
    }

    Data.BOSS_RUSH = {
        "One-Tailed Sand Tanuki",
        "Two-Tailed Flame Cat",
        "Three-Tailed Coral Turtle",
        "Four-Tailed Lava Ape",
        "Five-Tailed Steam Horse",
        "Six-Tailed Acid Slug",
        "Seven-Tailed Scale Beetle",
        "Eight-Tailed Ink Ox",
        "Nine-Tailed Fox",
        "Ten-Tails",
    }
    Data.BOSS_RUSH_ID = {
        ["One-Tailed Sand Tanuki"]    = "bj_sand",
        ["Two-Tailed Flame Cat"]      = "bj_cat",
        ["Three-Tailed Coral Turtle"] = "bj_turtle",
        ["Four-Tailed Lava Ape"]      = "bj_ape",
        ["Five-Tailed Steam Horse"]   = "bj_horse",
        ["Six-Tailed Acid Slug"]      = "bj_slug",
        ["Seven-Tailed Scale Beetle"] = "bj_beetle",
        ["Eight-Tailed Ink Ox"]       = "bj_ox",
        ["Nine-Tailed Fox"]           = "bj_fox",
        ["Ten-Tails"]                 = "bj_ten",
    }

    Data.ELEM_RUSH = {
        "Puck",
        "Guanyin",
        "Ifrit",
        "Adam",
        "Statue of God",
    }
    Data.ELEM_RUSH_ID = {
        ["Puck"]          = "er_puck",
        ["Guanyin"]       = "er_guanyin",
        ["Ifrit"]         = "er_ifrit",
        ["Adam"]          = "er_adam",
        ["Statue of God"] = "er_statue",
    }

    -- Token Shop items (Guild + Arena)
    Data.TOKEN_SHOP_OPTIONS = {
        "Guild: Mythic Token (150)",
        "Guild: Elemental Key (15)",
        "Guild: Guild Loot Bag (60)",
        "Guild: Pet Egg (20)",
        "Guild: 25 Crest Tokens (15)",
        "Guild: 5 Large XP Scrolls (10)",
        "Arena: Mythic Token (300)",
        "Arena: Pet Egg (40)",
        "Arena: 50 Crest Tokens (40)",
        "Arena: 1,000 Gems (30)",
        "Arena: 5 Large XP Scrolls (20)",
    }
    Data.TOKEN_SHOP_MAP = {
        ["Guild: Mythic Token (150)"]     = { shop = "guild", id = "mtoken", price = 150 },
        ["Guild: Elemental Key (15)"]     = { shop = "guild", id = "ekey",   price = 15  },
        ["Guild: Guild Loot Bag (60)"]    = { shop = "guild", id = "bag",    price = 60  },
        ["Guild: Pet Egg (20)"]           = { shop = "guild", id = "egg",    price = 20  },
        ["Guild: 25 Crest Tokens (15)"]   = { shop = "guild", id = "crest",  price = 15  },
        ["Guild: 5 Large XP Scrolls (10)"]= { shop = "guild", id = "scroll", price = 10  },
        ["Arena: Mythic Token (300)"]     = { shop = "arena", id = "mtoken", price = 300 },
        ["Arena: Pet Egg (40)"]           = { shop = "arena", id = "egg",    price = 40  },
        ["Arena: 50 Crest Tokens (40)"]   = { shop = "arena", id = "crest",  price = 40  },
        ["Arena: 1,000 Gems (30)"]        = { shop = "arena", id = "gems",   price = 30  },
        ["Arena: 5 Large XP Scrolls (20)"]= { shop = "arena", id = "scroll", price = 20  },
    }

    ctx.Data = Data

    -- ====================== REMOTE REFERENCES ======================
    ctx.RemotesFolder = ReplicatedStorage:WaitForChild("Remotes", 10)
    ctx.PacketRemote  = nil
    ctx.Networking    = nil

    -- ====================== STATES ======================
    ctx.States = {
        -- Combat Advantage (not built into game)
        autoFocusTarget  = false,
        targetPriority   = "Lowest HP",
        targetDelay      = 0.25,
        autoInstantRetry = false,
        retryMode        = "Instant Retry (Free)",
        autoDungeon      = false,

        -- Scheduled / Smart Modes
        autoWorldBoss    = false,
        autoGuildBoss    = false,
        selectedBossRush = "One-Tailed Sand Tanuki",
        autoBossRush     = false,
        selectedElemRush = "Puck",
        autoElemRush     = false,
        autoArena        = false,
        bossDelay        = 2.0,

        -- Fast Smart Story
        storyMode        = "Auto Push Next Unclear",
        selectedDiff     = "Normal",
        selectedStageOpt = "",
        autoStory        = false,
        storyDelay       = 1.2,

        -- Smart Optimizer (Team, Gear, Pet, Fuse)
        equipProfile     = "Balanced (Role-Aware)",
        autoSmartEquip   = false,
        autoBestPet      = false,
        autoFusePets     = false,

        -- AFK Passive Farm
        autoClaim        = false,
        claimDelay       = 20,
        autoTavern       = false,
        autoOpenBags     = false,
        autoHatchEggs    = false,
        autoTokenShop    = false,
        tokenShopItems   = {
            ["Guild: Mythic Token (150)"] = true,
            ["Guild: Elemental Key (15)"] = true,
            ["Guild: Pet Egg (20)"]       = true,
            ["Arena: Mythic Token (300)"] = true,
            ["Arena: Pet Egg (40)"]       = true,
        },
        selectedMealOpt  = "",
        cookAmount       = 1,

        -- Settings
        antiAfk           = true,
        minimizeToTray    = false,
        showNotifications = true,
    }

    return ctx
end
