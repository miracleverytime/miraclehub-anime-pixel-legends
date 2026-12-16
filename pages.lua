-- ======================================================================
-- Miracle Hub — pages.lua  [ANIME PIXEL LEGENDS v2.2]
-- Lean, zero-redundancy UI: 4 focused tabs containing ONLY high-value
-- capabilities not already built into the game.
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

    -- ====================== PAGE 1: COMBAT, ARENA, DUNGEON & BOSSES ======================
    ctx.registerPage("Combat", function()
        -- Section 1: Combat Advantages (Not built into game)
        local _, combatContent = CreateSectionCard(" Combat Advantages", 1, Colors.Success)
        CreateInfoText(combatContent, "Only What In-Game Auto Lacks",
            "- Smart Focus Target: fokus serang musuh prioritas (HP terendah / Energy tertinggi / Boss).\n" ..
            "- Auto Retry/Revive: langsung lanjut saat kalah tanpa tunggu timer.\n" ..
            "- Dungeon Perfect Dodge: otomatis tap tepat di zona hijau saat timing bar muncul.",
            Colors.Success)

        BindToggle(combatContent, "Smart Focus Target", "autoFocusTarget", function(state)
            if state then
                Notify("Smart Target", "Focusing: " .. tostring(States.targetPriority), Colors.Electric, 2.5)
            end
        end)
        CreateDropdown(combatContent, "Target Priority", Data.TARGET_PRIORITIES, "targetPriority")
        CreateSlider(combatContent, "Target Check Delay", 0.1, 1.5, "targetDelay", "s")

        BindToggle(combatContent, "Auto Retry / Revive on Defeat", "autoInstantRetry", function(state)
            if state then
                Notify("Auto Retry", "Mode: " .. tostring(States.retryMode), Colors.Success, 2.5)
            end
        end)
        CreateDropdown(combatContent, "Defeat Action", Data.RETRY_MODES, "retryMode")

        CreateSubHeader(combatContent, "The Dungeon")
        BindToggle(combatContent, "Dungeon Auto Perfect Dodge", "autoDungeonDodge", function(state)
            if state then
                Notify("Dungeon Dodge ON", "Auto-hitting green perfect zone on dodge prompts!", Colors.Success, 3.5)
            end
        end)
        CreateActionButton(combatContent, "Enter Solo Dungeon", function()
            Logic.StartSoloDungeon()
        end, Colors.Accent)

        -- Section 2: Auto Arena PvP
        local _, pvpContent = CreateSectionCard(" Auto Arena PvP", 2, Colors.Rainbow)
        BindToggle(pvpContent, "Auto Arena (Weakest Opponent)", "autoArena", function(state, revert)
            if state then
                if not Logic.HasPvpTeam() then
                    if revert then revert() end
                    Notify("Arena Blocked", "Set your PvP Team first (Team Slot 5) in game!", Colors.Warning, 4.5)
                    return
                end
                Notify("Auto Arena ON", "Hunting weakest opponents until daily limit...", Colors.Success, 3.5)
            end
        end)
        CreateActionButton(pvpContent, "Fight Weakest Opponent Once", function()
            Logic.FightWeakestArena()
        end, Colors.Rainbow)

        -- Section 3: Scheduled Boss Modes (World Boss, Boss Rush, Elem Rush)
        local _, bossContent = CreateSectionCard(" Scheduled Bosses", 3, Colors.Warning)
        local wbInit = Logic.GetWorldBossStatus()
        local _, wbLbl       = CreateStatRow(bossContent, "World Boss Status", wbInit.text, wbInit.up and Colors.Success or Colors.Warning)
        local _, rushCdLbl   = CreateStatRow(bossContent, "Boss Rush Cooldown", "Checking...", Colors.Electric)
        local _, elemStatLbl = CreateStatRow(bossContent, "Elem Rush Today", "Checking...", Colors.Frozen)

        BindToggle(bossContent, "Auto World Boss (Standby Priority)", "autoWorldBoss", function(state)
            if state then
                local st = Logic.GetWorldBossStatus()
                if st.up then
                    Notify("World Boss ON", "World Boss ACTIVE! Joining automatically...", Colors.Success, 3.5)
                else
                    Notify("World Boss Standby", st.text .. " — will auto-join when it opens.", Colors.Warning, 4.5)
                end
            end
        end)
        CreateActionButton(bossContent, "Fight World Boss Now", function()
            Logic.FightWorldBoss(false)
        end, Colors.Warning)

        CreateSubHeader(bossContent, "Boss Rush (Auto Restart After Cooldown)")
        CreateDropdown(bossContent, "Boss Rush Target", Data.BOSS_RUSH, "selectedBossRush")
        BindToggle(bossContent, "Auto Boss Rush", "autoBossRush", function(state)
            if state then
                local rest = Logic.GetBossRushCooldown()
                if rest > 0 then
                    Notify("Boss Rush Standby", "On cooldown (" .. Logic.FormatTime(rest) .. "). Will start when ready.", Colors.Warning, 4)
                else
                    Notify("Boss Rush ON", "Target: " .. tostring(States.selectedBossRush), Colors.Success, 3)
                end
            end
        end)
        CreateActionButton(bossContent, "Start Selected Boss Rush", function()
            Logic.StartBossRush(false)
        end, Colors.Electric)

        CreateSubHeader(bossContent, "Elemental Rush (Daily 3/3)")
        CreateDropdown(bossContent, "Elemental Boss", Data.ELEM_RUSH, "selectedElemRush")
        BindToggle(bossContent, "Auto Elemental Rush", "autoElemRush", function(state, revert)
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
        CreateActionButton(bossContent, "Start Selected Elem Rush", function()
            Logic.StartElemRush()
        end, Colors.Frozen)
        CreateSlider(bossContent, "Mode Loop Delay", 1, 10, "bossDelay", "s")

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

    -- ====================== PAGE 2: FAST SMART STORY ======================
    ctx.registerPage("Story", function()
        local _, storyContent = CreateSectionCard(" Fast Smart Story", 1, Colors.Gold)

        local _, modeLbl   = CreateStatRow(storyContent, "Current Mode", Logic.GetCurrentModeLabel(), Colors.Electric)
        local _, progLbl   = CreateStatRow(storyContent, "Story Progress", Logic.GetStoryProgressSummary(), Colors.Gold)
        local _, targetLbl = CreateStatRow(storyContent, "Next Target", Logic.GetTargetStoryInfoText(), Colors.Success)

        CreateInfoText(storyContent, "Why Better Than In-Game Auto Story",
            "- Tanpa delay 5 detik antar stage, otomatis resume setelah World Boss / Arena selesai.\n" ..
            "- Auto Push Next Unclear: lanjut 1-1 -> 13-5 & validasi unlock otomatis.\n" ..
            "- Farm Highest Unlocked Boss: otomatis ulang boss (X-5) tertinggi yang terbuka.",
            Colors.Gold)

        CreateDropdown(storyContent, "Story Mode", Data.STORY_MODES, "storyMode", function()
            pcall(function() targetLbl.Text = Logic.GetTargetStoryInfoText() end)
        end)

        CreateDynamicDropdown(storyContent, "Difficulty", function()
            return Logic.GetDifficultyOptions()
        end, "selectedDiff", function(val)
            local opts = Logic.GetStageOptions()
            if opts and opts[1] then States.selectedStageOpt = opts[1] end
            pcall(function()
                progLbl.Text = Logic.GetStoryProgressSummary()
                targetLbl.Text = Logic.GetTargetStoryInfoText()
            end)
            if tostring(val):find("[LOCKED]", 1, true) then
                local _, err = Logic.ResolveTargetStoryStage()
                if err then Notify("Difficulty Locked", tostring(err), Colors.Warning, 4) end
            end
        end)

        if States.selectedStageOpt == "" then
            local initOpts = Logic.GetStageOptions()
            if initOpts and initOpts[1] then States.selectedStageOpt = initOpts[1] end
        end

        CreateDynamicDropdown(storyContent, "Stage (for Selected mode)", function()
            return Logic.GetStageOptions()
        end, "selectedStageOpt", function(val)
            pcall(function() targetLbl.Text = Logic.GetTargetStoryInfoText() end)
            if tostring(val):sub(1, 8) == "[LOCKED]" then
                Notify("Stage Locked", "Stage belum terbuka! Pakai 'Auto Push Next Unclear' untuk membukanya otomatis.", Colors.Warning, 4.5)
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

        CreateSlider(storyContent, "Story Loop Delay", 0.5, 6, "storyDelay", "s")

        CreateSubHeader(storyContent, "Quick Actions")
        CreateActionButton(storyContent, "Start Target Stage Now", function()
            Logic.StartStoryResolved(false)
        end, Colors.Success)
        CreateActionButton(storyContent, "Start Chapter Speedrun", function()
            Logic.StartChapterSpeedrun()
        end, Colors.Rainbow)

        SpawnLiveUpdater(modeLbl, 1.5, function()
            modeLbl.Text = Logic.GetCurrentModeLabel()
            progLbl.Text = Logic.GetStoryProgressSummary()
            local info = Logic.GetTargetStoryInfoText()
            targetLbl.Text = info
            targetLbl.TextColor3 = info:sub(1, 8) == "Blocked:" and Colors.Warning or Colors.Success
        end)
    end)

    -- ====================== PAGE 3: AFK PASSIVE FARM ======================
    ctx.registerPage("AFK Farm", function()
        -- Section 1: Live Account Summary
        local _, statContent = CreateSectionCard(" Live Overview", 1, Colors.Accent)
        local _, lvLbl   = CreateStatRow(statContent, "Level / Best Wave", "Loading...", Colors.Accent)
        local _, resLbl  = CreateStatRow(statContent, "Gems / Ore", "Loading...", Colors.Gold)
        local _, freeLbl = CreateStatRow(statContent, "Daily Free 10x", "Checking...", Colors.Success)
        local _, tavLbl  = CreateStatRow(statContent, "Tavern Status", Logic.GetTavernSummary(), Colors.Electric)
        local _, bagsLbl = CreateStatRow(statContent, "Bags & Pet Eggs", "Checking...", Colors.Warning)

        -- Section 2: Smart Equip (Role-Aware Gear & Best Pet)
        local _, eqContent = CreateSectionCard(" Smart Equip (Gear & Pet)", 2, Colors.Electric)
        CreateInfoText(eqContent, "Endgame-Ready Smart Optimizer",
            "- Prioritas Carry otomatis: Secret > Mythic > Legendary, Evo, Stars & Level.\n" ..
            "- Sadar pasif karakter (Dodge/SPD/Energy/Boss), skala level gear (Equip.Power), Grade, & Divine/Secret Ability.\n" ..
            "- Pilih profil: Balanced (Role), Full DPS (Speed/Boss), atau Survival (High Wave/Abyss).",
            Colors.Electric)
        CreateDropdown(eqContent, "Build Profile", Data.EQUIP_PROFILES, "equipProfile", function(val)
            Notify("Smart Equip", "Profile set to: " .. tostring(val), Colors.Electric, 2.5)
        end)
        BindToggle(eqContent, "Auto Smart Equip Gear (AFK)", "autoSmartEquip", function(state)
            if state then
                task.spawn(function() Logic.SmartEquipGear(true) end)
            end
        end)
        BindToggle(eqContent, "Auto Equip Best Pet (AFK)", "autoBestPet", function(state)
            if state then
                task.spawn(function() Logic.SmartEquipBestPet(true) end)
            end
        end)
        CreateActionButton(eqContent, "Smart Equip Best Gear Now", function()
            Logic.SmartEquipGear(true)
        end, Colors.Success)
        CreateActionButton(eqContent, "Equip Best Pet Now", function()
            Logic.SmartEquipBestPet(true)
        end, Colors.Electric)

        -- Section 3: Passive AFK Automation
        local _, afkContent = CreateSectionCard(" AFK Automation", 3, Colors.Success)
        BindToggle(afkContent, "Auto Tavern (Collect & Resend Idle)", "autoTavern", function(state)
            if state then
                Notify("Auto Tavern ON", "Auto collecting finished runs & sending idle fighters.", Colors.Success, 3.5)
            end
        end)
        BindToggle(afkContent, "Auto Claim (All / Daily / Group / Guild)", "autoClaim")
        BindToggle(afkContent, "Auto Claim Daily Free 10x Roll", "autoFreeRoll")
        BindToggle(afkContent, "Auto Open World Boss / Guild Bags", "autoOpenBags")
        BindToggle(afkContent, "Auto Hatch Pet & Beast Eggs", "autoHatchEggs")
        CreateSlider(afkContent, "Claim Interval", 10, 60, "claimDelay", "s")

        CreateSubHeader(afkContent, "One-Click Triggers")
        CreateActionButton(afkContent, "Collect & Send Tavern Now", function()
            Logic.RunTavernCycle(true)
        end, Colors.Gold)
        CreateActionButton(afkContent, "Claim Rewards + Guild Check-In Now", function()
            Logic.ClaimAllRewards(true)
        end, Colors.Success)
        CreateActionButton(afkContent, "Claim Daily Free 10x Roll", function()
            Logic.ClaimFreeRoll(true)
        end, Colors.Rainbow)
        CreateActionButton(afkContent, "Open All Bags Now", function()
            Logic.OpenAllBags(true)
        end, Colors.Warning)
        CreateActionButton(afkContent, "Hatch Available Eggs Now", function()
            Logic.HatchAvailableEggs(true)
        end, Colors.Electric)

        -- Section 4: Smart Ramen Kitchen
        local _, ramenContent = CreateSectionCard(" Smart Ramen Kitchen", 4, Colors.Warning)
        if States.selectedMealOpt == "" then
            local mOpts = Logic.GetMealOptions()
            if mOpts and mOpts[1] then States.selectedMealOpt = mOpts[1] end
        end
        CreateDynamicDropdown(ramenContent, "Meal (Cookable First)", function()
            return Logic.GetMealOptions()
        end, "selectedMealOpt")
        CreateSlider(ramenContent, "Cook Amount", 1, 10, "cookAmount")
        CreateActionButton(ramenContent, "Cook Best Available Meal", function()
            Logic.CookBestAvailableMeal()
        end, Colors.Success)
        CreateActionButton(ramenContent, "Cook Selected Meal", function()
            Logic.CookSelectedMeal()
        end, Colors.Warning)

        SpawnLiveUpdater(lvLbl, 2.0, function()
            local d = Logic.GetPlayerData()
            if d then
                lvLbl.Text = string.format("Lv %d | Best Wave %d", tonumber(d.level) or 1, tonumber(d.best) or 0)
                resLbl.Text = string.format("%d Gems | %d Ore", tonumber(d.gems) or 0, tonumber(d.ore) or 0)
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

    -- ====================== PAGE 4: SETTINGS & SYSTEM ======================
    ctx.registerPage("Settings", function()
        local _, sysContent = CreateSectionCard(" System & Protection", 1, Colors.Accent)
        BindToggle(sysContent, "Anti-AFK (Prevent 20m Kick)", "antiAfk")
        BindToggle(sysContent, "Show Notifications", "showNotifications")
        BindToggle(sysContent, "Minimize to Tray (close button)", "minimizeToTray")
        CreateActionButton(sysContent, "Resync With Server", function()
            Logic.Resync()
        end, Colors.Electric)

        if ctx.UltraLow then
            CreateActionButton(sysContent, "Enable Ultra Low Graphics", function()
                ctx.UltraLow.Apply()
            end, Colors.Warning)
        end
    end)

    return ctx
end
