-- BUILD A BOAT FOR TREASURE hub, made with Cool GUI. Loaded by hub.lua.
--
-- How the game works (from its own scripts and tried live, 2026-12-26):
--   River: 9 stages of 770 studs, cave i starts at z = 1369 + 770 * (i - 1). About every 2 seconds the server looks where you are and
--     writes the stage in OtherData.Stage1 to Stage9. It counts inside the solid cave walls too, but not under the river bed (y -60).
--   Chest: touching GoldenChest.Trigger sets OtherData.End after about 3 seconds, a Gold Block follows 6 seconds later, and 5 seconds
--     after that you respawn. Going to the chest without the stages gives nothing. Until you respawn the first stages don't count again.
--   Gold: 8 for the start and each stage, 25 for the chest, times 1.25 (group) and 2 (Double Gold pass). A stage you never saw gives
--     a treasure as well. ClaimRiverResultsGold:FireServer() pays it and works right after the chest: no need to wait for the window.
--   Building: BuildingTool.RF:InvokeServer(name, how many you own, target part, CFrame relative to it, anchored, CFrame, nil, false).
--     The tool must be in your hand, distance doesn't matter. ScalingTool.RF(model, size, CFrame) also moves and turns.
--     PaintingTool.RF({ { model, color }, ... }). DeleteTool.RF(model). A stretched block costs its volume divided by 8, at least 1.
--   Quests: QuestMakerEvent:FireServer(number), 0 stops it. Only the team leader, and only with an empty plot.
--   Codes: CheckCodeFunction:InvokeServer(text) returns whether it worked.
--     Cloud, Target, Ramp: touch a part. Find Me: click a block five times from within 10 studs. Invasion (101, 16 to 29 December):
--     put one block down, launch, stay alive for 4 minutes; high above the plot nothing reaches you.
--   Easter eggs: OtherStages holds 9 stages and swaps them while you play, so secret stages come and go. A wall that hides something is the
--     only part with a BreakEvent and no RockScript; explosions open it.
--     Wizard Room (always there): touch the DirtPart with a script in ForestStage.TerrainWall1, click the five books by color, touch
--     PlushieRewardPart. The room stays open for the whole server. A wrong book drops exploding pumpkins for 13 seconds.
--     Arcade: 24 lights, 0.133 seconds each. Which one wins is not known: the account had the plushie and all 24 did nothing.
--     How the other eggs work comes from player guides (the wiki and videos), not from the game.
-- Tried live on 2026-12-26: Auto Gold (237 gold and 1 Gold Block a run, about 31 seconds, with group and Double Gold), out of sight under the chest,
--   building and removing (Castle, Pirate Ship, House, Rocket, Your Text, Ferris Wheel, Heart, Spiral Staircase and all ten added in v1.1), the codes (hi, =D and =P gave
--   5 gold each, the other three were refused). The five quests were done with test scripts that work the same way.
--   The Easter Eggs tab: Go, the marked hut, the Arcade button, and the Wizard Room button with the door already open (the books were clicked by a test script).
-- Not tried live: the Wizard Room button with a closed door, Grab Open Treasures, the eggs behind explosions, the Do Quests button itself (the account had them all), Pyramid and Rainbow Helix, Share Blocks, farming for hours.
-- Left alone on purpose: the test place, admin things, PromptRobuxEvent and everything else that costs Robux.

local env = (type(getgenv) == "function" and getgenv()) or _G
local shared = env._UniversalHub -- set by hub.lua, which keeps a copy of every download for when GitHub is down
local function download(url) return shared and shared.get(url) or game:HttpGet(url, true) end
local CoolGUI = loadstring(download("https://raw.githubusercontent.com/Qryptic0/cool-gui/refs/tags/v3.14/library.lua"))()

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalPlayer = game:GetService("Players").LocalPlayer

local UI = CoolGUI.new({
    title        = "Build A Boat",
    subtitle     = "Yoki",
    version      = "v1.1",
    glyph        = "B",
    theme        = "obsidian",
    configFolder = "BuildABoatForTreasure",
})
local kit = loadstring(download("https://raw.githubusercontent.com/Qryptic0/yoki/main/kit.lua"))()(UI)

local catMain, catWorld, catMisc = UI:addCategory("Main"), UI:addCategory("World"), UI:addCategory("Misc")
local tabFarm = UI:addTab("Gold Farm", catMain, { icon = "coin" })
local tabBuild = UI:addTab("Auto Builder", catMain, { icon = "box" })
local tabFree = UI:addTab("Free Stuff", catMain, { icon = "gift" })
local tabEggs = UI:addTab("Easter Eggs", catMain, { icon = "search" })
local tabMove = UI:addTab("Movement", catWorld, { icon = "map" })
local tabTools = UI:addTab("Tools", catMisc, { icon = "sliders" })
local tabSettings = UI:addTab("Settings", catMisc, { icon = "gear" })

-- Only one thing at a time may move you or hold your tools: "farm", "build", "quest" or "easter egg". The farm steps aside for the others.
local busy = nil

-- === THE GAME ===
local function find(root, ...)
    for _, name in ipairs({ ... }) do
        root = root and root:FindFirstChild(name)
    end
    return root
end
local function need(root, ...)
    return find(root, ...) or error(table.concat({ ... }, ".") .. " is gone", 0)
end
local function saved(name) -- a number or text the game keeps for you, or nil
    local v = find(LocalPlayer, "OtherData", name)
    return v and v.Value
end
local function owned(name)
    local v = find(LocalPlayer, "Data", name)
    return v and v.Value or 0
end
local function plot()
    local team = LocalPlayer.Team
    if not team then return nil end
    for _, part in ipairs(workspace:GetChildren()) do -- a second part with the same name exists sometimes, without the remote
        if part.Name == tostring(team.TeamColor) .. "Zone" and part:FindFirstChild("VoteLaunchRE") then return part end
    end
end
local function comma(n)
    local s = tostring(math.floor(n + 0.5))
    while true do
        local more, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        s = more
        if k == 0 then return s end
    end
end
-- Keeps you at a spot until done() is true. Returns whether that happened in time
local function hold(cf, seconds, done, go)
    local from = os.clock()
    while os.clock() - from < seconds and UI:isAlive() and (not go or go()) do
        local _, hum, root = kit.parts()
        if root then
            if hum.SeatPart then hum.Sit = false end
            root.CFrame = cf
            root.AssemblyLinearVelocity = Vector3.zero
        end
        if done and done() then return true end
        task.wait()
    end
    return false
end
local function goHome()
    local zone = plot()
    local _, _, root = kit.parts()
    if not (zone and root) then return end
    root.CFrame = CFrame.new(zone.CFrame:PointToWorldSpace(Vector3.new(0, zone.Size.Y / 2 + 5, zone.Size.Z / 2 - 12)))
    root.AssemblyLinearVelocity = Vector3.zero
end

-- === GOLD FARM ===
do
    local group = tabFarm:addGroup("Gold Farm", true)
    local runs, gold, blocks, from, doing = 0, 0, 0, nil, "Off"

    local function going() return kit.on.goldFarm and (busy == nil or busy == "farm") end
    -- The middle of a solid cave wall, so nobody sees you
    local function hidingSpot(stage)
        local cave = need(workspace, "BoatStages", "NormalStages", "CaveStage" .. stage)
        local best, most = nil, 0
        for _, model in ipairs(cave:GetChildren()) do
            local wall = model.Name == "TerrainWall" and model:FindFirstChild("StonePart")
            if wall and wall.Size.Y > most then best, most = wall, wall.Size.Y end
        end
        if not best then error("the cave walls look different", 0) end
        return CFrame.new(best.Position + Vector3.new(0, 0, 5))
    end

    local function run()
        local missed = 0
        for stage = 1, 9 do
            if (saved("Stage" .. stage) or "") == "" then
                doing = ("Stage %d of 9"):format(stage)
                local counted = hold(hidingSpot(stage), 8, function() return (saved("Stage" .. stage) or "") ~= "" end, going)
                if not going() then return end
                if not counted then missed += 1 end
            end
        end
        if missed >= 5 then error("the river stages don't count any more", 0) end

        doing = "Treasure chest"
        local chest = need(workspace, "BoatStages", "NormalStages", "TheEnd", "GoldenChest", "Trigger")
        local body, goldThen, blocksThen = LocalPlayer.Character, owned("Gold"), owned("GoldBlock")
        local under = chest.CFrame * CFrame.new(0, -7, 0) -- under the chest, your head touches it
        if not hold(under, 12, function() return (saved("End") or "") ~= "" end, going) then
            if going() then error("the chest didn't open", 0) end
            return
        end
        need(workspace, "ClaimRiverResultsGold"):FireServer()
        runs += 1
        doing = "Waiting for the Gold Block"
        hold(under, 10, function() return owned("GoldBlock") > blocksThen end, going)
        gold += math.max(0, owned("Gold") - goldThen)
        blocks += math.max(0, owned("GoldBlock") - blocksThen)
        doing = "Waiting to respawn"
        hold(under, 12, function() return LocalPlayer.Character ~= body end, going)
        local t = os.clock()
        while going() and not kit.parts() and os.clock() - t < 10 do task.wait(0.1) end
    end

    kit.toggle(group, "Auto Gold", "Goes down the river by itself for gold and Gold Blocks, about 30 seconds a run. It hides you inside the cave walls and under the chest.", "goldFarm", false, function(on)
        if on then
            runs, gold, blocks, from = 0, 0, 0, os.clock()
        end
    end)
    kit.auto("goldFarm", 0.2, function()
        if busy then doing = "Waiting: " .. busy return end
        busy = "farm"
        local ok, err = pcall(run)
        if busy == "farm" then busy = nil end
        if not kit.on.goldFarm then
            doing = "Off"
            if not busy then goHome() end
        end
        if not ok then error(err, 0) end
    end)
    group:addBanner("Farming can get you banned. Hiding only keeps other players from seeing you, the game itself can still notice.", "warning")

    local grid = group:addStatGrid({
        { id = "doing", label = "Now", value = "Off" }, { id = "runs", label = "Runs", value = "0" },
        { id = "gold", label = "Gold earned", value = "0" }, { id = "blocks", label = "Gold Blocks earned", value = "0" },
        { id = "goldHour", label = "Gold per hour", value = "-" }, { id = "blocksHour", label = "Gold Blocks per hour", value = "-" },
        { id = "goldAll", label = "Your gold", value = "-" }, { id = "blocksAll", label = "Your Gold Blocks", value = "-" },
    }, 2)
    UI:loop(1, function()
        local hours = from and math.max(os.clock() - from, 1) / 3600
        grid.setMany({
            doing = kit.on.goldFarm and doing or "Off", runs = tostring(runs), gold = comma(gold), blocks = comma(blocks),
            goldAll = comma(owned("Gold")), blocksAll = comma(owned("GoldBlock")),
        })
        if kit.on.goldFarm and runs > 0 then
            grid.setMany({ goldHour = comma(gold / hours), blocksHour = comma(blocks / hours) })
        end
    end)
end

