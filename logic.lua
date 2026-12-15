-- ======================================================================
-- Miracle Hub — logic.lua  [ANIME PIXEL LEGENDS]
-- Game logic + automation module.
-- ======================================================================

return function(ctx)
    local Colors            = ctx.Colors
    local States            = ctx.States
    local Data              = ctx.Data
    local player            = ctx.player
    local UserInputService  = ctx.UserInputService
    local RunService        = ctx.RunService
    local ReplicatedStorage = ctx.ReplicatedStorage
    local SESSION           = ctx.SESSION

    local Notify        = ctx.UI.Notify
    local humanoid      = ctx.humanoid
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

    local FieldModule, PlayerDataModule, BannerUIModule
    pcall(function()
        local client = ReplicatedStorage:FindFirstChild("Client")
        if client then
            local f = client:FindFirstChild("Field")
            if f then FieldModule = require(f) end
            local pd = client:FindFirstChild("PlayerData")
            if pd then PlayerDataModule = require(pd) end
            local bu = client:FindFirstChild("BannerUI")
            if bu then BannerUIModule = require(bu) end
        end
    end)

    function Logic.GetPlayerData()
        if not PlayerDataModule then return nil end
        local ok, data = pcall(function()
            return PlayerDataModule.Get and PlayerDataModule.Get() or nil
        end)
        return ok and data or nil
    end

    function Logic.IsInBattle()
        if not FieldModule or type(FieldModule.views) ~= "table" then return false end
        for _, v in pairs(FieldModule.views) do
            if type(v) == "table" and v.side == "foe" and v.alive then
                return true
            end
        end
        return false
    end

    -- ====================== STORY & STAGE HELPERS ======================
    function Logic.GetSelectedStageNumber()
        local chIdx = 1
        for i, name in ipairs(Data.CHAPTERS) do
            if name == States.selectedChapter then
                chIdx = i
                break
            end
        end
        local stIdx = 1
        for i, name in ipairs(Data.STAGES) do
            if name == States.selectedStage then
                stIdx = i
                break
            end
        end
        return (chIdx - 1) * 5 + stIdx, chIdx, stIdx
    end

    function Logic.StartSelectedStory()
        local stageNum = Logic.GetSelectedStageNumber()
        local diffId = Data.DIFF_ID[States.selectedDiff] or 1
        local ok, res = SafeInvoke("Story", "start", stageNum, diffId)
        if ok and type(res) == "table" and res.ok == false and res.msg then
            Notify("Story", tostring(res.msg), Colors.Warning, 3)
        end
        return ok, res
    end

    function Logic.StartChapterSpeedrun()
        local _, chIdx = Logic.GetSelectedStageNumber()
        local diffId = Data.DIFF_ID[States.selectedDiff] or 1
        local startStage = (chIdx - 1) * 5 + 1
        local ok, res = SafeInvoke("Story", "run", startStage, diffId)
        if ok and type(res) == "table" then
            if res.ok then
                Notify("Speedrun", "Started Chapter " .. chIdx .. " speedrun!", Colors.Success, 3)
            elseif res.msg then
                Notify("Speedrun", tostring(res.msg), Colors.Warning, 3)
            end
        end
        return ok, res
    end

    function Logic.ToggleInGameAuto()
        local d = Logic.GetPlayerData()
        local current = d and d.auto == true or false
        SafeFire("Setting", "auto", not current)
        Notify("Combat", "In-Game Auto: " .. (not current and "ON" or "OFF"), (not current) and Colors.Success or Colors.TextMuted, 2.5)
    end

    -- ====================== BOSS & RAID HELPERS ======================
    function Logic.FightWorldBoss()
        local ok, res = SafeInvoke("WorldBoss", "fight")
        if ok and type(res) == "table" and res.ok == false and res.msg then
            Notify("World Boss", tostring(res.msg), Colors.Warning, 3)
        end
        return ok, res
    end

    function Logic.StartBossRush()
        local bossId = Data.BOSS_RUSH_ID[States.selectedBossRush] or "bj_sand"
        local ok, res = SafeInvoke("Rush", "start", bossId)
        if ok and type(res) == "table" and res.ok == false and res.msg then
            Notify("Boss Rush", tostring(res.msg), Colors.Warning, 3)
        end
        return ok, res
    end

    function Logic.StartElemRush()
        local bossId = Data.ELEM_RUSH_ID[States.selectedElemRush] or "er_puck"
        local ok, res = SafeInvoke("Elem", "start", bossId)
        if ok and type(res) == "table" and res.ok == false and res.msg then
            Notify("Elem Rush", tostring(res.msg), Colors.Warning, 3)
        end
        return ok, res
    end

    function Logic.StartRaid()
        local ok, res = SafeInvoke("Raid", "start")
        if ok and type(res) == "table" and res.ok == false and res.msg then
            Notify("Raid", tostring(res.msg), Colors.Warning, 3)
        end
        return ok, res
    end

    -- ====================== SUMMON, CLAIM & RAMEN HELPERS ======================
    function Logic.RollBanner(amountOverride, freeMode)
        local amount = tonumber(amountOverride or States.selectedRollAmount) or 10
        local bannerId = Data.BANNER_ID[States.selectedBanner]
        local featured = nil
        local tierId = nil

        if bannerId == nil and BannerUIModule then
            pcall(function()
                if BannerUIModule.FeaturedNow then
                    featured = BannerUIModule.FeaturedNow()
                end
            end)
        end
        if not freeMode and BannerUIModule then
            pcall(function()
                if BannerUIModule.TierId then
                    tierId = BannerUIModule.TierId()
                end
            end)
        end

        local arg3 = freeMode and "free" or nil
        local ok, res = SafeInvoke("Roll", amount, bannerId, arg3, featured, tierId)
        if ok and type(res) == "table" and res.ok == false and res.msg then
            Notify("Summon", tostring(res.msg), Colors.Warning, 3)
        end
        return ok, res
    end

    function Logic.ClaimRewards(kind)
        local ok, res = SafeInvoke("Claim", kind or "all")
        if ok and type(res) == "table" and res.ok then
            Notify("Claim", "Claimed " .. tostring(kind or "all") .. " rewards!", Colors.Success, 2.5)
        end
        return ok, res
    end

    function Logic.CookMeal()
        local mealId = Data.MEAL_ID[States.selectedMeal] or "onigiri"
        local amt = math.max(1, math.floor(tonumber(States.cookAmount) or 1))
        local ok, res = SafeInvoke("Ramen", "cook", mealId, amt)
        if ok and type(res) == "table" then
            if res.ok then
                Notify("Ramen", "Cooked " .. amt .. "x " .. States.selectedMeal, Colors.Success, 3)
            elseif res.msg then
                Notify("Ramen", tostring(res.msg), Colors.Warning, 3)
            end
        end
        return ok, res
    end

    function Logic.Resync()
        SafeFire("Resync")
        Notify("System", "Resync sent to server.", Colors.Electric, 2.5)
    end

    -- ====================== AUTOMATION LOOPS ======================
    -- 1. Auto Combat (Specials & Gear Abilities)
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            if (States.autoSpecial or States.autoGearAbility) and FieldModule and type(FieldModule.views) == "table" then
                pcall(function()
                    for _, v in pairs(FieldModule.views) do
                        if type(v) == "table" and v.side == "team" and v.alive and v.id then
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
                        end
                    end
                end)
                task.wait(States.combatDelay or 0.25)
            else
                task.wait(0.4)
            end
        end
    end)

    -- 2. Auto Story Loop
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            if States.autoStory then
                if not Logic.IsInBattle() then
                    Logic.StartSelectedStory()
                end
                task.wait(States.storyDelay or 2.0)
            else
                task.wait(0.5)
            end
        end
    end)

    -- 3. Auto Bosses / Raid Loop
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            if States.autoWorldBoss or States.autoBossRush or States.autoElemRush or States.autoRaid then
                if not Logic.IsInBattle() then
                    if States.autoWorldBoss then
                        Logic.FightWorldBoss()
                    elseif States.autoBossRush then
                        Logic.StartBossRush()
                    elseif States.autoElemRush then
                        Logic.StartElemRush()
                    elseif States.autoRaid then
                        Logic.StartRaid()
                    end
                end
                task.wait(States.bossDelay or 2.5)
            else
                task.wait(0.5)
            end
        end
    end)

    -- 4. Auto Roll (Summon) Loop
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            if States.autoRoll then
                local ok, res = Logic.RollBanner()
                if ok and type(res) == "table" and res.ok == false and res.shop then
                    States.autoRoll = false
                    Notify("Auto Summon", "Not enough gems — stopped.", Colors.Warning, 4)
                end
                task.wait(States.rollDelay or 1.2)
            else
                task.wait(0.5)
            end
        end
    end)

    -- 5. Auto Claim Loop
    task.spawn(function()
        while _G._MiracleHubSession == SESSION do
            if States.autoClaim then
                SafeInvoke("Claim", "all")
                SafeInvoke("Claim", "daily")
                SafeInvoke("Claim", "group")
                task.wait(States.claimDelay or 15)
            else
                task.wait(1)
            end
        end
    end)

    -- ====================== VISUALS + MOVEMENT LOCK (GENERIC) ======================
    RunService.Heartbeat:Connect(function()
        local lighting = game:GetService("Lighting")
        if not Logic._lightingDefaults then
            Logic._lightingDefaults = {
                Brightness     = lighting.Brightness,
                Ambient        = lighting.Ambient,
                OutdoorAmbient = lighting.OutdoorAmbient,
                FogStart       = lighting.FogStart,
                FogEnd         = lighting.FogEnd,
                GlobalShadows  = lighting.GlobalShadows,
            }
        end
        local defaults = Logic._lightingDefaults
        if States.fullBright then
            lighting.Brightness     = States.brightness
            lighting.Ambient        = Color3.fromRGB(255, 255, 255)
            lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
        else
            lighting.Brightness     = defaults.Brightness
            lighting.Ambient        = defaults.Ambient
            lighting.OutdoorAmbient = defaults.OutdoorAmbient
        end
        if States.noFog then
            lighting.FogEnd   = 100000
            lighting.FogStart = 100000
        else
            lighting.FogEnd   = defaults.FogEnd
            lighting.FogStart = defaults.FogStart
        end
        if States.noShadows then
            lighting.GlobalShadows = false
        else
            lighting.GlobalShadows = defaults.GlobalShadows
        end

        if humanoid and not Logic._humanoidDefaults then
            Logic._humanoidDefaults = {
                WalkSpeed    = humanoid.WalkSpeed,
                JumpPower    = humanoid.UseJumpPower and humanoid.JumpPower or nil,
                JumpHeight   = (not humanoid.UseJumpPower) and humanoid.JumpHeight or nil,
                UseJumpPower = humanoid.UseJumpPower,
            }
        end
        local humDefaults = Logic._humanoidDefaults

        if States.lockWalkSpeed and humanoid then
            humanoid.WalkSpeed = States.walkSpeed
        elseif humanoid and humDefaults then
            humanoid.WalkSpeed = humDefaults.WalkSpeed
        end

        if States.lockJumpPower and humanoid then
            if humanoid.UseJumpPower then
                humanoid.JumpPower = States.jumpPower
            else
                humanoid.JumpHeight = (States.jumpPower * States.jumpPower) / (2 * 196.2)
            end
        elseif humanoid and humDefaults then
            if humanoid.UseJumpPower and humDefaults.JumpPower then
                humanoid.JumpPower = humDefaults.JumpPower
            elseif not humanoid.UseJumpPower and humDefaults.JumpHeight then
                humanoid.JumpHeight = humDefaults.JumpHeight
            end
        end
    end)

    -- ====================== FLY (GENERIC) ======================
    local flyBody = nil
    RunService.Heartbeat:Connect(function()
        if States.fly and player.Character then
            local root = player.Character:FindFirstChild("HumanoidRootPart")
            if root then
                if not flyBody or not flyBody.Parent then
                    flyBody = Instance.new("BodyVelocity")
                    flyBody.MaxForce = Vector3.new(1e6, 1e6, 1e6)
                    flyBody.Parent = root
                end
                local vel = Vector3.new()
                local cam = game:GetService("Workspace").CurrentCamera
                local cf = cam.CFrame
                if not ctx.isMobile then
                    if UserInputService:IsKeyDown(Enum.KeyCode.W) then vel += cf.LookVector end
                    if UserInputService:IsKeyDown(Enum.KeyCode.S) then vel -= cf.LookVector end
                    if UserInputService:IsKeyDown(Enum.KeyCode.A) then vel -= cf.RightVector end
                    if UserInputService:IsKeyDown(Enum.KeyCode.D) then vel += cf.RightVector end
                    if UserInputService:IsKeyDown(Enum.KeyCode.Space) then vel += Vector3.new(0, 1, 0) end
                    if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then vel -= Vector3.new(0, 1, 0) end
                end
                flyBody.Velocity = vel.Magnitude > 0 and vel.Unit * States.flySpeed or Vector3.new()
            end
        else
            if flyBody then flyBody:Destroy() flyBody = nil end
        end
    end)

    -- Infinite jump
    UserInputService.JumpRequest:Connect(function()
        if States.infiniteJump and humanoid then
            humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end)

    -- ====================== ANTI AFK (GENERIC) ======================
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

    UserInputService.InputBegan:Connect(function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.Keyboard
            or t == Enum.UserInputType.MouseButton1
            or t == Enum.UserInputType.MouseButton2
            or t == Enum.UserInputType.MouseButton3
            or t == Enum.UserInputType.Touch
            or t == Enum.UserInputType.Gamepad1 then
            _lastRealInput = os.clock()
        end
    end)

    UserInputService.InputChanged:Connect(function(input)
        local t = input.UserInputType
        if t == Enum.UserInputType.MouseMovement
            or t == Enum.UserInputType.MouseWheel
            or t == Enum.UserInputType.Touch then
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
                    if VirtualUser.CaptureController then
                        VirtualUser:CaptureController()
                    end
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

    local ANTI_AFK_INTERVAL = 60
    task.spawn(function()
        _afkStats.active = true
        local countdown  = ANTI_AFK_INTERVAL

        while _G._MiracleHubSession == SESSION do
            task.wait(1)
            if States.antiAfk then
                countdown = countdown - 1
                _afkStats.nextTriggerIn = math.max(countdown, 0)
                if countdown <= 0 then
                    countdown = ANTI_AFK_INTERVAL
                    local idleSec = os.clock() - _lastRealInput
                    if idleSec >= _IDLE_THRESHOLD then
                        TriggerAntiAfk()
                    else
                        _afkStats.skippedActive = _afkStats.skippedActive + 1
                    end
                end
            else
                countdown = ANTI_AFK_INTERVAL
                _afkStats.nextTriggerIn = ANTI_AFK_INTERVAL
            end
        end
        _afkStats.active = false
    end)

    player.Idled:Connect(function()
        if States.antiAfk then
            TriggerAntiAfk()
        end
    end)

    ctx._triggerAntiAfk = TriggerAntiAfk

    -- ====================== CHARACTER RESPAWN HANDLER ======================
    player.CharacterAdded:Connect(function(char)
        ctx.character = char
        humanoid = char:WaitForChild("Humanoid")
        ctx.humanoid = humanoid
        flyBody = nil
        Logic._humanoidDefaults = nil
    end)

    ctx.Logic = Logic
    return ctx
end
