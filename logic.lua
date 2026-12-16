-- ======================================================================
-- Miracle Hub — logic.lua  [ANIME PIXEL LEGENDS v2]
-- Event-driven battle tracker, unlock-aware smart automation, QoL tools.
-- ======================================================================

return function(ctx)
    local Colors            = ctx.Colors
    local States            = ctx.States
    local Data              = ctx.Data
    local player            = ctx.player
    local UserInputService  = ctx.UserInputService
    local ReplicatedStorage = ctx.ReplicatedStorage
    local SESSION           = ctx.SESSION

    local Notify        = ctx.UI.Notify
    local RemotesFolder = ctx.RemotesFolder or ReplicatedStorage:FindFirstChild("Remotes")

    local Logic = {}

    -- ====================== SAFE MODULE & REMOTE HELPERS ======================
    local function GetRemote(name)
        if not RemotesFolder then
            RemotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
        end
        if not RemotesFolder then return nil end
        return RemotesFolder:FindFirstChild(name)
    end

    local function SafeFire(remoteName, ...)
        local r = GetRemote(remoteName)
        if not r or not r:IsA("RemoteEvent") then return false end
        local args = { ... }
        local ok = pcall(function()
            r:FireServer(table.unpack(args))
        end)
        return ok
    end

    local function SafeInvoke(remoteName, ...)
        local r = GetRemote(remoteName)
        if not r or not r:IsA("RemoteFunction") then return false, nil end
        local args = { ... }
        local ok, res = pcall(function()
            return r:InvokeServer(table.unpack(args))
        end)
        return ok, res
    end

    local function SafeRequire(folder, name)
        if not folder then return nil end
        local m = folder:FindFirstChild(name)
        if not m or not m:IsA("ModuleScript") then return nil end
        local ok, res = pcall(require, m)
        return ok and res or nil
    end

    local ClientFolder = ReplicatedStorage:FindFirstChild("Client")
    local SharedFolder = ReplicatedStorage:FindFirstChild("Shared")

    local FieldModule      = SafeRequire(ClientFolder, "Field")
    local PlayerDataModule = SafeRequire(ClientFolder, "PlayerData")
    local BannerUIModule   = SafeRequire(ClientFolder, "BannerUI")
    local StoryUIModule    = SafeRequire(ClientFolder, "StoryUI")

    local ServerClock = SafeRequire(SharedFolder, "ServerClock")
    local StoryMod    = SafeRequire(SharedFolder, "Story")
    local DefsMod     = SafeRequire(SharedFolder, "Defs")
    local WorldBossM  = SafeRequire(SharedFolder, "WorldBoss")
    local BossRushM   = SafeRequire(SharedFolder, "BossRush")
    local ElemRushM   = SafeRequire(SharedFolder, "ElemRush")
    local RamenMod    = SafeRequire(SharedFolder, "Ramen")
    local TavernMod   = SafeRequire(SharedFolder, "Tavern")
    local PetsMod     = SafeRequire(SharedFolder, "Pets")
    local EquipMod    = SafeRequire(SharedFolder, "Equip")
    local MetaMod     = SafeRequire(SharedFolder, "Meta")
    local DuelMod     = SafeRequire(SharedFolder, "Duel")

    -- Registry of toggle setVisual callbacks so logic can cleanly sync UI when auto-stopping
    ctx._toggleVisuals = ctx._toggleVisuals or {}
    local function AutoStopState(stateKey, title, msg, color)
        States[stateKey] = false
        local setter = ctx._toggleVisuals and ctx._toggleVisuals[stateKey]
        if type(setter) == "function" then
            pcall(setter, false)
        end
        if title and msg then
            Notify(title, msg, color or Colors.Warning, 4.5)
        end
    end

    local function ServerNow()
        if ServerClock and ServerClock.Now then
            local ok, v = pcall(ServerClock.Now)
            if ok and type(v) == "number" then return v end
        end
        return os.time()
    end

    function Logic.FormatTime(sec)
        sec = math.max(0, math.floor(tonumber(sec) or 0))
        if sec >= 3600 then
            local h = math.floor(sec / 3600)
            local m = math.floor((sec % 3600) / 60)
            return string.format("%dh %02dm", h, m)
        elseif sec >= 60 then
            local m = math.floor(sec / 60)
            local s = sec % 60
            return string.format("%dm %02ds", m, s)
        else
            return string.format("%ds", sec)
        end
    end

    function Logic.GetPlayerData()
        if not PlayerDataModule then return nil end
        local ok, data = pcall(function()
            return PlayerDataModule.Get and PlayerDataModule.Get() or nil
        end)
        return ok and data or nil
    end

    -- ====================== EVENT-DRIVEN BATTLE TRACKER ======================
    Logic.BattleState = {
        mode         = "infinite",
        state        = "fight",
        lastStateAt  = os.clock(),
        lastEndedAt  = 0,
        lastDodgeKey = nil,
    }

    local END_EVENTS = {
        storyend    = "story",
        rushend     = "bossrush",
        erushend    = "elemrush",
        arenaend    = "arena",
        arenaresult = "arena",
        gbossend    = "gboss",
        dgend       = "dungeon",
        duelend     = "duel",
        raidend     = "raid",
    }

    local battleRemote = GetRemote("Battle")
    if battleRemote and battleRemote:IsA("RemoteEvent") then
        local conn
        conn = battleRemote.OnClientEvent:Connect(function(ev, payload)
            if _G._MiracleHubSession ~= SESSION then
                if conn then conn:Disconnect() end
                return
            end
            if ev == "state" and type(payload) == "table" then
                local mode = "infinite"
                if payload.dg then mode = "dungeon"
                elseif payload.erush then mode = "elemrush"
                elseif payload.raid then mode = "raid"
                elseif payload.duel then mode = "duel"
                elseif payload.gboss then mode = "gboss"
                elseif payload.arena then mode = "arena"
                elseif payload.rush then mode = "bossrush"
                elseif payload.story then mode = "story"
                elseif payload.wb then mode = "worldboss"
                end

                Logic.BattleState.mode = mode
                Logic.BattleState.state = payload.state or "fight"
                Logic.BattleState.lastStateAt = os.clock()

                -- Dungeon Auto Perfect Dodge
                if mode == "dungeon" and States.autoDungeonDodge and type(payload.dg) == "table" then
                    local def = payload.dg.def
                    if type(def) == "table" and type(def.who) == "table" then
                        local uid = player and player.UserId or 0
                        if table.find(def.who, uid) or table.find(def.who, 0) then
                            if def.k ~= Logic.BattleState.lastDodgeKey then
                                Logic.BattleState.lastDodgeKey = def.k
                                local lead = tonumber(def.lead) or 0.12
                                local aim = tonumber(def.zone) or 0.6
                                task.spawn(function()
                                    task.wait(math.max(0.05, lead + 0.08))
                                    if _G._MiracleHubSession ~= SESSION or not States.autoDungeonDodge then return end
                                    SafeInvoke("Dungeon", "act", { a = "dodge", aim = aim })
                                end)
                            end
                        end
                    end
                end
            elseif END_EVENTS[ev] then
                -- Real mode completion event (NOT per-wave `cleared`!)
                Logic.BattleState.state = "ended"
                Logic.BattleState.lastEndedAt = os.clock()
                if ev == "storyend" and type(payload) == "table" and States.autoStory then
                    if payload.win == false then
                        Notify("Auto Story", "Defeated on current stage — retrying...", Colors.Warning, 3)
                    end
                end
                if ev == "arenaresult" or ev == "arenaend" or ev == "duelend" then
                    Logic.BattleState.mode = "infinite"
                end
            elseif ev == "worldboss" and type(payload) == "table" and payload.ended then
                Logic.BattleState.mode = "infinite"
                Logic.BattleState.state = "ended"
                Logic.BattleState.lastEndedAt = os.clock()
            elseif ev == "rvoffer" then
                if States.autoInstantRetry then
                    task.spawn(function()
                        task.wait(0.25)
                        if _G._MiracleHubSession ~= SESSION or not States.autoInstantRetry then return end
                        local d = Logic.GetPlayerData()
                        if States.retryMode == "Use Revive Token First" and d and (d.reviveTokens or 0) > 0 then
                            local ok, res = SafeInvoke("Revive", "token")
                            if ok and type(res) == "table" and res.ok then
                                Notify("Auto Revive", "Used Revive Token!", Colors.Success, 3)
                                return
                            end
                        end
                        SafeInvoke("Revive", "again")
                    end)
                end
            end
        end)
    end

    function Logic.GetCurrentModeLabel()
        local m = Logic.BattleState.mode or "infinite"
        if m == "infinite" and StoryUIModule and StoryUIModule.InStory then
            local ok, inS = pcall(StoryUIModule.InStory)
            if ok and inS then m = "story" end
        end
        local labels = {
            infinite  = "Infinite Wave",
            story     = "Story Stage",
            bossrush  = "Boss Rush",
            elemrush  = "Elemental Rush",
            raid      = "Raid",
            worldboss = "World Boss",
            arena     = "Arena PvP",
            dungeon   = "Dungeon",
            duel      = "Duel",
            gboss     = "Guild Boss",
        }
        local st = Logic.BattleState.state == "ended" and " (Finished)" or ""
        return (labels[m] or m) .. st
    end

    -- Can we start `desiredMode` right now?
    -- Never interrupt an in-progress multi-wave Story / Boss fight!
    function Logic.CanEnterMode(desiredMode)
        -- Give PlayerData 0.8s after a mode ends so star/unlock patches arrive before picking next stage
        if Logic.BattleState.lastEndedAt > 0 and (os.clock() - Logic.BattleState.lastEndedAt) < 0.8 then
            return false
        end

        local cur = Logic.BattleState.mode or "infinite"
        -- Sync with StoryUI.InStory() in case hub was injected mid-story before a `state` event fired
        if cur == "infinite" and StoryUIModule and StoryUIModule.InStory then
            local ok, inS = pcall(StoryUIModule.InStory)
            if ok and inS then
                cur = "story"
                Logic.BattleState.mode = "story"
                Logic.BattleState.state = "fight"
            end
        end

        if cur == "infinite" then
            return true
        end
        if cur == desiredMode then
            return Logic.BattleState.state == "ended" or Logic.BattleState.state == "result"
        end
        -- Different special mode active: only enter once it has officially ended
        return Logic.BattleState.state == "ended" or Logic.BattleState.state == "result"
    end

    -- ====================== SMART STORY HELPERS (UNLOCK-AWARE) ======================
    function Logic.ParseDiffId(diffStr)
        local s = tostring(diffStr or States.selectedDiff or "Normal")
        local clean = s:match("^([A-Za-z]+)") or "Normal"
        return Data.DIFF_ID[clean] or 1, clean
    end

    function Logic.GetDifficultyOptions()
        local d = Logic.GetPlayerData()
        local out = {}
        for _, name in ipairs(Data.DIFFICULTIES) do
            local id = Data.DIFF_ID[name]
            local unlocked = (id == 1)
            if d and StoryMod and StoryMod.DiffUnlocked then
                local ok, u = pcall(StoryMod.DiffUnlocked, d, id)
                if ok then unlocked = (u == true) end
            end
            table.insert(out, name .. (unlocked and " [UNLOCKED]" or " [LOCKED]"))
        end
        return out
    end

    function Logic.FormatStageLabel(stageNum, diffId, d)
        if not StoryMod or not StoryMod.Stages then
            local ch = math.floor((stageNum - 1) / 5) + 1
            local st = ((stageNum - 1) % 5) + 1
            return string.format("%d-%d", ch, st)
        end
        local info = StoryMod.Stages[stageNum]
        local ch = info and info.chapter or (math.floor((stageNum - 1) / 5) + 1)
        local st = info and info.index or (((stageNum - 1) % 5) + 1)
        local stName = info and info.name or ("Stage " .. st)
        local stars = 0
        if d and StoryMod.Prog then
            local ok, prog = pcall(StoryMod.Prog, d, diffId)
            if ok and type(prog) == "table" then
                stars = tonumber(prog[stageNum]) or 0
            end
        end
        local tag = (st == 5) and " [BOSS]" or ""
        return string.format("%d-%d: %s%s (%d*)", ch, st, stName, tag, stars)
    end

    function Logic.GetStageOptions()
        local d = Logic.GetPlayerData()
        local diffId, diffName = Logic.ParseDiffId(States.selectedDiff)
        if not d or not StoryMod or not StoryMod.Stages then
            return { "1-1: LANTERN PATH (0*)" }
        end

        local diffOk = true
        if StoryMod.DiffUnlocked then
            local ok, u = pcall(StoryMod.DiffUnlocked, d, diffId)
            if ok then diffOk = (u == true) end
        end
        if not diffOk then
            local reqText = "Locked"
            if StoryMod.UnlockText then
                local ok, txt = pcall(StoryMod.UnlockText, diffId)
                if ok and txt then reqText = tostring(txt) end
            end
            return { "[LOCKED] " .. diffName .. " (" .. reqText .. ")" }
        end

        local prog = StoryMod.Prog and StoryMod.Prog(d, diffId) or {}
        local options = {}
        local firstLocked = nil
        for i = 1, #StoryMod.Stages do
            local unlocked = StoryMod.Unlocked and StoryMod.Unlocked(prog, i) or (i == 1)
            if unlocked then
                local label = Logic.FormatStageLabel(i, diffId, d)
                if (tonumber(prog[i]) or 0) == 0 then
                    label = label .. " [NEW]"
                end
                table.insert(options, label)
            elseif not firstLocked then
                firstLocked = i
            end
        end
        if firstLocked then
            local info = StoryMod.Stages[firstLocked]
            local ch = info and info.chapter or (math.floor((firstLocked - 1) / 5) + 1)
            local st = info and info.index or (((firstLocked - 1) % 5) + 1)
            table.insert(options, string.format("[LOCKED] %d-%d: %s", ch, st, info and info.name or "Locked"))
        end
        if #options == 0 then
            table.insert(options, "1-1: LANTERN PATH (0*)")
        end
        return options
    end

    function Logic.ParseStageNumber(optStr)
        if type(optStr) ~= "string" or optStr == "" then return nil end
        if optStr:sub(1, 8) == "[LOCKED]" then return nil end
        local ch, st = optStr:match("^(%d+)%-(%d+)")
        ch, st = tonumber(ch), tonumber(st)
        if not ch or not st then return nil end
        return (ch - 1) * 5 + st, ch, st
    end

    function Logic.GetStoryProgressSummary()
        local d = Logic.GetPlayerData()
        if not d or not StoryMod or not StoryMod.Stages then return "N/A" end
        local diffId, diffName = Logic.ParseDiffId(States.selectedDiff)
        if StoryMod.DiffUnlocked and not StoryMod.DiffUnlocked(d, diffId) then
            local req = StoryMod.UnlockText and StoryMod.UnlockText(diffId) or "Locked"
            return diffName .. ": LOCKED (" .. tostring(req) .. ")"
        end
        local prog = StoryMod.Prog(d, diffId) or {}
        local cleared, total = 0, #StoryMod.Stages
        for i = 1, total do
            if (tonumber(prog[i]) or 0) > 0 then cleared += 1 end
        end
        return string.format("%s: %d/%d Cleared", diffName, cleared, total)
    end

    function Logic.ResolveTargetStoryStage()
        local d = Logic.GetPlayerData()
        if not d or not StoryMod or not StoryMod.Stages then
            return nil, nil, "PlayerData not ready yet."
        end
        local diffId, diffName = Logic.ParseDiffId(States.selectedDiff)

        if StoryMod.DiffUnlocked and not StoryMod.DiffUnlocked(d, diffId) then
            local req = StoryMod.UnlockText and StoryMod.UnlockText(diffId) or ("Unlock " .. diffName .. " first")
            return nil, nil, diffName .. " is locked! Requirement: " .. tostring(req)
        end

        local prog = StoryMod.Prog(d, diffId) or {}
        local total = #StoryMod.Stages
        local mode = States.storyMode or "Auto Push Next Unclear"

        if mode == "Auto Push Next Unclear" then
            -- First priority: unlocked stage with 0 stars (never cleared yet)
            for i = 1, total do
                if StoryMod.Unlocked(prog, i) and (tonumber(prog[i]) or 0) == 0 then
                    return i, diffId, nil
                end
            end
            -- Second priority: unlocked stage with < 3 stars
            for i = 1, total do
                if StoryMod.Unlocked(prog, i) and (tonumber(prog[i]) or 0) < 3 then
                    return i, diffId, nil
                end
            end
            return nil, nil, "All " .. total .. " stages in " .. diffName .. " are already 3-starred!"
        elseif mode == "Farm Highest Unlocked Boss" then
            for i = total, 5, -5 do
                if StoryMod.Unlocked(prog, i) then
                    return i, diffId, nil
                end
            end
            return nil, nil, "No Boss stage (X-5) unlocked yet in " .. diffName .. ". Use 'Auto Push Next Unclear' first!"
        else
            -- Farm Selected Stage
            local stageNum = Logic.ParseStageNumber(States.selectedStageOpt)
            if not stageNum then
                return nil, nil, "Select an UNLOCKED stage from the Stage dropdown first!"
            end
            if not StoryMod.Unlocked(prog, stageNum) then
                local lockTxt = StoryMod.StageLockText and StoryMod.StageLockText(stageNum, diffId) or "Stage is still locked!"
                return nil, nil, tostring(lockTxt)
            end
            return stageNum, diffId, nil
        end
    end

    function Logic.GetTargetStoryInfoText()
        local stageNum, diffId, err = Logic.ResolveTargetStoryStage()
        if not stageNum then
            return "Blocked: " .. tostring(err)
        end
        local info = StoryMod and StoryMod.Stages and StoryMod.Stages[stageNum]
        local ch = info and info.chapter or (math.floor((stageNum - 1) / 5) + 1)
        local st = info and info.index or (((stageNum - 1) % 5) + 1)
        local ore = StoryMod and StoryMod.OreFor and StoryMod.OreFor(stageNum, diffId) or 0
        local frags = StoryMod and StoryMod.FragsFor and StoryMod.FragsFor(stageNum, false, diffId) or 0
        local tag = (st == 5) and " BOSS" or ""
        return string.format("%d-%d%s | +%d Ore +%d Frag", ch, st, tag, ore, frags)
    end

    function Logic.StartStoryResolved(silentIfOk)
        local stageNum, diffId, err = Logic.ResolveTargetStoryStage()
        if not stageNum then
            Notify("Story", tostring(err), Colors.Warning, 4.5)
            return false, err
        end
        local ok, res = SafeInvoke("Story", "start", stageNum, diffId)
        if ok and type(res) == "table" then
            if res.ok then
                Logic.BattleState.mode = "story"
                Logic.BattleState.state = "fight"
                Logic.BattleState.lastStateAt = os.clock()
                if not silentIfOk then
                    local d = Logic.GetPlayerData()
                    Notify("Story", "Started " .. Logic.FormatStageLabel(stageNum, diffId, d), Colors.Success, 2.5)
                end
                return true, res
            elseif res.msg then
                Notify("Story", tostring(res.msg), Colors.Warning, 4)
                return false, res.msg
            end
        end
        return false, "Server did not respond"
    end

    function Logic.StartChapterSpeedrun()
        local stageNum, diffId, err = Logic.ResolveTargetStoryStage()
        if not stageNum then
            Notify("Speedrun", tostring(err), Colors.Warning, 4.5)
            return false
        end
        local chIdx = math.floor((stageNum - 1) / 5) + 1
        local startStage = (chIdx - 1) * 5 + 1
        local ok, res = SafeInvoke("Story", "run", startStage, diffId)
        if ok and type(res) == "table" then
            if res.ok then
                Notify("Speedrun", "Started Chapter " .. chIdx .. " speedrun!", Colors.Success, 3)
                return true
            elseif res.msg then
                Notify("Speedrun", tostring(res.msg), Colors.Warning, 4)
            end
        end
        return false
    end

    -- ====================== STATUS-AWARE BOSSES, ARENA & DUNGEON ======================
    function Logic.GetWorldBossStatus()
        local now = ServerNow()
        if not WorldBossM or not WorldBossM.Up then
            return { up = false, text = "Unknown" }
        end
        local up = false
        local nextIn, leavesIn = 0, 0
        pcall(function()
            up = WorldBossM.Up(now) == true
            if up and WorldBossM.LeavesIn then
                leavesIn = WorldBossM.LeavesIn(now) or 0
            elseif WorldBossM.NextIn then
                nextIn = WorldBossM.NextIn(now) or 0
            end
        end)
        if up then
            return { up = true, leavesIn = leavesIn, text = "ACTIVE! Leaves in " .. Logic.FormatTime(leavesIn) }
        else
            return { up = false, nextIn = nextIn, text = "Closed (Opens in " .. Logic.FormatTime(nextIn) .. ")" }
        end
    end

    function Logic.FightWorldBoss(silentClosed)
        local st = Logic.GetWorldBossStatus()
        if not st.up then
            if not silentClosed then
                Notify("World Boss", "World Boss is currently closed. " .. st.text, Colors.Warning, 4)
            end
            return false, "closed"
        end
        local ok, res = SafeInvoke("WorldBoss", "fight")
        if ok and type(res) == "table" then
            if res.ok then
                Logic.BattleState.mode = "worldboss"
                Logic.BattleState.state = "fight"
                Logic.BattleState.lastStateAt = os.clock()
                Notify("World Boss", "Joined World Boss fight!", Colors.Success, 3)
                return true
            elseif res.msg then
                Notify("World Boss", tostring(res.msg), Colors.Warning, 3.5)
                return false, res.msg
            end
        end
        return false, "failed"
    end

    function Logic.GetBossRushCooldown()
        local d = Logic.GetPlayerData()
        if not d or not BossRushM or not BossRushM.RestLeft then return 0 end
        local ok, rest = pcall(BossRushM.RestLeft, d, ServerNow())
        return (ok and tonumber(rest)) or 0
    end

    function Logic.StartBossRush(silentCd)
        local rest = Logic.GetBossRushCooldown()
        if rest > 0 then
            if not silentCd then
                Notify("Boss Rush", "On cooldown! Ready in " .. Logic.FormatTime(rest), Colors.Warning, 4)
            end
            return false, "cooldown"
        end
        local bossId = Data.BOSS_RUSH_ID[States.selectedBossRush] or "bj_sand"
        local ok, res = SafeInvoke("Rush", "start", bossId)
        if ok and type(res) == "table" then
            if res.ok then
                Logic.BattleState.mode = "bossrush"
                Logic.BattleState.state = "fight"
                Logic.BattleState.lastStateAt = os.clock()
                Notify("Boss Rush", "Started " .. States.selectedBossRush, Colors.Success, 2.5)
                return true
            elseif res.msg then
                Notify("Boss Rush", tostring(res.msg), Colors.Warning, 3.5)
                return false, res.msg
            end
        end
        return false, "failed"
    end

    function Logic.GetElemRushStatus()
        local d = Logic.GetPlayerData()
        local winsLeft = 0
        if d and ElemRushM and ElemRushM.WinsLeft then
            local ok, w = pcall(ElemRushM.WinsLeft, d, ServerNow())
            if ok then winsLeft = tonumber(w) or 0 end
        end
        local keys = d and tonumber(d.elemKeys) or 0
        return winsLeft, keys
    end

    function Logic.StartElemRush()
        local winsLeft = Logic.GetElemRushStatus()
        if winsLeft <= 0 then
            Notify("Elemental Rush", "Daily limit reached (0/3 wins left today).", Colors.Warning, 4)
            return false, "limit"
        end
        local bossId = Data.ELEM_RUSH_ID[States.selectedElemRush] or "er_puck"
        local ok, res = SafeInvoke("Elem", "start", bossId)
        if ok and type(res) == "table" then
            if res.ok then
                Logic.BattleState.mode = "elemrush"
                Logic.BattleState.state = "fight"
                Logic.BattleState.lastStateAt = os.clock()
                Notify("Elemental Rush", "Started " .. States.selectedElemRush, Colors.Success, 2.5)
                return true
            elseif res.msg then
                Notify("Elemental Rush", tostring(res.msg), Colors.Warning, 4)
                return false, res.msg
            end
        end
        return false, "failed"
    end

    function Logic.StartRaid()
        local ok, res = SafeInvoke("Raid", "start")
        if ok and type(res) == "table" then
            if res.ok then
                Logic.BattleState.mode = "raid"
                Logic.BattleState.state = "fight"
                Logic.BattleState.lastStateAt = os.clock()
                Notify("Raid", "Raid started!", Colors.Success, 2.5)
                return true
            elseif res.msg then
                Notify("Raid", tostring(res.msg), Colors.Warning, 4)
                return false, res.msg
            end
        end
        return false, "failed"
    end

    -- Arena PvP (Smart Weakest Target)
    function Logic.HasPvpTeam()
        local d = Logic.GetPlayerData()
        if not d or not DuelMod or not DuelMod.Team then return true end
        local ok, team = pcall(DuelMod.Team, d)
        return ok and type(team) == "table" and #team > 0
    end

    function Logic.FightWeakestArena()
        if not Logic.HasPvpTeam() then
            local slot = DefsMod and DefsMod.PvpSlot or 5
            Notify("Arena PvP", "Set a PvP team first (Team Slot " .. tostring(slot) .. ")!", Colors.Warning, 4.5)
            return false, "no_team"
        end
        local ok, listRes = SafeInvoke("Arena", "find")
        if not ok or type(listRes) ~= "table" or not listRes.ok then
            Notify("Arena PvP", tostring(listRes and listRes.msg or "Could not fetch Arena opponents."), Colors.Warning, 3.5)
            return false, "fetch_failed"
        end
        if (tonumber(listRes.left) or 0) <= 0 then
            Notify("Arena PvP", "No Arena fights left today!", Colors.Warning, 4)
            return false, "no_fights"
        end
        local list = listRes.list or {}
        if #list == 0 then
            Notify("Arena PvP", "No opponents found right now.", Colors.Warning, 3)
            return false, "empty"
        end

        local weakest = list[1]
        local weakestScore = tonumber(weakest.power) or tonumber(weakest.rating) or math.huge
        for i = 2, #list do
            local opp = list[i]
            local score = tonumber(opp.power) or tonumber(opp.rating) or math.huge
            if score < weakestScore then
                weakest = opp
                weakestScore = score
            end
        end

        local fOk, fRes = SafeInvoke("Arena", "fight", weakest.userId)
        if fOk and type(fRes) == "table" and fRes.ok then
            Logic.BattleState.mode = "arena"
            Logic.BattleState.state = "fight"
            Logic.BattleState.lastStateAt = os.clock()
            Notify("Arena PvP", "Fighting " .. tostring(weakest.name or "Opponent") .. " (Left: " .. tostring((listRes.left or 1) - 1) .. ")", Colors.Success, 3)
            return true
        else
            Notify("Arena PvP", tostring(fRes and fRes.msg or "Could not start Arena fight."), Colors.Warning, 3.5)
            return false, "fight_failed"
        end
    end

    function Logic.StartSoloDungeon()
        local ok, res = SafeInvoke("Dungeon", "solo", nil)
        if ok and type(res) == "table" then
            if res.ok then
                Notify("Dungeon", "Entered Solo Dungeon!", Colors.Success, 3)
                return true
            elseif res.msg then
                Notify("Dungeon", tostring(res.msg), Colors.Warning, 4)
            end
        end
        return false
    end

    -- ====================== PROGRESSION: SUMMON, CLAIM, TAVERN, BAGS, EGGS, RAMEN ======================
    function Logic.GetFreeRollStatus()
        local d = Logic.GetPlayerData()
        if not d then return false, "Unknown" end
        local every = (DefsMod and DefsMod.FreeEvery) or 86400
        local last = tonumber(d.freeAt) or 0
        local left = (last + every) - ServerNow()
        if left <= 0 then
            return true, "READY!"
        end
        return false, "In " .. Logic.FormatTime(left)
    end

    function Logic.RollBanner(amountOverride, freeMode)
        local amount = tonumber(amountOverride or States.selectedRollAmount) or 10
        local bannerId = Data.BANNER_ID[States.selectedBanner]
        local featured, tierId = nil, nil

        if freeMode then
            local ready, txt = Logic.GetFreeRollStatus()
            if not ready then
                Notify("Free Roll", "Not ready yet (" .. txt .. ")", Colors.Warning, 3.5)
                return false, nil
            end
        end

        if bannerId == nil and BannerUIModule then
            pcall(function()
                if BannerUIModule.FeaturedNow then featured = BannerUIModule.FeaturedNow() end
            end)
        end
        if not freeMode and BannerUIModule then
            pcall(function()
                if BannerUIModule.TierId then tierId = BannerUIModule.TierId() end
            end)
        end

        local arg3 = freeMode and "free" or nil
        local ok, res = SafeInvoke("Roll", amount, bannerId, arg3, featured, tierId)
        if ok and type(res) == "table" then
            if res.ok then
                if freeMode then
                    Notify("Summon", "Claimed Daily Free 10x Roll!", Colors.Success, 3.5)
                end
            elseif res.msg then
                Notify("Summon", tostring(res.msg), Colors.Warning, 3.5)
            end
        end
        return ok, res
    end

    function Logic.ClaimAllRewards(showFeedback)
        local claimedAny = false
        for _, kind in ipairs({ "all", "daily", "group", "bonus" }) do
            local ok, res = SafeInvoke("Claim", kind)
            if ok and type(res) == "table" and res.ok then
                claimedAny = true
            end
        end
        if showFeedback then
            if claimedAny then
                Notify("Claim", "Claimed available rewards!", Colors.Success, 3)
            else
                Notify("Claim", "Nothing new to claim right now.", Colors.TextMuted, 2.5)
            end
        end
        return claimedAny
    end

    -- Auto Tavern (Collect finished & Send idle parties)
    function Logic.GetTavernSummary()
        local d = Logic.GetPlayerData()
        if not d or not TavernMod then return "N/A" end
        local now = ServerNow()
        local slots = TavernMod.SlotCount and TavernMod.SlotCount(d) or 3
        local runs = TavernMod.Runs and TavernMod.Runs(d, now) or {}
        local ready = 0
        for _, r in ipairs(runs) do
            if (r.left or 0) <= 0 then ready += 1 end
        end
        return string.format("%d/%d Active | %d Ready", #runs, slots, ready)
    end

    function Logic.RunTavernCycle(showFeedback)
        local d = Logic.GetPlayerData()
        if not d or not TavernMod then return 0, 0 end
        local now = ServerNow()
        local collected, sent = 0, 0

        -- 1. Collect finished runs
        local runs = TavernMod.Runs and TavernMod.Runs(d, now) or {}
        for _, entry in ipairs(runs) do
            if (entry.left or 0) <= 0 then
                local ok, res = SafeInvoke("Tavern", "collect", entry.slot)
                if not (ok and type(res) == "table" and res.ok) then
                    ok, res = SafeInvoke("Tavern", "collect", entry.i)
                end
                if ok and type(res) == "table" and res.ok then
                    collected += 1
                end
                task.wait(0.2)
            end
        end

        -- Refresh data & check free slots
        d = Logic.GetPlayerData() or d
        local maxSlots = TavernMod.SlotCount and TavernMod.SlotCount(d) or 3
        runs = TavernMod.Runs and TavernMod.Runs(d, now) or {}
        local freeSlots = maxSlots - #runs
        if freeSlots > 0 and TavernMod.Board then
            local board = TavernMod.Board(d, now) or {}
            local _, _, took = TavernMod.Today(d, now)
            took = type(took) == "table" and took or {}

            -- Build list of idle owned fighters (not currently away)
            local teamSet = {}
            for _, fk in ipairs(d.team or {}) do teamSet[fk] = true end
            local idleFighters = {}
            for fk, owned in pairs(d.owned or {}) do
                if owned then
                    local away = TavernMod.IsAway and TavernMod.IsAway(d, fk, now) or false
                    if not away then
                        table.insert(idleFighters, { key = fk, inTeam = teamSet[fk] == true })
                    end
                end
            end
            -- Prefer bench fighters first so main team stays untouched if needed
            table.sort(idleFighters, function(a, b)
                if a.inTeam ~= b.inTeam then return not a.inTeam end
                return a.key < b.key
            end)

            local usedInCycle = {}
            for _, mission in ipairs(board) do
                if freeSlots <= 0 then break end
                local mIdx = mission.idx
                local alreadyTook = took[mIdx] or took[tostring(mIdx)]
                if not alreadyTook then
                    local need = tonumber(mission.size) or 1
                    local party = {}
                    -- First pick fighters matching mission reqs if any
                    if type(mission.reqs) == "table" and #mission.reqs > 0 and TavernMod.Fits then
                        for _, req in ipairs(mission.reqs) do
                            local reqCount = tonumber(req.n) or 1
                            local got = 0
                            for _, f in ipairs(idleFighters) do
                                if got >= reqCount or #party >= need then break end
                                if not usedInCycle[f.key] and not table.find(party, f.key) then
                                    local okF, fits = pcall(TavernMod.Fits, f.key, req)
                                    if okF and fits then
                                        table.insert(party, f.key)
                                        got += 1
                                    end
                                end
                            end
                        end
                    end
                    -- Fill remaining party slots
                    for _, f in ipairs(idleFighters) do
                        if #party >= need then break end
                        if not usedInCycle[f.key] and not table.find(party, f.key) then
                            table.insert(party, f.key)
                        end
                    end

                    if #party >= need then
                        local ok, res = SafeInvoke("Tavern", "send", mIdx, party)
                        if ok and type(res) == "table" and res.ok then
                            sent += 1
                            freeSlots -= 1
                            for _, fk in ipairs(party) do usedInCycle[fk] = true end
                        end
                        task.wait(0.25)
                    end
                end
            end
        end

        if showFeedback then
            if collected > 0 or sent > 0 then
                Notify("Tavern", string.format("Collected %d, Sent %d expedition(s)!", collected, sent), Colors.Success, 3.5)
            else
                Notify("Tavern", "All slots busy or no ready expeditions right now.", Colors.TextMuted, 3)
            end
        end
        return collected, sent
    end

    -- Loot Bags & Pet Eggs
    function Logic.OpenAllBags(showFeedback)
        local d = Logic.GetPlayerData()
        if not d then return 0 end
        local opened = 0
        local wb = tonumber(d.wbBags) or 0
        for _ = 1, math.min(wb, 25) do
            local ok, res = SafeInvoke("WorldBoss", "openbag")
            if ok and type(res) == "table" and res.ok then opened += 1 else break end
            task.wait(0.15)
        end
        local gb = tonumber(d.lootBags) or 0
        for _ = 1, math.min(gb, 25) do
            local ok, res = SafeInvoke("Guild", "openbag")
            if ok and type(res) == "table" and res.ok then opened += 1 else break end
            task.wait(0.15)
        end
        if showFeedback then
            if opened > 0 then
                Notify("Loot Bags", "Opened " .. opened .. " bag(s)!", Colors.Success, 3)
            else
                Notify("Loot Bags", "You have 0 World Boss / Guild bags.", Colors.TextMuted, 3)
            end
        end
        return opened
    end

    function Logic.HatchAvailableEggs(showFeedback)
        local d = Logic.GetPlayerData()
        if not d or not PetsMod then return 0 end
        local room = PetsMod.Room and PetsMod.Room(d) or 0
        if room <= 0 then
            if showFeedback then
                Notify("Pet Eggs", "Pet storage is full! Fuse or sell pets first.", Colors.Warning, 4)
            end
            return 0
        end
        local hatched = 0
        local maxBatch = PetsMod.HatchMany or 10
        local normalEggs = PetsMod.Eggs and PetsMod.Eggs(d, "egg") or (tonumber(d.petEggs) or 0)
        if normalEggs > 0 and room > 0 then
            local n = math.min(normalEggs, room, maxBatch)
            local ok, res = SafeInvoke("Pet", "hatch", n)
            if ok and type(res) == "table" and res.ok then
                hatched += n
                room -= n
            end
        end
        local beastEggs = PetsMod.Eggs and PetsMod.Eggs(d, "beast") or (tonumber(d.beastEggs) or 0)
        if beastEggs > 0 and room > 0 then
            local n = math.min(beastEggs, room, maxBatch)
            local ok, res = SafeInvoke("Pet", "beast", n)
            if ok and type(res) == "table" and res.ok then
                hatched += n
            end
        end
        if showFeedback then
            if hatched > 0 then
                Notify("Pet Eggs", "Hatched " .. hatched .. " egg(s)!", Colors.Success, 3)
            else
                Notify("Pet Eggs", "You have 0 Pet/Beast eggs right now.", Colors.TextMuted, 3)
            end
        end
        return hatched
    end

    -- Smart Ramen Kitchen
    function Logic.GetMealOptions()
        local d = Logic.GetPlayerData()
        if not RamenMod or not RamenMod.Meals then return { "[x0] Onigiri" } end
        local list = {}
        for idx, m in ipairs(RamenMod.Meals) do
            local maxC = 0
            if d and RamenMod.MaxCook then
                local ok, v = pcall(RamenMod.MaxCook, d, m.id)
                if ok then maxC = tonumber(v) or 0 end
            end
            table.insert(list, {
                idx = idx,
                id = m.id,
                maxC = maxC,
                label = string.format("[x%d] %s (%s)", maxC, m.name, m.text or ""),
            })
        end
        -- Sort: cookable highest-tier first, then uncookable
        table.sort(list, function(a, b)
            local aReady, bReady = a.maxC > 0, b.maxC > 0
            if aReady ~= bReady then return aReady end
            return a.idx > b.idx
        end)
        local out = {}
        for _, item in ipairs(list) do table.insert(out, item.label) end
        return out
    end

    function Logic.CookSelectedMeal()
        local d = Logic.GetPlayerData()
        if not RamenMod or not RamenMod.Meals then return false end
        local opt = tostring(States.selectedMealOpt or "")
        local targetMeal = nil
        for _, m in ipairs(RamenMod.Meals) do
            if opt:find(m.name, 1, true) then
                targetMeal = m
                break
            end
        end
        if not targetMeal then
            Notify("Ramen", "Pick a meal from the dropdown first!", Colors.Warning, 3.5)
            return false
        end
        local maxC = (d and RamenMod.MaxCook) and (RamenMod.MaxCook(d, targetMeal.id) or 0) or 0
        if maxC <= 0 then
            Notify("Ramen", "Not enough ingredients for " .. targetMeal.name .. "!", Colors.Warning, 4)
            return false
        end
        local amt = math.min(maxC, math.max(1, math.floor(tonumber(States.cookAmount) or 1)))
        local ok, res = SafeInvoke("Ramen", "cook", targetMeal.id, amt)
        if ok and type(res) == "table" and res.ok then
            Notify("Ramen", "Cooked " .. amt .. "x " .. targetMeal.name .. " (" .. tostring(targetMeal.text or "") .. ")", Colors.Success, 3.5)
            return true
        else
            Notify("Ramen", tostring(res and res.msg or "Could not cook meal."), Colors.Warning, 3.5)
            return false
        end
    end

    function Logic.CookBestAvailableMeal()
        local d = Logic.GetPlayerData()
        if not d or not RamenMod or not RamenMod.Meals then return false end
        for i = #RamenMod.Meals, 1, -1 do
            local m = RamenMod.Meals[i]
            local maxC = RamenMod.MaxCook and RamenMod.MaxCook(d, m.id) or 0
            if maxC > 0 then
                local amt = math.min(maxC, math.max(1, math.floor(tonumber(States.cookAmount) or 1)))
                local ok, res = SafeInvoke("Ramen", "cook", m.id, amt)
                if ok and type(res) == "table" and res.ok then
                    Notify("Ramen", "Cooked best available: " .. amt .. "x " .. m.name .. " (" .. tostring(m.text or "") .. ")", Colors.Success, 3.5)
                    return true
                end
            end
        end
        Notify("Ramen", "Not enough ingredients to cook any meal right now.", Colors.Warning, 3.5)
        return false
    end

    -- ====================== UTILITY: IN-GAME QOL, SALVAGE, GUILD ======================
    function Logic.SetMaxBattleSpeed()
        local d = Logic.GetPlayerData()
        local maxSpd = (d and DefsMod and DefsMod.MaxSpeed) and DefsMod.MaxSpeed(d) or 2
        SafeFire("Setting", "speed", maxSpd)
        Notify("Battle Speed", "Set battle speed to max (" .. tostring(maxSpd) .. "x)", Colors.Success, 2.5)
    end

    function Logic.ToggleInGameAuto()
        local d = Logic.GetPlayerData()
        local nextVal = not (d and d.auto == true)
        SafeFire("Setting", "auto", nextVal)
        Notify("Combat", "In-Game Auto: " .. (nextVal and "ON" or "OFF"), nextVal and Colors.Success or Colors.TextMuted, 2.5)
    end

    function Logic.ToggleInGameOpt(optName, displayLabel)
        local d = Logic.GetPlayerData()
        local cur = d and type(d.opts) == "table" and d.opts[optName] == true or false
        local nextVal = not cur
        SafeFire("Setting", "opt", { optName, nextVal })
        Notify("In-Game Setting", displayLabel .. ": " .. (nextVal and "ON" or "OFF"), nextVal and Colors.Success or Colors.TextMuted, 2.5)
        return nextVal
    end

    function Logic.SalvageLowGear(showFeedback)
        local d = Logic.GetPlayerData()
        if not d or type(d.gear) ~= "table" then return 0 end
        local maxRarity = Data.SALVAGE_MAX_RARITY[States.salvageTier] or 1
        local worn = {}
        if EquipMod and EquipMod.Worn then
            pcall(function() worn = EquipMod.Worn(d) or {} end)
        end

        local salvaged = 0
        for id, g in pairs(d.gear) do
            if type(g) == "table" then
                local rarity = tonumber(g.r) or 99
                local isEquipped = worn[id] ~= nil
                if not isEquipped and MetaMod and MetaMod.Wearer then
                    local okW, wearer = pcall(MetaMod.Wearer, d, id)
                    if okW and wearer ~= nil then isEquipped = true end
                end
                if not isEquipped and rarity <= maxRarity then
                    local ok, res = SafeInvoke("Gear", "salvage", id)
                    if ok and type(res) == "table" and res.ok then
                        salvaged += 1
                    end
                    task.wait(0.08)
                end
            end
        end

        if showFeedback then
            if salvaged > 0 then
                Notify("Gear Salvage", "Salvaged " .. salvaged .. " unequipped low-rarity gear!", Colors.Success, 3.5)
            else
                Notify("Gear Salvage", "No unequipped gear matching '" .. tostring(States.salvageTier) .. "'.", Colors.TextMuted, 3)
            end
        end
        return salvaged
    end

    function Logic.GuildCheckIn()
        local ok, res = SafeInvoke("Guild", "checkin")
        if ok and type(res) == "table" then
            if res.ok then
                Notify("Guild", "Daily Guild Check-In claimed!", Colors.Success, 3)
            elseif res.msg then
                Notify("Guild", tostring(res.msg), Colors.Warning, 3.5)
            end
        end
    end

    function Logic.Resync()
        SafeFire("Resync")
        Notify("System", "Resync sent to server.", Colors.Electric, 2.5)
    end

    -- ====================== AUTOMATION LOOPS ======================
    -- 1. Smart Combat Loop (Auto Special, Auto Gear Ability, Smart Focus Target)
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            if (States.autoSpecial or States.autoGearAbility or States.autoFocusTarget)
                and FieldModule and type(FieldModule.views) == "table" then
                pcall(function()
                    local bestFoe, bestScore = nil, nil
                    local prio = States.targetPriority or "Lowest HP"

                    for _, v in pairs(FieldModule.views) do
                        if type(v) == "table" and v.alive and v.id then
                            if v.side == "team" then
                                if States.autoSpecial and (v.energy or 0) >= 100 then
                                    SafeFire("Special", v.id)
                                end
                                if States.autoGearAbility and type(v.gr) == "table" then
                                    for slot, ready in pairs(v.gr) do
                                        if ready == true then
                                            SafeFire("GearAbility", v.id, slot)
                                        end
                                    end
                                end
                            elseif States.autoFocusTarget and v.side == "foe" then
                                local score
                                if prio == "Lowest HP" then
                                    score = -(tonumber(v.hp) or math.huge)
                                elseif prio == "Highest Energy" then
                                    score = tonumber(v.energy) or 0
                                else
                                    -- Boss / Elite First
                                    score = (v.boss and 1e15 or 0) + (v.elite and 1e12 or 0) + (tonumber(v.maxHp) or 0)
                                end
                                if not bestScore or score > bestScore then
                                    bestScore = score
                                    bestFoe = v
                                end
                            end
                        end
                    end

                    if States.autoFocusTarget and bestFoe and FieldModule.focus ~= bestFoe.id then
                        SafeFire("Target", bestFoe.id)
                    end
                end)
                task.wait(States.combatDelay or 0.2)
            else
                task.wait(0.4)
            end
        end
    end)

    -- 2. Unified Smart Mode Scheduler (World Boss Priority -> Story -> Boss Rush -> Elem Rush -> Raid -> Arena)
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            local anyMode = States.autoWorldBoss or States.autoStory or States.autoBossRush
                or States.autoElemRush or States.autoRaid or States.autoArena

            if anyMode then
                -- Priority 1: World Boss (only when actually ACTIVE!)
                if States.autoWorldBoss and Logic.GetWorldBossStatus().up then
                    if Logic.CanEnterMode("worldboss") then
                        Logic.FightWorldBoss(true)
                        task.wait(States.bossDelay or 2.0)
                    else
                        task.wait(0.8)
                    end
                -- Priority 2: Smart Story
                elseif States.autoStory then
                    if Logic.CanEnterMode("story") then
                        local ok, err = Logic.StartStoryResolved(true)
                        if not ok and err and err ~= "Server did not respond" then
                            AutoStopState("autoStory", "Auto Story Stopped", tostring(err), Colors.Warning)
                        end
                        task.wait(States.storyDelay or 1.5)
                    else
                        task.wait(0.6)
                    end
                -- Priority 3: Boss Rush (only when cooldown == 0)
                elseif States.autoBossRush then
                    if Logic.GetBossRushCooldown() <= 0 and Logic.CanEnterMode("bossrush") then
                        Logic.StartBossRush(true)
                        task.wait(States.bossDelay or 2.0)
                    else
                        task.wait(1.5)
                    end
                -- Priority 4: Elemental Rush (auto-stops when daily wins == 0)
                elseif States.autoElemRush then
                    local winsLeft = Logic.GetElemRushStatus()
                    if winsLeft <= 0 then
                        AutoStopState("autoElemRush", "Elemental Rush Done", "Daily limit reached (0/3 wins left today).", Colors.Success)
                    elseif Logic.CanEnterMode("elemrush") then
                        local ok, reason = Logic.StartElemRush()
                        if not ok and reason ~= "failed" then
                            AutoStopState("autoElemRush", "Elemental Rush Stopped", tostring(reason), Colors.Warning)
                        end
                        task.wait(States.bossDelay or 2.0)
                    else
                        task.wait(0.8)
                    end
                -- Priority 5: Raid
                elseif States.autoRaid then
                    if Logic.CanEnterMode("raid") then
                        Logic.StartRaid()
                        task.wait(States.bossDelay or 2.0)
                    else
                        task.wait(0.8)
                    end
                -- Priority 6: Arena PvP (auto-stops when daily fights == 0 or no PvP team)
                elseif States.autoArena then
                    if Logic.CanEnterMode("arena") then
                        local ok, reason = Logic.FightWeakestArena()
                        if not ok and (reason == "no_fights" or reason == "no_team") then
                            AutoStopState("autoArena", "Auto Arena Stopped", reason == "no_fights" and "All daily Arena fights completed!" or "Set your PvP Team first (Team Slot 5)!", reason == "no_fights" and Colors.Success or Colors.Warning)
                        end
                        task.wait(States.bossDelay or 2.5)
                    else
                        task.wait(0.8)
                    end
                else
                    task.wait(1.0)
                end
            else
                task.wait(0.5)
            end
        end
    end)

    -- 3. Auto Summon Loop (with optional auto skipSummon & auto-stop on empty gems)
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            if States.autoRoll then
                if States.autoSkipOnRoll then
                    local d = Logic.GetPlayerData()
                    if d and type(d.opts) == "table" and d.opts.skipSummon ~= true then
                        SafeFire("Setting", "opt", { "skipSummon", true })
                    end
                end
                local ok, res = Logic.RollBanner()
                if ok and type(res) == "table" and res.ok == false and res.shop then
                    AutoStopState("autoRoll", "Auto Summon", "Out of gems — Auto Summon stopped.", Colors.Warning)
                end
                task.wait(States.rollDelay or 1.2)
            else
                task.wait(0.5)
            end
        end
    end)

    -- 4. Periodic Progression Loop (Claim, Tavern, Bags, Eggs, Salvage)
    task.spawn(function()
        local lastClaim, lastTavern, lastBagEgg, lastSalvage = 0, 0, 0, 0
        while _G._MiracleHubSession == SESSION do
            local now = os.clock()
            if States.autoClaim and (now - lastClaim) >= (States.claimDelay or 20) then
                lastClaim = now
                Logic.ClaimAllRewards(false)
            end
            if States.autoTavern and (now - lastTavern) >= 20 then
                lastTavern = now
                Logic.RunTavernCycle(false)
            end
            if (States.autoOpenBags or States.autoHatchEggs) and (now - lastBagEgg) >= 12 then
                lastBagEgg = now
                if States.autoOpenBags then Logic.OpenAllBags(false) end
                if States.autoHatchEggs then Logic.HatchAvailableEggs(false) end
            end
            if States.autoSalvageGear and (now - lastSalvage) >= 25 then
                lastSalvage = now
                Logic.SalvageLowGear(false)
            end
            task.wait(1)
        end
    end)

    -- ====================== ANTI AFK ======================
    local VirtualUser = game:GetService("VirtualUser")
    Logic._antiAfkStats = {
        lastTriggerTime = 0,
        triggerCount    = 0,
        lastMethod      = "none",
        active          = false,
        nextTriggerIn   = 60,
        skippedActive   = 0,
    }
    local _afkStats = Logic._antiAfkStats
    local _lastRealInput = os.clock()
    local _IDLE_THRESHOLD = 300

    local inputConn1 = UserInputService.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.Keyboard
            or t == Enum.UserInputType.MouseButton1
            or t == Enum.UserInputType.MouseButton2
            or t == Enum.UserInputType.Touch
            or t == Enum.UserInputType.Gamepad1 then
            _lastRealInput = os.clock()
        end
    end)

    local VIM = nil
    pcall(function() VIM = game:GetService("VirtualInputManager") end)

    local function TriggerAntiAfk()
        local success = false
        if VIM then
            pcall(function()
                VIM:SendKeyEvent(true,  Enum.KeyCode.LeftShift, false, game)
                task.wait(0.05)
                VIM:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game)
                success = true
                _afkStats.lastMethod = "VirtualInputManager"
            end)
        end
        if not success then
            pcall(function()
                local cam = workspace.CurrentCamera
                if cam then
                    if VirtualUser.CaptureController then VirtualUser:CaptureController() end
                    VirtualUser:Button2Down(Vector2.new(0, 0), cam.CFrame)
                    task.wait(0.05)
                    VirtualUser:Button2Up(Vector2.new(0, 0), cam.CFrame)
                    success = true
                    _afkStats.lastMethod = "VirtualUser.Button2"
                end
            end)
        end
        if success then
            _afkStats.lastTriggerTime = os.clock()
            _afkStats.triggerCount    = _afkStats.triggerCount + 1
        end
    end

    local idledConn = player.Idled:Connect(function()
        if _G._MiracleHubSession ~= SESSION then return end
        if States.antiAfk then TriggerAntiAfk() end
    end)

    task.spawn(function()
        _afkStats.active = true
        local countdown = 60
        while _G._MiracleHubSession == SESSION do
            task.wait(1)
            if States.antiAfk then
                countdown -= 1
                _afkStats.nextTriggerIn = math.max(countdown, 0)
                if countdown <= 0 then
                    countdown = 60
                    if (os.clock() - _lastRealInput) >= _IDLE_THRESHOLD then
                        TriggerAntiAfk()
                    else
                        _afkStats.skippedActive += 1
                    end
                end
            else
                countdown = 60
                _afkStats.nextTriggerIn = 60
            end
        end
        _afkStats.active = false
        if inputConn1 then inputConn1:Disconnect() end
        if idledConn then idledConn:Disconnect() end
    end)

    ctx._triggerAntiAfk = TriggerAntiAfk
    ctx.Logic = Logic
    return ctx
end
