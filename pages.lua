-- ======================================================================
-- Miracle Hub — pages.lua  [ANIME PIXEL LEGENDS v2]
-- Status-aware, unlock-validated, understandable UI for all 5 tabs.
-- ======================================================================

return function(ctx)
    local Colors  = ctx.Colors
    local States  = ctx.States
    local Data    = ctx.Data
    local UI      = ctx.UI
    local Logic   = ctx.Logic
    local SESSION = ctx.SESSION

    local Notify                = UI.Notify
    local CreateSectionCard     = UI.CreateSectionCard
    local CreateSubHeader       = UI.CreateSubHeader
    local CreateToggle          = UI.CreateToggle
    local CreateSlider          = UI.CreateSlider
    local CreateActionButton    = UI.CreateActionButton
    local CreateDropdown        = UI.CreateDropdown
    local CreateDynamicDropdown = UI.CreateDynamicDropdown
    local CreateInfoText        = UI.CreateInfoText
    local CreateStatRow         = UI.CreateStatRow

    ctx._toggleVisuals = ctx._toggleVisuals or {}

    local function BindToggle(parent, label, stateKey, onToggle)
        local container, getState, setVisual = CreateToggle(parent, label, stateKey, "", onToggle)
        ctx._toggleVisuals[stateKey] = setVisual
        return container, getState, setVisual
    end

    local function SpawnLiveUpdater(anchorInstance, interval, updateFn)
        task.spawn(function()
            while _G._MiracleHubSession == SESSION and anchorInstance and anchorInstance.Parent do
                pcall(updateFn)
                task.wait(interval or 1.5)
            end
        end)
    end

    -- ====================== PAGE 1: STORY & COMBAT ======================
    ctx.registerPage("Story", function()
        -- Section 1: Smart Story Engine
        local _, storyContent = CreateSectionCard(" Smart Story Engine", 1, Colors.Gold)

        local _, modeLbl     = CreateStatRow(storyContent, "Current Mode", Logic.GetCurrentModeLabel(), Colors.Electric)
        local _, progLbl     = CreateStatRow(storyContent, "Story Progress", Logic.GetStoryProgressSummary(), Colors.Gold)
        local _, targetLbl   = CreateStatRow(storyContent, "Next Target", Logic.GetTargetStoryInfoText(), Colors.Success)

        CreateInfoText(storyContent, "How Smart Story Works",
            "- Auto Push Next Unclear: otomatis clear stage baru satu per satu (1-1 -> 13-5).\n" ..
            "- Farm Highest Unlocked Boss: ulang boss stage (X-5) tertinggi yang sudah terbuka.\n" ..
            "- Farm Selected Stage: ulang stage pilihanmu. Stage terkunci otomatis diblokir dengan notif jelas.",
            Colors.Gold)

        CreateDropdown(storyContent, "Story Mode", Data.STORY_MODES, "storyMode", function()
            pcall(function()
                targetLbl.Text = Logic.GetTargetStoryInfoText()
            end)
        end)

        CreateDynamicDropdown(storyContent, "Difficulty", function()
            return Logic.GetDifficultyOptions()
        end, "selectedDiff", function(val)
            -- Reset selected stage to first unlocked stage of new difficulty
            local opts = Logic.GetStageOptions()
            if opts and opts[1] then
                States.selectedStageOpt = opts[1]
            end
            pcall(function()
                progLbl.Text = Logic.GetStoryProgressSummary()
                targetLbl.Text = Logic.GetTargetStoryInfoText()
            end)
            if tostring(val):find("[LOCKED]", 1, true) then
                local _, err = Logic.ResolveTargetStoryStage()
                if err then Notify("Difficulty Locked", tostring(err), Colors.Warning, 4) end
            end
        end)

        -- Initialize selectedStageOpt to a valid unlocked stage if empty
        if States.selectedStageOpt == "" then
            local initOpts = Logic.GetStageOptions()
            if initOpts and initOpts[1] then States.selectedStageOpt = initOpts[1] end
        end

        CreateDynamicDropdown(storyContent, "Stage (for Selected mode)", function()
            return Logic.GetStageOptions()
        end, "selectedStageOpt", function(val)
            pcall(function()
                targetLbl.Text = Logic.GetTargetStoryInfoText()
            end)
            if tostring(val):sub(1, 8) == "[LOCKED]" then
                Notify("Stage Locked", "Stage ini belum terbuka! Pakai 'Auto Push Next Unclear' untuk membukanya otomatis.", Colors.Warning, 4.5)
            end
        end)

        BindToggle(storyContent, "Auto Story", "autoStory", function(state, revert)
            if state then
                local stageNum, diffId, err = Logic.ResolveTargetStoryStage()
                if not stageNum then
                    if revert then revert() end
                    Notify("Auto Story Blocked", tostring(err), Colors.Warning, 5)
                    return
                end
                local d = Logic.GetPlayerData()
                Notify("Auto Story ON", "Target: " .. Logic.FormatStageLabel(stageNum, diffId, d), Colors.Success, 3.5)
            else
                Notify("Auto Story", "Auto Story stopped.", Colors.TextMuted, 2)
            end
        end)

        CreateSlider(storyContent, "Story Loop Delay", 0.5, 8, "storyDelay", "s")

        CreateSubHeader(storyContent, "Quick Actions")
        CreateActionButton(storyContent, "Start Target Stage Now", function()
            Logic.StartStoryResolved(false)
        end, Colors.Success)
        CreateActionButton(storyContent, "Start Chapter Speedrun", function()
            Logic.StartChapterSpeedrun()
        end, Colors.Rainbow)

        -- Section 2: Smart Combat
        local _, combatContent = CreateSectionCard(" Smart Combat", 2, Colors.Success)
        BindToggle(combatContent, "Auto Special (Energy >= 100)", "autoSpecial")
        BindToggle(combatContent, "Auto Gear Ability", "autoGearAbility")
        BindToggle(combatContent, "Smart Focus Target", "autoFocusTarget", function(state)
            if state then
                Notify("Smart Target", "Focusing: " .. tostring(States.targetPriority), Colors.Electric, 2.5)
            end
        end)
        CreateDropdown(combatContent, "Target Priority", Data.TARGET_PRIORITIES, "targetPriority")
        BindToggle(combatContent, "Auto Retry / Revive on Defeat", "autoInstantRetry", function(state)
            if state then
                Notify("Auto Retry", "Mode: " .. tostring(States.retryMode), Colors.Success, 2.5)
            end
        end)
        CreateDropdown(combatContent, "Defeat Action", Data.RETRY_MODES, "retryMode")
        CreateSlider(combatContent, "Combat Check Delay", 0.1, 1.5, "combatDelay", "s")

        SpawnLiveUpdater(modeLbl, 1.5, function()
            modeLbl.Text = Logic.GetCurrentModeLabel()
            progLbl.Text = Logic.GetStoryProgressSummary()
            local info = Logic.GetTargetStoryInfoText()
            targetLbl.Text = info
            targetLbl.TextColor3 = info:sub(1, 8) == "Blocked:" and Colors.Warning or Colors.Success
        end)
    end)

    -- ====================== PAGE 2: MODES, BOSSES, ARENA & DUNGEON ======================
    ctx.registerPage("Modes", function()
        -- Section 1: World Boss
        local _, wbContent = CreateSectionCard(" World Boss (Priority)", 1, Colors.Warning)
        local wbInit = Logic.GetWorldBossStatus()
        local _, wbLbl = CreateStatRow(wbContent, "World Boss Status", wbInit.text, wbInit.up and Colors.Success or Colors.Warning)

        BindToggle(wbContent, "Auto World Boss (Standby Priority)", "autoWorldBoss", function(state)
            if state then
                local st = Logic.GetWorldBossStatus()
                if st.up then
                    Notify("World Boss ON", "World Boss ACTIVE! Joining automatically...", Colors.Success, 3.5)
                else
                    Notify("World Boss Standby", st.text .. " — will auto-join when it opens.", Colors.Warning, 4.5)
                end
            end
        end)
        CreateActionButton(wbContent, "Fight World Boss Now", function()
            Logic.FightWorldBoss(false)
        end, Colors.Warning)

        -- Section 2: Boss Rush & Elemental Rush & Raid
        local _, rushContent = CreateSectionCard(" Boss Rush & Elemental Rush", 2, Colors.Electric)
        local _, rushCdLbl = CreateStatRow(rushContent, "Boss Rush Cooldown", "Checking...", Colors.Electric)
        local _, elemStatLbl = CreateStatRow(rushContent, "Elem Rush Today", "Checking...", Colors.Frozen)

        CreateDropdown(rushContent, "Boss Rush Target", Data.BOSS_RUSH, "selectedBossRush")
        BindToggle(rushContent, "Auto Boss Rush", "autoBossRush", function(state)
            if state then
                local rest = Logic.GetBossRushCooldown()
                if rest > 0 then
                    Notify("Boss Rush Standby", "On cooldown (" .. Logic.FormatTime(rest) .. "). Will start automatically when ready.", Colors.Warning, 4)
                else
                    Notify("Boss Rush ON", "Target: " .. tostring(States.selectedBossRush), Colors.Success, 3)
                end
            end
        end)
        CreateActionButton(rushContent, "Start Selected Boss Rush", function()
            Logic.StartBossRush(false)
        end, Colors.Electric)

        CreateSubHeader(rushContent, "Elemental Rush & Raid")
        CreateDropdown(rushContent, "Elemental Boss", Data.ELEM_RUSH, "selectedElemRush")
        BindToggle(rushContent, "Auto Elemental Rush", "autoElemRush", function(state, revert)
            if state then
                local winsLeft = Logic.GetElemRushStatus()
                if winsLeft <= 0 then
                    if revert then revert() end
                    Notify("Elemental Rush", "Daily limit reached (0/3 wins left today).", Colors.Warning, 4)
                else
                    Notify("Elemental Rush ON", "Target: " .. tostring(States.selectedElemRush) .. " (" .. winsLeft .. "/3 left)", Colors.Success, 3)
                end
            end
        end)
        CreateActionButton(rushContent, "Start Selected Elem Rush", function()
            Logic.StartElemRush()
        end, Colors.Frozen)

        BindToggle(rushContent, "Auto Raid", "autoRaid")
        CreateActionButton(rushContent, "Start Raid Now", function()
            Logic.StartRaid()
        end, Colors.BadgeLegend)
        CreateSlider(rushContent, "Mode Loop Delay", 1, 10, "bossDelay", "s")

        -- Section 3: Arena PvP & Dungeon
        local _, pvpContent = CreateSectionCard(" Arena PvP & Dungeon", 3, Colors.Rainbow)
        CreateInfoText(pvpContent, "Smart Arena & Dungeon",
            "- Auto Arena: mencari lawan power terendah setiap fight sampai kuota harian habis.\n" ..
            "- Dungeon Auto Perfect Dodge: otomatis tap tepat di zona hijau saat timing bar muncul.",
            Colors.Rainbow)

        BindToggle(pvpContent, "Auto Arena PvP (Weakest Target)", "autoArena", function(state, revert)
            if state then
                if not Logic.HasPvpTeam() then
                    if revert then revert() end
                    Notify("Arena Blocked", "Set your PvP Team first (Team Slot 5) in game!", Colors.Warning, 4.5)
                    return
                end
                Notify("Auto Arena ON", "Hunting weakest opponents until daily limit...", Colors.Success, 3.5)
            end
        end)
        CreateActionButton(pvpContent, "Fight Weakest Arena Opponent Once", function()
            Logic.FightWeakestArena()
        end, Colors.Rainbow)

        CreateSubHeader(pvpContent, "The Dungeon")
        BindToggle(pvpContent, "Dungeon Auto Perfect Dodge", "autoDungeonDodge", function(state)
            if state then
                Notify("Dungeon Dodge ON", "Will automatically hit green perfect zone on dodge prompts!", Colors.Success, 3.5)
            end
        end)
        CreateActionButton(pvpContent, "Enter Solo Dungeon", function()
            Logic.StartSoloDungeon()
        end, Colors.Accent)

        SpawnLiveUpdater(wbLbl, 1.5, function()
            local wb = Logic.GetWorldBossStatus()
            wbLbl.Text = wb.text
            wbLbl.TextColor3 = wb.up and Colors.Success or Colors.Warning

            local rest = Logic.GetBossRushCooldown()
            rushCdLbl.Text = rest > 0 and ("Cooldown: " .. Logic.FormatTime(rest)) or "READY!"
            rushCdLbl.TextColor3 = rest > 0 and Colors.Warning or Colors.Success

            local winsLeft, keys = Logic.GetElemRushStatus()
            elemStatLbl.Text = string.format("%d/3 Wins Left | %d Keys", winsLeft, keys)
            elemStatLbl.TextColor3 = winsLeft > 0 and Colors.Frozen or Colors.Warning
        end)
    end)

    -- ====================== PAGE 3: FARM & PROGRESSION ======================
    ctx.registerPage("Farm", function()
        -- Section 1: Smart Auto Summon
        local _, rollContent = CreateSectionCard(" Auto Summon", 1, Colors.Rainbow)
        local _, gemsLbl = CreateStatRow(rollContent, "Current Gems", "0", Colors.Electric)
        local _, freeLbl = CreateStatRow(rollContent, "Daily Free 10x", "Checking...", Colors.Success)

        CreateDropdown(rollContent, "Banner", Data.BANNERS, "selectedBanner")
        CreateDropdown(rollContent, "Roll Amount", Data.ROLL_AMOUNTS, "selectedRollAmount")
        BindToggle(rollContent, "Auto Enable Skip Summon", "autoSkipOnRoll")
        BindToggle(rollContent, "Auto Summon", "autoRoll", function(state)
            if state then
                Notify("Auto Summon ON", "Rolling " .. tostring(States.selectedRollAmount) .. "x on " .. tostring(States.selectedBanner), Colors.Success, 3)
            end
        end)
        CreateSlider(rollContent, "Roll Delay", 0.8, 5, "rollDelay", "s")

        CreateSubHeader(rollContent, "Manual Summon")
        CreateActionButton(rollContent, "Claim Daily Free 10x Roll", function()
            Logic.RollBanner(10, true)
        end, Colors.Success)
        CreateActionButton(rollContent, "Roll 10x Now", function()
            Logic.RollBanner(10, false)
        end, Colors.Gold)

        -- Section 2: Passive Farming (Claim, Tavern, Bags, Eggs)
        local _, passContent = CreateSectionCard(" Passive Farm (Claim, Tavern, Bags, Eggs)", 2, Colors.Success)
        local _, tavLbl  = CreateStatRow(passContent, "Tavern Status", Logic.GetTavernSummary(), Colors.Gold)
        local _, bagsLbl = CreateStatRow(passContent, "Bags & Pet Eggs", "Checking...", Colors.Electric)

        BindToggle(passContent, "Auto Claim (All / Daily / Group / Bonus)", "autoClaim")
        CreateSlider(passContent, "Claim Interval", 10, 60, "claimDelay", "s")
        CreateActionButton(passContent, "Claim All Rewards Now", function()
            Logic.ClaimAllRewards(true)
        end, Colors.Success)

        CreateSubHeader(passContent, "Tavern Expeditions")
        BindToggle(passContent, "Auto Tavern (Collect & Resend)", "autoTavern", function(state)
            if state then
                Notify("Auto Tavern ON", "Auto collecting finished runs & sending idle fighters.", Colors.Success, 3.5)
            end
        end)
        CreateActionButton(passContent, "Collect & Send Tavern Now", function()
            Logic.RunTavernCycle(true)
        end, Colors.Gold)

        CreateSubHeader(passContent, "Loot Bags & Pet Eggs")
        BindToggle(passContent, "Auto Open World Boss / Guild Bags", "autoOpenBags")
        BindToggle(passContent, "Auto Hatch Pet & Beast Eggs", "autoHatchEggs")
        CreateActionButton(passContent, "Open All Bags Now", function()
            Logic.OpenAllBags(true)
        end, Colors.Warning)
        CreateActionButton(passContent, "Hatch Available Eggs Now", function()
            Logic.HatchAvailableEggs(true)
        end, Colors.Electric)

        -- Section 3: Smart Ramen Kitchen
        local _, ramenContent = CreateSectionCard(" Smart Ramen Kitchen", 3, Colors.Warning)
        if States.selectedMealOpt == "" then
            local mOpts = Logic.GetMealOptions()
            if mOpts and mOpts[1] then States.selectedMealOpt = mOpts[1] end
        end
        CreateDynamicDropdown(ramenContent, "Meal (Cookable First)", function()
            return Logic.GetMealOptions()
        end, "selectedMealOpt")
        CreateSlider(ramenContent, "Cook Amount", 1, 10, "cookAmount")
        CreateActionButton(ramenContent, "Cook Selected Meal", function()
            Logic.CookSelectedMeal()
        end, Colors.Warning)
        CreateActionButton(ramenContent, "Cook Best Available Meal", function()
            Logic.CookBestAvailableMeal()
        end, Colors.Success)

        SpawnLiveUpdater(gemsLbl, 2.0, function()
            local d = Logic.GetPlayerData()
            if d then
                gemsLbl.Text = tostring(d.gems or 0)
                local wb = tonumber(d.wbBags) or 0
                local gb = tonumber(d.lootBags) or 0
                local pe = tonumber(d.petEggs) or 0
                local be = tonumber(d.beastEggs) or 0
                bagsLbl.Text = string.format("%d Bags | %d Pet / %d Beast Eggs", wb + gb, pe, be)
            end
            local freeReady, freeTxt = Logic.GetFreeRollStatus()
            freeLbl.Text = freeTxt
            freeLbl.TextColor3 = freeReady and Colors.Success or Colors.TextMuted
            tavLbl.Text = Logic.GetTavernSummary()
        end)
    end)

    -- ====================== PAGE 4: UTILITY & LIVE DASHBOARD ======================
    ctx.registerPage("Utility", function()
        -- Section 1: Live Account Dashboard
        local _, dashContent = CreateSectionCard(" Live Account Overview", 1, Colors.Accent)
        local _, lvLbl    = CreateStatRow(dashContent, "Level / Best Wave", "Loading...", Colors.Accent)
        local _, resLbl   = CreateStatRow(dashContent, "Gems / Ore", "Loading...", Colors.Gold)
        local _, spdLbl   = CreateStatRow(dashContent, "Battle Speed / Auto", "Loading...", Colors.Electric)
        local _, gearLbl  = CreateStatRow(dashContent, "Gear Inventory", "Loading...", Colors.TextSecondary)

        -- Section 2: In-Game QoL Controls
        local _, qolContent = CreateSectionCard(" In-Game QoL Controls", 2, Colors.Electric)
        CreateActionButton(qolContent, "Set Max Unlocked Battle Speed", function()
            Logic.SetMaxBattleSpeed()
        end, Colors.Success)
        CreateActionButton(qolContent, "Toggle In-Game Auto", function()
            Logic.ToggleInGameAuto()
        end, Colors.Electric)
        CreateActionButton(qolContent, "Toggle Skip Summon Animation", function()
            Logic.ToggleInGameOpt("skipSummon", "Skip Summon")
        end, Colors.Accent)
        CreateActionButton(qolContent, "Toggle Auto Fight Secret Boss", function()
            Logic.ToggleInGameOpt("sbAuto", "Auto Secret Boss")
        end, Colors.Gold)
        CreateActionButton(qolContent, "Toggle In-Game Boss Rush Auto", function()
            Logic.ToggleInGameOpt("rushAuto", "Boss Rush Auto")
        end, Colors.Warning)

        -- Section 3: Safe Auto Gear Salvage
        local _, gearContent = CreateSectionCard(" Safe Gear Auto-Salvage", 3, Colors.Warning)
        CreateInfoText(gearContent, "Equipped Gear Protection",
            "Hanya men-salvage gear yang TIDAK dipakai dan rarity-nya <= batas pilihan (maks Epic). Gear Legendary/Mythic/Secret/Divine selalu aman.",
            Colors.Warning)
        CreateDropdown(gearContent, "Salvage Up To Rarity", Data.SALVAGE_TIERS, "salvageTier")
        BindToggle(gearContent, "Auto Salvage Low Gear", "autoSalvageGear")
        CreateActionButton(gearContent, "Salvage Matching Gear Now", function()
            Logic.SalvageLowGear(true)
        end, Colors.Warning)

        -- Section 4: Guild & System
        local _, sysContent = CreateSectionCard(" Guild & System", 4, Colors.Success)
        CreateActionButton(sysContent, "Guild Daily Check-In", function()
            Logic.GuildCheckIn()
        end, Colors.Success)
        BindToggle(sysContent, "Anti-AFK (Prevent 20m Kick)", "antiAfk")
        CreateActionButton(sysContent, "Resync With Server", function()
            Logic.Resync()
        end, Colors.Electric)

        SpawnLiveUpdater(lvLbl, 2.0, function()
            local d = Logic.GetPlayerData()
            if not d then return end
            lvLbl.Text = string.format("Lv %d | Best Wave %d", tonumber(d.level) or 1, tonumber(d.best) or 0)
            resLbl.Text = string.format("%d Gems | %d Ore", tonumber(d.gems) or 0, tonumber(d.ore) or 0)
            spdLbl.Text = string.format("%sx Speed | Auto %s", tostring(d.speed or 1), d.auto and "ON" or "OFF")
            local gc = 0
            for _ in pairs(d.gear or {}) do gc += 1 end
            gearLbl.Text = tostring(gc) .. " item(s)"
        end)
    end)

    -- ====================== PAGE 5: SETTINGS ======================
    ctx.registerPage("Settings", function()
        local _, genContent = CreateSectionCard(" General", 1, Colors.Accent)
        BindToggle(genContent, "Show Notifications", "showNotifications")
        BindToggle(genContent, "Minimize to Tray (close button)", "minimizeToTray")

        if ctx.UltraLow then
            CreateActionButton(genContent, "Enable Ultra Low Graphics", function()
                ctx.UltraLow.Apply()
            end, Colors.Warning)
        end
    end)

    return ctx
end
