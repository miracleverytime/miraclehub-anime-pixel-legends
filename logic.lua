-- ======================================================================
-- Miracle Hub — logic.lua  [ANIME PIXEL LEGENDS v3.0]
-- Complete endgame-ready, zero-redundancy automation engine.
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

    local ServerClock  = SafeRequire(SharedFolder, "ServerClock")
    local StoryMod     = SafeRequire(SharedFolder, "Story")
    local DefsMod      = SafeRequire(SharedFolder, "Defs")
    local PassivesMod  = SafeRequire(SharedFolder, "Passives")
    local WorldBossM   = SafeRequire(SharedFolder, "WorldBoss")
    local BossRushM    = SafeRequire(SharedFolder, "BossRush")
    local ElemRushM    = SafeRequire(SharedFolder, "ElemRush")
    local RamenMod     = SafeRequire(SharedFolder, "Ramen")
    local TavernMod    = SafeRequire(SharedFolder, "Tavern")
    local PetsMod      = SafeRequire(SharedFolder, "Pets")
    local EquipMod     = SafeRequire(SharedFolder, "Equip")
    local MetaMod      = SafeRequire(SharedFolder, "Meta")
    local DuelMod      = SafeRequire(SharedFolder, "Duel")
    local GuildMod     = SafeRequire(SharedFolder, "Guild")
    local TokenShopMod = SafeRequire(SharedFolder, "TokenShop")
    local ElementsMod  = SafeRequire(SharedFolder, "Elements")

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

    -- ====================== EVENT-DRIVEN BATTLE TRACKER & FULL AUTO DUNGEON ======================
    Logic.BattleState = {
        mode         = "infinite",
        state        = "fight",
        lastStateAt  = os.clock(),
        lastEndedAt  = 0,
        lastDodgeKey = nil,
        lastTurnTok  = 0,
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

    local function TryDungeonDodge(def)
        if not States.autoDungeon or type(def) ~= "table" or type(def.who) ~= "table" then return end
        local uid = player and player.UserId or 0
        if not (table.find(def.who, uid) or table.find(def.who, 0)) then return end
        if def.k == Logic.BattleState.lastDodgeKey then return end
        Logic.BattleState.lastDodgeKey = def.k
        local lead = tonumber(def.lead) or 0.12
        local aim = tonumber(def.zone) or 0.6
        task.spawn(function()
            task.wait(math.max(0.05, lead + 0.08))
            if _G._MiracleHubSession ~= SESSION or not States.autoDungeon then return end
            SafeInvoke("Dungeon", "act", { a = "dodge", aim = aim })
        end)
    end

    local function TryDungeonTurn(turnPayload)
        if not States.autoDungeon or type(turnPayload) ~= "table" then return end
        if type(turnPayload.def) == "table" then
            TryDungeonDodge(turnPayload.def)
        end
        if turnPayload.wait ~= true then return end
        Logic.BattleState.lastTurnTok += 1
        local myTok = Logic.BattleState.lastTurnTok
        local zone = tonumber(turnPayload.zone) or 0.6
        task.spawn(function()
            task.wait(0.35)
            if _G._MiracleHubSession ~= SESSION or not States.autoDungeon or Logic.BattleState.lastTurnTok ~= myTok then return end
            -- Try Ultimate -> Skill -> Attack, all aimed directly at green perfect crit zone
            for _, action in ipairs({ "ult", "skill", "attack" }) do
                local ok, res = SafeInvoke("Dungeon", "act", { a = action, aim = zone })
                if ok and type(res) == "table" and res.ok then
                    return
                end
                task.wait(0.1)
            end
        end)
    end

    local function TryDungeonChoice(choicePayload)
        if not States.autoDungeon or type(choicePayload) ~= "table" or type(choicePayload.options) ~= "table" then return end
        local tierRank = { chest = 4, rare = 3, common = 2, cursed = 1 }
        local bestIdx, bestScore = 1, -1
        for i, opt in ipairs(choicePayload.options) do
            local tier = type(opt) == "table" and opt.tier or "common"
            local sc = tierRank[tier] or 2
            if sc > bestScore then
                bestScore = sc
                bestIdx = i
            end
        end
        task.spawn(function()
            task.wait(0.4)
            if _G._MiracleHubSession ~= SESSION or not States.autoDungeon then return end
            SafeInvoke("Dungeon", "boon", bestIdx)
        end)
    end

    -- Auto-Draft listener for Solo/Party Dungeon (`DungeonParty` RemoteEvent)
    local dungeonPartyRemote = GetRemote("DungeonParty")
    if dungeonPartyRemote and dungeonPartyRemote:IsA("RemoteEvent") then
        local dpConn
        dpConn = dungeonPartyRemote.OnClientEvent:Connect(function(payload)
            if _G._MiracleHubSession ~= SESSION then
                if dpConn then dpConn:Disconnect() end
                return
            end
            if not States.autoDungeon or type(payload) ~= "table" then return end
            local party = payload.party or payload
            if type(party) == "table" and (party.phase == "draft" or type(party.draft) == "table" or type(party.options) == "table") then
                task.spawn(function()
                    task.wait(0.45)
                    if _G._MiracleHubSession ~= SESSION or not States.autoDungeon then return end
                    SafeInvoke("Dungeon", "pick", 1)
                end)
            end
        end)
    end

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

                if mode == "dungeon" and type(payload.dg) == "table" then
                    if type(payload.dg.def) == "table" then
                        TryDungeonDodge(payload.dg.def)
                    end
                    if type(payload.dg.turn) == "table" then
                        TryDungeonTurn(payload.dg.turn)
                    end
                end
            elseif ev == "dgturn" then
                TryDungeonTurn(payload)
            elseif ev == "dgchoice" then
                TryDungeonChoice(payload)
            elseif ev == "rushwin" then
                -- Auto continue to next beast inside Boss Rush without waiting 15s
                if States.autoBossRush then
                    task.spawn(function()
                        task.wait(0.35)
                        if _G._MiracleHubSession ~= SESSION or not States.autoBossRush then return end
                        SafeInvoke("Rush", "continue")
                    end)
                end
            elseif END_EVENTS[ev] then
                Logic.BattleState.state = "ended"
                Logic.BattleState.lastEndedAt = os.clock()
                if ev == "storyend" and type(payload) == "table" and States.autoStory then
                    if payload.win == false then
                        Notify("Auto Story", "Defeated on current stage — retrying...", Colors.Warning, 3)
                    end
                end
                if ev == "arenaresult" or ev == "arenaend" or ev == "duelend" or ev == "gbossend" or ev == "dgend" then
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

    function Logic.CanEnterMode(desiredMode)
        if Logic.BattleState.lastEndedAt > 0 and (os.clock() - Logic.BattleState.lastEndedAt) < 0.8 then
            return false
        end

        local cur = Logic.BattleState.mode or "infinite"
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

    function Logic.FormatNum(n)
        n = tonumber(n) or 0
        if n >= 1e9 then
            return string.format("%.1fB", n / 1e9)
        elseif n >= 1e6 then
            return string.format("%.1fM", n / 1e6)
        elseif n >= 1e4 then
            return string.format("%.1fK", n / 1e3)
        end
        return tostring(math.floor(n))
    end

    function Logic.GetStoryProgressSummary()
        local d = Logic.GetPlayerData()
        if not d or not StoryMod or not StoryMod.Stages then return "N/A" end
        local diffId, diffName = Logic.ParseDiffId(States.selectedDiff)
        if StoryMod.DiffUnlocked and not StoryMod.DiffUnlocked(d, diffId) then
            return diffName .. " (Locked)"
        end
        local prog = StoryMod.Prog(d, diffId) or {}
        local cleared, total = 0, #StoryMod.Stages
        for i = 1, total do
            if (tonumber(prog[i]) or 0) > 0 then cleared += 1 end
        end
        return string.format("%s %d/%d", diffName, cleared, total)
    end

    function Logic.ResolveTargetStoryStage()
        local d = Logic.GetPlayerData()
        if not d or not StoryMod or not StoryMod.Stages then
            return nil, nil, "PlayerData not ready yet.", "Loading..."
        end
        local diffId, diffName = Logic.ParseDiffId(States.selectedDiff)

        if StoryMod.DiffUnlocked and not StoryMod.DiffUnlocked(d, diffId) then
            local req = StoryMod.UnlockText and StoryMod.UnlockText(diffId) or ("Unlock " .. diffName .. " first")
            return nil, nil, diffName .. " is locked! Requirement: " .. tostring(req), diffName .. " Locked"
        end

        local prog = StoryMod.Prog(d, diffId) or {}
        local total = #StoryMod.Stages
        local mode = States.storyMode or "Auto Push Next Unclear"

        if mode == "Auto Push Next Unclear" then
            local unlockedCount = 0
            for i = 1, total do
                if StoryMod.Unlocked(prog, i) then
                    unlockedCount += 1
                    if (tonumber(prog[i]) or 0) == 0 then
                        return i, diffId, nil, nil
                    end
                end
            end
            for i = 1, total do
                if StoryMod.Unlocked(prog, i) and (tonumber(prog[i]) or 0) < 3 then
                    return i, diffId, nil, nil
                end
            end
            if unlockedCount < total then
                local w2Wave = StoryMod.Diff and StoryMod.Diff(diffId) and StoryMod.Diff(diffId).w2
                local reqTxt = w2Wave and ("Reach Best Wave " .. tostring(w2Wave) .. " to unlock World 2!") or "Unlock World 2 to continue!"
                return nil, nil, "All " .. unlockedCount .. " unlocked stages in " .. diffName .. " are 3-starred! " .. reqTxt, "W1 Done (W2 Lock)"
            end
            return nil, nil, "All " .. total .. " stages in " .. diffName .. " are already 3-starred!", "All 3* Cleared!"
        elseif mode == "Farm Highest Unlocked Boss" then
            for i = total, 5, -5 do
                if StoryMod.Unlocked(prog, i) then
                    return i, diffId, nil, nil
                end
            end
            return nil, nil, "No Boss stage (X-5) unlocked yet in " .. diffName .. ". Use 'Auto Push Next Unclear' first!", "No Boss Unlocked"
        else
            local stageNum = Logic.ParseStageNumber(States.selectedStageOpt)
            if not stageNum then
                return nil, nil, "Select an UNLOCKED stage from the Stage dropdown first!", "Pick Stage"
            end
            if not StoryMod.Unlocked(prog, stageNum) then
                local lockTxt = StoryMod.StageLockText and StoryMod.StageLockText(stageNum, diffId) or "Stage is still locked!"
                return nil, nil, tostring(lockTxt), "Stage Locked"
            end
            return stageNum, diffId, nil, nil
        end
    end

    function Logic.GetTargetStoryInfoText()
        local stageNum, diffId, err, shortErr = Logic.ResolveTargetStoryStage()
        if not stageNum then
            return shortErr or "Locked", true
        end
        local info = StoryMod and StoryMod.Stages and StoryMod.Stages[stageNum]
        local ch = info and info.chapter or (math.floor((stageNum - 1) / 5) + 1)
        local st = info and info.index or (((stageNum - 1) % 5) + 1)
        local ore = StoryMod and StoryMod.OreFor and StoryMod.OreFor(stageNum, diffId) or 0
        local tag = (st == 5) and " BOSS" or ""
        return string.format("%d-%d%s (+%d Ore)", ch, st, tag, ore), false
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

    -- ====================== STATUS-AWARE BOSSES, GUILD BOSS, ARENA & DUNGEON ======================
    function Logic.IsInGuild()
        local d = Logic.GetPlayerData()
        return d ~= nil and type(d.guild) == "string" and d.guild ~= ""
    end

    function Logic.GetWorldBossStatus()
        local now = ServerNow()
        if not WorldBossM or not WorldBossM.Up then
            return { up = false, text = "Unknown" }
        end
        local up, nextIn, leavesIn = false, 0, 0
        pcall(function()
            up = WorldBossM.Up(now) == true
            if up and WorldBossM.LeavesIn then
                leavesIn = WorldBossM.LeavesIn(now) or 0
            elseif WorldBossM.NextIn then
                nextIn = WorldBossM.NextIn(now) or 0
            end
        end)
        if up then
            return { up = true, leavesIn = leavesIn, text = "ACTIVE (" .. Logic.FormatTime(leavesIn) .. ")" }
        else
            return { up = false, nextIn = nextIn, text = "Closed (" .. Logic.FormatTime(nextIn) .. ")" }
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

    function Logic.FightGuildBoss(silentErr)
        if not Logic.IsInGuild() then
            if not silentErr then
                Notify("Guild Boss", "Join a Guild first to fight Guild Boss!", Colors.Warning, 4)
            end
            return false, "no_guild"
        end
        local ok, res = SafeInvoke("Guild", "bossstart")
        if ok and type(res) == "table" then
            if res.ok then
                Logic.BattleState.mode = "gboss"
                Logic.BattleState.state = "fight"
                Logic.BattleState.lastStateAt = os.clock()
                Notify("Guild Boss", "Started Guild Boss fight!", Colors.Success, 3)
                return true
            elseif res.msg then
                if not silentErr then
                    Notify("Guild Boss", tostring(res.msg), Colors.Warning, 3.5)
                end
                return false, tostring(res.msg)
            end
        end
        return false, "failed"
    end

    function Logic.GetBossRushOptions()
        local out = {}
        if BossRushM and type(BossRushM.Rushes) == "table" and #BossRushM.Rushes > 0 then
            for _, r in ipairs(BossRushM.Rushes) do
                if type(r) == "table" and r.name then
                    table.insert(out, tostring(r.name))
                end
            end
        end
        if #out == 0 then
            return Data.BOSS_RUSH or { "Tailed Beast Rush" }
        end
        return out
    end

    function Logic.ResolveBossRushId(selectedName)
        local target = string.lower(tostring(selectedName or States.selectedBossRush or ""))
        if BossRushM and type(BossRushM.Rushes) == "table" then
            for _, r in ipairs(BossRushM.Rushes) do
                if type(r) == "table" and r.id then
                    if string.lower(tostring(r.name or "")) == target or string.lower(tostring(r.id)) == target then
                        return r.id, r.name or r.id
                    end
                end
            end
            if BossRushM.Rushes[1] and BossRushM.Rushes[1].id then
                return BossRushM.Rushes[1].id, BossRushM.Rushes[1].name or BossRushM.Rushes[1].id
            end
        end
        return Data.BOSS_RUSH_ID[States.selectedBossRush] or "bijuu", States.selectedBossRush or "Tailed Beast Rush"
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
        local rushId, rushName = Logic.ResolveBossRushId(States.selectedBossRush)
        local ok, res = SafeInvoke("Rush", "start", rushId)
        if ok and type(res) == "table" then
            if res.ok then
                Logic.BattleState.mode = "bossrush"
                Logic.BattleState.state = "fight"
                Logic.BattleState.lastStateAt = os.clock()
                Notify("Boss Rush", "Started " .. tostring(rushName) .. "!", Colors.Success, 2.5)
                return true
            elseif res.msg then
                Notify("Boss Rush", tostring(res.msg), Colors.Warning, 3.5)
                return false, tostring(res.msg)
            end
        end
        return false, "failed"
    end

    function Logic.GetElemRushStatus(bossNameOverride)
        local d = Logic.GetPlayerData()
        local bossKey = Data.ELEM_RUSH_ID[bossNameOverride or States.selectedElemRush] or "er_puck"
        local winsLeft = 0
        local teamOk = false
        local keys = 0
        if d then
            if ElemRushM and ElemRushM.WinsLeft then
                local ok, w = pcall(ElemRushM.WinsLeft, d, bossKey, d.day)
                if ok then winsLeft = tonumber(w) or 0 end
            end
            if PetsMod and PetsMod.Eggs then
                local okK, k = pcall(PetsMod.Eggs, d, "ekey")
                if okK then keys = tonumber(k) or 0 end
            else
                keys = tonumber(d.elemKeys) or 0
            end
            if ElemRushM and ElemRushM.TeamOk and ElemRushM.TeamOf and ElementsMod then
                local okT, resT = pcall(function()
                    return ElemRushM.TeamOk(d, bossKey, ElementsMod, ElemRushM.TeamOf(d, bossKey))
                end)
                if okT then teamOk = (resT == true) end
            else
                teamOk = true
            end
        end
        return winsLeft, keys, teamOk, bossKey
    end

    function Logic.StartElemRush()
        local winsLeft, keys, teamOk, bossId = Logic.GetElemRushStatus()
        if winsLeft <= 0 and keys <= 0 then
            Notify("Elemental Rush", "Daily limit reached (0/3 wins left) & 0 Elemental Keys.", Colors.Warning, 4)
            return false, "limit"
        end
        if not teamOk then
            Notify("Elemental Rush", "Set a valid elemental team for " .. tostring(States.selectedElemRush) .. " in game first!", Colors.Warning, 4.5)
            return false, "bad_team"
        end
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
                return false, tostring(res.msg)
            end
        end
        return false, "failed"
    end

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
                Notify("Dungeon", "Started Solo Dungeon! Auto-Drafting...", Colors.Success, 3)
                if States.autoDungeon then
                    task.delay(0.5, function()
                        if _G._MiracleHubSession == SESSION and States.autoDungeon then
                            SafeInvoke("Dungeon", "pick", 1)
                        end
                    end)
                end
                return true
            elseif res.msg then
                Notify("Dungeon", tostring(res.msg), Colors.Warning, 4)
            end
        end
        return false
    end

    -- ====================== AFK PASSIVE FARM: CLAIM ALL, TAVERN, TOKEN SHOP, BAGS, EGGS, FUSE, RAMEN ======================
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

    function Logic.ClaimFreeRoll(showIfNotReady)
        local ready, txt = Logic.GetFreeRollStatus()
        if not ready then
            if showIfNotReady then
                Notify("Free Roll", "Not ready yet (" .. txt .. ")", Colors.Warning, 3.5)
            end
            return false
        end
        local featured = nil
        if BannerUIModule and BannerUIModule.FeaturedNow then
            pcall(function() featured = BannerUIModule.FeaturedNow() end)
        end
        local ok, res = SafeInvoke("Roll", 10, nil, "free", featured, nil)
        if ok and type(res) == "table" and res.ok then
            Notify("Free Roll", "Claimed Daily Free 10x Roll!", Colors.Success, 3.5)
            return true
        end
        return false
    end

    -- Unified Claim: Standard (all/daily/group/bonus) + Daily Free 10x + Full Guild (checkin/chest/boss/quests/milestones)
    function Logic.ClaimAllRewards(showFeedback)
        local claimedCount = 0
        for _, kind in ipairs({ "all", "daily", "group", "bonus" }) do
            local ok, res = SafeInvoke("Claim", kind)
            if ok and type(res) == "table" and res.ok then
                claimedCount += 1
            end
        end

        if Logic.ClaimFreeRoll(false) then
            claimedCount += 1
        end

        if Logic.IsInGuild() then
            for _, action in ipairs({ "checkin", "claim", "bossclaim" }) do
                local ok, res = SafeInvoke("Guild", action)
                if ok and type(res) == "table" and res.ok then
                    claimedCount += 1
                end
            end
            if GuildMod and type(GuildMod.Quests) == "table" then
                for _, q in ipairs(GuildMod.Quests) do
                    if q.id then
                        local ok, res = SafeInvoke("Guild", "quest", q.id)
                        if ok and type(res) == "table" and res.ok then claimedCount += 1 end
                    end
                end
            end
            if GuildMod and type(GuildMod.Milestones) == "table" then
                for _, m in ipairs(GuildMod.Milestones) do
                    if m.id then
                        local ok, res = SafeInvoke("Guild", "milestone", m.id)
                        if ok and type(res) == "table" and res.ok then claimedCount += 1 end
                    end
                end
            end
        end

        if showFeedback then
            if claimedCount > 0 then
                Notify("Claim All", "Claimed " .. claimedCount .. " reward(s)!", Colors.Success, 3)
            else
                Notify("Claim All", "Nothing new to claim right now.", Colors.TextMuted, 2.5)
            end
        end
        return claimedCount > 0
    end

    -- Smart Auto Token Shop Buyer (Guild & Arena Shops)
    function Logic.BuyTokenShopTargets(showFeedback)
        local d = Logic.GetPlayerData()
        if not d or not TokenShopMod then return 0 end
        local selected = States.tokenShopItems
        if type(selected) ~= "table" then return 0 end

        local bought = 0
        for label, enabled in pairs(selected) do
            if enabled then
                local info = Data.TOKEN_SHOP_MAP[label]
                if info then
                    local okC, coins = pcall(TokenShopMod.Coins, d, info.shop)
                    local okL, left  = pcall(TokenShopMod.Left, d, info.shop, info.id)
                    coins = okC and (tonumber(coins) or 0) or 0
                    left  = okL and (tonumber(left) or 0) or 0

                    while coins >= info.price and left > 0 do
                        local ok, res = SafeInvoke("TokenShop", "buy", info.shop, info.id)
                        if ok and type(res) == "table" and res.ok then
                            bought += 1
                            coins -= info.price
                            left -= 1
                        else
                            break
                        end
                        task.wait(0.15)
                    end
                end
            end
        end

        if showFeedback then
            if bought > 0 then
                Notify("Token Shop", "Purchased " .. bought .. " item(s)!", Colors.Success, 3.5)
            else
                Notify("Token Shop", "Not enough tokens or selected items sold out.", Colors.TextMuted, 3)
            end
        end
        return bought
    end

    -- Auto Tavern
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
        return string.format("%d/%d Run | %d Ready", #runs, slots, ready)
    end

    function Logic.RunTavernCycle(showFeedback)
        local d = Logic.GetPlayerData()
        if not d or not TavernMod then return 0, 0 end
        local now = ServerNow()
        local collected, sent = 0, 0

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

        d = Logic.GetPlayerData() or d
        local maxSlots = TavernMod.SlotCount and TavernMod.SlotCount(d) or 3
        runs = TavernMod.Runs and TavernMod.Runs(d, now) or {}
        local freeSlots = maxSlots - #runs
        if freeSlots > 0 and TavernMod.Board then
            local board = TavernMod.Board(d, now) or {}
            local _, _, took = TavernMod.Today(d, now)
            took = type(took) == "table" and took or {}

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

    -- Loot Bags & Pet Eggs & Safe Auto Fuse Duplicate Pets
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
                Notify("Pet Eggs", "Pet storage is full! Turn on Auto Fuse Pets or sell pets.", Colors.Warning, 4)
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

    -- Safe Auto Fuse: never eats Shiny, S/X Grade, equipped, or already-starred pets as fodder
    function Logic.SmartFuseDuplicatePets(showFeedback)
        local d = Logic.GetPlayerData()
        if not d or type(d.petBag) ~= "table" or not PetsMod or not PetsMod.Defs then return 0 end
        local maxStars = tonumber(PetsMod.MaxStars) or 5

        local bySpecies = {}
        for pid, pet in pairs(d.petBag) do
            if type(pet) == "table" and pet.k then
                local isShiny = (pet.sh ~= nil) or (PetsMod.IsShiny and PetsMod.IsShiny(pet) == true)
                local stars = tonumber(pet.st) or 0
                local gradeId = ""
                if PetsMod.Grade then
                    local okG, gr = pcall(PetsMod.Grade, pet.k, pet.s)
                    if okG and type(gr) == "table" and gr.id then gradeId = tostring(gr.id) end
                end
                local statSum, statN = 0, 0
                if type(pet.s) == "table" then
                    for _, sv in pairs(pet.s) do
                        if type(sv) == "number" then statSum += sv; statN += 1 end
                    end
                end
                local avgQ = statN > 0 and (statSum / statN) or 1
                local keepScore = (isShiny and 10000 or 0)
                    + (pid == d.petId and 5000 or 0)
                    + stars * 1000
                    + ((gradeId == "X" and 800) or (gradeId == "S" and 500) or 0)
                    + avgQ * 100

                bySpecies[pet.k] = bySpecies[pet.k] or {}
                table.insert(bySpecies[pet.k], {
                    id        = pid,
                    stars     = stars,
                    isShiny   = isShiny,
                    gradeId   = gradeId,
                    equipped  = (pid == d.petId),
                    keepScore = keepScore,
                })
            end
        end

        local fused = 0
        for _, copies in pairs(bySpecies) do
            if #copies >= 2 then
                table.sort(copies, function(a, b) return a.keepScore > b.keepScore end)
                local main = copies[1]
                local curStars = main.stars
                if curStars < maxStars then
                    for i = 2, #copies do
                        if curStars >= maxStars then break end
                        local fod = copies[i]
                        local safeFodder = (not fod.isShiny)
                            and (not fod.equipped)
                            and (fod.stars == 0)
                            and (fod.gradeId ~= "S")
                            and (fod.gradeId ~= "X")
                        if safeFodder then
                            local ok, res = SafeInvoke("Pet", "fuse", main.id, fod.id)
                            if ok and type(res) == "table" and res.ok then
                                fused += 1
                                curStars = tonumber(res.stars) or (curStars + 1)
                            end
                            task.wait(0.15)
                        end
                    end
                end
            end
        end

        if showFeedback then
            if fused > 0 then
                Notify("Auto Fuse Pets", "Fused " .. fused .. " duplicate pet(s) safely!", Colors.Success, 3.5)
            else
                Notify("Auto Fuse Pets", "No safe duplicate pets to fuse right now.", Colors.TextMuted, 3)
            end
        end
        return fused
    end

    -- One-click Run All AFK Tasks
    function Logic.RunAllAfkTasks()
        Logic.ClaimAllRewards(false)
        Logic.RunTavernCycle(false)
        Logic.OpenAllBags(false)
        Logic.SmartFuseDuplicatePets(false)
        Logic.HatchAvailableEggs(false)
        Logic.BuyTokenShopTargets(false)
        Notify("AFK Tasks", "Completed Claim, Tavern, Bags, Fuse, Hatch & Token Shop!", Colors.Success, 3.5)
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
            SafeInvoke("Ramen", "eat", targetMeal.id, true)
            Notify("Ramen", "Cooked & ate " .. amt .. "x " .. targetMeal.name .. " (" .. tostring(targetMeal.text or "") .. ")", Colors.Success, 3.5)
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
                    SafeInvoke("Ramen", "eat", m.id, true)
                    Notify("Ramen", "Cooked & ate best: " .. amt .. "x " .. m.name .. " (" .. tostring(m.text or "") .. ")", Colors.Success, 3.5)
                    return true
                end
            end
        end
        Notify("Ramen", "Not enough ingredients to cook any meal right now.", Colors.Warning, 3.5)
        return false
    end

    -- ====================== SMART TEAM BUILDER (AUTO BEST 4-UNIT COMP + FRONT/BACK) ======================
    function Logic.SmartBuildBestTeam(autoEquipAfter)
        local d = Logic.GetPlayerData()
        if not d or type(d.owned) ~= "table" or not DefsMod or not DefsMod.Chars then
            Notify("Smart Team", "Character data not ready.", Colors.Warning, 3)
            return false
        end

        local profile = States.equipProfile or "Balanced (Role-Aware)"
        local pool = {}
        for fk, starVal in pairs(d.owned) do
            local ch = DefsMod.Chars[fk]
            if ch and starVal ~= false then
                local isSecret = (DefsMod.IsSecret and DefsMod.IsSecret(fk)) == true
                local rarity = tonumber(ch.rarity) or 1
                local isEvo = type(d.evo) == "table" and d.evo[fk] == true
                local stars = tonumber(starVal) or 0
                local lv = (type(d.lv) == "table" and tonumber(d.lv[fk])) or 1
                local cls = ch.class or "fighter"
                local basePower = (tonumber(ch.atk) or 50) * 6 + (tonumber(ch.hp) or 800) * 0.25

                local unitScore = (isSecret and 20000 or 0)
                    + rarity * 4500
                    + (isEvo and 2500 or 0)
                    + stars * 450
                    + lv * 35
                    + basePower

                local frontScore = ((cls == "tank" and 3000) or (cls == "fighter" and 1800) or (cls == "support" and 200) or 0)
                    + (tonumber(ch.hp) or 0)

                table.insert(pool, {
                    key        = fk,
                    name       = ch.name or fk,
                    class      = cls,
                    score      = unitScore,
                    frontScore = frontScore,
                })
            end
        end

        if #pool == 0 then
            Notify("Smart Team", "No owned fighters found.", Colors.Warning, 3)
            return false
        end
        table.sort(pool, function(a, b) return a.score > b.score end)

        local picked = {}
        local pickedMap = {}
        local function addUnit(u)
            if not u or pickedMap[u.key] or #picked >= 4 then return false end
            pickedMap[u.key] = true
            table.insert(picked, u)
            return true
        end

        -- Balanced / Survival: guarantee 1 strong Support/Healer (within reasonable tier of top unit)
        if profile ~= "Full DPS (Speed / Boss)" then
            local topScore = pool[1].score
            for _, u in ipairs(pool) do
                if (u.class == "support" or u.class == "healer") and u.score >= (topScore - 7500) then
                    addUnit(u)
                    break
                end
            end
        end

        -- Survival: guarantee 1 strong Tank if owned within reasonable tier
        if profile == "Survival (High Wave / Abyss)" then
            local topScore = pool[1].score
            for _, u in ipairs(pool) do
                if u.class == "tank" and u.score >= (topScore - 7500) then
                    addUnit(u)
                    break
                end
            end
        end

        -- Fill remaining slots with highest-scoring units overall
        for _, u in ipairs(pool) do
            if #picked >= 4 then break end
            addUnit(u)
        end

        -- Position: Front (Slots 1-2) = highest frontScore (Tank/Fighter), Back (Slots 3-4) = Ranged/Support
        table.sort(picked, function(a, b) return a.frontScore > b.frontScore end)

        local newTeam = {}
        local names = {}
        for _, u in ipairs(picked) do
            table.insert(newTeam, u.key)
            table.insert(names, u.name)
        end

        SafeFire("SetTeam", newTeam)
        Notify("Smart Team (" .. profile:match("^([^%(]+)") .. ")", "Front: " .. tostring(names[1] or "-") .. ", " .. tostring(names[2] or "-"), Colors.Success, 4.5)

        if autoEquipAfter then
            task.delay(0.8, function()
                if _G._MiracleHubSession == SESSION then
                    Logic.SmartEquipGear(true)
                end
            end)
        end
        return true
    end

    -- ====================== SMART EQUIP v2.4 (LV 1 TO LV 200+ ENDGAME ENGINE) ======================
    local function AnalyzeUnitPassive(unitKey)
        local traits = {
            wantsDodge = false,
            wantsSpd   = false,
            wantsEn    = false,
            wantsTank  = false,
            isBossKill = false,
        }
        if not PassivesMod or not PassivesMod.For then return traits end
        local ok, p = pcall(PassivesMod.For, unitKey)
        if not ok or type(p) ~= "table" then return traits end
        if p.dodgeCounter or (type(p.stats) == "table" and (tonumber(p.stats.dodge) or 0) > 0) then
            traits.wantsDodge = true
        end
        if p.nth or (type(p.ramp) == "table" and p.ramp.on == "attack") then
            traits.wantsSpd = true
        end
        if p.onSp or p.every or p.aura then
            traits.wantsEn = true
        end
        if p.taunt or p.thorns or (type(p.stats) == "table" and (tonumber(p.stats.dr) or 0) >= 0.15) then
            traits.wantsTank = true
        end
        if p.vsBoss then
            traits.isBossKill = true
        end
        return traits
    end

    local function ScoreGearForUnit(g, def, unit, profile)
        local r = tonumber(g.r) or 1
        local role = unit.role
        local traits = unit.traits or {}

        local lvMult = 1
        if EquipMod and EquipMod.Power then
            local okP, pm = pcall(EquipMod.Power, g)
            if okP and type(pm) == "number" and pm > 0 then lvMult = pm end
        else
            lvMult = 1 + (tonumber(g.l) or 0) * 0.12
        end

        local rarMult = (EquipMod and type(EquipMod.RarityMult) == "table" and tonumber(EquipMod.RarityMult[r])) or (0.8 + r * 0.45)
        local quality = 0.5
        if EquipMod and EquipMod.Quality then
            local okQ, q = pcall(EquipMod.Quality, g)
            if okQ and type(q) == "number" then quality = q end
        end

        local score = rarMult * 130 + quality * 90 + (lvMult - 1) * 140

        local s = type(g.s) == "table" and g.s or {}
        local atk     = (tonumber(s.atk) or 0) * lvMult
        local hp      = (tonumber(s.hp) or 0) * lvMult
        local crit    = (tonumber(s.crit) or 0) * lvMult
        local critDmg = (tonumber(s.critDmg) or 0) * lvMult
        local spd     = (tonumber(s.spd) or 0) * lvMult
        local sp      = (tonumber(s.sp) or 0) * lvMult
        local en      = (tonumber(s.en) or 0) * lvMult
        local dr      = (tonumber(s.dr) or 0) * lvMult
        local heal    = (tonumber(s.heal) or 0) * lvMult
        local ls      = (tonumber(s.ls) or 0) * lvMult
        local dodge   = (tonumber(s.dodge) or 0) * lvMult

        local offMult, defMult = 1.0, 1.0
        if profile == "Full DPS (Speed / Boss)" then
            offMult, defMult = 1.45, 0.45
        elseif profile == "Survival (High Wave / Abyss)" then
            offMult, defMult = 0.75, 1.65
        end

        local atkScore = atk * 9.5
        local hpScore  = hp * 0.75

        if role == "dps" then
            score += (atkScore + crit * 920 + critDmg * 500 + spd * 750 + sp * 560 + en * 260 + ls * 340) * offMult
                   + (hpScore * 0.05 + dr * 80 + dodge * 120) * defMult
        elseif role == "bruiser" then
            score += (atkScore * 0.85 + crit * 680 + critDmg * 380 + spd * 620 + sp * 420 + en * 240) * offMult
                   + (hpScore * 0.55 + dr * 1100 + ls * 680 + dodge * 480) * defMult
        elseif role == "tank" then
            score += (hpScore * 1.15 + dr * 2700 + heal * 800 + dodge * 750 + ls * 520) * defMult
                   + (atkScore * 0.12 + en * 320 + sp * 150) * offMult
        else
            score += (en * 1300 + heal * 1550 + hpScore * 0.85 + dr * 2200) * defMult
                   + (sp * 520 + spd * 380 + atkScore * 0.08) * offMult
        end

        if traits.wantsDodge then score += dodge * 850 end
        if traits.wantsSpd   then score += spd * 520 end
        if traits.wantsEn    then score += en * 650 + sp * 220 end
        if traits.wantsTank  then score += dr * 900 + hpScore * 0.35 end

        if type(def) == "table" then
            if type(def.pv) == "table" then
                local pv = def.pv
                if (role == "support" or traits.wantsEn) and type(pv.start) == "table" and pv.start.en then
                    score += 180
                end
                if (role == "dps" or role == "bruiser") then
                    if pv.vsBoss then score += traits.isBossKill and 220 or 160 end
                    if pv.nth then score += 160 end
                    if pv.vsStatus then score += 110 end
                end
                if (role == "tank" or role == "bruiser" or traits.wantsTank) then
                    if pv.regen or pv.thorns or pv.counter or pv.immune then score += 160 end
                end
            end

            if type(def.ability) == "table" then
                local ab = def.ability
                local abTierBonus = (r >= 8 and 650) or (r >= 7 and 460) or (r >= 5 and 240) or 100
                if ab.hit then
                    if role == "dps" or role == "bruiser" or profile == "Full DPS (Speed / Boss)" then
                        score += abTierBonus * offMult
                    else
                        score += abTierBonus * 0.35
                    end
                end
                if ab.team or ab.heal then
                    if role == "support" or role == "tank" or profile == "Survival (High Wave / Abyss)" then
                        score += abTierBonus * 1.15 * defMult
                    else
                        score += abTierBonus * 0.45
                    end
                end
                if ab.self then
                    if role == "tank" or role == "bruiser" or unit.isFront then
                        score += abTierBonus * defMult
                    else
                        score += abTierBonus * 0.25
                    end
                end
            end
        end

        return score
    end

    function Logic.SmartEquipGear(showFeedback)
        local d = Logic.GetPlayerData()
        if not d or type(d.team) ~= "table" or #d.team == 0 or type(d.gear) ~= "table" then
            if showFeedback then
                Notify("Smart Equip", "Team or gear data not ready.", Colors.Warning, 3)
            end
            return 0
        end

        local maxSlots = (MetaMod and MetaMod.GearSlots) or 2
        local profile = States.equipProfile or "Balanced (Role-Aware)"

        local units = {}
        for idx, fk in ipairs(d.team) do
            local ch = DefsMod and DefsMod.Chars and DefsMod.Chars[fk] or {}
            local cls = ch.class or "fighter"
            local isFront = idx <= 2
            local isSecret = (DefsMod and DefsMod.IsSecret and DefsMod.IsSecret(fk)) == true
            local isEvo = type(d.evo) == "table" and d.evo[fk] == true
            local stars = (type(d.owned) == "table" and tonumber(d.owned[fk])) or 0
            local lv = (type(d.lv) == "table" and tonumber(d.lv[fk])) or 1
            local rarity = tonumber(ch.rarity) or 1

            local role
            if profile == "Full DPS (Speed / Boss)" and (cls == "fighter" or cls == "ranged") then
                role = "dps"
            elseif cls == "ranged" then
                role = "dps"
            elseif cls == "fighter" then
                role = (isFront and "bruiser" or "dps")
            elseif cls == "tank" then
                role = "tank"
            else
                role = "support"
            end

            local isCarryRole = (role == "dps" or role == "bruiser")
            local carryScore = (isCarryRole and 50000 or 0)
                + (isSecret and 12000 or 0)
                + rarity * 2500
                + (isEvo and 1800 or 0)
                + stars * 300
                + lv * 10

            table.insert(units, {
                key        = fk,
                name       = ch.name or fk,
                role       = role,
                isFront    = isFront,
                carryScore = carryScore,
                traits     = AnalyzeUnitPassive(fk),
            })
        end
        table.sort(units, function(a, b) return a.carryScore > b.carryScore end)

        local currentByUnit = {}
        for _, u in ipairs(units) do currentByUnit[u.key] = {} end
        if MetaMod and MetaMod.Wearer then
            for gid, _ in pairs(d.gear) do
                local okW, wearer, slot = pcall(MetaMod.Wearer, d, gid)
                if okW and wearer and currentByUnit[wearer] and slot then
                    currentByUnit[wearer][slot] = gid
                end
            end
        end

        local allGear = {}
        local gearTypeById = {}
        for gid, g in pairs(d.gear) do
            if type(g) == "table" and g.t then
                local def = EquipMod and EquipMod.Def and EquipMod.Def(g.t) or nil
                table.insert(allGear, { id = gid, g = g, def = def, itemType = g.t })
                gearTypeById[gid] = g.t
            end
        end

        local usedGearIds = {}
        local changes = 0

        for _, u in ipairs(units) do
            local scored = {}
            for _, item in ipairs(allGear) do
                if not usedGearIds[item.id] then
                    table.insert(scored, {
                        id       = item.id,
                        itemType = item.itemType,
                        score    = ScoreGearForUnit(item.g, item.def, u, profile),
                    })
                end
            end
            table.sort(scored, function(a, b) return a.score > b.score end)

            local chosen = {}
            local chosenTypes = {}
            for _, cand in ipairs(scored) do
                if #chosen >= maxSlots then break end
                if not chosenTypes[cand.itemType] then
                    chosenTypes[cand.itemType] = true
                    usedGearIds[cand.id] = true
                    table.insert(chosen, cand)
                end
            end

            local curSlots = currentByUnit[u.key] or {}
            local finalSlot = {}
            local remaining = {}

            for _, cand in ipairs(chosen) do
                local placed = false
                for sIdx = 1, maxSlots do
                    if curSlots[sIdx] == cand.id and not finalSlot[sIdx] then
                        finalSlot[sIdx] = cand.id
                        placed = true
                        break
                    end
                end
                if not placed then table.insert(remaining, cand) end
            end

            local stillRem = {}
            for _, cand in ipairs(remaining) do
                local placed = false
                for sIdx = 1, maxSlots do
                    local oldId = curSlots[sIdx]
                    if not finalSlot[sIdx] and oldId and gearTypeById[oldId] == cand.itemType then
                        finalSlot[sIdx] = cand.id
                        placed = true
                        break
                    end
                end
                if not placed then table.insert(stillRem, cand) end
            end

            local remIdx = 1
            for sIdx = 1, maxSlots do
                if not finalSlot[sIdx] and stillRem[remIdx] then
                    finalSlot[sIdx] = stillRem[remIdx].id
                    remIdx += 1
                end
            end

            for sIdx = 1, maxSlots do
                local targetId = finalSlot[sIdx]
                if targetId and curSlots[sIdx] ~= targetId then
                    local targetType = gearTypeById[targetId]
                    for otherSlot = 1, maxSlots do
                        if otherSlot ~= sIdx and curSlots[otherSlot] and gearTypeById[curSlots[otherSlot]] == targetType then
                            SafeInvoke("Gear", "unequip", u.key, otherSlot)
                            curSlots[otherSlot] = nil
                            task.wait(0.08)
                        end
                    end
                    local ok, res = SafeInvoke("Gear", "equip", u.key, sIdx, targetId)
                    if ok and type(res) == "table" and res.ok then
                        changes += 1
                        curSlots[sIdx] = targetId
                    end
                    task.wait(0.12)
                end
            end
        end

        if showFeedback then
            if changes > 0 then
                Notify("Smart Equip (" .. profile:match("^([^%(]+)") .. ")", "Updated " .. changes .. " gear slot(s) across your team!", Colors.Success, 3.5)
            else
                Notify("Smart Equip", "Your team already has the optimal gear for '" .. profile .. "'!", Colors.TextMuted, 3)
            end
        end
        return changes
    end

    function Logic.SmartEquipBestPet(showFeedback)
        local d = Logic.GetPlayerData()
        if not d or type(d.petBag) ~= "table" or not PetsMod or not PetsMod.Defs then
            if showFeedback then
                Notify("Best Pet", "No pets found in your Pet Bag.", Colors.TextMuted, 3)
            end
            return false
        end

        local profile = States.equipProfile or "Balanced (Role-Aware)"
        local bestId, bestScore, bestName = nil, -1, ""
        for pid, pet in pairs(d.petBag) do
            if type(pet) == "table" and pet.k then
                local def = PetsMod.Defs[pet.k]
                if def then
                    local rarity = tonumber(def.rarity) or 1
                    local stars = tonumber(pet.st) or 0
                    local shiny = (PetsMod.IsShiny and PetsMod.IsShiny(pet)) and 1 or 0
                    local roleBonus
                    if profile == "Full DPS (Speed / Boss)" then
                        roleBonus = (def.role == "attack" and 220) or (def.role == "support" and 140) or 30
                    elseif profile == "Survival (High Wave / Abyss)" then
                        roleBonus = (def.role == "support" and 220) or (def.role == "defense" and 160) or 80
                    else
                        roleBonus = (def.role == "support" and 160) or (def.role == "attack" and 120) or 50
                    end

                    local statSum, statN = 0, 0
                    if type(pet.s) == "table" then
                        for _, sv in pairs(pet.s) do
                            if type(sv) == "number" then
                                statSum += sv
                                statN += 1
                            end
                        end
                    end
                    local avgQ = statN > 0 and (statSum / statN) or 1
                    local score = rarity * 10000
                        + (def.secret and 3000 or 0)
                        + shiny * 1500
                        + stars * 400
                        + roleBonus
                        + avgQ * 120

                    if score > bestScore then
                        bestScore = score
                        bestId = pid
                        bestName = def.name or pet.k
                    end
                end
            end
        end

        if not bestId then
            if showFeedback then Notify("Best Pet", "No valid pets in Pet Bag.", Colors.TextMuted, 3) end
            return false
        end
        if d.petId == bestId then
            if showFeedback then
                Notify("Best Pet", "Already equipping your best pet (" .. bestName .. ")!", Colors.TextMuted, 3)
            end
            return false
        end

        local ok, res = SafeInvoke("Pet", "equip", bestId)
        if ok and type(res) == "table" and res.ok then
            Notify("Best Pet", "Equipped best pet: " .. bestName .. "!", Colors.Success, 3.5)
            return true
        end
        return false
    end

    function Logic.Resync()
        SafeFire("Resync")
        Notify("System", "Resync sent to server.", Colors.Electric, 2.5)
    end

    -- ====================== AUTOMATION LOOPS ======================
    -- 1. Smart Focus Target Loop
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            if States.autoFocusTarget and FieldModule and type(FieldModule.views) == "table" then
                pcall(function()
                    local bestFoe, bestScore = nil, nil
                    local prio = States.targetPriority or "Lowest HP"

                    for _, v in pairs(FieldModule.views) do
                        if type(v) == "table" and v.alive and v.id and v.side == "foe" then
                            local score
                            if prio == "Lowest HP" then
                                score = -(tonumber(v.hp) or math.huge)
                            elseif prio == "Highest Energy" then
                                score = tonumber(v.energy) or 0
                            else
                                score = (v.boss and 1e15 or 0) + (v.elite and 1e12 or 0) + (tonumber(v.maxHp) or 0)
                            end
                            if not bestScore or score > bestScore then
                                bestScore = score
                                bestFoe = v
                            end
                        end
                    end

                    if bestFoe and FieldModule.focus ~= bestFoe.id then
                        SafeFire("Target", bestFoe.id)
                    end
                end)
                task.wait(States.targetDelay or 0.25)
            else
                task.wait(0.4)
            end
        end
    end)

    -- 2. Unified Smart Mode Scheduler (World Boss -> Guild Boss -> Story -> Boss Rush -> Elem Rush -> Arena)
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            local anyMode = States.autoWorldBoss or States.autoGuildBoss or States.autoStory
                or States.autoBossRush or States.autoElemRush or States.autoArena

            if anyMode then
                if States.autoWorldBoss and Logic.GetWorldBossStatus().up then
                    if Logic.CanEnterMode("worldboss") then
                        Logic.FightWorldBoss(true)
                        task.wait(States.bossDelay or 2.0)
                    else
                        task.wait(0.8)
                    end
                elseif States.autoGuildBoss then
                    if not Logic.IsInGuild() then
                        AutoStopState("autoGuildBoss", "Guild Boss Stopped", "You are not in a Guild.", Colors.Warning)
                    elseif Logic.CanEnterMode("gboss") then
                        local ok, reason = Logic.FightGuildBoss(true)
                        if not ok and reason and reason ~= "failed" then
                            AutoStopState("autoGuildBoss", "Guild Boss Done", tostring(reason), Colors.Success)
                        end
                        task.wait(States.bossDelay or 2.0)
                    else
                        task.wait(0.8)
                    end
                elseif States.autoStory then
                    if Logic.CanEnterMode("story") then
                        local ok, err = Logic.StartStoryResolved(true)
                        if not ok and err and err ~= "Server did not respond" then
                            AutoStopState("autoStory", "Auto Story Stopped", tostring(err), Colors.Warning)
                        end
                        task.wait(States.storyDelay or 1.2)
                    else
                        task.wait(0.6)
                    end
                elseif States.autoBossRush then
                    if Logic.GetBossRushCooldown() <= 0 and Logic.CanEnterMode("bossrush") then
                        local ok, reason = Logic.StartBossRush(true)
                        if not ok and reason and reason ~= "cooldown" and reason ~= "failed" then
                            AutoStopState("autoBossRush", "Boss Rush Stopped", tostring(reason), Colors.Warning)
                        end
                        task.wait(States.bossDelay or 2.0)
                    else
                        task.wait(1.5)
                    end
                elseif States.autoElemRush then
                    local winsLeft, keys, teamOk = Logic.GetElemRushStatus()
                    if winsLeft <= 0 and keys <= 0 then
                        AutoStopState("autoElemRush", "Elemental Rush Done", "Daily limit reached (0/3) & 0 Keys.", Colors.Success)
                    elseif not teamOk then
                        AutoStopState("autoElemRush", "Elemental Rush Blocked", "Set a valid elemental team for " .. tostring(States.selectedElemRush) .. " first!", Colors.Warning)
                    elseif Logic.CanEnterMode("elemrush") then
                        local ok, reason = Logic.StartElemRush()
                        if not ok and reason ~= "failed" then
                            AutoStopState("autoElemRush", "Elemental Rush Stopped", tostring(reason), Colors.Warning)
                        end
                        task.wait(States.bossDelay or 2.0)
                    else
                        task.wait(0.8)
                    end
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

    -- 3. Periodic AFK Farm Loop (Claim All, Tavern, Token Shop, Bags, Fuse, Hatch, Smart Equip)
    task.spawn(function()
        local lastClaim, lastTavern, lastBagEgg, lastShop, lastEquip = 0, 0, 0, 0, 0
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
            if (States.autoOpenBags or States.autoHatchEggs or States.autoFusePets) and (now - lastBagEgg) >= 12 then
                lastBagEgg = now
                if States.autoOpenBags then Logic.OpenAllBags(false) end
                if States.autoFusePets then Logic.SmartFuseDuplicatePets(false) end
                if States.autoHatchEggs then Logic.HatchAvailableEggs(false) end
            end
            if States.autoTokenShop and (now - lastShop) >= 25 then
                lastShop = now
                Logic.BuyTokenShopTargets(false)
            end
            if (States.autoSmartEquip or States.autoBestPet) and (now - lastEquip) >= 20 then
                lastEquip = now
                if States.autoSmartEquip then Logic.SmartEquipGear(false) end
                if States.autoBestPet then Logic.SmartEquipBestPet(false) end
            end
            task.wait(1)
        end
    end)

    -- ====================== ANTI AFK (PREVENTS 20m KICK & 18m REJOIN) ======================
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
