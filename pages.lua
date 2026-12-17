-- ======================================================================
-- Miracle Hub — pages.lua  [ANIME PIXEL LEGENDS v3.0.1]
-- Balanced 2-column desktop masonry layout (odd=Left, even=Right)
-- and clean single-column mobile flow across all 4 tabs.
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
    local CreateMultiSelect     = UI.CreateMultiSelect
    local CreateInfoText        = UI.CreateInfoText
    local _RawCreateStatRow     = UI.CreateStatRow

    -- Safe StatRow wrapper: prevents value text from ever overflowing onto the left label
    local function CreateStatRow(parent, label, value, valColor)
        local r, valLbl = _RawCreateStatRow(parent, label, value, valColor)
        if r then r.ClipsDescendants = true end
        if valLbl then
            valLbl.TextTruncate = Enum.TextTruncate.AtEnd
            valLbl.ClipsDescendants = true
        end
        return r, valLbl
    end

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

    -- ====================== PAGE 1: COMBAT (4 BALANCED SECTIONS: 2 LEFT / 2 RIGHT) ======================
    ctx.registerPage("Combat", function()
        -- #1 LEFT: Smart Combat
        local _, combatContent = CreateSectionCard(" Smart Combat", 1, Colors.Success)
        CreateInfoText(combatContent, "Only What In-Game Auto Lacks",
            "- Smart Focus Target: fokus serang musuh prioritas.\n" ..
            "- Auto Retry/Revive: langsung lanjut saat kalah tanpa tunggu timer.",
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

        -- #2 RIGHT: World Boss & Guild Boss
        local _, wbContent = CreateSectionCard(" World & Guild Boss", 2, Colors.Warning)
        local wbInit = Logic.GetWorldBossStatus()
        local _, wbLbl       = CreateStatRow(wbContent, "World Boss Status", wbInit.text, wbInit.up and Colors.Success or Colors.Warning)
        local _, rushCdLbl   = CreateStatRow(wbContent, "Boss Rush Cooldown", "Checking...", Colors.Electric)
        local _, elemStatLbl = CreateStatRow(wbContent, "Elem Rush Today", "Checking...", Colors.Frozen)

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
        BindToggle(wbContent, "Auto Guild Boss (Daily Tries)", "autoGuildBoss", function(state, revert)
            if state then
                if not Logic.IsInGuild() then
                    if revert then revert() end
                    Notify("Guild Boss Blocked", "Join a Guild first!", Colors.Warning, 4)
                    return
                end
                Notify("Guild Boss ON", "Fighting Guild Boss until daily tries finish.", Colors.Success, 3)
            end
        end)
        CreateSlider(wbContent, "Mode Loop Delay", 1, 10, "bossDelay", "s")

        -- #3 LEFT: Dungeon & Arena PvP
        local _, pvpContent = CreateSectionCard(" Dungeon & Arena PvP", 3, Colors.Rainbow)
        CreateInfoText(pvpContent, "Dungeon & Arena Automation",
            "- Full Auto Dungeon: 100% Perfect Crit (Ult/Skill/Atk) + 100% Perfect Dodge + Auto Boon.\n" ..
            "- Auto Arena: otomatis lawan power terendah sampai kuota harian habis.",
            Colors.Rainbow)
        BindToggle(pvpContent, "Full Auto Dungeon (Crit + Dodge)", "autoDungeon", function(state)
            if state then
                Notify("Auto Dungeon ON", "Auto Perfect Crit + Perfect Dodge + Auto Boon!", Colors.Success, 3.5)
            end
        end)
        CreateActionButton(pvpContent, "Enter Solo Dungeon", function()
            Logic.StartSoloDungeon()
        end, Colors.Accent)
        CreateSubHeader(pvpContent, "Arena PvP")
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

        -- #4 RIGHT: Boss Rush & Elemental Rush
        local _, rushContent = CreateSectionCard(" Boss & Elemental Rush", 4, Colors.Electric)
        CreateSubHeader(rushContent, "Boss Rush")
        CreateDynamicDropdown(rushContent, "Boss Rush Mode", function()
            return Logic.GetBossRushOptions()
        end, "selectedBossRush")
        BindToggle(rushContent, "Auto Boss Rush (After CD)", "autoBossRush", function(state)
            if state then
                local rest = Logic.GetBossRushCooldown()
                if rest > 0 then
                    Notify("Boss Rush Standby", "On cooldown (" .. Logic.FormatTime(rest) .. "). Will start when ready.", Colors.Warning, 4)
                else
                    Notify("Boss Rush ON", "Starting " .. tostring(States.selectedBossRush) .. " (auto-continue ON)", Colors.Success, 3)
                end
            end
        end)
        CreateSubHeader(rushContent, "Elemental Rush")
        CreateDropdown(rushContent, "Elemental Boss", Data.ELEM_RUSH, "selectedElemRush")
        BindToggle(rushContent, "Auto Elemental Rush (3/3)", "autoElemRush", function(state, revert)
            if state then
                local winsLeft, keys, teamOk = Logic.GetElemRushStatus()
                if not teamOk then
                    if revert then revert() end
                    Notify("Elem Rush Blocked", "Set a valid elemental team for " .. tostring(States.selectedElemRush) .. " in game first!", Colors.Warning, 4.5)
                elseif winsLeft <= 0 and keys <= 0 then
                    if revert then revert() end
                    Notify("Elemental Rush", "Daily limit reached (0/3 wins) & 0 Keys.", Colors.Warning, 4)
                else
                    Notify("Elemental Rush ON", "Target: " .. tostring(States.selectedElemRush) .. " (" .. winsLeft .. "/3 + " .. keys .. " Keys)", Colors.Success, 3)
                end
            end
        end)

        SpawnLiveUpdater(wbLbl, 1.5, function()
            local wb = Logic.GetWorldBossStatus()
            wbLbl.Text = wb.text
            wbLbl.TextColor3 = wb.up and Colors.Success or Colors.Warning

            local rest = Logic.GetBossRushCooldown()
            rushCdLbl.Text = rest > 0 and ("CD: " .. Logic.FormatTime(rest)) or "READY!"
            rushCdLbl.TextColor3 = rest > 0 and Colors.Warning or Colors.Success

            local winsLeft, keys, teamOk = Logic.GetElemRushStatus()
            local teamTag = teamOk and "OK" or "No Team"
            elemStatLbl.Text = string.format("%d/3 | %dK | %s", winsLeft, keys, teamTag)
            elemStatLbl.TextColor3 = (teamOk and (winsLeft > 0 or keys > 0)) and Colors.Frozen or Colors.Warning
        end)
    end)

    -- ====================== PAGE 2: STORY (2 BALANCED SECTIONS: 1 LEFT / 1 RIGHT) ======================
    ctx.registerPage("Story", function()
        -- #1 LEFT: Story Controls
        local _, storyContent = CreateSectionCard(" Fast Smart Story", 1, Colors.Gold)

        local modeLbl, progLbl, targetLbl

        local function refreshTargetLabel()
            if not targetLbl then return end
            pcall(function()
                local info, isBlocked = Logic.GetTargetStoryInfoText()
                targetLbl.Text = info
                targetLbl.TextColor3 = isBlocked and Colors.Warning or Colors.Success
            end)
        end

        CreateDropdown(storyContent, "Story Mode", Data.STORY_MODES, "storyMode", function()
            refreshTargetLabel()
        end)

        CreateDynamicDropdown(storyContent, "Difficulty", function()
            return Logic.GetDifficultyOptions()
        end, "selectedDiff", function(val)
            local opts = Logic.GetStageOptions()
            if opts and opts[1] then States.selectedStageOpt = opts[1] end
            pcall(function()
                if progLbl then progLbl.Text = Logic.GetStoryProgressSummary() end
            end)
            refreshTargetLabel()
            if tostring(val):find("[LOCKED]", 1, true) then
                local _, _, err = Logic.ResolveTargetStoryStage()
                if err then Notify("Difficulty Locked", tostring(err), Colors.Warning, 4) end
            end
        end)

        if States.selectedStageOpt == "" then
            local initOpts = Logic.GetStageOptions()
            if initOpts and initOpts[1] then States.selectedStageOpt = initOpts[1] end
        end

        CreateDynamicDropdown(storyContent, "Stage (Selected Mode)", function()
            return Logic.GetStageOptions()
        end, "selectedStageOpt", function(val)
            refreshTargetLabel()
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
        CreateActionButton(storyContent, "Start Target Stage Now", function()
            Logic.StartStoryResolved(false)
        end, Colors.Success)

        -- #2 RIGHT: Live Story Status & Guide
        local _, infoContent = CreateSectionCard(" Story Status & Guide", 2, Colors.Electric)
        local initTarget, initBlocked = Logic.GetTargetStoryInfoText()
        _, modeLbl   = CreateStatRow(infoContent, "Current Mode", Logic.GetCurrentModeLabel(), Colors.Electric)
        _, progLbl   = CreateStatRow(infoContent, "Story Progress", Logic.GetStoryProgressSummary(), Colors.Gold)
        _, targetLbl = CreateStatRow(infoContent, "Next Target", initTarget, initBlocked and Colors.Warning or Colors.Success)

        CreateInfoText(infoContent, "Why Better Than In-Game Auto",
            "- Tanpa delay 5 detik antar stage & otomatis resume setelah World Boss / Guild Boss / Arena selesai.\n" ..
            "- Auto Push Next Unclear: lanjut 1-1 -> 13-5 & validasi unlock otomatis.\n" ..
            "- Farm Highest Unlocked Boss: otomatis ulang boss (X-5) tertinggi yang terbuka.",
            Colors.Gold)

        SpawnLiveUpdater(modeLbl, 1.5, function()
            modeLbl.Text = Logic.GetCurrentModeLabel()
            progLbl.Text = Logic.GetStoryProgressSummary()
            refreshTargetLabel()
        end)
    end)

    -- ====================== PAGE 3: AFK FARM (4 BALANCED SECTIONS: 2 LEFT / 2 RIGHT) ======================
    ctx.registerPage("AFK Farm", function()
        -- #1 LEFT: Live Overview
        local _, statContent = CreateSectionCard(" Live Overview", 1, Colors.Accent)
        local _, lvLbl   = CreateStatRow(statContent, "Level / Best Wave", "Loading...", Colors.Accent)
        local _, resLbl  = CreateStatRow(statContent, "Gems / Ore", "Loading...", Colors.Gold)
        local _, freeLbl = CreateStatRow(statContent, "Daily Free 10x", "Checking...", Colors.Success)
        local _, tavLbl  = CreateStatRow(statContent, "Tavern Status", Logic.GetTavernSummary(), Colors.Electric)
        local _, bagsLbl = CreateStatRow(statContent, "Bags & Pet Eggs", "Checking...", Colors.Warning)

        -- #2 RIGHT: Smart Optimizer (Team, Gear, Pet, Fuse)
        local _, eqContent = CreateSectionCard(" Smart Optimizer", 2, Colors.Electric)
        CreateInfoText(eqContent, "Endgame Optimizer (Lv 1 - Lv 200+)",
            "- Prioritas Carry otomatis: Secret > Mythic > Legendary, Evo, Stars & Level.\n" ..
            "- Sadar pasif unit, Equip.Power, Grade, & Divine/Secret Ability.\n" ..
            "- Auto Fuse Pet aman: melindungi Shiny, Grade S/X, & pet berbintang.",
            Colors.Electric)
        CreateDropdown(eqContent, "Build Profile", Data.EQUIP_PROFILES, "equipProfile", function(val)
            Notify("Smart Optimizer", "Profile set to: " .. tostring(val), Colors.Electric, 2.5)
        end)
        BindToggle(eqContent, "Auto Smart Equip Gear (AFK)", "autoSmartEquip", function(state)
            if state then task.spawn(function() Logic.SmartEquipGear(true) end) end
        end)
        BindToggle(eqContent, "Auto Equip Best Pet (AFK)", "autoBestPet", function(state)
            if state then task.spawn(function() Logic.SmartEquipBestPet(true) end) end
        end)
        BindToggle(eqContent, "Auto Fuse Duplicate Pets (Safe)", "autoFusePets", function(state)
            if state then task.spawn(function() Logic.SmartFuseDuplicatePets(true) end) end
        end)
        CreateSubHeader(eqContent, "Quick Optimize")
        CreateActionButton(eqContent, "Auto Build Best Team + Equip Gear", function()
            Logic.SmartBuildBestTeam(true)
        end, Colors.Rainbow)
        CreateActionButton(eqContent, "Smart Equip Best Gear Now", function()
            Logic.SmartEquipGear(true)
        end, Colors.Success)
        CreateActionButton(eqContent, "Equip Best Pet + Fuse Dupes Now", function()
            Logic.SmartFuseDuplicatePets(true)
            Logic.SmartEquipBestPet(true)
        end, Colors.Electric)

        -- #3 LEFT: Passive AFK & Token Shop
        local _, afkContent = CreateSectionCard(" Passive AFK & Shop", 3, Colors.Success)
        BindToggle(afkContent, "Auto Claim All (Rewards/Guild/Free)", "autoClaim")
        BindToggle(afkContent, "Auto Tavern (Collect & Resend)", "autoTavern")
        BindToggle(afkContent, "Auto Open World Boss / Guild Bags", "autoOpenBags")
        BindToggle(afkContent, "Auto Hatch Pet & Beast Eggs", "autoHatchEggs")
        CreateSlider(afkContent, "Claim Interval", 10, 60, "claimDelay", "s")
        CreateSubHeader(afkContent, "Token Shop")
        CreateMultiSelect(afkContent, "Auto Buy Items", Data.TOKEN_SHOP_OPTIONS, "tokenShopItems")
        BindToggle(afkContent, "Auto Buy Selected Shop Items", "autoTokenShop")
        CreateActionButton(afkContent, "Run All AFK Tasks Now", function()
            Logic.RunAllAfkTasks()
        end, Colors.Gold)

        -- #4 RIGHT: Smart Ramen Kitchen
        local _, ramenContent = CreateSectionCard(" Smart Ramen Kitchen", 4, Colors.Warning)
        if States.selectedMealOpt == "" then
            local mOpts = Logic.GetMealOptions()
            if mOpts and mOpts[1] then States.selectedMealOpt = mOpts[1] end
        end
        CreateDynamicDropdown(ramenContent, "Meal (Cookable First)", function()
            return Logic.GetMealOptions()
        end, "selectedMealOpt")
        CreateSlider(ramenContent, "Cook Amount", 1, 10, "cookAmount")
        CreateActionButton(ramenContent, "Cook & Eat Best Meal", function()
            Logic.CookBestAvailableMeal()
        end, Colors.Success)
        CreateActionButton(ramenContent, "Cook & Eat Selected Meal", function()
            Logic.CookSelectedMeal()
        end, Colors.Warning)

        SpawnLiveUpdater(lvLbl, 2.0, function()
            local d = Logic.GetPlayerData()
            if d then
                lvLbl.Text = string.format("Lv %d | Wave %d", tonumber(d.level) or 1, tonumber(d.best) or 0)
                resLbl.Text = string.format("%s | %s Ore", Logic.FormatNum(d.gems), Logic.FormatNum(d.ore))
                local wb = tonumber(d.wbBags) or 0
                local gb = tonumber(d.lootBags) or 0
                local pe = tonumber(d.petEggs) or 0
                local be = tonumber(d.beastEggs) or 0
                bagsLbl.Text = string.format("%d Bag | %dP / %dB", wb + gb, pe, be)
            end
            local freeReady, freeTxt = Logic.GetFreeRollStatus()
            freeLbl.Text = freeTxt
            freeLbl.TextColor3 = freeReady and Colors.Success or Colors.TextMuted
            tavLbl.Text = Logic.GetTavernSummary()
        end)
    end)

    -- ====================== PAGE 4: SETTINGS (2 BALANCED SECTIONS: 1 LEFT / 1 RIGHT) ======================
    ctx.registerPage("Settings", function()
        -- #1 LEFT: General & Protection
        local _, sysContent = CreateSectionCard(" General & Protection", 1, Colors.Accent)
        BindToggle(sysContent, "Anti-AFK (Prevent 20m Kick)", "antiAfk")
        BindToggle(sysContent, "Show Notifications", "showNotifications")
        BindToggle(sysContent, "Minimize to Tray (close button)", "minimizeToTray")

        -- #2 RIGHT: Performance & Utilities
        local _, perfContent = CreateSectionCard(" Performance & Utilities", 2, Colors.Warning)
        CreateInfoText(perfContent, "AFK Protection Info",
            "- Anti-AFK mencegah kick idle 20 menit & rejoin paksa 18 menit agar hub tetap aktif.\n" ..
            "- Ultra Low Graphics bersifat satu arah (relog untuk normal kembali).",
            Colors.TextSecondary)
        CreateActionButton(perfContent, "Resync With Server", function()
            Logic.Resync()
        end, Colors.Electric)

        if ctx.UltraLow then
            CreateActionButton(perfContent, "Enable Ultra Low Graphics", function()
                ctx.UltraLow.Apply()
            end, Colors.Warning)
        end
    end)

    return ctx
end
