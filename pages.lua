-- ======================================================================
-- Miracle Hub — pages.lua  [ANIME PIXEL LEGENDS]
-- All page builders registered via ctx.registerPage.
-- ======================================================================

return function(ctx)
    local Colors = ctx.Colors
    local States = ctx.States
    local Data   = ctx.Data
    local UI     = ctx.UI
    local Logic  = ctx.Logic

    local Notify             = UI.Notify
    local CreateSectionCard  = UI.CreateSectionCard
    local CreateSubHeader    = UI.CreateSubHeader
    local CreateToggle       = UI.CreateToggle
    local CreateSlider       = UI.CreateSlider
    local CreateActionButton = UI.CreateActionButton
    local CreateDropdown     = UI.CreateDropdown
    local CreateInfoText     = UI.CreateInfoText
    local CreateStatRow      = UI.CreateStatRow

    -- ====================== PAGE 1: COMBAT & STORY ======================
    ctx.registerPage("Combat", function()
        local _, combatContent = CreateSectionCard(" Auto Combat", 1, Colors.Success)
        CreateToggle(combatContent, "Auto Special", "autoSpecial",
            "Automatically fires Special when team unit energy >= 100")
        CreateToggle(combatContent, "Auto Gear Ability", "autoGearAbility",
            "Automatically fires ready Gear Abilities on team units")
        CreateSlider(combatContent, "Combat Check Delay", 0.1, 2, "combatDelay", "s")
        CreateActionButton(combatContent, "Toggle In-Game Auto", function()
            Logic.ToggleInGameAuto()
        end, Colors.Electric)

        local _, storyContent = CreateSectionCard(" Auto Story", 2, Colors.Gold)
        CreateDropdown(storyContent, "Chapter", Data.CHAPTERS, "selectedChapter")
        CreateDropdown(storyContent, "Stage", Data.STAGES, "selectedStage")
        CreateDropdown(storyContent, "Difficulty", Data.DIFFICULTIES, "selectedDiff")
        CreateToggle(storyContent, "Auto Story Farm", "autoStory",
            "Automatically starts the selected stage when out of battle")
        CreateSlider(storyContent, "Story Loop Delay", 0.5, 10, "storyDelay", "s")

        CreateSubHeader(storyContent, "Quick Actions")
        CreateActionButton(storyContent, "Start Selected Stage Now", function()
            Logic.StartSelectedStory()
        end, Colors.Success)
        CreateActionButton(storyContent, "Start Chapter Speedrun", function()
            Logic.StartChapterSpeedrun()
        end, Colors.Rainbow)
    end)

    -- ====================== PAGE 2: BOSSES & RAIDS ======================
    ctx.registerPage("Bosses", function()
        local _, wbContent = CreateSectionCard(" World Boss", 1, Colors.Warning)
        CreateToggle(wbContent, "Auto Fight World Boss", "autoWorldBoss",
            "Joins World Boss automatically when idle")
        CreateActionButton(wbContent, "Fight World Boss Now", function()
            Logic.FightWorldBoss()
        end, Colors.Warning)

        local _, rushContent = CreateSectionCard(" Boss Rush", 2, Colors.Electric)
        CreateDropdown(rushContent, "Boss Rush Target", Data.BOSS_RUSH, "selectedBossRush")
        CreateToggle(rushContent, "Auto Boss Rush", "autoBossRush",
            "Repeats selected Tailed Beast Boss Rush when idle")
        CreateActionButton(rushContent, "Start Selected Boss Rush", function()
            Logic.StartBossRush()
        end, Colors.Electric)

        local _, elemContent = CreateSectionCard(" Elemental Rush", 3, Colors.Frozen)
        CreateDropdown(elemContent, "Elemental Boss", Data.ELEM_RUSH, "selectedElemRush")
        CreateToggle(elemContent, "Auto Elemental Rush", "autoElemRush",
            "Repeats selected Elemental Rush boss when idle")
        CreateActionButton(elemContent, "Start Selected Elemental Rush", function()
            Logic.StartElemRush()
        end, Colors.Frozen)

        local _, raidContent = CreateSectionCard(" Raid", 4, Colors.BadgeLegend)
        CreateToggle(raidContent, "Auto Raid", "autoRaid",
            "Automatically starts Raid when idle")
        CreateActionButton(raidContent, "Start Raid Now", function()
            Logic.StartRaid()
        end, Colors.BadgeLegend)
        CreateSlider(raidContent, "Boss Loop Delay", 1, 10, "bossDelay", "s")
    end)

    -- ====================== PAGE 3: SUMMON, CLAIMS & RAMEN ======================
    ctx.registerPage("Summon", function()
        local _, rollContent = CreateSectionCard(" Auto Summon", 1, Colors.Rainbow)
        CreateDropdown(rollContent, "Banner", Data.BANNERS, "selectedBanner")
        CreateDropdown(rollContent, "Roll Amount", Data.ROLL_AMOUNTS, "selectedRollAmount")
        CreateToggle(rollContent, "Auto Summon", "autoRoll",
            "Automatically rolls the selected banner until stopped or out of gems")
        CreateSlider(rollContent, "Roll Delay", 0.8, 5, "rollDelay", "s")

        CreateSubHeader(rollContent, "Manual Summon")
        CreateActionButton(rollContent, "Roll 1x", function()
            Logic.RollBanner(1, false)
        end, Colors.Accent)
        CreateActionButton(rollContent, "Roll 10x", function()
            Logic.RollBanner(10, false)
        end, Colors.Gold)
        CreateActionButton(rollContent, "Claim Free Roll", function()
            Logic.RollBanner(10, true)
        end, Colors.Success)

        local _, claimContent = CreateSectionCard(" Auto Claim", 2, Colors.Success)
        CreateToggle(claimContent, "Auto Claim All / Daily / Group", "autoClaim",
            "Periodically claims milestones, missions, daily, and group rewards")
        CreateSlider(claimContent, "Claim Interval", 5, 60, "claimDelay", "s")
        CreateActionButton(claimContent, "Claim All Now", function()
            Logic.ClaimRewards("all")
            Logic.ClaimRewards("daily")
            Logic.ClaimRewards("group")
        end, Colors.Success)

        local _, ramenContent = CreateSectionCard(" Ramen Kitchen", 3, Colors.Warning)
        CreateDropdown(ramenContent, "Meal", Data.MEALS, "selectedMeal")
        CreateSlider(ramenContent, "Cook Amount", 1, 10, "cookAmount")
        CreateActionButton(ramenContent, "Cook Selected Meal", function()
            Logic.CookMeal()
        end, Colors.Warning)

        local pd = Logic.GetPlayerData()
        if pd then
            local _, statsContent = CreateSectionCard(" Account Stats", 4, Colors.Accent)
            CreateStatRow(statsContent, "Level", tostring(pd.level or 1), Colors.Accent)
            CreateStatRow(statsContent, "Best Wave", tostring(pd.best or 0), Colors.Gold)
            CreateStatRow(statsContent, "Gems", tostring(pd.gems or 0), Colors.Electric)
            CreateStatRow(statsContent, "Ore", tostring(pd.ore or 0), Colors.Warning)
        end
    end)

    -- ====================== PAGE 4: MISC (GENERIC) ======================
    ctx.registerPage("Misc", function()
        local _, moveContent = CreateSectionCard(" Movement", 1, Colors.Electric)
        CreateToggle(moveContent, "Lock WalkSpeed", "lockWalkSpeed")
        CreateSlider(moveContent, "WalkSpeed", 1, 500, "walkSpeed")
        CreateToggle(moveContent, "Lock JumpPower", "lockJumpPower")
        CreateSlider(moveContent, "JumpPower", 1, 500, "jumpPower")
        CreateToggle(moveContent, "Infinite Jump", "infiniteJump")

        local _, flyContent = CreateSectionCard(" Fly", 2, Colors.TextSecondary)
        CreateInfoText(flyContent, "Controls", "[F] Toggle Fly | [W/A/S/D] Move | [Space] Up | [Ctrl] Down")
        local _, _, setFlyVisual = CreateToggle(flyContent, "Fly", "fly",
            "Hold WASD to fly, Space=up, Ctrl=down",
            function(state)
                if ctx.ToggleFly then
                    ctx.ToggleFly(state)
                else
                    Notify("Misc", "Fly " .. (state and "ON" or "OFF"), state and Colors.Success or Colors.TextMuted)
                end
            end)
        ctx._setFlyVisual = setFlyVisual
        CreateSlider(flyContent, "Fly Speed", 1, 300, "flySpeed")

        local _, utilContent = CreateSectionCard(" Utilities", 3, Colors.Accent)
        CreateActionButton(utilContent, "Resync With Server", function()
            Logic.Resync()
        end, Colors.Electric)
    end)

    -- ====================== PAGE 5: SETTINGS ======================
    ctx.registerPage("Settings", function()
        local _, genContent = CreateSectionCard(" General", 1, Colors.Accent)
        CreateToggle(genContent, "Show Notifications", "showNotifications")
        CreateToggle(genContent, "Minimize to Tray (close button)", "minimizeToTray")

        if ctx.UltraLow then
            CreateActionButton(genContent, "Enable Ultra Low Graphics", function()
                ctx.UltraLow.Apply()
            end, Colors.Warning)
        end
    end)

    return ctx
end