-- === DESIGNS ===
-- Each one fills a list of parts: centre, size, color and turn (optional), in studs. The ground is y = 0, the river is at +z.
local designs, order = {}, {}
do
    local rgb = Color3.fromRGB
    local STONE, DARK, WHITE = rgb(150, 150, 158), rgb(70, 70, 80), rgb(240, 240, 240)
    local WOOD, BROWN, RED = rgb(158, 108, 64), rgb(96, 62, 38), rgb(196, 48, 48)
    local GOLD, BLUE, GREEN = rgb(255, 196, 46), rgb(64, 128, 230), rgb(76, 160, 82)
    local function design(name, fn)
        table.insert(order, name)
        designs[name] = function(text)
            local list = {}
            fn(function(x, y, z, sx, sy, sz, color, turn)
                table.insert(list, { at = Vector3.new(x, y, z), size = Vector3.new(sx, sy, sz), color = color, turn = turn })
            end, text)
            return list
        end
    end
    local function rainbow(share) return Color3.fromHSV(share % 1, 0.75, 1) end
    -- A long part from one point to another, in the x-y plane
    local function beam(add, x1, y1, x2, y2, z, thick, deep, color)
        local dx, dy = x2 - x1, y2 - y1
        add((x1 + x2) / 2, (y1 + y2) / 2, z, math.sqrt(dx * dx + dy * dy), thick, deep, color, CFrame.Angles(0, 0, math.atan2(dy, dx)))
    end

    design("Castle", function(add)
        add(0, 0.5, 0, 56, 1, 56, GREEN)
        for _, side in ipairs({ -1, 1 }) do
            add(side * 25, 8, 0, 2, 14, 42, STONE)
            add(side * 13.5, 8, 25, 17, 14, 2, STONE) -- left and right of the gate
            for z = -18, 18, 6 do add(side * 25, 16, z, 2, 2, 3, DARK) end
            for _, z in ipairs({ -25, 25 }) do -- corner towers
                add(side * 25, 12, z, 8, 22, 8, STONE)
                add(side * 25, 23.5, z, 10, 1, 10, DARK)
                for step = 0, 3 do add(side * 25, 25 + step * 2, z, 8 - step * 2, 2, 8 - step * 2, RED) end
                add(side * 25, 12, z + (z > 0 and 4 or -4), 2, 5, 0.6, GOLD)
            end
        end
        add(0, 8, -25, 42, 14, 2, STONE)
        for x = -18, 18, 6 do
            add(x, 16, -25, 3, 2, 2, DARK)
            add(x, 16, 25, 3, 2, 2, DARK)
        end
        add(0, 13, 25, 10, 4, 2, STONE)
        for x = -4, 4, 2 do add(x, 6, 25, 0.5, 10, 0.5, DARK) end
        add(0, 12, -8, 14, 22, 14, STONE) -- the keep
        add(0, 23.5, -8, 16, 1, 16, DARK)
        for step = 0, 4 do add(0, 25.5 + step * 3, -8, 13 - step * 2.7, 3, 13 - step * 2.7, BLUE) end
        add(0, 43, -8, 0.6, 8, 0.6, WOOD)
        add(3, 45.5, -8, 5, 3, 0.4, GOLD)
        add(0, 4, -0.8, 6, 6, 0.6, BROWN)
        for _, x in ipairs({ -5, 5 }) do add(x * 0.8, 15, -0.8, 2.5, 5, 0.6, GOLD) end
    end)

    design("Pyramid", function(add)
        for step = 0, 9 do
            local wide = 38 - step * 3.6
            add(0, 1.5 + step * 3, 0, wide, 3, wide, step % 2 == 0 and rgb(226, 190, 118) or rgb(208, 170, 98))
        end
        add(0, 31.5, 0, 3.4, 3, 3.4, GOLD)
        add(0, 4, 19.3, 7, 8, 1.4, DARK)
        for _, x in ipairs({ -10, 10 }) do
            add(x, 1, 24, 4, 2, 4, STONE)
            add(x, 9, 24, 2, 14, 2, rgb(226, 190, 118))
            add(x, 17, 24, 2.6, 2, 2.6, GOLD)
        end
    end)

    design("House", function(add)
        add(0, 0.5, 0, 34, 1, 28, STONE)
        for _, side in ipairs({ -1, 1 }) do
            add(side * 14, 7, 0, 1, 12, 22, WHITE)
            add(side * 14.6, 7, 0, 0.4, 5, 7, rgb(150, 210, 255))
            add(side * 8.5, 7, 11, 11, 12, 1, WHITE)
            add(side * 8.5, 7, 11.6, 5, 5, 0.4, rgb(150, 210, 255))
            -- roof: two slabs that meet in the middle, and the triangle under them in steps
            add(side * 7.6, 18, 0, 19, 1, 26, RED, CFrame.Angles(0, 0, -side * math.rad(35)))
        end
        for step = 0, 4 do
            add(0, 13.9 + step * 1.8, 11, 25.6 - step * 5.1, 1.8, 0.9, WHITE)
            add(0, 13.9 + step * 1.8, -11, 25.6 - step * 5.1, 1.8, 0.9, WHITE)
        end
        add(0, 7, -11, 27, 12, 1, WHITE)
        add(0, 11, 11, 6, 4, 1, WHITE)
        add(0, 5, 11, 5.6, 8, 0.6, BROWN)
        add(1.8, 5, 11.5, 0.5, 0.5, 0.5, GOLD)
        add(9, 22, -5, 3, 12, 3, rgb(140, 70, 60))
        add(0, 0.6, 17, 6, 0.4, 6, WOOD)
        for _, x in ipairs({ -12, 12 }) do
            add(x, 2, 15.5, 6, 2, 2, GREEN)
            add(x, 3.4, 15.5, 5, 0.8, 1.4, rgb(255, 120, 170))
        end
    end)

    design("Rocket", function(add)
        local function ring(y, radius, tall, planks, color)
            local wide = 2 * radius * math.tan(math.pi / planks) + 0.3
            for i = 1, planks do
                local a = i / planks * 2 * math.pi
                add(math.sin(a) * radius, y, math.cos(a) * radius, wide, tall, 1, type(color) == "function" and color(i) or color, CFrame.Angles(0, a, 0))
            end
        end
        add(0, 0.5, 0, 26, 1, 26, DARK)
        ring(4, 3.4, 4, 8, rgb(60, 60, 66))
        ring(19, 6, 26, 12, WHITE)
        ring(9, 6.4, 3, 12, RED)
        ring(30, 6.4, 2, 12, RED)
        for step = 0, 5 do ring(33.2 + step * 2.4, 5.5 - step * 0.9, 2.6, 12, RED) end
        add(0, 49, 0, 0.8, 6, 0.8, GOLD)
        for _, y in ipairs({ 17, 25 }) do
            add(0, y, 6.3, 3.6, 3.6, 0.8, DARK)
            add(0, y, 6.6, 2.6, 2.6, 0.8, rgb(90, 200, 255))
        end
        for i = 0, 3 do
            local a = i * math.pi / 2 + math.pi / 4
            local out = CFrame.Angles(0, a, 0)
            add(math.sin(a) * 9, 7, math.cos(a) * 9, 1, 12, 6, RED, out)
            add(math.sin(a) * 12.4, 4, math.cos(a) * 12.4, 1, 7, 2.4, RED, out)
        end
        for i = 1, 6 do
            local a = i / 6 * 2 * math.pi
            add(math.sin(a) * 1.8, 1.6, math.cos(a) * 1.8, 1.4, 2, 1.4, i % 2 == 0 and GOLD or rgb(255, 120, 30))
        end
    end)

    design("Pirate Ship", function(add)
        local wide = { 12, 16, 18, 20 }
        for i, w in ipairs(wide) do -- the hull, wider to the top, with a pointed front
            local y, color = i * 2 - 1, i == 4 and GOLD or (i % 2 == 0 and WOOD or BROWN)
            add(0, y, -4, w, 2, 44, color)
            for step = 1, 4 do add(0, y, 17 + step * 2.4, w * (1 - step * 0.21), 2, 2.4, color) end
        end
        add(0, 8.4, -4, 18, 0.8, 42, rgb(190, 140, 90))
        for _, side in ipairs({ -1, 1 }) do
            add(side * 9.6, 9.8, -2, 0.8, 2, 40, BROWN)
            for z = -14, 12, 6.5 do
                add(side * 9.8, 5, z, 1.4, 2.4, 2.4, DARK)
                add(side * 11.4, 5, z, 3, 1.2, 1.2, DARK)
            end
        end
        add(0, 11.4, -20, 18, 5.4, 12, WOOD) -- the cabin
        add(0, 14.5, -20, 20, 0.8, 13, BROWN)
        for _, x in ipairs({ -5, 0, 5 }) do add(x, 11.6, -26.2, 3, 2.6, 0.5, GOLD) end
        for _, mast in ipairs({ { -8, 40 }, { 9, 34 } }) do
            local z, tall = mast[1], mast[2]
            add(0, 8 + tall / 2, z, 1.4, tall, 1.4, BROWN)
            for i = 0, 2 do
                local w, y = 24 - i * 6, 18 + i * (tall / 4.2)
                add(0, y + 3.8, z, w, 0.8, 0.8, BROWN)
                add(0, y, z + 0.9, w - 2, 6.6, 0.5, i == 1 and RED or WHITE)
            end
        end
        add(3.4, 46, -8, 6, 3.4, 0.4, rgb(25, 25, 28)) -- flag with a white skull
        add(3.4, 46.3, -7.9, 1.6, 1.4, 0.8, WHITE)
        add(3.4, 45.2, -7.9, 0.9, 0.7, 0.8, WHITE)
        add(0, 11.5, 32, 0.9, 0.9, 14, BROWN, CFrame.Angles(math.rad(-18), 0, 0))
    end)

    design("Ferris Wheel", function(add)
        local high, radius = 27, 21
        add(0, 0.5, 0, 34, 1, 18, DARK)
        for _, z in ipairs({ -4, 4 }) do
            beam(add, -13, 1, 0, high, z * 1.5, 1.4, 1.4, WHITE)
            beam(add, 13, 1, 0, high, z * 1.5, 1.4, 1.4, WHITE)
            for i = 1, 24 do
                local a, b = i / 24 * 2 * math.pi, (i + 1) / 24 * 2 * math.pi
                beam(add, math.cos(a) * radius, high + math.sin(a) * radius, math.cos(b) * radius, high + math.sin(b) * radius, z, 1.1, 1.1, rainbow(i / 24))
            end
            for i = 0, 3 do
                local a = i / 4 * math.pi
                beam(add, -math.cos(a) * radius, high - math.sin(a) * radius, math.cos(a) * radius, high + math.sin(a) * radius, z, 0.7, 0.7, WHITE)
            end
        end
        add(0, high, 0, 3, 3, 15, GOLD)
        for i = 0, 7 do
            local a = (i + 0.5) / 8 * 2 * math.pi
            local x, y = math.cos(a) * radius, high + math.sin(a) * radius
            add(x, y, 0, 0.6, 0.6, 8, WHITE)
            add(x, y - 3.6, 0, 4.4, 2, 5, rainbow(i / 8))
            add(x, y - 0.6, 0, 5, 0.5, 5.6, rainbow(i / 8))
            for _, side in ipairs({ -2, 2 }) do add(x + side, y - 1.8, 0, 0.3, 2.4, 0.3, WHITE) end
        end
    end)

    design("Rainbow Helix", function(add)
        add(0, 0.5, 0, 24, 1, 24, DARK)
        for i = 0, 47 do
            local a, y = i / 48 * 6 * math.pi, 2 + i * 1.25
            local x, z = math.cos(a) * 9, math.sin(a) * 9
            add(x, y, z, 2.6, 2.6, 2.6, rainbow(i / 48), CFrame.Angles(0, -a, 0))
            add(-x, y, -z, 2.6, 2.6, 2.6, rainbow(i / 48 + 0.5), CFrame.Angles(0, -a, 0))
            if i % 3 == 0 then add(0, y, 0, 16, 0.7, 0.7, WHITE, CFrame.Angles(0, -a, 0)) end
        end
    end)

    design("Spiral Staircase", function(add)
        add(0, 0.5, 0, 26, 1, 26, STONE)
        add(0, 32, 0, 4, 62, 4, STONE)
        for i = 1, 52 do -- each step is 1.2 higher, so you can walk up
            local a = i / 16 * 2 * math.pi
            add(math.sin(a) * 6.5, 1 + i * 1.2, math.cos(a) * 6.5, 4.4, 0.8, 9, i % 2 == 0 and WOOD or BROWN, CFrame.Angles(0, a, 0))
        end
        add(0, 63.5, -6.5, 24, 1, 11, STONE) -- half a floor: the last steps come up through the open half
        for _, side in ipairs({ -1, 1 }) do add(side * 11.5, 65.5, -6.5, 1, 3, 11, GOLD) end
        add(0, 65.5, -11.5, 22, 3, 1, GOLD)
    end)

    design("Heart", function(add)
        local points, n = {}, 44
        for i = 0, n do
            local t = i / n * 2 * math.pi
            points[i] = { 16 * math.sin(t) ^ 3 * 1.4, 28 + (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) * 1.4 }
        end
        add(0, 1, 0, 16, 2, 8, DARK)
        add(0, 3, 0, 3, 5, 3, DARK)
        for i = 1, n do
            local a, b = points[i - 1], points[i]
            beam(add, a[1], a[2], b[1], b[2], 0, 2.4, 3, rgb(255, 40, 90))
            beam(add, a[1] * 0.72, 28 + (a[2] - 28) * 0.72, b[1] * 0.72, 28 + (b[2] - 28) * 0.72, 0, 1.6, 2, rgb(255, 130, 170))
        end
    end)

    -- A part from one point to another, in any direction
    local function pole(add, a, b, thick, deep, color)
        local way = b - a
        local face = math.abs(way.Unit.Y) > 0.99 and CFrame.Angles(0, 0, math.pi / 2) or CFrame.lookAt(Vector3.new(), way.Unit) * CFrame.Angles(0, math.pi / 2, 0)
        local mid = (a + b) / 2
        add(mid.X, mid.Y, mid.Z, way.Magnitude, thick, deep, color, face)
    end
    -- A flat round plate: boxes turned around the same middle. face turns the whole plate, for wheels
    local function disc(add, x, y, z, radius, tall, color, boxes, face)
        boxes = boxes or 3
        local a = math.pi / boxes / 2
        for i = 1, boxes do
            add(x, y, z, 2 * radius * math.cos(a), tall, 2 * radius * math.sin(a), color, (face or CFrame.new()) * CFrame.Angles(0, i * math.pi / boxes, 0))
        end
    end
    local function ball(add, x, y, z, radius, layers, color, boxes)
        for i = 1, layers do
            local high = ((i - 0.5) / layers * 2 - 1) * radius
            disc(add, x, y + high, z, math.sqrt(radius ^ 2 - high ^ 2), 2 * radius / layers, color, boxes)
        end
    end
    -- A round wall of planks
    local function tube(add, x, y, z, radius, tall, thick, planks, color)
        local wide = 2 * radius * math.tan(math.pi / planks) + 0.3
        for i = 1, planks do
            local a = i / planks * 2 * math.pi
            add(x + math.sin(a) * radius, y, z + math.cos(a) * radius, wide, tall, thick, color, CFrame.Angles(0, a, 0))
        end
    end

    design("Eiffel Tower", function(add)
        local IRON, LIGHT = rgb(122, 92, 70), rgb(150, 116, 88)
        local levels = { { 0, 21 }, { 14, 14 }, { 26, 9 }, { 42, 5.4 }, { 62, 3 }, { 84, 1.2 } } -- height, half the width
        for _, sx in ipairs({ -1, 1 }) do
            for _, sz in ipairs({ -1, 1 }) do
                add(sx * 21, 0.75, sz * 21, 8, 1.5, 8, STONE)
                for i = 1, #levels - 1 do
                    local a, b = levels[i], levels[i + 1]
                    local thick = 3.2 - i * 0.45
                    pole(add, Vector3.new(sx * a[2], a[1] + 1, sz * a[2]), Vector3.new(sx * b[2], b[1] + 1, sz * b[2]), thick, thick, IRON)
                end
            end
        end
        for side = 0, 3 do
            local turn = CFrame.Angles(0, side * math.pi / 2, 0)
            local function at(x, y, z) return turn:PointToWorldSpace(Vector3.new(x, y, z)) end
            for i = 2, #levels - 1 do -- the crosses between the legs
                local a, b = levels[i], levels[i + 1]
                pole(add, at(-a[2], a[1] + 1, a[2]), at(b[2], b[1] + 1, b[2]), 0.6, 0.6, LIGHT)
                pole(add, at(a[2], a[1] + 1, a[2]), at(-b[2], b[1] + 1, b[2]), 0.6, 0.6, LIGHT)
            end
            for i = 0, 5 do -- the arch
                local a, b = i / 6 * math.pi, (i + 1) / 6 * math.pi
                pole(add, at(-math.cos(a) * 13, 3 + math.sin(a) * 10, 15.5), at(-math.cos(b) * 13, 3 + math.sin(b) * 10, 15.5), 1, 1, LIGHT)
            end
            for _, rail in ipairs({ { 16.6, 16 }, { 28.4, 11 } }) do
                local p = at(0, rail[1] + 1, rail[2] - 0.3)
                add(p.X, p.Y, p.Z, rail[2] * 2, 0.4, 0.4, GOLD, turn)
            end
        end
        add(0, 15, 0, 32, 1.4, 32, IRON)
        add(0, 27, 0, 22, 1.2, 22, IRON)
        add(0, 63, 0, 9, 1, 9, IRON)
        add(0, 85.5, 0, 5, 2, 5, LIGHT)
        add(0, 87.5, 0, 3.4, 2, 3.4, GOLD)
        add(0, 93, 0, 0.6, 9, 0.6, DARK)
    end)

    design("Windmill", function(add)
        disc(add, 0, 0.5, 0, 17, 1, GREEN, 4)
        for i = 0, 5 do tube(add, 0, 3.5 + i * 5, 0, 8.6 - i * 0.75, 5, 1, 10, i % 2 == 0 and WHITE or rgb(226, 218, 200)) end
        disc(add, 0, 11, 0, 11, 0.7, WOOD, 4) -- the balcony
        for i = 1, 16 do
            local a = i / 16 * 2 * math.pi
            add(math.sin(a) * 10.4, 12.6, math.cos(a) * 10.4, 0.4, 2.6, 0.4, BROWN)
        end
        tube(add, 0, 14, 0, 10.4, 0.4, 0.4, 16, BROWN)
        for i = 0, 3 do disc(add, 0, 31.8 + i * 1.8, 0, 6.4 - i * 1.6, 1.8, RED, 3) end
        add(0, 4, 8.9, 3.6, 6, 0.8, BROWN)
        add(0, 7.3, 9, 4.6, 0.7, 1, DARK)
        add(1.1, 4, 9.4, 0.4, 0.4, 0.4, GOLD)
        for _, y in ipairs({ 17, 23 }) do
            add(0, y, 7 - (y - 17) * 0.16, 2.6, 3, 0.8, DARK)
            add(0, y, 7.3 - (y - 17) * 0.16, 1.9, 2.3, 0.6, rgb(150, 210, 255))
        end
        add(0, 29, 6.5, 1.6, 1.6, 7, DARK)
        for i = 0, 3 do -- the blades
            local turn = CFrame.Angles(0, 0, i * math.pi / 2 + math.rad(20))
            local function blade(x, y, z, sx, sy, sz, color)
                local p = turn:PointToWorldSpace(Vector3.new(x, y, z))
                add(p.X, p.Y + 29, p.Z, sx, sy, sz, color, turn)
            end
            blade(0, 10, 9.6, 0.8, 19, 0.8, BROWN)
            blade(3.6, 11.5, 9.6, 0.4, 15, 0.4, BROWN)
            blade(2, 11.5, 9.3, 3, 15, 0.2, WHITE)
            for rung = 0, 5 do blade(2, 4.2 + rung * 2.9, 9.7, 3.6, 0.4, 0.4, WOOD) end
        end
        add(0, 29, 10.2, 2.4, 2.4, 0.8, GOLD)
        for i = 1, 8 do -- flowers
            local a = i / 8 * 2 * math.pi + 0.3
            add(math.sin(a) * 14, 1.7, math.cos(a) * 14, 0.3, 1.4, 0.3, GREEN)
            add(math.sin(a) * 14, 2.6, math.cos(a) * 14, 1, 0.6, 1, rainbow(i / 8))
        end
    end)

    design("Lighthouse", function(add)
        disc(add, 0, 1, 0, 15, 2, DARK, 4)
        disc(add, 0, 2.8, 0, 12, 1.6, STONE, 4)
        for i = 1, 7 do -- rocks
            local a = i / 7 * 2 * math.pi
            add(math.sin(a) * 14.5, 1.6, math.cos(a) * 14.5, 4 + i % 3, 3.2 + i % 2, 4, i % 2 == 0 and STONE or DARK, CFrame.Angles(0.2, i, 0.1))
        end
        for i = 0, 7 do tube(add, 0, 6.1 + i * 5, 0, 7 - i * 0.4, 5, 1, 10, i % 2 == 0 and WHITE or RED) end
        disc(add, 0, 44.2, 0, 7, 1.2, DARK, 4) -- the gallery
        for i = 1, 12 do
            local a = i / 12 * 2 * math.pi
            add(math.sin(a) * 6.4, 46.2, math.cos(a) * 6.4, 0.3, 3, 0.3, WHITE)
        end
        tube(add, 0, 47.6, 0, 6.4, 0.3, 0.3, 12, WHITE)
        disc(add, 0, 48, 0, 1.8, 6, GOLD, 3)
        for i = 1, 6 do
            local a = i / 6 * 2 * math.pi
            add(math.sin(a) * 4, 48, math.cos(a) * 4, 0.5, 6.4, 0.5, DARK)
        end
        for i = 0, 3 do disc(add, 0, 51.8 + i * 1.3, 0, 5 - i * 1.3, 1.3, RED, 3) end
        add(0, 57.5, 0, 0.4, 3, 0.4, DARK)
        for _, side in ipairs({ -1, 1 }) do add(0, 48, side * 13, 2.2, 2.2, 20, rgb(255, 244, 170), CFrame.Angles(0, 0, 0)) end -- the light
        add(0, 6.4, 7.3, 3.4, 5.6, 0.8, BROWN)
        for i = 1, 3 do add(0, 15 + i * 7, 6.9 - i * 0.55, 1.8, 2.6, 0.8, rgb(150, 210, 255)) end
        add(11, 5.6, 0, 7, 6, 8, WHITE) -- the keeper's house
        for _, side in ipairs({ -1, 1 }) do
            add(11, 9.8, side * 2.3, 8, 0.7, 5.8, RED, CFrame.Angles(side * math.rad(32), 0, 0))
        end
        add(14.7, 5, 0, 0.4, 4, 2.2, BROWN)
    end)

    design("Christmas Tree", function(add)
        disc(add, 0, 0.5, 0, 15, 1, WHITE, 4)
        disc(add, 0, 4, 0, 2.2, 6, BROWN, 2)
        local top = 0
        for tier = 0, 5 do
            local wide = 13 - tier * 2
            for step = 0, 2 do disc(add, 0, 8 + tier * 5.4 + step * 1.8, 0, wide * (1 - step * 0.27), 1.8, step == 2 and rgb(58, 138, 70) or rgb(38, 110, 54), 3) end
            for i = 1, 8 - tier do -- the balls
                local a = i / (8 - tier) * 2 * math.pi + tier * 0.7
                add(math.sin(a) * wide * 0.97, 6.9 + tier * 5.4, math.cos(a) * wide * 0.97, 1.3, 1.3, 1.3, rainbow(i / 5 + tier * 0.3), CFrame.Angles(0.6, a, 0.6))
            end
            top = 8 + tier * 5.4 + 4.5
        end
        for i = 0, 26 do -- the gold ribbon around it
            local share = i / 26
            local a, r = share * 7 * math.pi, 12.4 - share * 10
            add(math.sin(a) * r, 9 + share * 27, math.cos(a) * r, 2.6, 0.6, 0.6, GOLD, CFrame.Angles(0, a, 0))
        end
        for i = 0, 4 do add(0, top + 2.2, 0, 1.1, 5.4, 1, GOLD, CFrame.Angles(0, 0, i * math.pi / 5)) end
        for i, gift in ipairs({ { -9, 9, 4 }, { -3, 12, 3 }, { 4, 11, 4.4 }, { 10, 7, 3.2 }, { 11, -6, 4 }, { -11, -5, 3.6 } }) do
            local x, z, s = gift[1], gift[2], gift[3]
            local color, band = rainbow(i / 6), i % 2 == 0 and GOLD or WHITE
            add(x, 1 + s / 2, z, s, s, s, color)
            add(x, 1 + s / 2, z, s + 0.2, s + 0.2, 0.7, band)
            add(x, 1 + s / 2, z, 0.7, s + 0.2, s + 0.2, band)
            for _, side in ipairs({ -1, 1 }) do add(x + side * 0.7, 1.5 + s, z, 1.4, 0.5, 0.6, band, CFrame.Angles(0, 0, side * 0.6)) end
        end
    end)

    design("Snowman", function(add)
        local SNOW, COAL = rgb(245, 250, 255), rgb(30, 30, 34)
        disc(add, 0, 0.5, 0, 14, 1, WHITE, 4)
        ball(add, 0, 8, 0, 8, 9, SNOW, 4)
        ball(add, 0, 19, 0, 6, 7, SNOW, 4)
        ball(add, 0, 27.5, 0, 4.4, 7, SNOW, 4)
        for _, side in ipairs({ -1, 1 }) do
            add(side * 1.6, 28.6, 4, 0.9, 0.9, 0.9, COAL)
            pole(add, Vector3.new(side * 5, 20, 0), Vector3.new(side * 14, 26, 1), 0.8, 0.8, BROWN)
            pole(add, Vector3.new(side * 11.5, 24.2, 1), Vector3.new(side * 13, 28, 1), 0.5, 0.5, BROWN)
            pole(add, Vector3.new(side * 11.5, 24.4, 1), Vector3.new(side * 15, 23.6, 2), 0.5, 0.5, BROWN)
        end
        for i = 0, 3 do add(0, 27.3, 4.4 + i, 1.3 - i * 0.3, 1.3 - i * 0.3, 1.1, rgb(255, 130, 40)) end
        for i = -2, 2 do add(i * 0.8, 25.6 + math.abs(i) * 0.35, 4, 0.6, 0.6, 0.6, COAL) end
        for i = 0, 2 do add(0, 16.4 + i * 2.6, 5.7 + (i == 1 and 0.3 or 0), 1, 1, 0.8, COAL) end
        tube(add, 0, 24, 0, 4, 1.7, 1.2, 10, RED) -- the scarf
        add(2.6, 20.8, 5.6, 1.8, 6, 0.7, RED, CFrame.Angles(0.15, 0, 0.12))
        for i = 0, 2 do add(2 + i * 0.6, 17.6, 6, 0.4, 1, 0.5, GOLD) end
        disc(add, 0, 31.6, 0, 5.4, 0.7, COAL, 4)
        disc(add, 0, 34.8, 0, 3.4, 5.8, COAL, 4)
        disc(add, 0, 32.8, 0, 3.6, 1.2, RED, 4)
        pole(add, Vector3.new(14.6, 1, 2), Vector3.new(13.6, 29, 1.4), 0.7, 0.7, WOOD) -- the broom
        for i = -2, 2 do add(13.5 + i * 0.6, 31, 1.4, 0.5, 5, 0.9, GOLD, CFrame.Angles(0, 0, -i * 0.12)) end
    end)

    design("Robot", function(add)
        local STEEL, GLOW = rgb(120, 134, 156), rgb(90, 230, 255)
        for _, side in ipairs({ -1, 1 }) do
            add(side * 6, 1.5, 1.5, 6, 3, 10, DARK) -- legs
            add(side * 6, 3.4, 5, 5, 1.2, 2.6, STEEL)
            add(side * 6, 7.5, 0, 4.4, 9, 4.6, STEEL)
            add(side * 6, 12.5, 0.4, 5.2, 2.6, 5.8, GOLD)
            add(side * 6, 17, 0, 4, 7, 4.2, STEEL)
            add(side * 6, 7.5, 2.6, 2.4, 6, 0.5, BLUE)
            add(side * 13, 37, 0, 7, 6, 8, BLUE) -- shoulders and arms
            add(side * 13, 40.4, 0, 5, 1, 6, GOLD)
            add(side * 14, 31, 0, 4, 7, 4, STEEL)
            add(side * 14, 26.6, 0, 4.8, 2.2, 4.8, GOLD)
            add(side * 14, 22, 0.6, 5, 7.4, 5, BLUE)
            add(side * 14, 17.4, 0.6, 5.4, 1.6, 5.4, DARK)
            for finger = -1, 1 do add(side * 14 + finger * 1.7, 15, 2, 1.2, 3.4, 1.4, STEEL) end
            add(side * (14 - 2.8), 15.6, 0, 1, 3, 1.4, STEEL)
            add(side * 5.4, 47, 0, 1, 4, 4, GOLD) -- ears
            add(side * 6.4, 50, 0, 0.5, 7, 0.5, DARK)
            add(side * 6.4, 53.8, 0, 1.2, 1.2, 1.2, RED)
            add(side * 2.2, 47.8, 4.6, 2.6, 1.8, 0.6, GLOW)
            add(side * 4, 30, -6.4, 4, 14, 4, DARK) -- jet pack
            add(side * 4, 22, -6.4, 3, 2.4, 3, STEEL)
            add(side * 4, 20, -6.4, 2.2, 2.4, 2.2, rgb(255, 140, 40))
        end
        add(0, 21.6, 0, 16, 3, 7, DARK)
        add(0, 25.4, 0, 12, 5, 6.6, STEEL)
        add(0, 34, 0, 19, 13, 9, BLUE)
        add(0, 35, 4.8, 13, 9, 0.8, STEEL)
        disc(add, 0, 35.6, 5.4, 3, 0.8, GOLD, 4, CFrame.Angles(math.pi / 2, 0, 0))
        disc(add, 0, 35.6, 5.9, 2.2, 0.8, GLOW, 4, CFrame.Angles(math.pi / 2, 0, 0))
        for i = 0, 4 do add(-4 + i * 2, 31.4, 5.4, 1.2, 0.8, 0.5, rainbow(i / 5)) end
        for i = 0, 2 do add(0, 23.8 + i * 1.6, 3.5, 7, 0.6, 0.5, DARK) end
        add(0, 41.6, 0, 5, 2.4, 5, DARK)
        add(0, 47, 0, 10, 8.6, 8.6, STEEL)
        add(0, 51.6, 0, 8, 0.8, 7, BLUE)
        add(0, 47.8, 4.4, 8.4, 3, 0.5, DARK)
        for i = -2, 2 do add(i * 1.3, 44.6, 4.5, 0.8, 1.2, 0.5, WHITE) end
    end)

    design("Race Car", function(add)
        local PAINT, WHEEL = rgb(226, 36, 44), rgb(28, 28, 32)
        local flat = CFrame.Angles(0, 0, math.pi / 2)
        for _, z in ipairs({ -13, 13 }) do
            for _, side in ipairs({ -1, 1 }) do
                disc(add, side * 9.4, 4, z, 4, 3.8, WHEEL, 4, flat)
                disc(add, side * 11.2, 4, z, 2.4, 0.6, STONE, 4, flat)
                disc(add, side * 11.5, 4, z, 0.8, 0.6, GOLD, 2, flat)
                pole(add, Vector3.new(side * 3, 4, z), Vector3.new(side * 8, 4, z), 0.7, 0.7, DARK)
                pole(add, Vector3.new(side * 3, 5, z - 2), Vector3.new(side * 8, 4.4, z), 0.5, 0.5, DARK)
            end
        end
        add(0, 2, 0, 13, 0.6, 28, DARK)
        add(0, 4, -4, 9, 4, 22, PAINT)
        for i = 0, 5 do add(0, 3.7 - i * 0.14, 8.5 + i * 2.6, 7 - i * 0.9, 3.4 - i * 0.35, 2.7, i % 2 == 0 and PAINT or WHITE) end
        add(0, 1.8, 24, 17, 0.5, 3.6, DARK) -- front wing
        add(0, 2.4, 23.4, 16, 0.4, 1.8, GOLD)
        for _, side in ipairs({ -1, 1 }) do
            add(side * 8.5, 2.8, 24, 0.5, 2.4, 4.4, PAINT)
            add(side * 6, 4, -3, 4.4, 3.4, 13, PAINT) -- side pods
            add(side * 6, 4, 3.7, 3.6, 2.4, 0.5, DARK)
            add(side * 6, 5.8, -3, 1.2, 0.3, 13, WHITE)
            add(side * 7, 9, -18, 0.5, 6, 5, PAINT) -- rear wing
            add(side * 3, 7.4, -17, 0.5, 5, 1.6, DARK)
            pole(add, Vector3.new(side * 2.8, 6.4, 5), Vector3.new(side * 5.4, 7.4, 6), 0.3, 0.3, DARK) -- mirrors
            add(side * 5.6, 7.6, 6, 1.6, 1, 0.5, PAINT)
            add(side * 1.6, 4.4, -16, 1.2, 1.2, 3, STONE) -- exhausts
        end
        add(0, 10.6, -18, 14, 0.6, 4, PAINT)
        add(0, 11.6, -19.4, 14, 0.5, 2.4, GOLD, CFrame.Angles(0.4, 0, 0))
        add(0, 6.2, 1, 5, 0.6, 8, DARK) -- cockpit and driver
        add(0, 7.4, -0.6, 3, 2.6, 2.4, BLUE)
        add(0, 9.8, -0.4, 2.4, 2.4, 2.4, WHITE)
        add(0, 9.8, 0.8, 1.9, 1, 0.4, DARK)
        add(0, 7.6, 2.4, 2.2, 1.6, 0.4, DARK, CFrame.Angles(-0.4, 0, 0))
        tube(add, 0, 9, 0.6, 3, 0.5, 0.5, 8, DARK)
        for i = 0, 3 do add(0, 8 - i * 0.7, -5 - i * 2.6, 3.4 - i * 0.6, 4 - i * 0.6, 2.8, PAINT) end
        add(0, 9.2, -5, 2, 1.6, 3, DARK)
        for _, side in ipairs({ -1, 1 }) do -- the number 7
            add(side * 8.4, 5, -3, 0.3, 0.6, 3, WHITE)
            pole(add, Vector3.new(side * 8.4, 5, -3 - side * 1.3), Vector3.new(side * 8.4, 2.8, -3 + side * 0.4), 0.6, 0.3, WHITE)
        end
    end)

    design("Airplane", function(add)
        local high = 11
        local function ring(z, radius, long, color)
            local wide = 2 * radius * math.tan(math.pi / 10) + 0.3
            for i = 1, 10 do
                local a = i / 10 * 2 * math.pi
                add(math.sin(a) * radius, high + math.cos(a) * radius, z, wide, 0.8, long, color, CFrame.Angles(0, 0, -a))
            end
        end
        for i = 0, 3 do ring(-15 + i * 10, 4.4, 10, WHITE) end
        for i = 0, 3 do ring(21 + i * 2, 4.1 - i * 0.95, 2.2, i == 3 and BLUE or WHITE) end
        for i = 0, 3 do ring(-22 - i * 4, 3.9 - i * 0.8, 4.2, i > 1 and BLUE or WHITE) end
        add(0, high + 1.8, 19.4, 5.8, 1.8, 2.4, DARK) -- cockpit window
        for _, side in ipairs({ -1, 1 }) do
            add(side * 4.5, high - 0.6, 0, 0.5, 0.8, 40, BLUE) -- stripe and windows
            for z = -16, 14, 3 do add(side * 4.4, high + 1.2, z, 0.7, 1.4, 1.4, rgb(120, 200, 255)) end
            add(side * 4.6, high, 16.6, 0.5, 4, 2, STONE)
            for i = 0, 4 do -- wings, swept back
                add(side * (6.8 + i * 4.8), high - 1.8 + i * 0.35, 1 - i * 2.2, 5, 0.9 - i * 0.1, 11 - i * 1.7, i == 4 and BLUE or STONE)
            end
            add(side * 28.4, high + 1.4, -8.6, 0.4, 4, 3, BLUE)
            for _, x in ipairs({ 12, 20 }) do -- engines
                disc(add, side * x, high - 3.6, 4.5 - x * 0.35, 1.9, 6.4, WHITE, 4, CFrame.Angles(math.pi / 2, 0, 0))
                disc(add, side * x, high - 3.6, 8 - x * 0.35, 1.5, 0.8, DARK, 3, CFrame.Angles(math.pi / 2, 0, 0))
            end
            add(side * 5, high + 1, -33, 9, 0.6, 5, BLUE)
            add(side * 3.4, 4.8, -3, 0.7, 5.6, 0.7, DARK) -- wheels
            disc(add, side * 3.4, 1.7, -3, 1.7, 1.8, DARK, 3, CFrame.Angles(0, 0, math.pi / 2))
        end
        for i = 0, 3 do add(0, high + 4 + i * 2.4, -31 - i * 1.4, 0.9, 2.5, 8 - i * 1.4, i % 2 == 0 and BLUE or GOLD) end
        add(0, 4.8, 17, 0.7, 5.6, 0.7, DARK)
        disc(add, 0, 1.7, 17, 1.7, 1.4, DARK, 3, CFrame.Angles(0, 0, math.pi / 2))
    end)

    design("Dragon", function(add)
        local SKIN, BELLY, HORN = rgb(46, 150, 84), rgb(222, 206, 130), rgb(240, 232, 210)
        local spine = {} -- from the tip of the tail to the head
        for i = 0, 26 do
            local t = i / 26
            local high = 3 + 11 * math.sin(math.clamp((t - 0.2) / 0.5, 0, 1) * math.pi / 2) + (t > 0.72 and ((t - 0.72) / 0.28) ^ 1.3 * 19 or 0)
            spine[i] = Vector3.new(math.sin(t * 7) * 9 * (1 - t) ^ 0.7, high, -38 + t * 62 - (t > 0.8 and (t - 0.8) * 22 or 0))
        end
        for i = 1, 26 do
            local t = i / 26
            local thick = 1.2 + 7.4 * math.sin(math.min(t / 0.62, 1) * math.pi / 2) * (t < 0.62 and t / 0.62 or 1) - (t > 0.62 and (t - 0.62) * 11 or 0)
            local a, b = spine[i - 1], spine[i]
            pole(add, a, b + (b - a) * 0.25, thick, thick, i % 2 == 0 and SKIN or rgb(38, 130, 72))
            pole(add, a - Vector3.new(0, thick * 0.42, 0), b - Vector3.new(0, thick * 0.42, 0), thick * 0.3, thick * 0.7, BELLY)
            if i % 2 == 0 then add(b.X, b.Y + thick * 0.62, b.Z, 0.7, 2 + thick * 0.2, 1.4, RED, CFrame.Angles(-0.5, 0, 0)) end
        end
        local head = spine[26]
        local x, y, z = head.X, head.Y + 1.5, head.Z + 2
        add(x, y, z, 6, 5, 7, SKIN)
        add(x, y - 0.2, z + 6, 4.4, 2.4, 6, SKIN)
        add(x, y - 3, z + 5, 4, 1, 7, SKIN, CFrame.Angles(0.25, 0, 0))
        add(x, y - 2.4, z + 5, 2, 0.4, 5, RED, CFrame.Angles(0.2, 0, 0))
        for i = 0, 3 do add(x, y - 2.6 - i * 0.5, z + 11 + i * 2.6, 2 + i * 1.2, 2 + i * 1.2, 2.8, i % 2 == 0 and rgb(255, 150, 40) or GOLD, CFrame.Angles(0.2, 0, i * 0.6)) end -- fire
        for _, side in ipairs({ -1, 1 }) do
            add(x + side * 2.9, y + 1, z + 1.8, 0.6, 1.5, 1.8, GOLD)
            add(x + side * 3.2, y + 1, z + 1.9, 0.3, 1.4, 0.6, DARK)
            add(x + side * 1.2, y + 1.2, z + 8.4, 0.8, 0.6, 0.8, DARK)
            for tooth = 0, 2 do add(x + side * 1.9, y - 1.8, z + 4.6 + tooth * 1.8, 0.4, 1.1, 0.5, WHITE) end
            pole(add, Vector3.new(x + side * 2, y + 2, z - 2), Vector3.new(x + side * 3.6, y + 5.6, z - 7), 1.1, 1.1, HORN)
            for _, leg in ipairs({ { 4, 14 }, { -13, 11 } }) do
                local lz, top = leg[1], leg[2]
                pole(add, Vector3.new(side * 3.6, top - 1, lz), Vector3.new(side * 7.4, 6.4, lz + 2.4), 3.4, 3.4, SKIN)
                pole(add, Vector3.new(side * 7.4, 7, lz + 2.4), Vector3.new(side * 7.4, 1, lz), 2.4, 2.4, SKIN)
                add(side * 7.4, 0.8, lz + 1.4, 3.8, 1.6, 5, SKIN)
                for claw = -1, 1 do add(side * 7.4 + claw * 1.2, 0.6, lz + 4.4, 0.6, 0.8, 1.6, HORN) end
            end
            -- wings: an arm, three long fingers and the skin between them
            local root, elbow = Vector3.new(side * 3, 17, 0), Vector3.new(side * 14, 29, -3)
            pole(add, root, elbow, 1.6, 1.6, SKIN)
            local tips = { Vector3.new(side * 36, 33, -7), Vector3.new(side * 32, 24, -14), Vector3.new(side * 22, 17, -19), Vector3.new(side * 8, 14, -17) }
            for i, tip in ipairs(tips) do
                if i < 4 then pole(add, elbow, tip, 0.9, 0.9, SKIN) end
                local after = tips[i + 1]
                for strip = 1, after and 7 or 0 do
                    local s = strip / 7.4
                    pole(add, elbow:Lerp(tip, s), elbow:Lerp(after, s), 0.3, 5.6, strip % 2 == 0 and RED or rgb(170, 40, 44))
                end
            end
        end
    end)

    design("Treehouse", function(add)
        local LEAF, LEAF2 = rgb(74, 156, 70), rgb(98, 180, 82)
        disc(add, 0, 0.5, 0, 18, 1, GREEN, 4)
        for i = 0, 5 do disc(add, 0, 3 + i * 4, 0, 4.4 - i * 0.3, 4, BROWN, 3) end
        for i = 1, 5 do
            local a = i / 5 * 2 * math.pi
            pole(add, Vector3.new(math.sin(a) * 3, 3.5, math.cos(a) * 3), Vector3.new(math.sin(a) * 8.6, 1, math.cos(a) * 8.6), 1.8, 1.8, BROWN) -- roots
            pole(add, Vector3.new(math.sin(a) * 2, 15, math.cos(a) * 2), Vector3.new(math.sin(a) * 9, 20.6, math.cos(a) * 9), 1.2, 1.2, BROWN)
        end
        add(0, 21.5, 0, 24, 1, 24, WOOD) -- the floor and the fence
        for i = -11, 11, 5.5 do
            for _, side in ipairs({ -11.6, 11.6 }) do
                add(i, 23.4, side, 0.5, 3, 0.5, BROWN)
                add(side, 23.4, i, 0.5, 3, 0.5, BROWN)
            end
        end
        for _, side in ipairs({ -11.6, 11.6 }) do
            add(side, 24.8, 0, 0.5, 0.5, 23.6, BROWN)
            if side < 0 then add(0, 24.8, side, 23.6, 0.5, 0.5, BROWN) else for _, x in ipairs({ -7.4, 7.4 }) do add(x, 24.8, side, 8.8, 0.5, 0.5, BROWN) end end
        end
        for _, side in ipairs({ -1, 1 }) do -- the house
            add(side * 7, 27, -2, 0.8, 10, 14, WOOD)
            add(side * 7.3, 27.6, -2, 0.6, 4, 4.6, rgb(150, 210, 255))
            add(side * 7.5, 27.6, -2, 0.4, 0.4, 5, WHITE)
            add(side * 4.6, 27, 5, 5.4, 10, 0.8, WOOD)
            add(side * 4.3, 34.4, -2, 10.8, 0.8, 17, RED, CFrame.Angles(0, 0, -side * math.rad(35)))
        end
        add(0, 27, -9, 14.6, 10, 0.8, WOOD)
        add(0, 30.6, 5, 4, 2.8, 0.8, WOOD)
        for step = 0, 2 do
            add(0, 32.9 + step * 1.6, 5, 12 - step * 4, 1.6, 0.7, WOOD)
            add(0, 32.9 + step * 1.6, -9, 12 - step * 4, 1.6, 0.7, WOOD)
        end
        add(0, 25.6, 5.1, 3.6, 7, 0.5, BROWN)
        add(1.2, 25.6, 5.5, 0.4, 0.4, 0.4, GOLD)
        for i = 0, 9 do add(0, 2 + i * 2.1, 12.4, 3.4, 0.5, 0.6, WOOD) end -- the ladder
        for _, side in ipairs({ -1.7, 1.7 }) do add(side, 11.5, 12.7, 0.5, 21, 0.5, BROWN) end
        for i, puff in ipairs({ { 0, 45, -3, 7.5 }, { -10, 40, -7, 6 }, { 10, 40, -7, 6 }, { -9, 41, 5, 5 }, { 9, 41, 5, 5 } }) do -- leaves
            ball(add, puff[1], puff[2], puff[3], puff[4], 5, i % 2 == 0 and LEAF2 or LEAF, 2)
        end
        for _, side in ipairs({ -1, 1 }) do -- the swing and the lanterns
            add(-15 + side * 1.6, 11.6, 4, 0.25, 16, 0.25, rgb(214, 190, 140))
            add(side * 10.5, 26.4, 11.6, 0.9, 1.6, 0.9, GOLD)
        end
        pole(add, Vector3.new(-10, 20, 4), Vector3.new(-17, 19.8, 4), 0.9, 0.9, BROWN)
        add(-15, 3.6, 4, 4.2, 0.5, 1.8, WOOD)
    end)

    -- Letters of 5 by 7 dots, one number per row
    local FONT = {
        A = { 14, 17, 17, 31, 17, 17, 17 }, B = { 30, 17, 17, 30, 17, 17, 30 }, C = { 14, 17, 16, 16, 16, 17, 14 }, D = { 30, 17, 17, 17, 17, 17, 30 },
        E = { 31, 16, 16, 30, 16, 16, 31 }, F = { 31, 16, 16, 30, 16, 16, 16 }, G = { 14, 17, 16, 23, 17, 17, 14 }, H = { 17, 17, 17, 31, 17, 17, 17 },
        I = { 31, 4, 4, 4, 4, 4, 31 }, J = { 7, 2, 2, 2, 2, 18, 12 }, K = { 17, 18, 20, 24, 20, 18, 17 }, L = { 16, 16, 16, 16, 16, 16, 31 },
        M = { 17, 27, 21, 21, 17, 17, 17 }, N = { 17, 25, 21, 19, 17, 17, 17 }, O = { 14, 17, 17, 17, 17, 17, 14 }, P = { 30, 17, 17, 30, 16, 16, 16 },
        Q = { 14, 17, 17, 17, 21, 18, 13 }, R = { 30, 17, 17, 30, 20, 18, 17 }, S = { 15, 16, 16, 14, 1, 1, 30 }, T = { 31, 4, 4, 4, 4, 4, 4 },
        U = { 17, 17, 17, 17, 17, 17, 14 }, V = { 17, 17, 17, 17, 17, 10, 4 }, W = { 17, 17, 17, 21, 21, 27, 17 }, X = { 17, 17, 10, 4, 10, 17, 17 },
        Y = { 17, 17, 10, 4, 4, 4, 4 }, Z = { 31, 1, 2, 4, 8, 16, 31 },
        ["0"] = { 14, 17, 19, 21, 25, 17, 14 }, ["1"] = { 4, 12, 4, 4, 4, 4, 14 }, ["2"] = { 14, 17, 1, 6, 8, 16, 31 }, ["3"] = { 30, 1, 1, 14, 1, 1, 30 },
        ["4"] = { 2, 6, 10, 18, 31, 2, 2 }, ["5"] = { 31, 16, 30, 1, 1, 17, 14 }, ["6"] = { 14, 16, 16, 30, 17, 17, 14 }, ["7"] = { 31, 1, 2, 4, 8, 8, 8 },
        ["8"] = { 14, 17, 17, 14, 17, 17, 14 }, ["9"] = { 14, 17, 17, 15, 1, 1, 14 }, ["!"] = { 4, 4, 4, 4, 4, 0, 4 }, ["?"] = { 14, 17, 1, 2, 4, 0, 4 },
        ["-"] = { 0, 0, 0, 31, 0, 0, 0 }, ["."] = { 0, 0, 0, 0, 0, 0, 4 }, ["+"] = { 0, 4, 4, 31, 4, 4, 0 }, ["<"] = { 10, 31, 31, 31, 14, 4, 0 }, -- < is a heart
    }
    design("Your Text", function(add, text)
        text = tostring(text or ""):upper()
        local dot, left = 1.5, -(#text * 6 - 1) / 2 * 1.5
        for i = 1, #text do
            local rows, color = FONT[text:sub(i, i)], rainbow((i - 1) / math.max(#text, 6))
            for r, bits in ipairs(rows or {}) do
                local col = 0
                while col < 5 do -- dots next to each other become one part
                    local len = 0
                    while col + len < 5 and math.floor(bits / 2 ^ (4 - col - len)) % 2 == 1 do len += 1 end
                    if len > 0 then add(left + ((i - 1) * 6 + col + len / 2) * dot, 3 + (7 - r + 0.5) * dot, 0, len * dot, dot, 2, color) end
                    col += math.max(len, 1)
                end
            end
        end
        if #text > 0 then add(0, 1, 0, -left * 2 + 4, 2, 5, DARK) end
    end)
end

-- === AUTO BUILDER ===
do
    -- Blocks of 2 x 2 x 2 that the Scaling Tool can stretch
    local TYPES = { "Plastic", "Wood", "SmoothWood", "Stone", "Metal", "Titanium", "Obsidian", "Marble", "Brick", "Concrete", "Rusted", "Coal", "Ice", "Glass", "Neon", "Gold", "Grass", "Sand", "Fabric", "Bouncy", "Toy" }
    local MOST = "The one I have most of"
    local pick, kind, size, turn, side, ahead, up, text = order[1], MOST, 100, 0, 0, 0, 0, "YOKI"
    local stop, state, built = false, "Ready", {}

    -- With Share Blocks on, the blocks of your team leader are used
    local function owner()
        local share, leader = find(LocalPlayer, "Settings", "ShareBlocks"), find(LocalPlayer.Team, "TeamLeader")
        return share and share.Value and leader and game:GetService("Players"):FindFirstChild(leader.Value) or LocalPlayer
    end
    local function free(block)
        local v = find(owner(), "Data", block)
        local used = v and v:FindFirstChild("Used")
        return v and math.floor(v.Value - (used and used.Value or 0)) or 0
    end
    local function material()
        if kind ~= MOST then return kind:gsub(" ", "") .. "Block" end
        local best, most = "PlasticBlock", -1
        for _, name in ipairs(TYPES) do
            if name ~= "Gold" and free(name .. "Block") > most then best, most = name .. "Block", free(name .. "Block") end
        end
        return best
    end
    -- The parts of the picked design at the chosen size, and how many blocks they cost
    local function plan()
        local list, cost, scale = designs[pick](text), 0, size / 100
        for _, p in ipairs(list) do
            p.at, p.size = p.at * scale, p.size * scale
            p.size = Vector3.new(math.max(p.size.X, 0.1), math.max(p.size.Y, 0.1), math.max(p.size.Z, 0.1))
            cost += math.max(p.size.X * p.size.Y * p.size.Z / 8, 1)
        end
        return list, math.ceil(cost)
    end
    -- Where every part goes in the world. nil when something would stick out of your plot
    local function place(list, zone)
        local base = zone.CFrame * CFrame.new(side, zone.Size.Y / 2 + up, ahead) * CFrame.Angles(0, math.rad(turn), 0)
        for _, p in ipairs(list) do
            p.cf = base * CFrame.new(p.at.X, p.at.Y, p.at.Z) * (p.turn or CFrame.new())
            for _, face in ipairs({ Vector3.new(p.size.X / 2, 0, 0), Vector3.new(0, p.size.Y / 2, 0), Vector3.new(0, 0, p.size.Z / 2) }) do
                for _, dir in ipairs({ 1, -1 }) do
                    local spot = zone.CFrame:PointToObjectSpace(p.cf:PointToWorldSpace(face * dir))
                    if math.abs(spot.X) >= zone.Size.X / 2 or math.abs(spot.Z) >= zone.Size.Z / 2 then return nil end
                end
            end
        end
        return list
    end
    local function tool(name, hand)
        local from = os.clock()
        while os.clock() - from < 10 and UI:isAlive() and not stop do -- you may be respawning
            local char, hum = kit.parts()
            local pack = LocalPlayer:FindFirstChild("Backpack")
            local t = char and (char:FindFirstChild(name) or pack and pack:FindFirstChild(name))
            if t and t:FindFirstChild("RF") then
                if hand and t.Parent ~= char then
                    hum:EquipTool(t)
                    task.wait(0.25)
                end
                return t.RF
            end
            task.wait(0.2)
        end
        return nil
    end
    -- Asks the server for every item of a list at the same time and waits for the answers
    local function all(list, ask)
        local left, from = #list, os.clock()
        for _, item in ipairs(list) do
            task.spawn(function()
                pcall(ask, item)
                left -= 1
            end)
        end
        while left > 0 and os.clock() - from < 5 do task.wait() end
    end

    local function build(list, block, zone)
        local folder = need(workspace, "Blocks", owner().Name)
        local painter = LocalPlayer:FindFirstChild("Backpack") and (LocalPlayer.Backpack:FindFirstChild("PaintingTool") or find(LocalPlayer.Character, "PaintingTool"))
        local known, made, tries = {}, 0, {}
        for _, model in ipairs(folder:GetChildren()) do known[model] = true end
        local queue, at = table.clone(list), 1
        while at <= #queue and not stop and UI:isAlive() do
            state = ("Building %d of %d"):format(made, #list)
            local batch = {}
            while at <= #queue and #batch < 20 do
                table.insert(batch, queue[at])
                at += 1
            end
            local put = tool("BuildingTool", true)
            if not put then error("the Building Tool is gone", 0) end
            all(batch, function(p) put:InvokeServer(block, owned(block), zone, zone.CFrame:ToObjectSpace(p.cf), true, p.cf, nil, false) end)
            -- Find out which new block belongs to which part
            local ready, waiting, from = {}, table.clone(batch), os.clock()
            repeat
                task.wait()
                for _, model in ipairs(folder:GetChildren()) do
                    local part = not known[model] and model.Name == block and model:FindFirstChild("PPart")
                    for i, p in ipairs(part and waiting or {}) do
                        if (part.Position - p.cf.Position).Magnitude < 0.2 then
                            known[model] = true
                            p.model = model
                            table.insert(ready, p)
                            table.insert(built, model)
                            table.remove(waiting, i)
                            break
                        end
                    end
                end
            until #waiting == 0 or os.clock() - from > 3
            local scale = tool("ScalingTool")
            if not scale then error("the Scaling Tool is gone", 0) end
            all(ready, function(p) scale:InvokeServer(p.model, p.size, p.cf) end)
            local paint = painter and #ready > 0 and tool("PaintingTool")
            if paint then
                local colors = {}
                for _, p in ipairs(ready) do table.insert(colors, { p.model, p.color }) end
                all({ colors }, function(c) paint:InvokeServer(c) end)
            end
            made += #ready
            for _, p in ipairs(waiting) do -- the server left it out: twice more, at the end
                tries[p] = (tries[p] or 0) + 1
                if tries[p] <= 2 then table.insert(queue, p) end
            end
            task.wait(0.15)
        end
        return made
    end

    local function work(name, fn)
        if busy and busy ~= "farm" then
            UI:notify("Busy", "Wait until the " .. busy .. " is done, or stop it.", "warning")
            return
        end
        busy, stop = "build", false
        task.spawn(function()
            local ok, err = pcall(fn)
            local _, hum = kit.parts()
            if hum then hum:UnequipTools() end
            busy, state = nil, "Ready"
            if not ok and UI:isAlive() then UI:notify(name .. " stopped", tostring(err), "danger", 10) end
        end)
    end
    local function start()
        local zone = plot()
        if not zone then return UI:notify("No plot", "Join a team first.", "warning") end
        if owned("ScalingTool") == 0 then
            return UI:notify("Scaling Tool needed", "The builder stretches blocks with it. It costs 5,000 gold in the shop, Auto Gold can earn that.", "warning", 12)
        end
        if zone:FindFirstChild("QuestNum") and zone.QuestNum.Value ~= 0 then return UI:notify("Quest is on", "Quests limit where you may build. Finish or cancel it first.", "warning") end
        local list, cost = plan()
        local block = material()
        if #list == 0 then return UI:notify("Nothing to build", "Type a text first.", "warning") end
        if cost > free(block) then
            return UI:notify("Not enough blocks", ("%s needs %s, you have %s left of that block. Pick another block or a smaller size."):format(pick, comma(cost), comma(free(block))), "warning", 10)
        end
        if not place(list, zone) then
            return UI:notify("Doesn't fit", "It sticks out of your plot. Make it smaller or move it to the middle.", "warning", 8)
        end
        work("Building", function()
            local name = pick
            local made = build(list, block, zone)
            if not UI:isAlive() then return end
            if stop then
                UI:notify("Stopped", ("%d of %d parts are up."):format(made, #list), "info")
            else
                UI:notify(name .. " is ready", ("%d of %d parts are up."):format(made, #list), made == #list and "success" or "warning", 8)
            end
        end)
    end
    local function removeAll()
        local list = {}
        for _, model in ipairs(built) do
            if model:IsDescendantOf(workspace) then table.insert(list, model) end
        end
        if #list == 0 then return UI:notify("Nothing to remove", "Nothing from this hub is standing.", "info") end
        work("Removing", function()
            for i = 1, #list, 20 do
                if stop or not UI:isAlive() then break end
                state = ("Removing %d of %d"):format(i, #list)
                local delete = tool("DeleteTool", true)
                if not delete then error("the Delete Tool is gone", 0) end
                all({ table.unpack(list, i, math.min(i + 19, #list)) }, function(model) delete:InvokeServer(model) end)
                task.wait(0.15)
            end
            local left = {}
            for _, model in ipairs(built) do
                if model:IsDescendantOf(workspace) then table.insert(left, model) end
            end
            built = left
        end)
    end

    local group = tabBuild:addGroup("What to Build", true)
    local names = { MOST }
    for _, name in ipairs(TYPES) do table.insert(names, name == "SmoothWood" and "Smooth Wood" or name) end
    group:addDropdown("Structure", "What the builder makes.", order, 1, function(v) pick = v end, "design")
    group:addInput("Text", "For the structure Your Text. A to Z, 0 to 9, ! ? - . + and < for a heart.", "YOKI", "YOKI", function(v) text = tostring(v):sub(1, 14) end, "buildText")
    group:addDropdown("Block", "What it is made of. Your Painting Tool gives the colors.", names, 1, function(v) kind = v end, "buildBlock")
    group:addSlider("Size", "Twice the size needs eight times the blocks.", 40, 250, 100, function(v) size = v end, { step = 10, suffix = "%", flag = "buildSize" })
    local grid = group:addStatGrid({
        { id = "state", label = "Now", value = "Ready" }, { id = "cost", label = "Blocks needed", value = "-" }, { id = "have", label = "Blocks you have left", value = "-" },
    }, 3)
    group:addButtonRow("Build", "Only on your own plot. The blocks come back when you remove them.", {
        { text = "Build", style = "accent", callback = start },
        { text = "Stop", callback = function() if busy == "build" then stop = true end end },
    })
    group:addButton("Remove", "Takes away everything this hub built since you opened it. Your own blocks stay.", "Remove", removeAll, "danger")

    local where = tabBuild:addGroup("Where on Your Plot", true)
    where:addSlider("Left or Right", "In studs from the middle.", -100, 100, 0, function(v) side = v end, { flag = "buildSide" })
    where:addSlider("Back or Forward", "Forward is where the plot faces the river.", -120, 120, 0, function(v) ahead = v end, { flag = "buildAhead" })
    where:addSlider("Height", "Studs above the ground.", 0, 200, 0, function(v) up = v end, { flag = "buildUp" })
    where:addSlider("Turn", "In degrees.", 0, 345, 0, function(v) turn = v end, { step = 15, flag = "buildTurn" })

    UI:loop(0.5, function()
        local ok, _, cost = pcall(plan)
        local have = free(material())
        grid.set("state", state)
        grid.set("cost", ok and comma(cost) or "-", ok and cost > have and UI.Theme.Danger or UI.Theme.TextPrimary)
        grid.set("have", comma(have))
    end)
    UI:onUnload(function() stop = true end)
end

-- === FREE STUFF ===
do
    -- Codes that lists on the internet called working in December 2026
    local CODES = { "hi", "=D", "=P", "Squid Army", "chillthrill709 was here", "Reindeer" }
    local group = tabFree:addGroup("Codes", true)
    local trying = false
    local function redeem()
        if trying then return end
        trying = true
        task.spawn(function()
            local before, worked = {}, {}
            local data = LocalPlayer:FindFirstChild("Data")
            for _, v in ipairs(data and data:GetChildren() or {}) do
                if v:IsA("ValueBase") then before[v] = v.Value end
            end
            for _, code in ipairs(CODES) do
                if not UI:isAlive() then return end
                local ok, good = pcall(function() return need(workspace, "CheckCodeFunction"):InvokeServer(code) end)
                if ok and good then table.insert(worked, code) end
                UI:log(("Code \"%s\": %s"):format(code, ok and good and "accepted" or "refused"), ok and good and "success" or "info")
                task.wait(3) -- the game's own button waits as long
            end
            trying = false
            local got = {}
            for v, old in pairs(before) do
                if type(old) == "number" and v.Value > old and (busy ~= "farm" or v.Name ~= "GoldBlock") then
                    table.insert(got, ("%s +%s"):format(v.Name, comma(v.Value - old)))
                end
            end
            if UI:isAlive() then
                UI:notify("Codes tried", #got > 0 and "You got " .. table.concat(got, ", ") .. "." or #worked > 0 and "Accepted, but nothing new: you had them already." or "None gave anything: used before or expired.", #got > 0 and "success" or "info", 12)
            end
        end)
    end
    group:addButton("Redeem All Codes", "Tries every code I know, one every 3 seconds.", "Redeem", redeem, "accent")

    -- QUESTS
    local quests = tabFree:addGroup("Quests", true)
    local stop = false
    local function year() return tostring(os.date("!*t").year) end
    local function christmas()
        local d = os.date("!*t")
        return d.month == 12 and d.day >= 16 and d.day < 30
    end
    local LIST = {
        { id = 1, name = "Cloud", gives = "100 gold, 25 balloons" },
        { id = 2, name = "Target", gives = "200 gold, 2 thrusters" },
        { id = 3, name = "Ramp", gives = "350 gold, 25 corner wedges, 100 wedges" },
        { id = 4, name = "Find Me", gives = "450 gold, 25 glue" },
        { id = 101, name = "Invasion", gives = "200 gold, 1 candy cane harpoon", when = christmas },
    }
    local BY_HAND = "Dragon, The Box, Soccer and Thin Ice give more, but you do those yourself."
    local function isDone(q) return saved("Q" .. q.id .. (q.id == 101 and year() or "")) ~= nil end
    local function running(zone, id) return function() return not stop and UI:isAlive() and zone.QuestNum.Value == id end end
    local function touch(zone, q)
        local go = running(zone, q.id)
        local from = os.clock()
        while go() and os.clock() - from < 20 do
            for _, part in ipairs(need(zone, "Quest"):GetDescendants()) do
                if go() and part:IsA("BasePart") and part.Name ~= "Lava" and part:FindFirstChildOfClass("TouchTransmitter") then
                    hold(part.CFrame, 2.5, nil, go) -- Ramp needs about 2 seconds
                end
            end
            task.wait(0.1)
        end
    end
    local function clickBlock(zone, q) -- a block that jumps to another place when you click it, from up to 10 studs away
        if type(fireclickdetector) ~= "function" then error("your executor can't click things in the map", 0) end
        local go, from = running(zone, q.id), os.clock()
        while go() and os.clock() - from < 40 do
            local block = need(zone, "Quest"):FindFirstChild("PPart", true)
            local click = block and block:FindFirstChildOfClass("ClickDetector")
            if click then
                local was = block.Position
                local spot = CFrame.new(was + Vector3.new(0, 5, 0))
                hold(spot, 0.5, nil, go)
                if go() then fireclickdetector(click) end
                hold(spot, 2, function() return not block.Parent or (block.Position - was).Magnitude > 1 end, go)
            else
                task.wait(0.2) -- found it five times: the reward is on its way
            end
        end
    end
    local function invasion(zone, q)
        local go = running(zone, q.id)
        local _, hum = kit.parts()
        local pack = LocalPlayer:FindFirstChild("Backpack")
        local tool = pack and pack:FindFirstChild("BuildingTool")
        local block
        for _, name in ipairs({ "PlasticBlock", "WoodBlock", "StoneBlock", "MetalBlock", "TitaniumBlock" }) do
            if owned(name) > 0 then block = name break end
        end
        if not (hum and tool and block) then error("it needs your Building Tool and one block", 0) end
        hum:EquipTool(tool) -- a launch needs something on the plot
        task.wait(0.4)
        local cf = zone.CFrame * CFrame.new(0, zone.Size.Y / 2 + 1, -100)
        tool.RF:InvokeServer(block, owned(block), zone, zone.CFrame:ToObjectSpace(cf), true, cf, nil, false)
        task.wait(0.5)
        hum:UnequipTools()
        need(zone, "VoteLaunchRE"):FireServer()
        -- The army can't reach you up there. After its 4 minutes Santa needs about 20 seconds more
        hold(CFrame.new(zone.Position + Vector3.new(0, 250, 0)), 300, function() return isDone(q) end, go)
        local folder, delete = find(workspace, "Blocks", LocalPlayer.Name), pack:FindFirstChild("DeleteTool")
        _, hum = kit.parts()
        if hum and folder and delete and delete:FindFirstChild("RF") then
            hum:EquipTool(delete)
            task.wait(0.4)
            for _, model in ipairs(folder:GetChildren()) do delete.RF:InvokeServer(model) end -- the plot was empty, so this is the one block
            hum:UnequipTools()
        end
    end
    local function doQuests()
        local zone, me = plot(), LocalPlayer.Name
        if busy and busy ~= "farm" then return UI:notify("Busy", "Wait until that is done first.", "warning") end
        if not zone then return UI:notify("No plot", "Join a team first.", "warning") end
        if find(LocalPlayer.Team, "TeamLeader") and LocalPlayer.Team.TeamLeader.Value ~= me then
            return UI:notify("Not the leader", "Only the leader of a team can start quests. Join an empty team.", "warning", 8)
        end
        for _, folder in ipairs(need(workspace, "Blocks"):GetChildren()) do
            local plr = game:GetService("Players"):FindFirstChild(folder.Name)
            if plr and plr.Team == LocalPlayer.Team and #folder:GetChildren() > 0 then
                return UI:notify("Plot isn't empty", "A quest needs an empty plot. Save your boat in the game, clear it, and try again.", "warning", 10)
            end
        end
        busy, stop = "quest", false
        task.spawn(function()
            local won, failed = {}, {}
            for _, q in ipairs(LIST) do
                if stop or not UI:isAlive() then break end
                if not isDone(q) and (not q.when or q.when()) then
                    local ok, err = pcall(function()
                        local from = os.clock()
                        while zone.QuestNum.Value ~= q.id and os.clock() - from < 30 and not stop do -- it takes a new quest only every few seconds
                            need(workspace, "QuestMakerEvent"):FireServer(q.id)
                            local t = os.clock()
                            while zone.QuestNum.Value ~= q.id and os.clock() - t < 3 do task.wait(0.1) end
                        end
                        if zone.QuestNum.Value ~= q.id then error("the game didn't start it", 0) end
                        task.wait(1)
                        ;(q.id == 101 and invasion or q.id == 4 and clickBlock or touch)(zone, q)
                        local waited = os.clock()
                        while not isDone(q) and os.clock() - waited < 5 do task.wait(0.1) end
                        if zone.QuestNum.Value == q.id then need(workspace, "QuestMakerEvent"):FireServer(0) end
                    end)
                    table.insert(isDone(q) and won or failed, q.name .. (ok and "" or ": " .. tostring(err)))
                end
            end
            busy = nil
            if not UI:isAlive() then return end
            goHome()
            if #won > 0 then UI:notify("Quests done", table.concat(won, ", "), "success", 10) end
            if #failed > 0 then UI:notify("Not finished", table.concat(failed, ", "), "warning", 10) end
            if #won + #failed == 0 and not stop then UI:notify("Nothing left", "You have done every quest this hub can do.", "info", 8) end
        end)
    end
    quests:addButtonRow("Do Quests", "Does Cloud, Target, Ramp, Find Me and, at Christmas, Invasion (4 minutes) for you. Skips what you have done.", {
        { text = "Start", style = "accent", callback = doQuests },
        { text = "Stop", callback = function() stop = true end },
    })
    quests:addLabel(BY_HAND)
    local cells = {}
    for _, q in ipairs(LIST) do table.insert(cells, { id = "q" .. q.id, label = q.name .. " (" .. q.gives .. ")", value = "-" }) end
    local grid = quests:addStatGrid(cells, 1)

    local stages = tabFree:addGroup("Stage Treasures", true)
    stages:addLabel("Every river stage gives a treasure the first time you see it. Auto Gold collects them. The stages differ per server, so hop when nothing new comes.")
    local found = stages:addStatGrid({ { id = "seen", label = "Stages you have seen", value = "-" }, { id = "new", label = "New ones on this server now", value = "-" } }, 2)
    UI:loop(2, function()
        for _, q in ipairs(LIST) do
            grid.set("q" .. q.id, isDone(q) and "Done" or q.when and not q.when() and "Only at Christmas" or "Open")
        end
        local seen, total, new = 0, 0, 0
        for _, icon in ipairs(find(ReplicatedStorage, "StageIcons") and ReplicatedStorage.StageIcons:GetChildren() or {}) do
            total += 1
            if saved(icon.Name) ~= nil then seen += 1 end
        end
        for i = 1, 9 do
            local name = find(workspace, "BoatStages", "StageInfo", "Stage" .. i, "StageName")
            if name and saved(name.Value) == nil then new += 1 end
        end
        found.setMany({ seen = ("%d of %d"):format(seen, total), new = tostring(new) })
    end)
    UI:onUnload(function() stop = true end)
end

-- === EASTER EGGS ===
do
    local stop, state = false, "Ready"
    local function going() return not stop and UI:isAlive() end
    local function river() return find(workspace, "BoatStages", "OtherStages") end
    local function plushies()
        local n = 0
        for i = 1, 4 do n += owned("Plushie" .. i) end
        return n
    end
    -- Keeps you at a spot while fn runs
    local function at(cf, fn)
        local on = true
        task.spawn(function() hold(cf, math.huge, function() return not on end, going) end)
        local ok, err = pcall(fn)
        on = false
        task.wait()
        if not ok then error(err, 0) end
    end
    local function click(part)
        if type(fireclickdetector) ~= "function" then error("your executor can't click things in the map", 0) end
        fireclickdetector(part:FindFirstChildOfClass("ClickDetector") or error("there is nothing to click", 0))
    end
    local function rewards() -- chests and plushies that stand in the open right now
        local list = {}
        for _, place in ipairs({ river(), find(workspace, "BoatStages", "NormalStages", "ForestStage") }) do
            for _, part in ipairs(place:GetDescendants()) do
                if part:IsA("BasePart") and part:FindFirstChildOfClass("TouchTransmitter") then
                    local model = part:FindFirstAncestorOfClass("Model")
                    while model and not (model.Name:find("^Treasure") or model.Name:match("^Plushie%d")) do model = model:FindFirstAncestorOfClass("Model") end
                    if model then table.insert(list, { model = model, part = part }) end
                end
            end
        end
        return list
    end

    -- The room behind the waterfall. A gem on its door goes dark for each right book, a wrong one drops exploding pumpkins
    local BOOKS = { -- in the order of Gem1 to Gem5: yellow, red, purple (its book is pink), blue, green
         Color3.fromRGB(225, 220, 77), Color3.fromRGB(255, 0, 0), Color3.fromRGB(255, 0, 191), Color3.fromRGB(4, 175, 236), Color3.fromRGB(0, 182, 0),
    }
    local function wizard()
        local entrance = need(workspace, "BoatStages", "NormalStages", "ForestStage")
        if not entrance:FindFirstChild("TheWizardRoom") then
            state = "Looking behind the waterfall"
            local wall
            for _, part in ipairs(need(entrance, "TerrainWall1"):GetChildren()) do
                if part.Name == "DirtPart" and part:FindFirstChildOfClass("TouchTransmitter") then wall = part end
            end
            if not wall then error("the wall behind the waterfall is gone", 0) end
            if not hold(wall.CFrame, 10, function() return entrance:FindFirstChild("TheWizardRoom") ~= nil end, going) then
                if going() then error("the room didn't open", 0) end
                return
            end
            task.wait(1)
        end
        local room = entrance.TheWizardRoom
        local shelf = need(room, "Books")
        local function solved(gem)
            local part = find(room, "Door", "Gem" .. gem)
            return part and part.Color.R < 0.15 and part.Color.G < 0.2
        end
        local function reward() return room:FindFirstChild("PlushieRewardPart", true) end
        at(shelf:GetPivot() + Vector3.new(0, 1, -12), function()
            task.wait(1)
            for i, color in ipairs(BOOKS) do
                state = ("Book %d of 5"):format(i)
                local book, off = nil, 0.05
                for _, model in ipairs(shelf:GetChildren()) do
                    for _, part in ipairs(model:GetChildren()) do
                        if part:IsA("BasePart") then
                            local d = math.abs(part.Color.R - color.R) + math.abs(part.Color.G - color.G) + math.abs(part.Color.B - color.B)
                            if d < off then book, off = model, d end
                        end
                    end
                end
                if not book then error("the books have other colors now", 0) end
                for _ = 1, 3 do -- books don't react while the pumpkins of somebody else fall
                    if solved(i) or reward() or not going() then break end
                    click(book)
                    local t = os.clock()
                    while not solved(i) and os.clock() - t < 4 and going() do task.wait(0.1) end
                end
                if going() and not solved(i) and not reward() then error("a book didn't work, try again in half a minute", 0) end
            end
            local t = os.clock()
            while not reward() and os.clock() - t < 8 and going() do task.wait(0.1) end
        end)
        local prize = reward()
        if not prize then
            if going() then error("the door didn't open", 0) end
            return
        end
        state = "Taking the plushie"
        hold(prize.CFrame, 3, nil, going)
        return "The door is open and you touched the plushie."
    end

    -- A light runs around 24 lamps and the button stops it. Which lamp wins isn't known, so it stops on every one
    local function lights(stage)
        local machine = need(stage, "ArcadeMachines", "LightStop")
        local button, lamps = need(machine, "Interface", "Buttons", "Button"), need(machine, "Lights")
        local before, done, now, since = plushies(), {}, 0, 0
        local function look()
            for i = 1, 24 do
                local lamp = lamps:FindFirstChild("Light_" .. i)
                if lamp and lamp.Material == Enum.Material.Neon then
                    if i ~= now then now, since = i, os.clock() end
                    return
                end
            end
        end
        local middle = lamps:GetPivot().Position
        local out = Vector3.new(button.Position.X - middle.X, 0, button.Position.Z - middle.Z)
        at(CFrame.new(button.Position + out.Unit * 6 + Vector3.new(0, 1, 0)), function()
            task.wait(1)
            local from, count = os.clock(), 0
            while going() and stage.Parent and count < 24 and plushies() == before and os.clock() - from < 240 do
                state = ("Light %d of 24"):format(count + 1)
                look()
                local coming = now % 24 + 1
                if now > 0 and not done[coming] and os.clock() - since > 0.03 and os.clock() - since < 0.09 then
                    click(button) -- the light moves one on before the server hears it
                    local t = os.clock()
                    while os.clock() - t < 0.9 do look() task.wait() end
                    if os.clock() - since > 0.5 and not done[now] then
                        done[now] = true
                        count += 1
                    end
                    t = os.clock()
                    local stood = now
                    while now == stood and os.clock() - t < 3 do look() task.wait() end
                end
                task.wait()
            end
        end)
        if plushies() > before then return "You got the plushie!" end
        return going() and "Stopped on every light. Nothing new: you probably have this plushie already." or nil
    end

    -- The one part of these stages that an explosion can break
    local function weakWall(stage)
        for _, event in ipairs(stage:GetDescendants()) do
            if event.Name == "BreakEvent" and not event.Parent:FindFirstChild("RockScript") and event.Parent:IsA("BasePart") then return event.Parent end
        end
    end

    -- Names of stages as in the game's files. "solve" does it for you, the others are yours
    local EGGS = {
        { name = "Wizard Room", gives = "Plushie 1", how = "Behind the right waterfall, just before the first cave. Books on the shelf open the door: yellow, red, pink, blue and green.", solve = wizard },
        { name = "Arcade", stage = "ArcadeStage", gives = "Zeg's plushie", how = "The blue machine with the running light. Stop it on the right lamp with the red button.", solve = lights },
        { name = "Locked Hut", stage = "TribeStage", gives = "Plushie 2", how = "Blow up the marked hut with a cannon or dynamite and walk in." },
        { name = "Clock Tower", stage = "GearStage", gives = "Fabbi's plushie", how = "In the first 5 minutes of every real hour a panel on the left tower is open. The lever behind it drains the water, the plushie is at the bottom." },
        { name = "Castle Attack", stage = "CastleStage", gives = "Large treasure", how = "Blow up the marked drawbridge, take the sword and survive the attack. Bring friends." },
        { name = "Toxic Waste", stage = "AcidStage", gives = "Medium treasure", how = "Blow up the barricade in the right wall and jump into the hole." },
        { name = "Crystal Cave", stage = "CrystalCaveStage", gives = "Medium treasure", how = "Shoot the crystals on the walls with cannons. That takes you to a portal maze: bring three crystals back to the middle." },
        { name = "Sleep Potion", stage = "TrenchStage", gives = "Treasure", how = "Click the berry bushes: blue, white, white. The potion puts the guard to sleep." },
        { name = "Wild West Cave", stage = "WildWestStage", gives = "Small treasure", how = "Walk into the cave on the right side and touch the chest." },
        { name = "Washing Machine", stage = "WashingMachineStage", gives = "Treasure", how = "Press the button of the TV in the corner and beat the small boss." },
    }
    local function here(egg)
        if not egg.stage then return find(workspace, "BoatStages", "NormalStages", "ForestStage") end
        return river() and river():FindFirstChild(egg.stage)
    end
    local function away(egg) UI:notify("Not in the river now", egg.name .. " comes and goes: the stages change now and then. Turn on Tell Me, or hop to another server.", "info", 8) end

    local function start(egg)
        local stage = here(egg)
        if not stage then return away(egg) end
        if busy and busy ~= "farm" then return UI:notify("Busy", "Wait until the " .. busy .. " is done, or stop it.", "warning") end
        busy, stop = "easter egg", false
        task.spawn(function()
            local ok, answer = pcall(egg.solve, stage)
            local stopped = stop
            busy, state = nil, "Ready"
            if not UI:isAlive() then return end
            goHome()
            if not ok then UI:notify(egg.name .. " stopped", tostring(answer), "danger", 10)
            elseif answer and not stopped then UI:notify(egg.name, answer, "success", 10) end
        end)
    end
    local mark
    local function unmark()
        if mark then mark:Destroy() end
        mark = nil
    end
    local function go(egg)
        local stage = here(egg)
        if not stage then return away(egg) end
        if busy then return UI:notify("Busy", "Stop the " .. busy .. " first.", "warning") end
        local _, _, root = kit.parts()
        if not root then return end
        unmark()
        local wall = egg.stage and weakWall(stage)
        local water = stage:FindFirstChild("Water")
        local goal = wall and wall.Position or egg.stage and water and water.Position + Vector3.new(0, 60, 0) or Vector3.new(130, 20, 1160)
        if wall then
            mark = Instance.new("Highlight")
            mark.FillColor, mark.OutlineColor = Color3.fromRGB(255, 196, 46), Color3.fromRGB(255, 255, 255)
            mark.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
            mark.Adornee, mark.Parent = wall, UI.ScreenGui
            goal += Vector3.new(wall.Position.X > -53 and -30 or 30, 8, 0)
        end
        UI:setFlag("fly", true) -- there is only water below you
        root.CFrame = CFrame.new(goal, wall and wall.Position or goal + Vector3.new(0, 0, 1))
        root.AssemblyLinearVelocity = Vector3.zero
        UI:notify(egg.name, egg.how, "info", 15)
    end

    local group = tabEggs:addGroup("Hidden Things", true)
    group:addLabel("The river swaps its stages now and then, so most of these come and go. The first two are done for you, for the rest it takes you there and tells you what to do.")
    local cells = { { id = "state", label = "Now", value = "Ready" }, { id = "count", label = "Plushies you have", value = "-" } }
    group:addButton("Stop", "Stops what it is doing.", "Stop", function() stop = true end)
    local top = group:addStatGrid(cells, 2)
    for _, egg in ipairs(EGGS) do
        local buttons = { { text = "Go", callback = function() go(egg) end } }
        if egg.solve then table.insert(buttons, 1, { text = "Do It", style = "accent", callback = function() start(egg) end }) end
        group:addButtonRow(egg.name, egg.how .. " Gives: " .. egg.gives .. ".", buttons)
    end

    local seeker = tabEggs:addGroup("In the River Now", true)
    local list = {}
    for i, egg in ipairs(EGGS) do list[i] = { id = "e" .. i, label = egg.name, value = "-" } end
    local grid = seeker:addStatGrid(list, 2)
    kit.toggle(seeker, "Tell Me", "Says so when a stage with something hidden comes into the river.", "eggAlert", false, function() end)
    kit.toggle(seeker, "Grab Open Treasures", "Goes to every hidden chest or plushie that stands open, also when somebody else opened it, and comes back.", "eggGrab", false, function() end)
    local took = {}
    kit.auto("eggGrab", 2, function()
        if busy then return end
        for model in pairs(took) do
            if not model:IsDescendantOf(workspace) then took[model] = nil end
        end
        for _, prize in ipairs(rewards()) do
            if not took[prize.model] and kit.on.eggGrab and not busy then
                local _, _, root = kit.parts()
                if not root then return end
                took[prize.model] = true
                local back = root.CFrame
                busy, stop = "easter egg", false
                pcall(hold, prize.part.CFrame, 2.5, nil, function() return going() and kit.on.eggGrab end)
                busy = nil
                _, _, root = kit.parts()
                if root then
                    root.CFrame = back
                    root.AssemblyLinearVelocity = Vector3.zero
                end
                UI:log("Touched " .. prize.model.Name, "success")
            end
        end
    end)
    local seen = {}
    UI:loop(1, function()
        top.setMany({ state = state, count = ("%d of 4 kinds"):format((function()
            local n = 0
            for i = 1, 4 do if owned("Plushie" .. i) > 0 then n += 1 end end
            return n
        end)()) })
        for i, egg in ipairs(EGGS) do
            local stage = here(egg)
            grid.set("e" .. i, stage and "Here" or "Not now", stage and UI.Theme.Success or UI.Theme.TextSecondary)
            if egg.stage and stage and seen[egg] ~= stage and kit.on.eggAlert then
                UI:notify(egg.name .. " is in the river", egg.how, "success", 20, { actionText = "Go", onAction = function() go(egg) end })
            end
            seen[egg] = stage
        end
    end)
    UI:onUnload(function()
        stop = true
        unmark()
    end)
end

-- === MOVEMENT AND TOOLS ===
local move = tabMove:addGroup("Movement", true)
kit.walkSpeed(move)
kit.fly(move)
kit.noclip(move)
move:addButton("My Plot", "Puts you back on your building plot.", "Go", function()
    if busy then return UI:notify("Busy", "Stop the " .. busy .. " first.", "warning") end
    goHome()
end)
kit.players(tabMove:addGroup("Players", true))
kit.tools(tabTools:addGroup("Tools", true), { afk = "Keeps Roblox from closing the game while you farm." })

tabSettings:addSettingsPreset()
UI:applyAutoLoad()
return UI
