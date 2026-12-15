-- ======================================================================
-- Miracle Hub — core.lua  [ANIME PIXEL LEGENDS]
-- Foundation module: services, player refs, Colors, game Data, States.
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

    -- ====================== PLAYER REFS ======================
    local player    = Players.LocalPlayer
    local playerGui = player:WaitForChild("PlayerGui")
    local character = player.Character or player.CharacterAdded:Wait()
    local humanoid  = character:WaitForChild("Humanoid")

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
    ctx.HubVersion = "v2.0.1"

    -- ====================== NAVIGATION DEFINITION (DATA-DRIVEN) ======================
    ctx.PAGES_CONFIG = {
        { name = "Combat",   icon = "rbxassetid://94453083847569",  unicode = "\226\154\153", section = "MAIN" },
        { name = "Bosses",   icon = "rbxassetid://119728161663428", unicode = "\226\151\142", section = "MAIN" },
        { name = "Summon",   icon = "rbxassetid://132085929213539", unicode = "\226\151\143", section = "MAIN" },
        { name = "Misc",     icon = "rbxassetid://84735219386165",  unicode = "\226\152\134", section = "MISC" },
        { name = "Settings", icon = "rbxassetid://70852659887126",  unicode = "\226\154\153", section = "MISC" },
    }

    -- ====================== SEARCH KEYWORDS ======================
    ctx.SEARCH_ITEMS = {
        {"combat", "Combat"}, {"special", "Combat"}, {"gear", "Combat"}, {"story", "Combat"}, {"stage", "Combat"}, {"auto", "Combat"},
        {"boss", "Bosses"}, {"world", "Bosses"}, {"rush", "Bosses"}, {"elem", "Bosses"}, {"raid", "Bosses"},
        {"summon", "Summon"}, {"roll", "Summon"}, {"banner", "Summon"}, {"claim", "Summon"}, {"daily", "Summon"}, {"ramen", "Summon"},
        {"walk", "Misc"}, {"speed", "Misc"}, {"fly", "Misc"}, {"jump", "Misc"}, {"resync", "Misc"},
        {"settings", "Settings"}, {"config", "Settings"}, {"ultralow", "Settings"},
    }

    -- ====================== ACTIVE LOOPS TRACKING ======================
    ctx.ACTIVE_LOOP_KEYS = {
        "autoSpecial", "autoGearAbility", "autoStory",
        "autoWorldBoss", "autoBossRush", "autoElemRush", "autoRaid",
        "autoRoll", "autoClaim",
        "fly", "lockWalkSpeed", "lockJumpPower", "infiniteJump",
        "fullBright", "noFog", "noShadows", "antiAfk",
    }
    ctx.ACTIVE_LOOP_LABELS = {
        autoSpecial     = "Auto Special",
        autoGearAbility = "Auto Gear Ability",
        autoStory       = "Auto Story",
        autoWorldBoss   = "Auto World Boss",
        autoBossRush    = "Auto Boss Rush",
        autoElemRush    = "Auto Elem Rush",
        autoRaid        = "Auto Raid",
        autoRoll        = "Auto Summon",
        autoClaim       = "Auto Claim",
        fly             = "Fly",
        lockWalkSpeed   = "Lock Walk Speed",
        lockJumpPower   = "Lock Jump Power",
        infiniteJump    = "Infinite Jump",
        fullBright      = "Full Bright",
        noFog           = "No Fog",
        noShadows       = "No Shadows",
        antiAfk         = "Anti AFK",
    }

    -- ====================== GAME DATA (VERIFIED VIA MCP) ======================
    local Data = {}

    Data.CHAPTERS = {
        "1. Wisteria Shrine",
        "2. Dungeon Gate",
        "3. Leaf Village",
        "4. Devil City",
        "5. Sol Cathedral",
        "6. Marine Fortress",
        "7. Hollow Desert",
        "8. Death City",
        "9. Green Planet",
        "10. Sky Dungeon",
        "11. Cursed Station",
        "12. Monster Village",
        "13. Ant Nest",
    }

    Data.STAGES = {
        "Stage 1",
        "Stage 2",
        "Stage 3",
        "Stage 4",
        "Stage 5 (Boss)",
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

    Data.BANNERS = {
        "Standard (Featured)",
        "The Golden Age",
        "Clover Rivals",
        "Tempest Flames",
        "Thorns and Magic",
        "The Great Tomb",
        "Origin Flame",
    }
    Data.BANNER_ID = {
        ["Standard (Featured)"] = nil,
        ["The Golden Age"]      = "goldenage",
        ["Clover Rivals"]       = "cloverrivals",
        ["Tempest Flames"]      = "tempest",
        ["Thorns and Magic"]    = "magus",
        ["The Great Tomb"]      = "greattomb",
        ["Origin Flame"]        = "adolla",
    }

    Data.ROLL_AMOUNTS = { "1", "10", "50" }

    Data.MEALS = {
        "Onigiri",
        "Dango",
        "Taiyaki",
        "Ramen",
        "Meat on Bone",
        "Deluxe Sushi",
        "Fire Curry",
        "Celestial Shaved Ice",
        "Dragon Bun",
        "Cosmic Parfait",
    }
    Data.MEAL_ID = {
        ["Onigiri"]              = "onigiri",
        ["Dango"]                = "dango",
        ["Taiyaki"]              = "taiyaki",
        ["Ramen"]                = "ramen",
        ["Meat on Bone"]         = "meatbone",
        ["Deluxe Sushi"]         = "sushi",
        ["Fire Curry"]           = "firecurry",
        ["Celestial Shaved Ice"] = "shavedice",
        ["Dragon Bun"]           = "dragonbun",
        ["Cosmic Parfait"]       = "parfait",
    }

    ctx.Data = Data

    -- ====================== REMOTE REFERENCES ======================
    ctx.RemotesFolder = ReplicatedStorage:WaitForChild("Remotes", 10)
    ctx.PacketRemote  = nil
    ctx.Networking    = nil

    -- ====================== STATES ======================
    ctx.States = {
        -- Combat
        autoSpecial      = false,
        autoGearAbility  = false,
        combatDelay      = 0.25,
        -- Story
        selectedChapter  = "1. Wisteria Shrine",
        selectedStage    = "Stage 1",
        selectedDiff     = "Normal",
        autoStory        = false,
        storyDelay       = 2.0,
        -- Bosses
        autoWorldBoss    = false,
        selectedBossRush = "One-Tailed Sand Tanuki",
        autoBossRush     = false,
        selectedElemRush = "Puck",
        autoElemRush     = false,
        autoRaid         = false,
        bossDelay        = 2.5,
        -- Summon & Claims
        selectedBanner     = "Standard (Featured)",
        selectedRollAmount = "10",
        autoRoll           = false,
        rollDelay          = 1.2,
        autoClaim          = false,
        claimDelay         = 15,
        selectedMeal       = "Onigiri",
        cookAmount         = 1,
        -- Misc / Generic
        lockWalkSpeed     = false,
        walkSpeed         = 31,
        lockJumpPower     = false,
        jumpPower         = 50,
        infiniteJump      = false,
        fly               = false,
        flySpeed          = 25,
        antiAfk           = true,
        fullBright        = false,
        brightness        = 5,
        noFog             = false,
        noShadows         = false,
        minimizeToTray    = false,
        showNotifications = true,
    }

    return ctx
end
