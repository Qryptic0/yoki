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
--   building and removing (Castle, Pirate Ship, House, Rocket, Your Text, Ferris Wheel, Heart, Spiral Staircase and all ten added in v1.1; the detailed versions of v1.2 only
--   as 3D pictures, except Neon City, Pagoda Temple, Carousel, Castle, Colosseum, Battleship and Roller Coaster, which were built), the codes (hi, =D and =P gave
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
    version      = "v1.2",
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
local designs, order, groups, kinds = {}, {}, {}, {} -- kinds: which colors want a block of their own, like glass
do
    local rgb = Color3.fromRGB
    local STONE, DARK, WHITE = rgb(150, 150, 158), rgb(70, 70, 80), rgb(240, 240, 240)
    local WOOD, BROWN, RED = rgb(158, 108, 64), rgb(96, 62, 38), rgb(196, 48, 48)
    local GOLD, BLUE, GREEN = rgb(255, 196, 46), rgb(64, 128, 230), rgb(76, 160, 82)
    -- A color that is made of glass or neon when you have enough of those blocks
    local function as(kind, color)
        kinds[color] = kind
        return color
    end
    local GLASS, LAMP = as("Glass", rgb(150, 210, 255)), as("Neon", rgb(255, 226, 150))
    local FIRE, BEACON = as("Neon", rgb(255, 140, 40)), as("Neon", rgb(255, 50, 50))
    local function design(name, group, fn)
        table.insert(order, name)
        groups[name] = group
        designs[name] = function(text)
            local list = {}
            fn(function(x, y, z, sx, sy, sz, color, turn)
                table.insert(list, { at = Vector3.new(x, y, z), size = Vector3.new(sx, sy, sz), color = color, turn = turn, kind = kinds[color] })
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

    -- Moves everything that is added through it, to build the same thing in several places
    local function inside(add, base)
        return function(x, y, z, sx, sy, sz, color, turn)
            local p = base:PointToWorldSpace(Vector3.new(x, y, z))
            add(p.X, p.Y, p.Z, sx, sy, sz, color, turn and base.Rotation * turn or base.Rotation)
        end
    end
    local function spot(x, y, z, degrees) return CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(degrees or 0), 0) end
    -- Things that several structures use. A window looks towards +z
    local function window(add, base, wide, high, frame)
        local a = inside(add, base)
        frame = frame or WHITE
        a(0, 0, 0, wide + 0.8, high + 0.8, 0.5, frame)
        a(0, 0, 0.2, wide, high, 0.5, GLASS)
        a(0, 0, 0.35, 0.25, high, 0.4, frame)
        a(0, 0, 0.35, wide, 0.25, 0.4, frame)
    end
    local function tree(add, x, z, s, color)
        disc(add, x, 3 * s, z, 0.8 * s, 6 * s, BROWN, 2)
        ball(add, x, 8.4 * s, z, 3.6 * s, 4, color or rgb(74, 156, 70), 2)
    end
    local function lantern(add, x, z, high)
        add(x, high / 2, z, 0.4, high, 0.4, DARK)
        add(x, high + 0.7, z, 1.2, 1.5, 1.2, LAMP)
        add(x, high + 1.6, z, 1.7, 0.4, 1.7, DARK)
    end
    local function banner(add, x, y, z, high, color) -- a pole with a flag that waves
        add(x, y + high / 2, z, 0.4, high, 0.4, WOOD)
        for i = 0, 3 do add(x + 0.9 + i * 1.3, y + high - 1.2 + math.sin(i * 1.4) * 0.3, z + math.sin(i * 1.4) * 0.4, 1.5, 2.2 - i * 0.3, 0.25, color, CFrame.Angles(0, -0.35 * math.cos(i * 1.4), 0)) end
    end

    design("Castle", "Buildings", function(add)
        add(0, 0.5, 0, 56, 1, 56, GREEN)
        for i = 0, 3 do -- the moat
            local a = inside(add, spot(0, 0, 0, i * 90))
            a(0, 0.3, 31.5, 70, 0.6, 7, rgb(60, 150, 220))
            a(0, 0.5, 35.4, 71.6, 1, 0.8, STONE)
        end
        add(0, 1.2, 32, 8, 0.6, 9, WOOD) -- the drawbridge
        for i = -3, 3 do add(0, 1.6, 32 + i * 1.25, 8, 0.2, 0.3, BROWN) end
        for _, side in ipairs({ -1, 1 }) do
            pole(add, Vector3.new(side * 3.8, 1.6, 36), Vector3.new(side * 3.8, 11, 26.2), 0.3, 0.3, DARK)
            add(side * 25, 8, 0, 2, 14, 42, STONE)
            add(side * 13.5, 8, 25, 17, 14, 2, STONE) -- left and right of the gate
            add(side * 25, 12.8, 0, 2.5, 0.6, 42, DARK)
            add(side * 22.8, 11.6, 0, 2.6, 0.6, 42, WOOD) -- the walk behind the wall
            for z = -18, 18, 6 do
                add(side * 25, 16, z, 2, 2, 3, STONE)
                add(side * 25, 17.2, z, 2.4, 0.4, 3.4, DARK)
                add(side * 26.1, 8, z, 0.3, 3, 0.7, DARK)
            end
            for _, z in ipairs({ -9, 9 }) do add(side * 26.6, 5, z, 1.8, 9, 2.4, STONE, CFrame.Angles(0, 0, side * 0.12)) end
            for _, z in ipairs({ -25, 25 }) do -- corner towers
                local out = z > 0 and 1 or -1
                add(side * 25, 2, z, 9.4, 3, 9.4, DARK)
                add(side * 25, 12, z, 8, 22, 8, STONE)
                add(side * 25, 17.6, z, 8.5, 0.6, 8.5, DARK)
                add(side * 25, 23.5, z, 10, 1, 10, DARK)
                for i = 0, 3 do
                    local a = inside(add, spot(side * 25, 0, z, i * 90))
                    for _, x in ipairs({ -3.6, 0, 3.6 }) do a(x, 24.9, 4.5, 1.6, 1.8, 0.9, STONE) end
                    a(0, 20.6, 4, 1.4, 3, 0.4, LAMP)
                    a(0, 10, 4, 0.7, 3.4, 0.4, DARK)
                end
                for step = 0, 4 do disc(add, side * 25, 26.3 + step * 1.9, z, 4.6 - step * 0.95, 1.9, step % 2 == 0 and RED or rgb(166, 38, 38), 2) end
                add(side * 25, 9, z + out * 4.3, 2.4, 8, 0.3, BLUE)
                add(side * 25, 10, z + out * 4.5, 1.2, 1.2, 0.3, GOLD, CFrame.Angles(0, 0, math.pi / 4))
                banner(add, side * 25, 34, z, 6, GOLD)
            end
            for _, z in ipairs({ -3, 7 }) do lantern(add, side * 6, z + 8, 4) end
        end
        add(0, 8, -25, 42, 14, 2, STONE)
        for x = -18, 18, 6 do
            for _, z in ipairs({ -25, 25 }) do
                add(x, 16, z, 3, 2, 2, STONE)
                add(x, 17.2, z, 3.4, 0.4, 2.4, DARK)
            end
        end
        add(0, 13, 25, 10, 4, 2, STONE) -- the gatehouse
        for _, side in ipairs({ -1, 1 }) do
            add(side * 6.4, 10, 26.4, 3.4, 18, 3.4, STONE)
            add(side * 6.4, 19.6, 26.4, 4.4, 1.2, 4.4, DARK)
            add(side * 6.4, 8, 28.3, 0.5, 1.2, 0.5, WOOD)
            add(side * 6.4, 9.2, 28.3, 0.8, 1.2, 0.8, FIRE)
        end
        for x = -4, 4, 2 do add(x, 7, 25, 0.5, 9, 0.5, DARK) end
        for y = 4, 10, 3 do add(0, y, 25, 9.4, 0.5, 0.5, DARK) end
        add(0, 1.1, 12, 7, 0.3, 24, rgb(190, 170, 130)) -- the path and the yard
        add(0, 12, -8, 14, 22, 14, STONE) -- the keep
        for _, x in ipairs({ -7, 7 }) do
            for _, z in ipairs({ -15, -1 }) do
                add(x, 13, z, 2.4, 25, 2.4, DARK)
                add(x, 26.4, z, 3, 1.6, 3, STONE)
            end
        end
        add(0, 23.5, -8, 16, 1, 16, DARK)
        for step = 0, 4 do add(0, 25.5 + step * 3, -8, 13 - step * 2.7, 3, 13 - step * 2.7, step % 2 == 0 and BLUE or rgb(50, 104, 196)) end
        banner(add, 0, 38.6, -8, 9, GOLD)
        add(0, 5, -0.8, 5, 8, 0.6, BROWN)
        add(0, 9.3, -0.7, 6, 0.8, 1, DARK)
        for i = 0, 2 do add(0, 1.4 + i * 0.5, 1.6 - i * 0.7, 7 - i, 0.6, 1.8, STONE) end
        add(0, 11.6, 0.6, 9, 0.6, 3, DARK) -- the balcony
        add(0, 13, 2, 9, 0.4, 0.4, GOLD)
        for i = -4, 4, 2 do add(i, 12.3, 2, 0.3, 1.4, 0.3, GOLD) end
        for _, x in ipairs({ -4, 0, 4 }) do window(add, spot(x, 16.4, -0.9), 1.8, 4, GOLD) end
        for _, side in ipairs({ -1, 1 }) do for _, z in ipairs({ -11, -5 }) do window(add, spot(side * 7.1, 15, z, side * 90), 1.8, 4, GOLD) end end
        tube(add, 13, 2, 8, 1.9, 2, 0.6, 8, STONE) -- the well
        for _, x in ipairs({ 11.4, 14.6 }) do add(x, 4.4, 8, 0.4, 5, 0.4, BROWN) end
        add(13, 7.3, 8, 5, 0.5, 4, RED)
        add(13, 5.6, 8, 3.6, 0.4, 0.4, WOOD)
        for i, z in ipairs({ -14, -5, 4 }) do -- market stalls
            local color = rainbow(i / 3)
            add(-16, 2, z, 4, 2, 5, WOOD)
            for _, dz in ipairs({ -2.4, 2.4 }) do add(-14.2, 3.6, z + dz, 0.3, 5.2, 0.3, BROWN) end
            for strip = -2, 2 do add(-15.6, 6.4, z + strip * 1.1, 5.4, 0.3, 1.1, strip % 2 == 0 and color or WHITE, CFrame.Angles(0, 0, -0.2)) end
            for item = -1, 1 do add(-15.6, 3.3, z + item * 1.4, 0.9, 0.7, 0.9, rainbow(i / 3 + item * 0.2 + 0.4)) end
        end
        tree(add, 16, -4, 1)
        tree(add, 15, -16, 0.8)
        for i = 0, 2 do add(17 - i % 2 * 2.4, 2 + math.floor(i / 2) * 2, 17, 2, 2, 2, GOLD) end -- hay
    end)

    design("Pyramid", "Buildings", function(add)
        local SAND, SAND2 = rgb(226, 190, 118), rgb(208, 170, 98)
        add(0, 0.4, 8, 60, 0.8, 62, rgb(236, 208, 146))
        for step = 0, 11 do
            local wide = 38 - step * 3
            add(0, 2 + step * 2.5, 0, wide, 2.5, wide, step % 2 == 0 and SAND or SAND2)
            if step < 11 then for i = 0, 3 do inside(add, spot(0, 0, 0, i * 90))(0, 3.1 + step * 2.5, wide / 2 - 0.4, wide + 0.3, 0.4, 1, rgb(190, 150, 84)) end end
        end
        for step = 0, 2 do add(0, 31.6 + step * 1.2, 0, 3.6 - step * 1.2, 1.2, 3.6 - step * 1.2, GOLD) end
        add(0, 36, 0, 0.9, 1.4, 0.9, LAMP, CFrame.Angles(0.6, 0.6, 0))
        for i = 0, 9 do add(0, 1.4 + i * 0.9, 24 - i * 1.05, 6, 0.9, 1.1, i % 2 == 0 and SAND2 or SAND) end -- the stairs and the door
        for _, side in ipairs({ -1, 1 }) do
            pole(add, Vector3.new(side * 3.7, 2.4, 24), Vector3.new(side * 3.7, 11.4, 13.6), 1, 1.4, STONE)
            add(side * 3.2, 14, 14, 1.8, 7, 3, SAND2)
            add(side * 4.6, 12.4, 14.6, 0.6, 1.4, 0.6, WOOD)
            add(side * 4.6, 13.7, 14.6, 0.9, 1.2, 0.9, FIRE)
        end
        add(0, 18, 14, 9, 1.4, 3.6, GOLD)
        add(0, 14, 13.4, 5, 6.6, 2, DARK)
        disc(add, 0, 19.8, 14.6, 1.2, 0.6, LAMP, 3, CFrame.Angles(math.pi / 2, 0, 0)) -- the sun with wings
        for _, side in ipairs({ -1, 1 }) do for i = 1, 3 do add(side * (0.8 + i * 1.1), 19.8 + i * 0.25, 14.4, 1.3, 1 - i * 0.18, 0.5, i % 2 == 0 and BLUE or GOLD) end end
        for _, side in ipairs({ -1, 1 }) do
            for _, z in ipairs({ 27, 35 }) do -- obelisks
                add(side * 7, 1.6, z, 3.4, 1.6, 3.4, STONE)
                for i = 0, 3 do add(side * 7, 4.4 + i * 4, z, 2 - i * 0.25, 4, 2 - i * 0.25, i % 2 == 0 and SAND or SAND2) end
                for i = 0, 2 do add(side * 7, 4.4 + i * 3.6, z + 0.9, 0.8, 1.2, 0.5, i % 2 == 0 and BLUE or RED) end
                add(side * 7, 19.2, z, 0.9, 1.4, 0.9, GOLD, CFrame.Angles(0, math.pi / 4, 0))
            end
            -- a sphinx on each side
            local a = inside(add, spot(side * 19, 0.8, 30))
            a(0, 0.7, -1, 7, 1.4, 17, STONE)
            a(0, 3.6, -3, 4.6, 4.4, 10, SAND)
            a(0, 6.4, 1.6, 4, 5, 3, SAND)
            for _, x in ipairs({ -1.7, 1.7 }) do
                a(x, 2.1, 4.6, 1.3, 1.4, 6, SAND2)
                a(x * 1.15, 3, -6, 1.6, 3, 4, SAND2)
                a(x * 0.42, 10.6, 3.9, 0.7, 0.4, 0.3, DARK)
                a(x * 1.25, 9.2, 1.8, 0.9, 4.4, 2.6, BLUE)
            end
            a(0, 10, 2.2, 3, 3.4, 3.2, SAND)
            for i = 0, 3 do a(0, 12.2 - i * 1.4, 1.5, 4.6, 0.7, 3.4, i % 2 == 0 and GOLD or BLUE) end
            a(0, 12.5, 3.4, 0.6, 1.2, 0.6, GOLD)
            a(0, 7.8, 4, 0.8, 1.8, 0.6, GOLD)
            disc(add, side * 24, 4.4, 8, 0.7, 8, BROWN, 2) -- palms
            for i = 1, 6 do
                local turn = i / 6 * 2 * math.pi
                pole(add, Vector3.new(side * 24, 8.4, 8), Vector3.new(side * 24 + math.sin(turn) * 4.4, 7.2, 8 + math.cos(turn) * 4.4), 0.3, 1.5, rgb(74, 156, 70))
            end
        end
    end)

    design("House", "Buildings", function(add)
        local WALL, TILE, TILE2 = rgb(244, 236, 220), rgb(170, 58, 48), rgb(146, 46, 40)
        add(0, 0.3, 3, 46, 0.6, 46, GREEN)
        add(0, 0.8, 0, 34, 1, 28, STONE)
        add(0, 1.5, 0, 27, 0.4, 21, WOOD)
        for _, side in ipairs({ -1, 1 }) do
            local s = side
            add(s * 14, 7, 0, 1, 12, 22, WALL)
            add(s * 14.2, 2, 0, 1.2, 2, 22.4, STONE)
            for _, z in ipairs({ -5.5, 5.5 }) do
                window(add, spot(s * 14.6, 7.6, z, s * 90), 4, 4.6)
                for _, dz in ipairs({ -3.2, 3.2 }) do add(s * 14.8, 7.6, z + dz, 0.4, 5.2, 1.4, BLUE) end
                add(s * 15.2, 4.6, z, 1.2, 1, 5, BROWN)
                for i = -2, 2 do add(s * 15.2, 5.4, z + i, 0.8, 0.8, 0.8, rainbow(i / 5 + 0.9)) end
            end
            for _, z in ipairs({ -11, 11 }) do add(s * 14, 7, z, 1.6, 12.4, 1.6, BROWN) end
            add(s * 8.5, 7, 11, 11, 12, 1, WALL)
            add(s * 8.5, 2, 11.2, 11, 2, 1.2, STONE)
            window(add, spot(s * 8.5, 7.6, 11.6), 5, 5)
            for _, dx in ipairs({ -3.6, 3.6 }) do add(s * 8.5 + dx, 7.6, 11.8, 1.4, 5.8, 0.4, BLUE) end
            for i = 0, 5 do -- the roof in rows of tiles
                local share = (i + 0.5) / 6
                add(s * (15.6 - share * 15.6), 12.9 + share * 10.6, 0, 3.6, 0.9, 26 + (i % 2) * 0.3, i % 2 == 0 and TILE or TILE2, CFrame.Angles(0, 0, -s * math.rad(34)))
            end
            add(s * 3.6, 6.4, 17.6, 0.7, 9.6, 0.7, WHITE) -- the porch
            add(s * 3.4, 3.4, 15, 0.4, 0.4, 5, WHITE)
            for z = 13, 17 do add(s * 3.4, 2.4, z, 0.3, 2, 0.3, WHITE) end
            add(s * 2, 12, 14.6, 4.6, 0.6, 7.4, TILE, CFrame.Angles(0, 0, -s * 0.4))
            lantern(add, s * 4.6, 23, 4)
            for x = 6, 22, 2 do -- the fence
                add(s * x, 1.7, 25.4, 0.7, 2.4, 0.4, WHITE)
                add(s * x, 3.1, 25.4, 0.5, 0.5, 0.4, WHITE, CFrame.Angles(0, 0, math.pi / 4))
            end
            add(s * 14, 1.8, 25.3, 17, 0.4, 0.3, WHITE)
            for x = 7, 13, 2 do add(s * x, 2, 14.4, 2.2, 2, 1.8, rgb(60, 140, 66)) add(s * x, 3.2, 14.6, 0.8, 0.6, 0.8, rainbow(x / 9)) end
        end
        add(0, 23.8, 0, 1.6, 0.7, 26.6, BROWN)
        for step = 0, 4 do
            add(0, 13.9 + step * 1.8, 11, 25.6 - step * 5.1, 1.8, 0.9, WALL)
            add(0, 13.9 + step * 1.8, -11, 25.6 - step * 5.1, 1.8, 0.9, WALL)
        end
        window(add, spot(0, 17, 11.6), 3, 3)
        add(0, 7, -11, 27, 12, 1, WALL)
        for _, x in ipairs({ -8, 0, 8 }) do window(add, spot(x, 7.6, -11.6, 180), 4, 4.6) end
        add(0, 11.6, 11, 6, 3, 1, WALL)
        add(0, 5.6, 11, 4.6, 8.4, 0.8, BROWN)
        for _, y in ipairs({ 4, 7.6 }) do add(0, y, 11.5, 3, 2.4, 0.3, rgb(126, 82, 50)) end
        add(1.7, 5.4, 11.7, 0.5, 0.5, 0.5, GOLD)
        add(0, 10.2, 12, 0.8, 0.8, 0.8, LAMP)
        add(0, 1.2, 15.4, 8, 0.8, 6, WOOD)
        for i = 0, 6 do add(i % 2 * 0.8 - 0.4, 0.75, 19.8 + i * 1.1, 3.6, 0.4, 0.9, STONE) end
        for i = 0, 5 do add(9, 16.6 + i * 1.9, -5, 3 - i % 2 * 0.2, 1.9, 3 - i % 2 * 0.2, i % 2 == 0 and rgb(140, 70, 60) or rgb(160, 84, 70)) end -- chimney and smoke
        add(9, 28.2, -5, 3.8, 0.7, 3.8, DARK)
        for i = 0, 2 do ball(add, 9 + i * 1.2, 30.4 + i * 2.6, -5, 1 + i * 0.35, 2, rgb(214, 214, 220), 2) end
        -- the living room
        add(-9, 2.6, -6, 7, 1.4, 3, BLUE)
        add(-9, 4, -7.4, 7, 2.2, 0.8, BLUE)
        add(-9, 2.2, -1.6, 4, 0.4, 2.4, BROWN)
        add(-9, 1.75, -2.6, 9, 0.2, 7, RED)
        add(8, 3, -8, 8, 2.8, 2.4, WHITE)
        add(8, 4.6, -8, 8.2, 0.4, 2.6, DARK)
        add(0, 11.4, 0, 1.4, 1.4, 1.4, LAMP)
        tree(add, -19, 14, 1)
        tree(add, 19, -12, 1.1)
        add(19, 3, 20, 0.4, 5, 0.4, BROWN) -- the mailbox
        add(19, 5.8, 20, 1.4, 1.2, 2.4, RED)
    end)

    design("Rocket", "Vehicles", function(add)
        disc(add, 0, 0.5, 0, 17, 1, DARK, 4)
        for i = 1, 16 do
            local a = i / 16 * 2 * math.pi
            add(math.sin(a) * 15.2, 1.1, math.cos(a) * 15.2, 2.8, 0.4, 0.9, i % 2 == 0 and GOLD or DARK, CFrame.Angles(0, a, 0))
        end
        for i = 0, 2 do tube(add, 0, 3 + i * 1.4, 0, 2.2 + (2 - i) * 0.6, 1.4, 0.7, 8, i == 1 and STONE or rgb(60, 60, 66)) end
        tube(add, 0, 19, 0, 6, 26, 1, 12, WHITE)
        for _, band in ipairs({ { 8, 3, RED }, { 13.4, 0.6, DARK }, { 20.8, 0.6, DARK }, { 28.6, 0.6, DARK }, { 30.6, 2, RED } }) do tube(add, 0, band[1], 0, 6.4, band[2], 1, 12, band[3]) end
        for i = 1, 8 do -- a chess pattern
            local a = i / 8 * 2 * math.pi
            add(math.sin(a) * 6.6, 11.2 + i % 2 * 1.6, math.cos(a) * 6.6, 2.4, 1.6, 0.5, DARK, CFrame.Angles(0, a, 0))
        end
        for step = 0, 6 do tube(add, 0, 33 + step * 2.2, 0, 5.6 * math.cos(step / 7 * math.pi / 2), 2.4, 1, 10, step % 3 == 2 and WHITE or RED) end
        add(0, 49.4, 0, 0.8, 5, 0.8, GOLD)
        add(0, 52.2, 0, 1.1, 1.1, 1.1, BEACON)
        for _, y in ipairs({ 17, 25 }) do
            disc(add, 0, y, 6.5, 2.1, 0.7, DARK, 3, CFrame.Angles(math.pi / 2, 0, 0))
            disc(add, 0, y, 6.8, 1.6, 0.7, GLASS, 3, CFrame.Angles(math.pi / 2, 0, 0))
        end
        for i = 0, 3 do
            local a = inside(add, spot(0, 0, 0, i * 90 + 45))
            for step = 0, 3 do a(0, 10.4 - step * 1.9, 7.4 + step * 1.6, 1, 7 - step * 0.4, 1.8, step == 3 and DARK or RED) end
            a(0, 1.8, 12.6, 2, 2, 2, STONE)
            -- a booster between the fins
            local b = i * math.pi / 2
            local x, z = math.sin(b) * 8.7, math.cos(b) * 8.7
            if i % 2 == 1 then
                disc(add, x, 13, z, 2.2, 17, WHITE, 3)
                disc(add, x, 12, z, 2.35, 1.2, RED, 3)
                for step = 0, 2 do disc(add, x, 22.2 + step * 1.4, z, 1.9 - step * 0.6, 1.4, RED, 3) end
                disc(add, x, 3.6, z, 1.6, 2, DARK, 3)
                disc(add, x, 1.9, z, 1.2, 1.4, FIRE, 2)
            end
        end
        for i = 1, 6 do
            local a = i / 6 * 2 * math.pi
            add(math.sin(a) * 1.8, 1.6, math.cos(a) * 1.8, 1.4, 2, 1.4, i % 2 == 0 and LAMP or FIRE)
        end
        for _, x in ipairs({ -3, 3 }) do for _, z in ipairs({ -19, -13.6 }) do add(x, 22, z, 0.8, 42, 0.8, RED) end end -- the launch tower
        for i = 0, 8 do
            local y = 3 + i * 4.8
            for _, z in ipairs({ -19, -13.6 }) do
                add(0, y, z, 6, 0.5, 0.5, RED)
                if i < 8 then pole(add, Vector3.new(i % 2 == 0 and -3 or 3, y, z), Vector3.new(i % 2 == 0 and 3 or -3, y + 4.8, z), 0.4, 0.4, RED) end
            end
            for _, x in ipairs({ -3, 3 }) do add(x, y, -16.3, 0.5, 0.5, 5.4, RED) end
            if i % 2 == 1 then add(0, y, -16.3, 5.4, 0.3, 5, STONE) end
        end
        for _, y in ipairs({ 18, 27 }) do
            add(0, y, -9.8, 2.4, 0.6, 7, STONE)
            for _, x in ipairs({ -1.1, 1.1 }) do add(x, y + 1.4, -9.8, 0.3, 0.3, 7, GOLD) end
        end
        add(0, 43.6, -16.3, 7, 0.8, 6.4, DARK)
        add(0, 45, -16.3, 1, 2, 1, BEACON)
    end)

    design("Pirate Ship", "Vehicles", function(add)
        local wide = { 10, 14, 17, 19, 20 }
        local BLACK = rgb(25, 25, 28)
        for i, w in ipairs(wide) do -- the hull, wider to the top, with a pointed front
            local y, color = i * 1.7 - 0.8, i == 4 and GOLD or (i % 2 == 0 and WOOD or BROWN)
            add(0, y, -4, w, 1.7, 44, color)
            for step = 1, 5 do add(0, y + step * step * 0.03, 17 + step * 2, w * (1 - step * step * 0.036), 1.7, 2, color) end
        end
        add(0, 8.7, -4, 18, 0.6, 42, rgb(190, 140, 90))
        for x = -8, 8, 2 do add(x, 9.05, -4, 0.15, 0.2, 42, BROWN) end
        for _, side in ipairs({ -1, 1 }) do
            add(side * 9.6, 11.2, 1, 0.8, 0.5, 34, GOLD)
            for z = -14, 17, 2.6 do add(side * 9.6, 10, z, 0.5, 2.2, 0.5, BROWN) end
            for z = -14, 12, 5.2 do
                add(side * 9.6, 5, z, 1.4, 2.2, 2.4, BLACK)
                add(side * 10.6, 6.4, z, 0.3, 0.7, 2.6, RED)
                pole(add, Vector3.new(side * 9, 5, z), Vector3.new(side * 12.8, 5.2, z), 1.1, 1.1, DARK)
                add(side * 12.8, 5.2, z, 0.5, 1.5, 1.5, DARK)
            end
            for _, z in ipairs({ -8, 9 }) do -- rope ladders
                for k = -1, 1 do pole(add, Vector3.new(side * 9.4, 11, z + k * 2.2), Vector3.new(side * 0.8, 32, z), 0.2, 0.2, rgb(214, 190, 140)) end
                for step = 1, 6 do
                    local s = step / 8
                    add(side * (9.4 - 8.6 * s), 11 + 21 * s, z, 0.2, 0.2, 4.6 * (1 - s) + 0.3, rgb(214, 190, 140))
                end
            end
            lantern(add, side * 8.4, -26, 17)
            add(side * 4, 9.8, 14, 1.6, 1.4, 3, WOOD) -- deck cannons and barrels
            pole(add, Vector3.new(side * 4, 10.8, 12.4), Vector3.new(side * 4, 11.4, 17), 1.1, 1.1, BLACK)
            disc(add, side * 7.4, 10.2, 3, 1, 2.4, WOOD, 3)
            disc(add, side * 7.4, 10.2, 3, 1.12, 0.3, BLACK, 3)
        end
        add(0, 11.8, -20, 18, 5.4, 12, WOOD) -- the cabin with the wheel on top
        for i = 0, 2 do add(0, 10 + i * 1.8, -13.9, 18.2, 0.3, 0.3, BROWN) end
        add(0, 11.4, -13.8, 3, 4.6, 0.5, BROWN)
        for _, x in ipairs({ -5.4, 5.4 }) do window(add, spot(x, 12, -13.9), 2.6, 2.4, GOLD) end
        add(0, 14.8, -20, 20, 0.8, 13.4, BROWN)
        for _, x in ipairs({ -5.6, 0, 5.6 }) do window(add, spot(x, 11.8, -26.2, 180), 3.2, 3, GOLD) end
        add(0, 9, -26.6, 17, 0.6, 1.2, GOLD)
        for _, side in ipairs({ -1, 1 }) do
            add(side * 9.6, 17, -20, 0.5, 0.4, 13, GOLD)
            for z = -26, -14, 3 do add(side * 9.6, 16, z, 0.4, 2, 0.4, BROWN) end
            for i = 0, 5 do add(side * 7.4, 9.6 + i, -13 + (5 - i) * 0.9, 2.8, 0.5, 1, WOOD) end
        end
        add(0, 16.2, -17, 0.7, 2.4, 0.7, BROWN)
        for i = 0, 3 do add(0, 17.8, -16.5, 3.4, 0.3, 0.3, GOLD, CFrame.Angles(0, 0, i * math.pi / 4)) end
        for _, mast in ipairs({ { -8, 40 }, { 9, 34 } }) do
            local z, tall = mast[1], mast[2]
            disc(add, 0, 8 + tall / 2, z, 0.85, tall, BROWN, 2)
            for i = 0, 2 do
                local w, y = 24 - i * 6, 18 + i * (tall / 4.2)
                add(0, y + 3.8, z, w, 0.8, 0.8, BROWN)
                for strip = 0, 3 do -- the wind is in the sails
                    add(0, y + 2.6 - strip * 1.7, z + 1 + math.sin((strip + 0.5) / 4 * math.pi) * 1.5, w - 2 + strip * 0.4, 1.8, 0.4, (strip + i) % 2 == 0 and WHITE or RED, CFrame.Angles((1.5 - strip) * -0.4, 0, 0))
                end
            end
            tube(add, 0, 8 + tall * 0.93, z, 1.9, 1.8, 0.4, 8, WOOD) -- the crow's nest
        end
        for i = 0, 3 do add(1.4 + i * 1.6, 46.6, -8 + math.sin(i * 1.5) * 0.4, 1.7, 3.6, 0.3, BLACK, CFrame.Angles(0, -0.3 * math.cos(i * 1.5), 0)) end -- flag with a white skull
        add(3.4, 47.1, -7.7, 1.6, 1.4, 1, WHITE)
        add(3.4, 46.1, -7.7, 0.9, 0.7, 1, WHITE)
        for _, turn in ipairs({ -0.6, 0.6 }) do add(3.4, 45.6, -7.7, 2.8, 0.35, 0.9, WHITE, CFrame.Angles(0, 0, turn)) end
        pole(add, Vector3.new(0, 9.4, 25), Vector3.new(0, 14.4, 40), 0.9, 0.9, BROWN)
        pole(add, Vector3.new(0, 14, 39), Vector3.new(0, 38, 9), 0.2, 0.2, rgb(214, 190, 140))
        for i = 0, 5 do local s = i / 6 add(0, 14.4 + s * 16, 35 - s * 20, 0.3, 3.4 - i * 0.2, 3.8 - i * 0.4, WHITE) end -- the front sail
        add(0, 8.6, 28.2, 1.6, 2.6, 1.6, GOLD) -- the figurehead
        ball(add, 0, 10.6, 28.8, 1, 3, GOLD, 2)
        add(5.4, 9.8, 5, 3, 1.4, 2, BROWN) -- a chest full of gold
        add(5.4, 10.6, 5, 2.6, 0.5, 1.6, GOLD)
        add(5.4, 11.4, 4, 3, 0.4, 2, BROWN, CFrame.Angles(-0.9, 0, 0))
    end)

    design("Ferris Wheel", "Fun", function(add)
        local high, radius = 29, 21
        add(0, 0.5, 0, 38, 1, 22, DARK)
        add(0, 1.2, 0, 36, 0.4, 20, rgb(190, 60, 90))
        for _, z in ipairs({ -4, 4 }) do
            for _, side in ipairs({ -1, 1 }) do
                beam(add, side * 13, 1, 0, high, z * 1.5, 1.5, 1.5, WHITE)
                for i = 1, 6 do local s = i / 7 add(side * 13 * (1 - s), 1 + (high - 1) * s, z * 1.5 + (z > 0 and 0.8 or -0.8), 0.7, 0.7, 0.4, LAMP) end
                add(side * 13, 1.6, z * 1.5, 3.4, 1.4, 3.4, STONE)
            end
            beam(add, -7.4, 13, 7.4, 13, z * 1.5, 0.8, 0.8, WHITE)
            for i = 1, 24 do
                local a, b = i / 24 * 2 * math.pi, (i + 1) / 24 * 2 * math.pi
                beam(add, math.cos(a) * radius, high + math.sin(a) * radius, math.cos(b) * radius, high + math.sin(b) * radius, z, 1.1, 1.1, rainbow(i / 24))
                if i % 2 == 0 then beam(add, math.cos(a) * 13, high + math.sin(a) * 13, math.cos(b + b - a) * 13, high + math.sin(b + b - a) * 13, z, 0.6, 0.6, WHITE) end
                add(math.cos(a) * radius, high + math.sin(a) * radius, z + (z > 0 and 0.7 or -0.7), 0.7, 0.7, 0.4, LAMP)
            end
            for i = 0, 5 do
                local a = (i + 0.5) / 6 * math.pi
                beam(add, -math.cos(a) * radius, high - math.sin(a) * radius, math.cos(a) * radius, high + math.sin(a) * radius, z, 0.6, 0.6, WHITE)
            end
            disc(add, 0, high, z * 1.75, 3, 0.8, GOLD, 4, CFrame.Angles(math.pi / 2, 0, 0))
            for i = 0, 4 do add(0, high, z * 1.95, 3.6, 0.7, 0.5, RED, CFrame.Angles(0, 0, i * math.pi / 5)) end
        end
        add(0, high, 0, 2.4, 2.4, 14, STONE)
        for i = 0, 11 do
            local a = (i + 0.5) / 12 * 2 * math.pi
            local x, y, color = math.cos(a) * radius, high + math.sin(a) * radius, rainbow(i / 12)
            add(x, y, 0, 0.6, 0.6, 8, WHITE)
            add(x, y - 4.4, 0, 4.2, 0.5, 4.8, color)
            for _, side in ipairs({ -1, 1 }) do
                add(x + side * 1.95, y - 3.5, 0, 0.4, 1.6, 4.8, color)
                add(x, y - 3.5, side * 2.2, 4, 1.6, 0.4, color)
                add(x + side * 1.9, y - 1.9, 0, 0.3, 2.4, 0.3, WHITE)
            end
            add(x, y - 0.8, 0, 4.8, 0.5, 5.4, color)
            add(x, y - 0.4, 0, 3, 0.5, 3.4, WHITE)
        end
        add(12, 4, 10, 4.4, 6, 4, WOOD) -- the ticket booth
        for i = -2, 2 do add(12 + i * 1.1, 7.6, 10.4, 1.1, 0.5, 5.6, i % 2 == 0 and RED or WHITE) end
        add(12, 4.6, 12.1, 2.6, 2, 0.3, GLASS)
        for i = 0, 3 do add(0, 0.9 + i * 0.4, 13.4 - i, 8, 0.5, 1.2, STONE) end
        for _, side in ipairs({ -1, 1 }) do
            for x = 5, 17, 3 do add(side * x, 2.6, 10.6, 0.3, 2.4, 0.3, GOLD) end
            if side < 0 then add(-11, 3.8, 10.6, 12.4, 0.3, 0.3, GOLD) end
            lantern(add, side * 18, 10, 6)
        end
    end)

    design("Rainbow Helix", "Fun", function(add)
        for i = 0, 2 do disc(add, 0, 0.5 + i, 0, 15 - i * 1.6, 1, i % 2 == 0 and DARK or WHITE, 4) end
        for i = 1, 12 do
            local a = i / 12 * 2 * math.pi
            ball(add, math.sin(a) * 12.6, 2.6, math.cos(a) * 12.6, 0.8, 2, rainbow(i / 12), 2)
        end
        disc(add, 0, 34, 0, 0.9, 62, WHITE, 2)
        for i = 0, 79 do
            local a, y = i / 80 * 7 * math.pi, 4 + i * 0.75
            local r = 8 + math.sin(i / 80 * math.pi * 3) * 1.6
            local x, z = math.cos(a) * r, math.sin(a) * r
            for k, side in ipairs({ 1, -1 }) do
                add(side * x, y, side * z, 2, 1.3, 3, rainbow(i / 80 + k / 2), CFrame.Angles(side * 0.3, -a, 0))
            end
            if i % 4 == 0 then
                for k, side in ipairs({ 1, -1 }) do pole(add, Vector3.new(0, y, 0), Vector3.new(side * x, y, side * z), 0.5, 0.5, k == 1 and WHITE or STONE) end
                add(x * 1.16, y, z * 1.16, 0.8, 0.8, 0.8, LAMP)
            end
        end
        for i = 0, 5 do add(0, 68, 0, 1.2, 8, 1.2, GOLD, CFrame.Angles(0, 0, i * math.pi / 6)) end
        ball(add, 0, 68, 0, 2.2, 5, LAMP, 3)
    end)

    design("Spiral Staircase", "Fun", function(add)
        for i = 0, 1 do disc(add, 0, 0.4 + i * 0.4, 0, 15 - i * 1.4, 0.8, i == 0 and DARK or STONE, 4) end
        disc(add, 0, 32, 0, 2.2, 62, STONE, 3)
        for i = 0, 7 do disc(add, 0, 5 + i * 8, 0, 2.6, 0.8, GOLD, 3) end
        local last
        for i = 1, 52 do -- each step is 1.2 higher, so you can walk up
            local a = i / 16 * 2 * math.pi
            local turn = CFrame.Angles(0, a, 0)
            add(math.sin(a) * 6.5, 1 + i * 1.2, math.cos(a) * 6.5, 4.4, 0.8, 9, i % 2 == 0 and WOOD or BROWN, turn)
            add(math.sin(a) * 6.5, 1.48 + i * 1.2, math.cos(a) * 6.5, 2, 0.2, 8.6, RED, turn)
            local top = Vector3.new(math.sin(a) * 10.8, 4.6 + i * 1.2, math.cos(a) * 10.8)
            add(top.X, top.Y - 1.6, top.Z, 0.3, 3.2, 0.3, GOLD, turn)
            if last then pole(add, last, top, 0.4, 0.4, GOLD) end
            last = top
            if i % 6 == 0 then add(top.X, top.Y + 0.9, top.Z, 1, 1.4, 1, LAMP) end
        end
        add(0, 63.5, -6.5, 24, 1, 11, STONE) -- half a floor: the last steps come up through the open half
        add(0, 64.1, -6.5, 22, 0.3, 9, RED)
        for _, side in ipairs({ -1, 1 }) do
            add(side * 11.5, 67, -6.5, 0.5, 0.5, 11, GOLD)
            for z = -11, -2, 1.8 do add(side * 11.5, 65.4, z, 0.3, 3, 0.3, GOLD) end
            for _, z in ipairs({ -11.4, -1.6 }) do
                add(side * 11.2, 70, z, 1.2, 12, 1.2, WHITE)
                add(side * 11.2, 76.2, z, 1.8, 0.8, 1.8, GOLD)
            end
            pole(add, Vector3.new(side * 9, 62.8, -6), Vector3.new(side * 1.6, 54, 0), 1, 1, DARK)
        end
        add(0, 67, -11.5, 22, 0.5, 0.5, GOLD)
        for x = -10, 10, 2 do add(x, 65.4, -11.5, 0.3, 3, 0.3, GOLD) end
        for i = 0, 3 do add(0, 77 + i * 1.2, -6.5, 25 - i * 5.4, 1.2, 12 - i * 2.6, i % 2 == 0 and BLUE or rgb(50, 104, 196)) end
        add(0, 82, -6.5, 1, 2, 1, GOLD)
        add(0, 75.4, -6.5, 1.6, 1.6, 1.6, LAMP)
        add(0, 65, -9.4, 5, 1.6, 2, WOOD)
        add(0, 66.6, -10.2, 5, 2, 0.5, WOOD)
    end)

    design("Heart", "Fun", function(add)
        local PINK = as("Neon", rgb(255, 130, 170))
        local points, n = {}, 44
        for i = 0, n do
            local t = i / n * 2 * math.pi
            points[i] = { 16 * math.sin(t) ^ 3 * 1.4, 31 + (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) * 1.4 }
        end
        for i = 0, 2 do disc(add, 0, 0.6 + i * 1.2, 0, 13 - i * 3, 1.2, i % 2 == 0 and WHITE or rgb(255, 170, 196), 4) end
        disc(add, 0, 5, 0, 1.6, 4, GOLD, 3)
        for i = 1, 12 do -- roses around it
            local a = i / 12 * 2 * math.pi
            local x, z = math.sin(a) * 11.2, math.cos(a) * 11.2
            add(x, 2.2, z, 0.3, 2.2, 0.3, GREEN)
            add(x, 3.6, z, 1.3, 1.1, 1.3, i % 2 == 0 and RED or rgb(255, 120, 170), CFrame.Angles(0, a, 0.2))
            add(x, 3.9, z, 0.8, 1.1, 0.8, rgb(150, 24, 40), CFrame.Angles(0.2, a + 0.8, 0))
        end
        for i = 1, n do
            local a, b = points[i - 1], points[i]
            local function ring(share, z, thick, deep, color) beam(add, a[1] * share, 31 + (a[2] - 31) * share, b[1] * share, 31 + (b[2] - 31) * share, z, thick, deep, color) end
            ring(1, 0, 2.4, 3.4, rgb(255, 40, 90))
            ring(1.07, 0, 0.7, 1.4, GOLD)
            ring(0.72, 0, 1.6, 2, rgb(255, 90, 140))
            if i % 2 == 0 then ring(0.86, 0, 0.8, 1, PINK) end
        end
        for i = 1, 11 do local p = points[i * 4] pole(add, Vector3.new(p[1] * 0.72, 31 + (p[2] - 31) * 0.72, 0), Vector3.new(p[1], p[2], 0), 0.6, 0.6, WHITE) end
        pole(add, Vector3.new(-26, 20, 7), Vector3.new(26, 42, -7), 0.9, 0.9, GOLD) -- the arrow
        for k = 0, 2 do add(26.4 + k * 1.2, 42.2 + k * 0.5, -7.1 - k * 0.3, 1.4, 3.6 - k * 1.2, 1, GOLD, CFrame.Angles(0, 0.26, 0.4)) end
        for k = 0, 3 do for _, s in ipairs({ -1, 1 }) do add(-26 + k * 1.5 - s * 0.4, 20 + k * 0.6 + s * 1.1, 7 - k * 0.4, 0.8, 2.6, 0.5, RED, CFrame.Angles(0, 0.26, 0.4 + s * 0.6)) end end
        for _, s in ipairs({ -1, 1 }) do -- two doves
            local a = inside(add, spot(s * 8, 4.2, 6, s * -60))
            a(0, 0.8, 0, 1.4, 1.4, 2.6, WHITE)
            a(0, 2, 1.2, 1, 1.2, 1, WHITE)
            a(0, 2, 1.9, 0.4, 0.4, 0.6, GOLD)
            for _, w in ipairs({ -1, 1 }) do a(w * 1.3, 1.6, -0.2, 2, 0.3, 1.8, WHITE, CFrame.Angles(0, 0, w * 0.5)) end
        end
    end)

    design("Eiffel Tower", "Buildings", function(add)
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
        add(0, 0.3, 0, 60, 0.6, 60, GREEN) -- a park with paths, trees and lights
        for i = 0, 3 do
            local a = inside(add, spot(0, 0, 0, i * 90))
            a(0, 0.75, 20, 8, 0.3, 20, rgb(214, 200, 170))
            a(24, 1.6, 10, 2, 2, 10, rgb(60, 140, 66))
            a(24, 1.6, -10, 2, 2, 10, rgb(60, 140, 66))
            tree(a, 26, 26, 0.9)
            tree(a, 14, 27, 0.7)
            lantern(a, 5, 28, 4)
            for x = -14, 14, 4 do a(x, 16.6, 15.8, 0.3, 1.8, 0.3, GOLD) end
            for x = -9, 9, 3 do a(x, 28.4, 10.8, 0.3, 1.6, 0.3, GOLD) end
            for x = -10, 10, 5 do a(x, 14.6, 16.2, 0.8, 0.8, 0.5, LAMP) end
            a(0, 18, 9, 10, 4, 0.5, GLASS)
            a(0, 20.3, 8, 13, 0.6, 8, DARK)
        end
        disc(add, 0, 1.2, 0, 6, 1, STONE, 4) -- a fountain in the middle
        disc(add, 0, 1.5, 0, 5, 0.6, GLASS, 4)
        disc(add, 0, 3, 0, 0.7, 4, WHITE, 2)
        for i = 1, 6 do local a = i / 6 * 2 * math.pi pole(add, Vector3.new(0, 5.4, 0), Vector3.new(math.sin(a) * 3.4, 2, math.cos(a) * 3.4), 0.3, 0.3, GLASS) end
        add(0, 98, 0, 1, 1, 1, BEACON)
    end)

    design("Windmill", "Buildings", function(add)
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
        for i = 0, 6 do add(math.sin(i * 0.9) * 0.8, 1.15, 10 + i * 1.1, 3, 0.4, 0.9, STONE) end -- a path, sacks, a cart and a fence
        for i = 0, 2 do add(-4.4 - i * 1.5, 2.1, 9.6 + i % 2, 1.3, 2, 1.3, rgb(214, 190, 140), CFrame.Angles(0, i, 0.1)) end
        add(8.6, 3, 11, 3.4, 0.4, 5, WOOD)
        for _, x in ipairs({ 6.8, 10.4 }) do
            add(x, 3.9, 11, 0.3, 1.6, 5, WOOD)
            disc(add, x, 2.3, 11, 1.3, 0.4, BROWN, 3, CFrame.Angles(0, 0, math.pi / 2))
        end
        add(8.6, 4, 11, 2.8, 1.8, 4, GOLD)
        for i = 1, 14 do
            local a = i / 16 * 2 * math.pi + 0.4
            add(math.sin(a) * 16, 2.1, math.cos(a) * 16, 0.5, 2.2, 0.5, BROWN)
            add(math.sin(a + 0.2) * 16, 2.4, math.cos(a + 0.2) * 16, 6.2, 0.4, 0.3, WOOD, CFrame.Angles(0, a + 0.2, 0))
        end
        for i = 0, 3 do local a = i * math.pi / 2 + 0.8 window(add, CFrame.Angles(0, a, 0) * CFrame.new(0, 17, 7.3), 1.8, 2.4, BROWN) end
        for _, x in ipairs({ -3, 3 }) do add(x, 6.6, 9.1, 0.8, 1.2, 0.8, LAMP) end
        disc(add, 0, 39, 0, 0.3, 2, DARK, 2)
        add(0, 40.2, 0, 3, 0.3, 0.3, GOLD)
        tree(add, -11, -9, 0.8)
    end)

    design("Lighthouse", "Buildings", function(add)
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
        add(0, 0.3, 0, 46, 0.6, 46, as("Glass", rgb(50, 120, 190))) -- the sea, a jetty and a boat
        for i = 1, 14 do local a = i / 14 * 2 * math.pi add(math.sin(a) * 18.4, 0.8, math.cos(a) * 18.4, 4, 0.5, 0.8, WHITE, CFrame.Angles(0, a + 0.2, 0)) end
        for i = 0, 6 do
            add(0, 2, 13 + i * 1.4, 4, 0.4, 1.2, i % 2 == 0 and WOOD or BROWN)
            if i % 2 == 0 then for _, x in ipairs({ -2, 2 }) do add(x, 1.8, 13 + i * 1.4, 0.5, 3.4, 0.5, BROWN) end end
        end
        for i, w in ipairs({ 2.2, 3, 3.4 }) do add(6, 0.6 + i * 0.6, 19, w, 0.6, 5 + i * 0.8, i == 3 and WHITE or RED) end
        add(6, 4.4, 19, 0.3, 5, 0.3, BROWN)
        add(6, 4.8, 17.8, 0.2, 3.4, 2, WHITE)
        window(add, spot(11, 6, 4.1), 2.2, 2.2, BROWN)
        window(add, spot(11, 6, -4.1, 180), 2.2, 2.2, BROWN)
        add(13, 12, 1, 1.4, 4, 1.4, STONE)
        for i = 0, 11 do local a = i * 0.5 add(math.sin(a) * 5.6, 5 + i * 3.1, math.cos(a) * 5.6, 2.4, 0.4, 2, STONE, CFrame.Angles(0, a, 0)) end
        ball(add, 0, 48, 0, 2.2, 4, LAMP, 2)
        for i = 1, 3 do add(-9 + i, 58 - i * 5, 8 - i * 6, 2.6, 0.25, 0.7, WHITE, CFrame.Angles(0, i, 0.3)) add(-7 + i, 58 - i * 5, 8 - i * 6, 2.6, 0.25, 0.7, WHITE, CFrame.Angles(0, i, -0.3)) end
    end)

    design("Christmas Tree", "Figures", function(add)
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
        for i = 0, 39 do -- lights around it, snow on the branches, a train around the foot
            local share = i / 40
            local a, r = share * 9 * math.pi + 1, 12.6 - share * 10.2
            add(math.sin(a) * r, 8.4 + share * 28, math.cos(a) * r, 0.6, 0.6, 0.6, i % 2 == 0 and LAMP or BEACON)
        end
        for tier = 0, 5 do for i = 1, 6 do
            local a, r = i / 6 * 2 * math.pi + tier, (13 - tier * 2) * 0.8
            add(math.sin(a) * r, 9.05 + tier * 5.4, math.cos(a) * r, 2.6, 0.3, 1.6, WHITE, CFrame.Angles(0, a, 0))
        end end
        for i = 1, 24 do local a = i / 24 * 2 * math.pi add(math.sin(a) * 14, 1.1, math.cos(a) * 14, 0.5, 0.3, 1.8, BROWN, CFrame.Angles(0, a, 0)) end
        for i = 0, 3 do
            local t = inside(add, CFrame.Angles(0, 0.3 + i * 0.24, 0) * CFrame.new(0, 0, 14) * CFrame.Angles(0, math.pi / 2, 0))
            t(0, 2.3, 0, 1.8, 1.5, 2.6, ({ RED, GREEN, BLUE, GOLD })[i + 1])
            for _, x in ipairs({ -0.9, 0.9 }) do for _, z in ipairs({ -0.8, 0.8 }) do t(x, 1.6, z, 0.4, 0.9, 0.9, DARK) end end
            if i == 3 then t(0, 3.7, 0.7, 0.7, 1.4, 0.7, DARK) end
        end
        for i = 1, 5 do -- candy canes
            local a = i / 5 * 2 * math.pi + 0.2
            local t = inside(add, CFrame.Angles(0, a, 0) * CFrame.new(0, 0, 12.4))
            for k = 0, 3 do t(0, 1.6 + k * 1.1, 0, 0.6, 1.1, 0.6, k % 2 == 0 and RED or WHITE) end
            t(0.6, 5.6, 0, 1.6, 0.6, 0.6, WHITE)
            t(1.3, 5, 0, 0.6, 0.9, 0.6, RED)
        end
    end)

    design("Snowman", "Figures", function(add)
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
        for i, p in ipairs({ { -11, 7 }, { -8, 11 }, { 8, 10 } }) do -- small snowmen, a sled, snowballs and firs
            ball(add, p[1], 2.4, p[2], 1.9, 4, SNOW, 2)
            ball(add, p[1], 5, p[2], 1.2, 3, SNOW, 2)
            add(p[1], 5.1, p[2] + 1.4, 0.3, 0.3, 1, rgb(255, 130, 40))
            for _, s in ipairs({ -0.4, 0.4 }) do add(p[1] + s, 5.5, p[2] + 1.1, 0.3, 0.3, 0.3, COAL) end
            add(p[1], 6.3, p[2], 1.8, 0.8, 1.8, rainbow(i / 3))
            add(p[1], 6.9, p[2], 0.7, 0.7, 0.7, WHITE)
        end
        add(-1, 1.9, 12, 3, 0.4, 5.4, WOOD)
        for _, x in ipairs({ -2.2, 0.2 }) do add(x, 1.3, 12.2, 0.3, 0.5, 6.4, RED) add(x, 1.9, 15.5, 0.3, 0.3, 1.4, RED, CFrame.Angles(-0.9, 0, 0)) end
        for i = 0, 5 do ball(add, 9 + i % 3 * 1.4 - math.floor(i / 3) * -0.7, 1.7 + math.floor(i / 3) * 1.1, 5.6, 0.75, 2, SNOW, 2) end
        for _, p in ipairs({ { -11, -6, 1 }, { 10, -7, 1.3 } }) do
            add(p[1], 2, p[2], 0.9, 2.4, 0.9, BROWN)
            for i = 0, 3 do
                disc(add, p[1], (4 + i * 2) * p[3], p[2], (3.4 - i * 0.8) * p[3], 1.5, GREEN, 3)
                disc(add, p[1], (4.9 + i * 2) * p[3], p[2], (2.6 - i * 0.7) * p[3], 0.4, SNOW, 3)
            end
        end
        add(3.4, 32.4, 1.6, 0.4, 3, 0.8, RED, CFrame.Angles(0, 0, -0.4)) -- a feather, cheeks and mittens
        for _, side in ipairs({ -1, 1 }) do
            add(side * 2.7, 26.8, 3.7, 0.9, 0.6, 0.4, rgb(255, 170, 180))
            ball(add, side * 13.6, 26, 1, 1.2, 3, RED, 2)
        end
    end)

    design("Robot", "Figures", function(add)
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
        for _, s in ipairs({ -1, 1 }) do -- bolts, pipes, stripes, a blade and a shield
            for i = 0, 2 do add(s * 8.4, 29.6 + i * 4.4, 4.7, 0.8, 0.8, 0.5, GOLD) end
            for i = 0, 2 do add(s * 16.7, 36 + i * 1.4, 0, 0.3, 0.7, 6, i % 2 == 0 and GOLD or DARK) end
            add(s * 9.4, 24.6, 3, 1, 8, 1, DARK, CFrame.Angles(0, 0, s * 0.35))
            for i = 0, 3 do add(s * 6, 5.4 + i * 1.6, 2.95, 1.6, 0.6, 0.3, GLOW) end
            add(s * 6, 12.5, 3.5, 2.2, 1.2, 0.5, GLOW)
            for i = 0, 2 do add(s * 6 + (i - 1) * 1.8, 0.9, 6.8, 1.4, 1.6, 1.2, STEEL) end
            add(s * 8.6, 41.2, -3, 1.4, 4, 1.4, DARK)
            disc(add, s * 8.6, 43.6, -3, 1, 1, FIRE, 2)
            for i = 0, 3 do add(s * 14, 28 + i * 1.6, 2.2, 2.6, 0.5, 0.3, DARK) end
            add(s * 3.4, 35.6, 5.3, 0.4, 8, 0.4, GOLD)
            add(s * 7.6, 18.2, 0, 0.4, 4, 3, GOLD)
            for i = 1, 3 do add(s * (6.4 - i * 0.1), 18.4 - i * 1.1, -6.4, 2 - i * 0.4, 1.2, 2 - i * 0.4, FIRE) end
        end
        local sword = CFrame.new(14, 15.6, 5) * CFrame.Angles(math.rad(14), 0, math.rad(-12))
        local a = inside(add, sword)
        a(0, 0, 0, 1, 5, 1, DARK)
        a(0, 2.8, 0, 5, 0.8, 1.4, GOLD)
        a(0, 13, 0, 2, 20, 0.5, STEEL)
        a(0, 13, 0, 0.8, 20.4, 0.8, GLOW)
        a(0, 23.6, 0, 1.4, 1.4, 0.5, STEEL, CFrame.Angles(0, 0, math.pi / 4))
        disc(add, -17.8, 22, 1, 7, 0.8, STEEL, 4, CFrame.Angles(0, 0, math.pi / 2))
        disc(add, -18.2, 22, 1, 5.4, 0.8, BLUE, 4, CFrame.Angles(0, 0, math.pi / 2))
        disc(add, -18.6, 22, 1, 2, 0.8, GOLD, 4, CFrame.Angles(0, 0, math.pi / 2))
        disc(add, 0, 0.3, 0, 18, 0.6, DARK, 4)
    end)

    design("Race Car", "Vehicles", function(add)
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
        add(0, 0.2, 2, 34, 0.4, 62, rgb(52, 52, 58)) -- the start line with an arch, cones and tires
        for i = 0, 15 do for k = 0, 1 do add(-15 + i * 2, 0.45, 28 + k * 2, 2, 0.15, 2, (i + k) % 2 == 0 and WHITE or DARK) end end
        for _, s in ipairs({ -1, 1 }) do
            for i = 0, 10 do add(s * 16.4, 0.6, -26 + i * 5.6, 1.4, 0.6, 5.6, i % 2 == 0 and RED or WHITE) end
            add(s * 15.6, 9.6, 29, 1.4, 19, 1.4, STONE)
            for i = 0, 3 do disc(add, s * 13.6, 0.9 + i, 24, 1.5, 1, i % 2 == 0 and DARK or WHITE, 3) end
            for i = 0, 2 do
                add(s * 12.8, 0.7, -8 - i * 7, 1.8, 0.4, 1.8, rgb(255, 120, 30))
                disc(add, s * 12.8, 1.8, -8 - i * 7, 0.6, 2, rgb(255, 120, 30), 2)
                disc(add, s * 12.8, 1.9, -8 - i * 7, 0.66, 0.6, WHITE, 2)
            end
            add(s * 3.6, 3, 21.6, 1, 0.5, 0.4, LAMP)
            add(s * 6, 5.9, -8, 2, 0.3, 1.8, GOLD)
            for i = 0, 3 do add(s * 8.3, 3.2 + i * 0.6, 2.6 - i * 0.6, 0.3, 0.3, 2, DARK) end
            for i = 0, 4 do for _, z in ipairs({ -13, 13 }) do local a = i / 5 * 2 * math.pi add(s * 11.6, 4 + math.cos(a) * 1.4, z + math.sin(a) * 1.4, 0.3, 1.7, 0.5, STONE, CFrame.Angles(a, 0, 0)) end end
        end
        add(0, 18, 29, 32, 4, 1, DARK)
        for i = 0, 15 do for k = 0, 1 do add(-15 + i * 2, 19 - k * 2, 29.6, 2, 2, 0.3, (i + k) % 2 == 0 and WHITE or DARK) end end
        for i = 0, 4 do add(-4 + i * 2, 15.2, 29, 1.2, 1.2, 1.2, BEACON) end
        add(0, 5.2, -17.4, 1.4, 1, 0.4, BEACON)
        add(0, 4.6, 14, 1, 0.3, 14, WHITE)
    end)

    design("Airplane", "Vehicles", function(add)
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
        add(0, 0.2, 0, 62, 0.4, 76, rgb(62, 62, 68)) -- a runway, stairs, luggage and more on the plane
        for i = 0, 6 do add(0, 0.45, -33 + i * 11, 1.4, 0.15, 6, WHITE) end
        for _, s in ipairs({ -1, 1 }) do
            for i = 0, 7 do add(s * 29.6, 0.8, -35 + i * 10, 0.8, 0.8, 0.8, i % 2 == 0 and LAMP or BEACON) end
            add(s * 28.4, high + 3.6, -8.6, 0.6, 0.6, 0.6, s > 0 and as("Neon", rgb(80, 255, 120)) or BEACON)
            add(s * 4.5, high + 2.6, 0, 0.4, 0.3, 40, GOLD)
            for i = 0, 3 do add(s * (8 + i * 4.8), high - 1.3 + i * 0.35, -4.4 - i * 1.4, 3.6, 0.3, 1.8, WHITE) end
            for _, x in ipairs({ 12, 20 }) do
                for k = 0, 2 do add(s * x, high - 3.6, 8.5 - x * 0.35, 2.6, 0.4, 0.3, STONE, CFrame.Angles(0, 0, k * math.pi / 3)) end
                add(s * x, high - 1.8, 3 - x * 0.35, 0.8, 1.8, 5, STONE)
            end
            add(s * 1.4, high + 1.9, 20.5, 2.2, 1.3, 0.4, GLASS)
            add(s * 3.4, 3.4, -3, 1.4, 0.4, 3, STONE)
        end
        for i = 0, 9 do add(-6.6 - i * 1.1, 9.8 - i * 0.95, 16.6, 1.3, 0.4, 3.4, STONE) end
        for _, z in ipairs({ 15, 18.2 }) do pole(add, Vector3.new(-5.6, 12.6, z), Vector3.new(-16.6, 3.2, z), 0.3, 0.3, GOLD) end
        for i = 0, 2 do
            local t = inside(add, spot(14, 0.4, 24 - i * 5.4))
            t(0, 1.2, 0, 3.4, 0.5, 4.4, i == 0 and GOLD or STONE)
            for _, x in ipairs({ -1.4, 1.4 }) do for _, z in ipairs({ -1.4, 1.4 }) do t(x, 0.6, z, 0.5, 1.1, 1.1, DARK) end end
            if i == 0 then t(0, 2.4, 0.6, 2.8, 2, 2, GOLD) t(0, 3.9, 0, 3, 0.3, 3.4, WHITE)
            else for k = 0, 3 do t(k % 2 * 1.6 - 0.8, 2 + math.floor(k / 2) * 1.1, 0, 1.4, 1, 2.6, rainbow(k / 4 + i * 0.13)) end end
        end
        add(0, high + 4.9, 2, 0.4, 1.6, 1.6, RED)
        add(0, high + 13.6, -35.4, 0.6, 0.6, 0.6, BEACON)
    end)

    design("Dragon", "Figures", function(add)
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
        for i = 1, 5 do local t = i / 6 * math.pi / 2 add(4, 0.3, 0, 60 * math.cos(t), 0.6, 76 * math.sin(t), rgb(92, 104, 84)) end
        disc(add, 14, 0.8, 26, 7, 1.6, GOLD, 4) -- a treasure and rocks to guard
        disc(add, 14, 2.2, 26, 5, 1.4, rgb(230, 170, 30), 4)
        disc(add, 14, 3.4, 26, 3, 1.2, GOLD, 3)
        for i = 1, 14 do local t = i * 2.4 add(14 + math.sin(t) * (3 + i % 4), 2 + i % 3 * 0.8, 26 + math.cos(t) * (3 + i % 4), 1, 0.3, 1, GOLD, CFrame.Angles(i, i * 2, 0)) end
        for i = 1, 5 do add(14 + math.sin(i * 1.3) * 3.4, 3.2, 26 + math.cos(i * 1.3) * 3.4, 0.9, 0.9, 0.9, as("Neon", rainbow(i / 5)), CFrame.Angles(0.7, i, 0.7)) end
        add(14, 5.6, 26, 3.2, 1.8, 2, BROWN)
        add(14, 6.8, 26, 3.4, 0.7, 2.2, GOLD)
        add(17, 6, 24, 0.5, 7, 0.9, STONE, CFrame.Angles(0.2, 0, -0.3))
        add(17.4, 7.6, 24.2, 2.2, 0.5, 0.7, GOLD, CFrame.Angles(0.2, 0, -0.3))
        for i = 1, 9 do local t = i * 0.7 + 2 add(math.sin(t) * 19, 1.6, math.cos(t) * 24, 4 + i % 3, 3 + i % 4, 4, i % 2 == 0 and STONE or DARK, CFrame.Angles(0.2, i, 0.2)) end
        for i = 6, 25 do -- scales along the back and claws on the wings
            local p, q = spine[i], spine[i + 1]
            for _, s in ipairs({ -1, 1 }) do add(p.X + s * 1.7, p.Y + 2.6 + (i > 14 and 0.8 or 0), p.Z, 0.9, 0.6, 1.8, rgb(30, 104, 58), CFrame.Angles(0, 0, -s * 0.6)) end
        end
        for _, s in ipairs({ -1, 1 }) do
            pole(add, Vector3.new(s * 14, 29, -3), Vector3.new(s * 15, 33, 0), 0.8, 0.8, HORN)
            for i = 0, 2 do pole(add, Vector3.new(x + s * 2.8, y - 0.6 - i * 0.9, z - 1.6), Vector3.new(x + s * 4.8, y - 0.2 - i * 1.6, z - 5), 0.6, 0.6, HORN) end
            add(x + s * 2.95, y + 2.1, z + 1.9, 0.9, 0.6, 2.6, rgb(30, 104, 58), CFrame.Angles(0.25, 0, 0))
        end
    end)

    design("Treehouse", "Buildings", function(add)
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
        for _, s in ipairs({ -1, 1 }) do -- lights along the fence, a slide, a campfire, a rope bridge with a second tree
            for i = 0, 5 do add(s * 11.6, 24.2 - (i % 2) * 0.4, -10 + i * 4, 0.6, 0.6, 0.6, LAMP) end
            window(add, spot(s * 4.6, 28, 5.5), 2.6, 3)
            add(s * 7.6, 25.2, -2, 1, 0.8, 5, BROWN)
            for i = -1, 1 do add(s * 7.6, 25.9, -2 + i * 1.5, 0.7, 0.8, 0.7, rainbow(i * 0.2 + 0.9)) end
        end
        for i = 0, 11 do
            add(12.6 + i * 0.95, 21 - i * 1.7, 9, 2.1, 0.4, 3.4, RED, CFrame.Angles(0, 0, -1.06))
            for _, z in ipairs({ 7.4, 10.6 }) do add(12.9 + i * 0.95, 21.6 - i * 1.7, z, 2.1, 1, 0.3, GOLD, CFrame.Angles(0, 0, -1.06)) end
        end
        for i = 1, 8 do local a = i / 8 * 2 * math.pi add(-6 + math.sin(a) * 1.8, 1.3, 14 + math.cos(a) * 1.8, 1, 0.8, 1, STONE, CFrame.Angles(0, a, 0)) end
        for i = 0, 2 do add(-6, 1.7, 14, 0.6, 0.6, 2.8, BROWN, CFrame.Angles(0.3, i * 2.1, 0)) end
        add(-6, 2.8, 14, 1.1, 1.8, 1.1, FIRE)
        add(-6, 3.9, 14, 0.6, 1.2, 0.6, LAMP)
        for _, s in ipairs({ -1, 1 }) do disc(add, -6 + s * 4, 1.6, 14.4, 0.7, 3.4, BROWN, 2, CFrame.Angles(math.pi / 2, 0, 0)) end
        disc(add, -34, 0.5, -4, 8, 1, GREEN, 3)
        for i = 0, 5 do disc(add, -34, 3 + i * 4, -4, 2.8 - i * 0.2, 4, BROWN, 2) end
        disc(add, -34, 21.4, -4, 6, 0.8, WOOD, 4)
        tube(add, -34, 23.4, -4, 5.8, 0.4, 0.3, 10, BROWN)
        for i = 1, 8 do local a = i / 8 * 2 * math.pi add(-34 + math.sin(a) * 5.8, 22.6, -4 + math.cos(a) * 5.8, 0.4, 2.2, 0.4, BROWN) end
        ball(add, -34, 32, -4, 6.6, 5, LEAF2, 3)
        disc(add, -34, 27, -4, 1.6, 8, BROWN, 2)
        for i = 0, 10 do
            local sag = math.sin(i / 10 * math.pi) * 1.6
            add(-12.8 - i * 1.55, 21.6 - sag, -4, 1.2, 0.3, 3.4, i % 2 == 0 and WOOD or BROWN)
            for _, z in ipairs({ -5.6, -2.4 }) do add(-12.8 - i * 1.55, 23.8 - sag, z, 1.7, 0.2, 0.2, rgb(214, 190, 140)) if i % 2 == 0 then add(-12.8 - i * 1.55, 22.7 - sag, z, 0.2, 2.2, 0.2, rgb(214, 190, 140)) end end
        end
    end)

    design("Cathedral", "Buildings", function(add)
        local WALL, TRIM, ROOF = rgb(206, 196, 176), rgb(168, 156, 136), rgb(74, 88, 110)
        add(0, 0.5, -2, 44, 1, 74, STONE)
        add(0, 1.2, -4, 24, 0.4, 56, rgb(120, 60, 60))
        for _, side in ipairs({ -1, 1 }) do
            local s = side
            add(s * 12, 12, -8, 1, 22, 48, WALL)
            add(s * 12.2, 2.4, -8, 1.4, 3, 48, TRIM)
            for i = 0, 5 do
                local z = 12 - i * 8
                add(s * 13.4, 9, z, 2.4, 17, 1.8, TRIM) -- buttresses
                pole(add, Vector3.new(s * 18, 9, z), Vector3.new(s * 12, 21, z), 1, 1.2, TRIM)
                add(s * 18, 6, z, 2, 11, 1.8, WALL)
                add(s * 18, 12.6, z, 1.2, 2.4, 1.2, TRIM)
                add(s * 13.4, 24.4, z, 1, 4, 1, TRIM)
                if i < 5 then -- colored windows
                    for k = 0, 3 do add(s * 12.2, 8 + k * 2.6, z - 4, 1.2, 2.5, 3.2, as("Glass", rainbow(i / 5 + k * 0.13))) end
                    add(s * 12.3, 18.6, z - 4, 1.2, 2.2, 2.2, as("Glass", rainbow(i / 5 + 0.6)), CFrame.Angles(math.pi / 4, 0, 0))
                    add(s * 12.3, 12, z - 4, 1.3, 10, 0.3, DARK)
                    add(s * 6, 10, z - 4, 1.2, 17, 1.2, WHITE) -- pillars inside
                    add(s * 6, 18.6, z - 4, 2, 0.8, 2, GOLD)
                    add(s * 3.6, 2.2, z - 3, 4, 0.5, 1.4, BROWN) -- benches
                    add(s * 3.6, 3.2, z - 3.6, 4, 1.8, 0.3, BROWN)
                end
            end
            for i = 0, 4 do
                local share = (i + 0.5) / 5
                add(s * 13.4 * (1 - share), 23.4 + share * 12, -8, 3.8, 0.9, 49, i % 2 == 0 and ROOF or rgb(86, 102, 126), CFrame.Angles(0, 0, -s * math.rad(42)))
            end
            -- the two towers
            local t = inside(add, spot(s * 11, 0, 22))
            for i = 0, 3 do
                local a = inside(t, spot(0, 0, 0, i * 90))
                a(0, 21, 5, 10.6, 40, 0.8, WALL)
                for _, y in ipairs({ 14, 28, 41 }) do a(0, y, 5.2, 11.4, 0.8, 1, TRIM) end
                for _, x in ipairs({ -1.8, 1.8 }) do
                    a(x, 35, 5.3, 1.8, 7.6, 0.6, DARK)
                    a(x, 39.2, 5.3, 1.3, 1.3, 0.6, DARK, CFrame.Angles(0, 0, math.pi / 4))
                    a(x, 21, 5.3, 1.3, 6, 0.6, GLASS)
                end
                a(5.2, 21, 5.2, 1.8, 42, 1.8, TRIM)
                a(5.2, 43.6, 5.2, 1.4, 4, 1.4, WALL)
                a(5.2, 46.6, 5.2, 0.8, 2.4, 0.8, GOLD)
            end
            for step = 0, 6 do disc(t, 0, 43 + step * 3, 0, 5 - step * 0.72, 3, step % 2 == 0 and ROOF or rgb(86, 102, 126), 2) end
            t(0, 66, 0, 0.6, 5, 0.6, GOLD)
            t(0, 66.8, 0, 2.6, 0.6, 0.6, GOLD)
        end
        for step = 0, 4 do add(0, 24.4 + step * 2.4, -31.6, 22 - step * 4.8, 2.4, 1, WALL) end
        add(0, 12, -31.8, 24, 22, 1, WALL)
        window(add, spot(0, 15, -31.2), 8, 12, GOLD)
        add(0, 20, 22.6, 12, 22, 1, WALL) -- the front
        for step = 0, 3 do add(0, 32.2 + step * 2.2, 22.6, 12 - step * 3.2, 2.2, 1, WALL) end
        disc(add, 0, 23, 23.2, 4.6, 0.8, TRIM, 4, CFrame.Angles(math.pi / 2, 0, 0)) -- the rose window
        disc(add, 0, 23, 23.6, 3.8, 0.8, DARK, 4, CFrame.Angles(math.pi / 2, 0, 0))
        for i = 1, 12 do
            local a = i / 12 * 2 * math.pi
            add(math.sin(a) * 2.6, 23 + math.cos(a) * 2.6, 23.9, 1, 2, 0.5, as("Glass", rainbow(i / 12)), CFrame.Angles(0, 0, -a))
        end
        add(0, 23, 24, 1.6, 1.6, 0.6, GOLD, CFrame.Angles(0, 0, math.pi / 4))
        for i = 0, 2 do -- the door in its arches
            local w = 5.4 - i * 0.9
            for _, s in ipairs({ -1, 1 }) do
                add(s * w, 6, 24.6 - i * 0.6, 0.8, 10, 0.8, i % 2 == 0 and TRIM or WALL)
                pole(add, Vector3.new(s * w, 11, 24.6 - i * 0.6), Vector3.new(0, 16.4 - i * 0.9, 24.6 - i * 0.6), 0.8, 0.8, i % 2 == 0 and TRIM or WALL)
            end
        end
        for _, s in ipairs({ -1, 1 }) do
            add(s * 1.6, 6, 23, 3, 10, 0.5, BROWN)
            for _, y in ipairs({ 3.4, 8 }) do add(s * 1.6, y, 23.3, 2.8, 0.4, 0.3, GOLD) end
            lantern(add, s * 7, 32, 5)
        end
        for i = 0, 3 do add(0, 1.2 + i * 0.4, 30 - i * 1.2, 16 - i, 0.5, 1.3, TRIM) end
        add(0, 2, -26, 12, 1, 8, WHITE) -- the altar
        add(0, 4, -27, 5, 3, 2, WHITE)
        add(0, 5.7, -27, 5.4, 0.4, 2.4, GOLD)
        add(0, 9, -29, 0.5, 6, 0.5, GOLD)
        add(0, 10.2, -29, 3, 0.5, 0.5, GOLD)
        for _, x in ipairs({ -2, 2 }) do add(x, 6.6, -27, 0.4, 1.4, 0.4, LAMP) end
        add(0, 1.5, -2, 2.6, 0.2, 46, RED)
    end)

    design("Modern Villa", "Buildings", function(add)
        local WALL, SLAB, DECK = rgb(242, 242, 244), rgb(60, 62, 70), rgb(176, 124, 78)
        add(0, 0.4, 4, 74, 0.8, 60, GREEN)
        add(-4, 1, -6, 50, 0.8, 26, SLAB)
        add(-4, 1.5, -6, 48, 0.3, 24, DECK)
        add(-4, 7.5, -18.6, 50, 12, 0.8, WALL)
        add(-28.6, 7.5, -6, 0.8, 12, 26, WALL)
        add(20.6, 7.5, -6, 0.8, 12, 26, WALL)
        for i = 0, 6 do -- the glass front
            local x = -25 + i * 5
            add(x, 7.4, 6.4, 4.8, 11.4, 0.4, GLASS)
            add(x + 2.5, 7.4, 6.4, 0.4, 11.6, 0.6, SLAB)
        end
        add(-4, 13.6, -5, 53, 1, 30, SLAB)
        add(-4, 13.6, 10.2, 53, 1.3, 0.4, LAMP)
        for i = 0, 5 do add(14, 2.6 + i * 1.9, 6.6, 11.6, 1.8, 0.5, i % 2 == 0 and STONE or rgb(170, 170, 178)) end -- the garage
        add(14, 0.95, 19, 12, 0.4, 24, STONE)
        for i = 0, 3 do add(14, 1.2, 10 + i * 6, 0.5, 0.2, 3, WHITE) end
        -- upstairs hangs over the pool side
        add(-14, 20, -17, 32, 12, 0.8, WALL)
        add(-29.6, 20, -5, 0.8, 12, 24.6, WALL)
        add(1.6, 20, -5, 0.8, 12, 24.6, WALL)
        for i = 0, 5 do
            add(-26.8 + i * 5.2, 20, 5.8, 5, 11.6, 0.4, GLASS)
            add(-24.2 + i * 5.2, 20, 5.8, 0.4, 11.8, 0.6, SLAB)
        end
        add(-14, 14.4, -5, 31, 0.4, 24, DECK)
        add(-14, 26.4, -4.6, 35, 1, 28, SLAB)
        add(-14, 26.4, 9.6, 35, 1.3, 0.4, LAMP)
        for i = 0, 7 do add(3.6 + i * 2.2, 14.6, -5, 1.6, 0.6, 22, DECK) end -- the roof terrace
        for x = 4, 20, 4 do add(x, 16.2, 9.4, 3.8, 3, 0.2, GLASS) end
        add(12, 17.2, 9.4, 18, 0.3, 0.4, STONE)
        for _, x in ipairs({ -22, -14, -6 }) do for _, z in ipairs({ -11, -4 }) do add(x, 27.4, z, 6.4, 0.3, 5.4, rgb(30, 50, 110), CFrame.Angles(0.24, 0, 0)) end end -- solar panels
        -- the pool with its chairs
        add(-14, 0.95, 20, 34, 0.6, 20, WHITE)
        add(-14, 1.15, 20, 26, 0.5, 13, as("Glass", rgb(70, 190, 240)))
        for i = -1, 1 do add(-14 + i * 6, 1.45, 20, 0.4, 0.1, 12, WHITE) end
        for _, x in ipairs({ -2.6, -1 }) do add(x, 2.6, 24, 0.3, 3, 0.3, STONE) end
        for i = 0, 3 do
            local x = -25 + i * 7
            add(x, 1.9, 28.4, 2.4, 0.4, 5, WHITE)
            add(x, 2.8, 30.6, 2.4, 0.4, 2.4, WHITE, CFrame.Angles(-0.8, 0, 0))
            if i % 2 == 0 then
                add(x + 3.4, 4.4, 29, 0.3, 7, 0.3, WHITE)
                for step = 0, 2 do disc(add, x + 3.4, 7.4 + step * 0.4, 29, 3.4 - step, 0.4, step % 2 == 0 and RED or WHITE, 3) end
            end
        end
        -- furniture: a sofa, a TV, a kitchen, a bed
        add(-20, 2.6, -8, 9, 1.4, 3.4, SLAB)
        add(-20, 4, -9.6, 9, 2.4, 0.9, SLAB)
        add(-15.8, 2.6, -5, 3, 1.4, 5, SLAB)
        add(-20.5, 2.2, -3, 4.4, 0.6, 2.6, DECK)
        add(-28, 7, -6, 0.4, 4.4, 8, DARK)
        add(-27.8, 7, -6, 0.3, 3.8, 7.4, as("Neon", rgb(90, 170, 255)))
        add(0, 3.4, -12, 12, 3.4, 3, WHITE)
        add(0, 5.2, -12, 12.4, 0.4, 3.4, DARK)
        for x = -4, 4, 4 do
            add(x, 3, -8.4, 1.6, 0.4, 1.6, RED)
            add(x, 2.2, -8.4, 0.4, 1.6, 0.4, STONE)
            add(x, 11.4, -12, 1, 1, 1, LAMP)
        end
        for i = 0, 11 do add(8 + i * 0.05, 2.2 + i, -16 + i * 1.1, 3.6, 0.4, 1.2, DECK) end
        add(-20, 15.8, -11, 8, 2, 9, WHITE)
        add(-20, 17, -9.6, 8.2, 0.5, 6.4, BLUE)
        for _, x in ipairs({ -22, -18 }) do add(x, 17.2, -14.4, 3, 0.8, 1.6, WHITE) end
        add(-20, 18.4, -15.9, 9, 5, 0.6, BROWN)
        -- a car on the drive
        local car = inside(add, spot(14, 1.2, 20))
        car(0, 1.6, 0, 5, 1.6, 11, RED)
        car(0, 3, -0.8, 4.4, 1.6, 5.6, DARK)
        car(0, 3.9, -0.8, 4, 0.3, 4.6, RED)
        for _, x in ipairs({ -1, 1 }) do
            for _, z in ipairs({ -3.4, 3.4 }) do disc(car, x * 2.4, 1, z, 1.2, 0.8, DARK, 3, CFrame.Angles(0, 0, math.pi / 2)) end
            car(x * 1.7, 1.9, 5.5, 1, 0.6, 0.3, LAMP)
            car(x * 1.7, 1.9, -5.5, 1, 0.5, 0.3, BEACON)
        end
        for _, p in ipairs({ { -33, 8 }, { -33, 26 }, { 25, 26 }, { 28, -10 } }) do -- palms
            for i = 0, 3 do add(p[1] + i * 0.3, 2.4 + i * 3.2, p[2], 1.1 - i * 0.1, 3.4, 1.1 - i * 0.1, BROWN, CFrame.Angles(0, 0, -0.09)) end
            for i = 1, 7 do
                local a = i / 7 * 2 * math.pi
                pole(add, Vector3.new(p[1] + 1, 14, p[2]), Vector3.new(p[1] + 1 + math.sin(a) * 5, 12, p[2] + math.cos(a) * 5), 0.3, 1.6, rgb(74, 156, 70))
            end
        end
        for i = 0, 7 do add(-34 + i * 0.01, 2, -20 + i * 4, 2, 3, 3.6, rgb(60, 140, 66)) add(33, 2, -20 + i * 6, 2, 3, 5.4, rgb(60, 140, 66)) end
        for x = 24, 32, 2.6 do add(x, 1.2, 12, 1.8, 0.4, 3, STONE) end
    end)

    design("Pagoda Temple", "Buildings", function(add)
        local ROOF, ROOF2, LACQUER = rgb(40, 74, 82), rgb(54, 94, 102), rgb(190, 44, 38)
        local PINK = rgb(255, 176, 204)
        add(0, 0.4, 8, 64, 0.8, 76, GREEN)
        for i = 0, 2 do add(0, 1.2 + i * 0.8, -6, 34 - i * 3, 0.8, 34 - i * 3, i == 1 and DARK or STONE) end
        for i = 0, 4 do add(0, 1 + i * 0.6, 15 - i * 0.9, 8, 0.6, 1, STONE) end
        local y = 3.2
        for tier = 0, 4 do
            local w, tall = 20 - tier * 2.8, 7.4 - tier * 0.6
            add(0, y + 0.3, -6, w + 3, 0.6, w + 3, WOOD)
            for i = 0, 3 do
                local a = inside(add, spot(0, y, -6, i * 90))
                a(0, tall / 2 + 0.6, w / 2 - 0.4, w - 0.6, tall, 0.5, rgb(240, 228, 206))
                for k = 0, 3 do a((k / 3 - 0.5) * (w - 0.8), tall / 2 + 0.6, w / 2, 0.8, tall, 0.8, LACQUER) end
                a(0, tall + 0.3, w / 2 + 0.2, w + 1, 0.8, 0.8, LACQUER)
                a(0, tall / 2 + 0.2, w / 2 + 0.05, w / 4, tall * 0.76, 0.4, i == 0 and tier == 0 and BROWN or DARK)
                a(0, tall / 2 + 0.2, w / 2 + 0.2, 0.3, tall * 0.76, 0.4, GOLD)
                a(0, 1.9, w / 2 + 1.3, w + 2.8, 0.3, 0.3, LACQUER) -- the balcony
                for k = 0, 4 do a((k / 4 - 0.5) * (w + 2.6), 1.2, w / 2 + 1.3, 0.3, 1.4, 0.3, LACQUER) end
                -- the roof: three rows that get flatter, and corners that point up
                for k = 0, 2 do
                    local out = w / 2 + 3 - k * 1.7
                    a(0, tall + 1 + k * 0.7, out - 0.8, out * 2, 0.5, 2.2, k % 2 == 0 and ROOF or ROOF2, CFrame.Angles(0.42 - k * 0.04, 0, 0))
                end
                local c = w / 2 + 2.6
                pole(a, Vector3.new(c - 0.4, tall + 0.9, c - 0.4), Vector3.new(c + 1.6, tall + 2.2, c + 1.6), 0.6, 0.8, GOLD)
                a(c + 0.4, tall - 0.4, c + 0.4, 0.8, 1.1, 0.8, tier % 2 == 0 and LAMP or LACQUER)
            end
            y += tall + 2.6
        end
        for i = 0, 3 do disc(add, 0, y - 0.2 + i * 0.8, -6, 4 - i * 1.1, 0.8, ROOF, 2) end
        add(0, y + 6, -6, 0.5, 8, 0.5, GOLD)
        for i = 0, 4 do disc(add, 0, y + 3.6 + i * 1.2, -6, 1.5 - i * 0.2, 0.4, GOLD, 2) end
        for _, s in ipairs({ -1, 1 }) do -- the gate
            add(s * 6, 7.6, 40, 1.4, 14, 1.4, LACQUER)
            add(s * 6, 1.4, 40, 2.2, 1.4, 2.2, DARK)
            pole(add, Vector3.new(0, 15.4, 40), Vector3.new(s * 9.6, 16.4, 40), 1.2, 1.8, LACQUER)
            pole(add, Vector3.new(0, 16.3, 40), Vector3.new(s * 10.4, 17.5, 40), 0.6, 2.2, DARK)
            for _, z in ipairs({ 20, 34 }) do -- stone lanterns
                add(s * 6, 1.2, z, 1.8, 0.8, 1.8, STONE)
                add(s * 6, 2.6, z, 0.8, 2, 0.8, STONE)
                add(s * 6, 4.2, z, 1.3, 1.2, 1.3, LAMP)
                for i = 0, 1 do add(s * 6, 5 + i * 0.5, z, 2.4 - i, 0.5, 2.4 - i, STONE) end
            end
            tree(add, s * 24, 34, 1.3, PINK)
            tree(add, s * 25, 4, 1.1, PINK)
            tree(add, s * 24, -20, 1.4, PINK)
            for i = 1, 7 do add(s * (17 + i % 4 * 3), 0.9, 6 + i * 4.4, 0.7, 0.15, 0.7, PINK, CFrame.Angles(0, i, 0)) end
        end
        add(0, 12, 40, 13, 1, 1, LACQUER)
        add(0, 13.7, 40, 1.8, 2.6, 0.7, DARK)
        add(0, 13.7, 40.3, 1.2, 2, 0.4, GOLD)
        add(0, 0.9, 27, 56, 0.4, 9, as("Glass", rgb(70, 160, 210))) -- the pond with a bridge
        for i = 0, 8 do
            local a = (i / 8 - 0.5) * 2
            add(0, 3.2 - a * a * 2, 27 + a * 6, 6, 0.5, 1.8, WOOD, CFrame.Angles(a * 0.55, 0, 0))
            for _, s in ipairs({ -1, 1 }) do
                add(s * 2.9, 4.6 - a * a * 2, 27 + a * 6, 0.3, 2.4, 0.3, LACQUER)
                add(s * 2.9, 5.8 - a * a * 2, 27 + a * 6, 0.4, 0.4, 1.8, LACQUER, CFrame.Angles(a * 0.55, 0, 0))
            end
        end
        for i = 1, 6 do add((i % 2 == 0 and 1 or -1) * (8 + i * 2.4), 1.2, 25 + i % 3 * 2, 0.6, 0.2, 1.8, i % 2 == 0 and rgb(255, 120, 40) or WHITE, CFrame.Angles(0, i * 1.3, 0)) end
        for i = 1, 5 do disc(add, (i % 2 == 0 and 1 or -1) * (9 + i * 3), 1.15, 24.4 + i % 2 * 5, 1, 0.15, GREEN, 2) end
    end)

    design("Colosseum", "Buildings", function(add)
        local WALL, TRIM, SHADE = rgb(222, 198, 158), rgb(196, 168, 126), rgb(110, 84, 62)
        local n, A, B = 32, 40, 32
        local function on(i, share, y) local a = i / n * 2 * math.pi return Vector3.new(math.sin(a) * A * share, y, math.cos(a) * B * share) end
        for i = 1, 6 do local t = i / 7 * math.pi / 2 add(0, 0.4, 0, 92 * math.cos(t), 0.8, 76 * math.sin(t), rgb(200, 190, 170)) end
        disc(add, 0, 1, 0, 19, 0.6, rgb(236, 208, 146), 4)
        for i = 1, n do
            local gone = i > 5 and i < 14 -- the side that fell down
            for level = 0, gone and 1 or 2 do
                local y = 0.8 + level * 9
                pole(add, on(i, 1, y), on(i, 1, y + 8), 2.2, 2.2, WALL) -- a pillar, and the arch to the next one
                pole(add, on(i, 1.035, y), on(i, 1.035, y + 8), 0.8, 0.8, TRIM)
                pole(add, on(i, 1, y + 8.4), on(i + 1, 1, y + 8.4), 1.4, 2.6, level % 2 == 0 and TRIM or WALL)
                pole(add, on(i + 0.12, 1, y + 5.8), on(i + 0.5, 1, y + 7.8), 1, 1.8, WALL)
                pole(add, on(i + 0.88, 1, y + 5.8), on(i + 0.5, 1, y + 7.8), 1, 1.8, WALL)
            end
            if not gone then
                pole(add, on(i, 1, 31.4), on(i + 1, 1, 31.4), 6.4, 1.6, WALL)
                pole(add, on(i, 1, 35), on(i + 1, 1, 35), 0.8, 2.4, TRIM)
                pole(add, on(i + 0.35, 1.02, 31.2), on(i + 0.65, 1.02, 31.2), 2.2, 1.6, SHADE)
            elseif i % 2 == 0 then add(on(i, 1.14, 1).X, 1.6, on(i, 1.14, 1).Z, 3, 2, 2.4, WALL, CFrame.Angles(0.3, i, 0.2)) end
            for row = 0, 4 do -- the seats
                if i % 8 ~= 0 or row > 3 then pole(add, on(i, 0.52 + row * 0.095, 3 + row * 3), on(i + 1, 0.52 + row * 0.095, 3 + row * 3), 1, 3.8, row % 2 == 0 and TRIM or WALL) end
            end
            pole(add, on(i, 0.47, 2.6), on(i + 1, 0.47, 2.6), 4, 0.7, SHADE)
        end
        for i = 0, 3 do -- stairs between the seats, gates, torches
            local a = i * math.pi / 2
            local x, z = math.sin(a), math.cos(a)
            for step = 0, 6 do add(x * (A * 0.5 + step * A * 0.055), 2.4 + step * 1.8, z * (B * 0.5 + step * B * 0.055), 4, 0.9, 2.6, STONE, CFrame.Angles(0, a, 0)) end
            for _, s in ipairs({ -1, 1 }) do
                local t = a + s * 0.32
                add(math.sin(t) * A * 0.45, 4, math.cos(t) * B * 0.45, 0.6, 6, 0.6, DARK)
                add(math.sin(t) * A * 0.45, 7.6, math.cos(t) * B * 0.45, 1.1, 1.6, 1.1, FIRE)
            end
            local t = 2.95 + i * 1.1
            banner(add, math.sin(t) * A * 0.97, 35, math.cos(t) * B * 0.97, 7, RED)
        end
        for _, s in ipairs({ -1, 1 }) do -- two gladiators
            local g = inside(add, spot(s * 5, 1.3, 0, -s * 90))
            for _, x in ipairs({ -0.7, 0.7 }) do g(x, 1.3, x * 0.6, 1, 2.6, 1, rgb(224, 172, 130)) end
            g(0, 3.2, 0, 2.6, 1.4, 1.4, BROWN)
            g(0, 4.8, 0, 2.6, 2, 1.4, GOLD)
            g(0, 6.6, 0, 1.4, 1.5, 1.4, STONE)
            g(0, 7.8, 0, 0.4, 1.2, 2, s > 0 and RED or BLUE)
            g(1.8, 5, 1, 0.8, 0.8, 3, rgb(224, 172, 130))
            g(1.8, 6.4, 2.6, 0.3, 4, 0.5, WHITE)
            disc(g, -1.8, 4.4, 1.2, 1.5, 0.4, s > 0 and RED or BLUE, 3, CFrame.Angles(math.pi / 2, 0, 0))
        end
    end)

    design("Clock Tower", "Buildings", function(add)
        local WALL, TRIM, ROOF = rgb(206, 178, 124), rgb(170, 140, 92), rgb(66, 84, 90)
        for i = 0, 2 do add(0, 0.5 + i, 0, 26 - i * 3, 1, 26 - i * 3, i == 1 and DARK or STONE) end
        for i = 0, 3 do
            local a = inside(add, spot(0, 0, 0, i * 90))
            a(0, 26, 7.4, 15, 46, 0.8, WALL)
            for x = -5, 5, 2.5 do a(x, 25, 7.9, 0.6, 42, 0.5, TRIM) end
            for level = 0, 3 do
                local y = 9 + level * 10
                a(0, y + 5, 8, 16, 0.8, 1, TRIM)
                for x = -3.75, 3.75, 2.5 do
                    a(x, y, 7.9, 1.3, 6, 0.5, GLASS)
                    a(x, y + 3.2, 7.9, 0.95, 0.95, 0.5, GLASS, CFrame.Angles(0, 0, math.pi / 4))
                end
            end
            a(7.4, 27, 7.4, 2.2, 50, 2.2, TRIM)
            a(0, 49.6, 7.6, 17.4, 1.2, 2, GOLD)
            a(0, 58, 8, 17, 16, 1, WALL) -- the clock
            disc(a, 0, 58, 8.5, 7, 0.6, GOLD, 5, CFrame.Angles(math.pi / 2, 0, 0))
            disc(a, 0, 58, 8.8, 6.3, 0.6, as("Neon", rgb(255, 246, 214)), 5, CFrame.Angles(math.pi / 2, 0, 0))
            for h = 1, 12 do
                local t = h / 12 * 2 * math.pi
                a(math.sin(t) * 5.2, 58 + math.cos(t) * 5.2, 9.15, h % 3 == 0 and 0.7 or 0.35, h % 3 == 0 and 1.8 or 1.2, 0.3, DARK, CFrame.Angles(0, 0, -t))
            end
            pole(a, Vector3.new(0, 58, 9.4), Vector3.new(-2.6, 60.4, 9.4), 0.7, 0.3, DARK)
            pole(a, Vector3.new(0, 58, 9.6), Vector3.new(2.7, 62.2, 9.6), 0.45, 0.3, DARK)
            a(0, 58, 9.7, 1, 1, 0.4, GOLD)
            for _, x in ipairs({ -7, 7 }) do for _, y in ipairs({ 51.6, 64.4 }) do a(x, y, 8.7, 1.6, 1.6, 0.4, GOLD, CFrame.Angles(0, 0, math.pi / 4)) end end
            a(0, 66.6, 8, 18.6, 1.2, 2.4, GOLD)
            for x = -7.5, 7.5, 2.5 do a(x, 68, 8.4, 0.9, 1.8, 0.7, TRIM) end
            a(8.6, 70, 8.6, 1.6, 6, 1.6, WALL)
            a(8.6, 74, 8.6, 0.9, 2.4, 0.9, GOLD)
            for x = -4, 4, 2 do a(x, 81, 5.4, 0.8, 5, 0.8, WALL) end -- where the bell hangs
            a(0, 84, 5.4, 12, 1, 1.4, GOLD)
            a(0, 4.8, 8.2, 4, 5.6, 0.8, BROWN)
            a(0, 7.8, 8.3, 5, 0.7, 1.2, TRIM)
            lantern(add, a == nil and 0 or math.sin(i * math.pi / 2 + 0.78) * 15, math.cos(i * math.pi / 2 + 0.78) * 15, 5)
        end
        for step = 0, 4 do add(0, 68.4 + step * 2.2, 0, 16 - step * 1.4, 2.2, 16 - step * 1.4, step % 2 == 0 and ROOF or rgb(80, 100, 106)) end
        for i = 0, 2 do disc(add, 0, 82.6 - i * 1.2, 0, 1.4 + i * 0.5, 1.2, GOLD, 3) end
        for step = 0, 6 do add(0, 86 + step * 2.4, 0, 11 - step * 1.6, 2.4, 11 - step * 1.6, step % 2 == 0 and ROOF or rgb(80, 100, 106)) end
        add(0, 105, 0, 0.6, 7, 0.6, GOLD)
        ball(add, 0, 104, 0, 1, 3, GOLD, 2)
    end)

    design("Neon City", "Buildings", function(add)
        local PINK, CYAN, LIME = as("Neon", rgb(255, 60, 190)), as("Neon", rgb(60, 230, 255)), as("Neon", rgb(170, 255, 80))
        local STEEL, ROAD = rgb(44, 48, 62), rgb(30, 32, 40)
        add(0, 0.4, 0, 78, 0.8, 78, ROAD)
        for _, p in ipairs({ -13, 13 }) do
            for i = -5, 5 do
                add(p, 0.9, i * 7, 0.4, 0.15, 3, GOLD)
                add(i * 7, 0.9, p, 3, 0.15, 0.4, GOLD)
            end
        end
        local function tower(x, z, wide, deep, high, color, top)
            local a = inside(add, spot(x, 0.8, z))
            a(0, 0.4, 0, wide + 4, 0.8, deep + 4, STONE)
            for _, s in ipairs({ -1, 1 }) do
                a(s * wide / 2, high / 2, 0, 0.6, high, deep, STEEL)
                a(0, high / 2, s * deep / 2, wide, high, 0.6, STEEL)
                for y = 4, high - 3, 4 do
                    a(s * (wide / 2 + 0.1), y, 0, 0.6, 1.5, deep - 2, y % 12 == 4 and rgb(255, 214, 130) or GLASS)
                    a(0, y, s * (deep / 2 + 0.1), wide - 2, 1.5, 0.6, y % 12 == 8 and rgb(255, 214, 130) or GLASS)
                end
                for _, k in ipairs({ -1, 1 }) do a(s * wide / 2, high / 2, k * deep / 2, 0.8, high, 0.8, k == s and color or DARK) end
            end
            a(0, high, 0, wide + 0.6, 0.8, deep + 0.6, DARK)
            if top == 1 then
                a(0, high + 6, 0, 0.6, 12, 0.6, STONE)
                a(0, high + 12.4, 0, 1, 1, 1, BEACON)
            elseif top == 2 then
                disc(a, 0, high + 0.8, 0, wide * 0.44, 0.8, STONE, 3)
                for _, s in ipairs({ -1, 1 }) do a(s * 1.4, high + 1.3, 0, 0.8, 0.2, 4.4, WHITE) end
                a(0, high + 1.3, 0, 2.4, 0.2, 0.8, WHITE)
            elseif top == 3 then
                for i = 0, 2 do a(0, high + 1.6 + i * 2.4, 0, wide * (0.75 - i * 0.2), 2.4, deep * (0.75 - i * 0.2), STEEL) a(0, high + 2.7 + i * 2.4, 0, wide * (0.75 - i * 0.2) + 0.4, 0.3, deep * (0.75 - i * 0.2) + 0.4, color) end
            end
        end
        tower(0, 0, 14, 14, 62, CYAN, 3)
        tower(-26, -26, 14, 14, 44, PINK, 1)
        tower(26, -26, 13, 13, 52, LIME, 2)
        tower(-26, 0, 12, 14, 30, CYAN, 2)
        tower(26, 0, 14, 12, 38, PINK, 1)
        tower(0, -26, 14, 12, 34, LIME, 1)
        tower(-26, 26, 14, 14, 24, LIME, 3)
        tower(26, 26, 14, 14, 20, CYAN, 2)
        add(0, 1.2, 26, 16, 0.8, 16, GREEN) -- the park
        disc(add, 0, 2, 26, 4, 0.8, STONE, 3)
        disc(add, 0, 2.3, 26, 3.4, 0.5, CYAN, 3)
        for _, x in ipairs({ -6, 6 }) do for _, z in ipairs({ 20, 32 }) do tree(add, x, z, 0.7) end end
        for _, sign in ipairs({ { 0, 40, 7.6, 0, PINK }, { 26, 28, 6.6, 0, CYAN }, { -26, 20, 7.6, 0, LIME } }) do -- billboards
            add(sign[1], sign[2], sign[3] + 0.4, 9, 6, 0.6, DARK)
            add(sign[1], sign[2], sign[3] + 0.8, 8, 5, 0.4, sign[5])
            for i = 0, 2 do add(sign[1] - 0.6 * i, sign[2] + 1.4 - i * 1.4, sign[3] + 1.1, 6 - i * 1.2, 0.7, 0.3, DARK) end
        end
        add(-13, 22, -26, 12.4, 3, 3, GLASS) -- a bridge between two towers
        for _, y in ipairs({ 20.4, 23.6 }) do add(-13, y, -26, 12.4, 0.4, 3.4, STONE) end
        for i = 1, 8 do -- flying cars and cars on the road
            local lane, along = i % 2 == 0 and 13 or -13, -32 + i * 8
            local a = inside(add, spot(i % 4 < 2 and lane or along, i > 4 and 14 + i * 2 or 1.4, i % 4 < 2 and along or lane, i % 4 < 2 and 0 or 90))
            a(0, 0.6, 0, 2.4, 0.9, 5, rainbow(i / 8))
            a(0, 1.4, -0.3, 2, 0.8, 2.6, GLASS)
            a(0, 0.1, 0, 2.6, 0.25, 4.4, i > 4 and CYAN or DARK)
            a(0, 0.7, 2.5, 2, 0.3, 0.2, WHITE)
            a(0, 0.7, -2.5, 2, 0.3, 0.2, RED)
        end
    end)

    design("Steam Train", "Vehicles", function(add)
        local PAINT, BLACK = rgb(36, 104, 72), rgb(32, 32, 38)
        local flat, long = CFrame.Angles(0, 0, math.pi / 2), CFrame.Angles(math.pi / 2, 0, 0)
        add(0, 0.4, 0, 16, 0.8, 100, rgb(140, 132, 124)) -- the track
        for i = 0, 24 do add(0, 1, -48 + i * 4, 11, 0.6, 1.4, BROWN) end
        for _, s in ipairs({ -1, 1 }) do add(s * 3.6, 1.6, 0, 0.6, 0.7, 100, STONE) end
        local function wheel(z, r, color)
            for _, s in ipairs({ -1, 1 }) do
                disc(add, s * 3.8, 1.9 + r, z, r, 0.8, color, 4, flat)
                disc(add, s * 4.1, 1.9 + r, z, r * 0.7, 0.5, BLACK, 3, flat)
                for k = 0, 2 do add(s * 4.3, 1.9 + r, z, 0.4, r * 1.6, 0.4, color, CFrame.Angles(k * math.pi / 3, 0, 0)) end
            end
            add(0, 1.9 + r, z, 7.6, 0.6, 0.6, DARK)
        end
        -- the engine, front at +z
        for _, z in ipairs({ 17, 24, 31 }) do wheel(z, 2.7, RED) end
        for _, z in ipairs({ 37, 41 }) do wheel(z, 1.5, RED) end
        for _, s in ipairs({ -1, 1 }) do
            add(s * 4.7, 3.8, 24, 0.4, 0.6, 15, STONE)
            add(s * 4.6, 4, 36, 0.5, 0.5, 9, STONE)
            add(s * 4.4, 4.4, 40, 2, 2.4, 4, BLACK)
            add(s * 4.6, 7.4, 28, 1.8, 0.4, 24, BLACK)
            add(s * 3.2, 10.8, 28, 0.25, 0.25, 22, GOLD)
            add(s * 2.6, 5.4, 44.4, 1.3, 1.3, 1, STONE)
        end
        add(0, 6, 28, 6, 1.4, 30, BLACK)
        disc(add, 0, 9.6, 30, 3.5, 24, PAINT, 5, long)
        for i = 0, 4 do disc(add, 0, 9.6, 19.6 + i * 5.2, 3.65, 0.6, GOLD, 5, long) end
        disc(add, 0, 9.6, 42.4, 3.3, 1.2, BLACK, 5, long)
        disc(add, 0, 9.6, 43.2, 1.4, 0.8, GOLD, 4, long)
        add(0, 13.4, 43, 1.8, 1.8, 1.2, GOLD)
        add(0, 13.4, 43.7, 1.3, 1.3, 0.4, LAMP)
        for i, r in ipairs({ 1.2, 1.2, 1.6, 2 }) do disc(add, 0, 12.6 + i * 1.3, 38, r, 1.3, i == 4 and GOLD or BLACK, 3) end
        for i, z in ipairs({ 31, 25 }) do
            disc(add, 0, 13.6, z, 1.5, 1.8, i == 1 and GOLD or PAINT, 3)
            disc(add, 0, 14.8, z, 1, 0.8, i == 1 and GOLD or PAINT, 3)
        end
        for i = -3, 3 do pole(add, Vector3.new(i * 0.4, 5, 45), Vector3.new(i * 1.4, 2.1, 48.4 - math.abs(i) * 0.7), 0.5, 0.5, RED) end
        for i = 0, 4 do ball(add, math.sin(i) * 0.8, 21 + i * 3.4, 37 - i * 4, 1.6 + i * 0.6, 3, rgb(222, 222, 228), 2) end
        add(0, 6, 13, 9, 1.2, 10, BLACK) -- the cab
        for _, s in ipairs({ -1, 1 }) do
            add(s * 4.2, 8.6, 13, 0.6, 5, 8.6, PAINT)
            for _, z in ipairs({ 9, 17 }) do add(s * 4.2, 13, z, 0.7, 5, 0.7, PAINT) end
            add(s * 4.5, 8.6, 13, 0.3, 3, 6.4, GOLD)
            add(s * 4.6, 8.6, 13, 0.3, 2.4, 5.8, PAINT)
        end
        add(0, 11, 17.2, 8.4, 9, 0.6, PAINT)
        for _, x in ipairs({ -2.6, 2.6 }) do disc(add, x, 13.4, 17.5, 0.9, 0.6, GLASS, 3, long) end
        for i, w in ipairs({ 10, 8, 5 }) do add(0, 15.4 + i * 0.5, 13, w, 0.5, 11, i == 3 and GOLD or BLACK) end
        add(0, 8.4, 16.6, 3, 2, 0.6, FIRE)
        -- the coal wagon and two carriages
        for _, z in ipairs({ -1, 6 }) do wheel(z, 1.6, RED) end
        add(0, 5.6, 2.5, 8, 1, 12, BLACK)
        for _, s in ipairs({ -1, 1 }) do
            add(s * 3.9, 8.2, 2.5, 0.5, 4.4, 12, PAINT)
            add(0, 8.2, 2.5 + s * 5.9, 8, 4.4, 0.5, PAINT)
            add(s * 4.2, 9.8, 2.5, 0.3, 0.4, 12.2, GOLD)
        end
        for i = 1, 12 do add((i % 3 - 1) * 2.2, 9.4 + i % 2 * 0.7, -2 + i * 0.75, 2.6, 2, 2.4, i % 2 == 0 and BLACK or rgb(48, 48, 54), CFrame.Angles(i, i * 2, 0)) end
        for car, back in ipairs({ -14, -36 }) do
            local color = car == 1 and rgb(150, 36, 40) or rgb(36, 66, 130)
            local a = inside(add, spot(0, 0, back))
            for _, z in ipairs({ -7, -3.6, 3.6, 7 }) do wheel(back + z, 1.4, STONE) end
            a(0, 5.4, 0, 8.6, 1, 20.4, BLACK)
            a(0, 6.1, 0, 8, 0.4, 19, WOOD)
            for _, s in ipairs({ -1, 1 }) do
                a(s * 4.2, 7.6, 0, 0.5, 3.4, 19, color)
                a(s * 4.4, 9.2, 0, 0.4, 0.4, 19, GOLD)
                a(s * 4.2, 13.6, 0, 0.5, 1.2, 19, color)
                for i = 0, 5 do a(s * 4.2, 11.2, -9.2 + i * 3.7, 0.6, 3.8, 0.8, color) end
                for i = 0, 4 do
                    a(s * 4.2, 11.2, -7.4 + i * 3.7, 0.3, 3.6, 2.9, GLASS)
                    a(s * 2.6, 7.2, -7.4 + i * 3.7, 2, 1, 2, RED)
                    a(s * 2.6, 8.6, -8.4 + i * 3.7, 2, 2.4, 0.4, RED)
                end
                a(0, 10, s * 9.6, 8, 8, 0.5, color)
                a(0, 9.4, s * 9.9, 2.4, 6, 0.3, BROWN)
                a(0, 5, s * 10.8, 1, 0.8, 2, STONE)
            end
            for i, w in ipairs({ 9.6, 8, 5.4 }) do a(0, 14 + i * 0.6, 0, w, 0.6, 20.6, i == 3 and STONE or BLACK) end
            for i = -1, 1 do a(0, 13.6, i * 6, 0.9, 0.7, 0.9, LAMP) end
        end
        for _, z in ipairs({ 40, -40 }) do -- signals
            add(10, 7, z, 0.6, 13, 0.6, WHITE)
            add(10, 12.6, z, 1.6, 4, 1.2, BLACK)
            add(10, 13.6, z + 0.6, 1, 1, 0.3, z > 0 and as("Neon", rgb(80, 255, 120)) or BEACON)
        end
    end)

    design("Battleship", "Vehicles", function(add)
        local HULL, DECK, GREY = rgb(112, 122, 136), rgb(168, 134, 98), rgb(148, 158, 172)
        for i, w in ipairs({ 11, 14, 16 }) do
            local y = i * 2.2 - 1.1
            add(0, y, -6, w, 2.2, 62, i == 1 and rgb(130, 44, 44) or HULL)
            for step = 1, 7 do add(0, y + (i == 3 and step * 0.06 or 0), 25 + step * 3 - 1.5, w * (1 - (step / 7.6) ^ 1.7), 2.2, 3, i == 1 and rgb(130, 44, 44) or HULL) end
            for step = 1, 2 do add(0, y, -37 - step * 2 + 1, w * (1 - step * 0.16), 2.2, 2, i == 1 and rgb(130, 44, 44) or HULL) end
        end
        add(0, 6.8, -6, 15, 0.4, 62, DECK)
        for step = 1, 5 do add(0, 6.9 + step * 0.06, 23.5 + step * 3, 14 * (1 - (step / 7.4) ^ 1.7), 0.4, 3, DECK) end
        for _, s in ipairs({ -1, 1 }) do
            add(s * 7.7, 9.2, -6, 0.2, 0.2, 62, WHITE)
            add(s * 7.7, 8.1, -6, 0.2, 0.2, 62, WHITE)
            for z = -36, 24, 5 do add(s * 7.7, 8.1, z, 0.25, 2.4, 0.25, WHITE) end
            for z = -30, 18, 6 do disc(add, s * 8.05, 5.4, z, 0.6, 0.3, DARK, 2, CFrame.Angles(0, 0, math.pi / 2)) end
            add(s * 5, 5, 38, 0.5, 2.4, 1.6, DARK, CFrame.Angles(0, s * 0.5, 0))
        end
        local function turret(z, y, back)
            local a = inside(add, spot(0, y, z, back and 180 or 0))
            disc(a, 0, 0.8, 0, 4.8, 1.8, HULL, 4)
            a(0, 3.2, -0.4, 8.4, 3, 7.4, GREY)
            a(0, 3.2, 3.7, 7.4, 2.4, 1.6, GREY, CFrame.Angles(-0.3, 0, 0))
            a(0, 4.9, -1, 6.6, 0.5, 5, HULL)
            for _, x in ipairs({ -2.4, 0, 2.4 }) do
                pole(a, Vector3.new(x, 3.2, 3.6), Vector3.new(x, 4.8, 13), 0.9, 0.9, HULL)
                pole(a, Vector3.new(x, 4.6, 11.8), Vector3.new(x, 4.9, 13.6), 1.2, 1.2, DARK)
            end
            for _, x in ipairs({ -4.4, 4.4 }) do a(x, 3.8, -2, 1, 0.8, 1.6, DARK) end
        end
        turret(24, 6.9)
        turret(13.4, 9.4)
        add(0, 8.4, 13, 9.6, 3, 9.6, HULL)
        turret(-25, 6.9, true)
        for i, box in ipairs({ { 12, 4, 22, -5 }, { 10, 4, 15, -3.4 }, { 8, 4.4, 9, -1.4 }, { 6, 4, 6, -1 } }) do -- the bridge
            local y = 5.2 + i * 4
            add(0, y, box[4], box[1], box[2], box[3], i % 2 == 0 and HULL or GREY)
            add(0, y + 2, box[4], box[1] + 1.2, 0.4, box[3] + 1.2, DARK)
            add(0, y + 0.7, box[4] + box[3] / 2 + 0.1, box[1] - 1, 1.1, 0.4, GLASS)
            for _, s in ipairs({ -1, 1 }) do add(s * (box[1] / 2 + 0.1), y + 0.7, box[4], 0.4, 1.1, box[3] - 1.6, GLASS) end
        end
        for _, z in ipairs({ -8.4, -14 }) do -- funnels
            for i = 0, 3 do disc(add, 0, 16 + i * 2.2, z - i * 0.3, 2, 2.2, i == 2 and RED or i == 3 and DARK or GREY, 3) end
            ball(add, 0, 26, z - 2.4, 1.6, 2, rgb(120, 120, 126), 2)
        end
        add(0, 29, -1, 0.7, 14, 0.7, DARK) -- the mast with radar and flags
        for i = 0, 2 do add(0, 28 + i * 3, -1, 7 - i * 2, 0.4, 0.4, DARK) end
        add(0, 36.6, -1, 5, 2.2, 0.4, STONE, CFrame.Angles(0.2, 0.6, 0))
        add(0, 38.6, -1, 0.8, 0.8, 0.8, BEACON)
        for i = 0, 7 do add(0.01, 30 - i * 1.9, 3 + i * 3.6, 0.2, 1.2, 1.5, rainbow(i / 8), CFrame.Angles(-0.5, 0, 0)) end
        for _, s in ipairs({ -1, 1 }) do
            for _, z in ipairs({ 5, -4, -13 }) do -- small guns
                local a = inside(add, spot(s * 6.8, 7, z, s * 70))
                disc(a, 0, 0.8, 0, 1.4, 1.6, HULL, 2)
                a(0, 2.2, 0, 2, 1.4, 2, GREY)
                for _, x in ipairs({ -0.5, 0.5 }) do pole(a, Vector3.new(x, 2.4, 0.8), Vector3.new(x, 4.6, 4.4), 0.35, 0.35, DARK) end
            end
            add(s * 6.6, 9.4, -18.6, 2.2, 1.4, 6, rgb(230, 120, 40)) -- lifeboats
            add(s * 6.6, 10.3, -18.6, 1.8, 0.5, 5, WHITE)
            for _, z in ipairs({ -21, -16 }) do add(s * 5.8, 9.4, z, 0.4, 5, 0.4, DARK) end
        end
        disc(add, 0, 7.2, -35, 5, 0.3, DARK, 4) -- a place for the helicopter
        for _, x in ipairs({ -1.2, 1.2 }) do add(x, 7.45, -35, 0.6, 0.2, 3.6, WHITE) end
        add(0, 7.45, -35, 2, 0.2, 0.6, WHITE)
        banner(add, 0, 7, -40, 7, RED)
        add(0, 0.3, -2, 40, 0.6, 96, as("Glass", rgb(40, 104, 170))) -- the sea
        for i = 0, 6 do for _, s in ipairs({ -1, 1 }) do
            add(s * (6 + i * 1.6), 0.8, 42 - i * 7, 0.7, 0.5, 7.4, WHITE, CFrame.Angles(0, s * -0.22, 0))
            add(s * (13 + i % 3 * 2), 0.7, 30 - i * 11, 2.6, 0.3, 0.5, rgb(120, 180, 226), CFrame.Angles(0, s * 0.3, 0))
        end end
    end)

    design("Roller Coaster", "Fun", function(add)
        local points, ups = {}, {}
        local function go(x, y, z, up)
            table.insert(points, Vector3.new(x, y, z))
            table.insert(ups, up or Vector3.new(0, 1, 0))
        end
        for i = 0, 4 do go(-34 + i * 7, 5, 24) end
        for i = 0, 19 do -- the loop drifts to the side, or it would hit itself
            local a = i / 20 * 2 * math.pi
            go(math.sin(a) * 11, 16 - math.cos(a) * 11, 24 - i / 20 * 6, Vector3.new(-math.sin(a), math.cos(a), 0))
        end
        for i = 0, 5 do go(i * 6.6, 5 + i * i * 0.1, 18) end
        for i = 1, 11 do
            local a = i / 12 * math.pi
            go(34 + math.sin(a) * 20, 7.5 + i * 2.2, -2 + math.cos(a) * 20, Vector3.new(-math.sin(a) * 0.6, 1, -math.cos(a) * 0.6))
        end
        for i = 0, 22 do
            local x = 34 - i * 68 / 22
            go(x, 9 + 23 * (1 - i / 22) ^ 1.5 * (0.55 + 0.45 * math.cos(i / 22 * 5 * math.pi)) + 3 * math.sin(i / 22 * math.pi), -22)
        end
        for i = 1, 11 do
            local a = i / 12 * math.pi
            go(-34 - math.sin(a) * 23, 9 - i * 0.33, 1 - math.cos(a) * 23, Vector3.new(math.sin(a) * 0.6, 1, math.cos(a) * 0.6))
        end
        local n = #points
        local RAIL, SPINE = rgb(230, 50, 60), rgb(250, 200, 60)
        local rails = {}
        for i = 1, n do
            local way = (points[i % n + 1] - points[(i - 2) % n + 1]).Unit
            local side = way:Cross(ups[i].Unit).Unit
            rails[i] = { points[i] + side * 1.5, points[i] - side * 1.5, points[i] - ups[i].Unit * 1.4, way, side }
        end
        for i = 1, n do
            local a, b = rails[i], rails[i % n + 1]
            pole(add, a[1], b[1], 0.5, 0.5, RAIL)
            pole(add, a[2], b[2], 0.5, 0.5, RAIL)
            pole(add, a[3], b[3], 0.9, 0.9, SPINE)
            pole(add, a[1], a[2], 0.35, 0.6, WHITE)
            if i % 2 == 0 and (i < 6 or i > 25) and points[i].Y > 5.4 then -- legs with crosses on the high ones
                local p = a[3]
                for _, s in ipairs({ -1, 1 }) do
                    local foot = Vector3.new(p.X, 0.6, p.Z) + Vector3.new(a[5].X, 0, a[5].Z) * (s * (1 + p.Y * 0.13))
                    pole(add, foot, p, 0.7, 0.7, WHITE)
                    add(foot.X, 0.6, foot.Z, 2, 1.2, 2, STONE)
                end
                if p.Y > 14 then local w = Vector3.new(a[5].X, 0, a[5].Z) * (0.5 + p.Y * 0.075) local m = Vector3.new(p.X, p.Y / 2, p.Z) pole(add, m - w, m + w, 0.5, 0.5, WHITE) end
            end
        end
        for _, s in ipairs({ -1, 1 }) do -- the frame that holds the loop
            pole(add, Vector3.new(s * 13, 0.6, 21), Vector3.new(s * 5, 28.6, 21), 1, 1, STONE)
            add(s * 13, 0.8, 21, 3, 1.4, 3, DARK)
        end
        add(0, 29, 21, 12, 1, 1, STONE)
        for i = 0, 4 do -- the train on its way up the loop
            local k = 6 + i
            local mid, a, up = (points[k] + points[k + 1]) / 2, rails[k], (ups[k] + ups[k + 1]).Unit
            local base = CFrame.lookAt(mid + up * 1.4, mid + up * 1.4 + (points[k + 1] - points[k]).Unit, up)
            local c = inside(add, base)
            c(0, 0, 0, 3.2, 1.4, 2.9, i == 4 and GOLD or BLUE)
            c(0, 1.2, 1, 3, 1.8, 0.5, DARK)
            for _, x in ipairs({ -0.8, 0.8 }) do
                c(x, 1.4, 0.2, 1, 1.4, 0.8, rainbow(i / 5 + x * 0.2))
                c(x, 2.6, 0.2, 0.9, 0.9, 0.9, rgb(240, 196, 150))
                c(x, 3, -0.6, 0.3, 1.6, 0.3, rgb(240, 196, 150))
            end
            c(0, 1.2, -0.9, 2.8, 0.3, 0.3, GOLD)
        end
        add(-27, 1.6, 30.4, 22, 3.2, 6, WOOD) -- the station
        add(-27, 3.4, 30.4, 22, 0.4, 6, STONE)
        for i = 0, 3 do
            add(-36.6 + i * 6.4, 8.4, 32.6, 0.7, 10, 0.7, WHITE)
            add(-36.6 + i * 6.4, 8.4, 20.4, 0.7, 14, 0.7, WHITE)
        end
        for i = 0, 6 do add(-38 + i * 3.6, 14.6, 26.6, 3.6, 0.8, 15, i % 2 == 0 and RED or WHITE) end
        add(-27, 17.6, 34, 17, 5, 0.6, DARK)
        for i = 0, 8 do add(-34.4 + i * 1.85, 17.6 + (i % 2) * 0.8, 34.4, 1.2, 2.6, 0.4, as("Neon", rainbow(i / 9))) end
        for i = 0, 5 do add(-18 + i * 1.1, 2.9 - i * 0.5, 30.4, 1.2, 0.5, 5, STONE) end
        for i = 0, 3 do tree(add, -12 + i * 13, i % 2 * 5 - 4, 0.9 + i % 2 * 0.3) end
    end)

    design("Carousel", "Fun", function(add)
        local CREAM, ROSE = rgb(255, 240, 214), rgb(226, 74, 110)
        for i = 0, 2 do disc(add, 0, 0.5 + i * 0.8, 0, 22 - i * 1.2, 0.8, i % 2 == 0 and ROSE or CREAM, 5) end
        disc(add, 0, 2.7, 0, 18, 0.2, WOOD, 5)
        for i = 1, 24 do local a = i / 24 * 2 * math.pi add(math.sin(a) * 21, 1.4, math.cos(a) * 21, 0.7, 0.7, 0.7, LAMP) end
        tube(add, 0, 11, 0, 5, 17, 0.6, 12, CREAM)
        for i = 1, 12 do -- mirrors on the middle
            local a = i / 12 * 2 * math.pi
            local t = inside(add, CFrame.Angles(0, a, 0))
            t(0, 10, 5.3, 1.9, 7, 0.4, GOLD)
            t(0, 10, 5.5, 1.4, 6.2, 0.4, i % 2 == 0 and GLASS or ROSE)
            t(0, 16.6, 5.5, 1.2, 1.2, 0.5, rainbow(i / 12), CFrame.Angles(0, 0, math.pi / 4))
        end
        for i = 1, 16 do -- the roof
            local a = i / 16 * 2 * math.pi
            local t = inside(add, CFrame.Angles(0, a, 0))
            local color = i % 2 == 0 and ROSE or CREAM
            pole(t, Vector3.new(0, 21, 20.4), Vector3.new(0, 26, 12), 0.6, 6.8, color)
            pole(t, Vector3.new(0, 26, 12), Vector3.new(0, 32.6, 1.6), 0.6, 3.6, color)
            t(0, 19.6, 20.6, 8.4, 2.6, 0.5, color)
            t(0, 18, 20.7, 2.2, 2.2, 0.4, GOLD, CFrame.Angles(0, 0, math.pi / 4))
            t(4.1, 20.8, 20.9, 0.8, 0.8, 0.8, LAMP)
        end
        disc(add, 0, 19.4, 0, 19.6, 0.6, WOOD, 5)
        for i = 0, 2 do ball(add, 0, 33.4 + i * 1.8, 0, 1.7 - i * 0.5, 3, GOLD, 2) end
        banner(add, 0, 37, 0, 5, ROSE)
        for i = 1, 12 do
            local a, inner = i / 12 * 2 * math.pi, i % 2 == 0
            local r = inner and 10.4 or 16
            local h = inside(add, CFrame.Angles(0, a, 0) * CFrame.new(0, 5.4 + math.sin(i * 2.1) * 1.2, r) * CFrame.Angles(0, math.pi / 2, 0)) -- a horse, looking around the circle
            local coat, saddle = ({ WHITE, rgb(120, 78, 50), rgb(60, 56, 60), rgb(222, 190, 140) })[i % 4 + 1], rainbow(i / 12)
            local up = h
            disc(up, 0, 4.6, 0, 0.25, 19, GOLD, 2)
            up(0, 0, 0, 1.8, 2, 4.2, coat)
            up(0, 1.8, 2.4, 1.2, 2.8, 1.4, coat, CFrame.Angles(0.5, 0, 0))
            up(0, 3.1, 3.5, 1.1, 1.3, 2.4, coat, CFrame.Angles(0.35, 0, 0))
            up(0, 2.3, 1.7, 0.5, 3, 0.8, GOLD, CFrame.Angles(0.5, 0, 0))
            up(0, 0.4, -2.5, 0.6, 2.6, 0.7, GOLD, CFrame.Angles(0.5, 0, 0))
            up(0, 1.1, -0.1, 2, 0.5, 1.8, saddle)
            up(0, 0.2, -0.1, 2.1, 1.6, 0.7, saddle)
            for _, x in ipairs({ -0.6, 0.6 }) do
                up(x, -1.7, 2, 0.6, 2.2, 0.6, coat, CFrame.Angles(-0.7 * x, 0, 0))
                up(x, -1.7, -1.7, 0.6, 2.2, 0.6, coat, CFrame.Angles(0.7 * x, 0, 0))
                up(x * 0.6, 4, 2.8, 0.3, 0.7, 0.3, coat)
            end
        end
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
    design("Your Text", "Fun", function(add, text)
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
        for i = -1, 1, 2 do -- a stage with lights under the letters
            if #text > 0 then
                add(0, 2.1, i * 2.2, -left * 2 + 4, 0.4, 0.4, GOLD)
                for x = left, -left, 3 do add(x, 1.2, i * 2.7, 0.8, 0.8, 0.5, LAMP) end
                add(i * (-left + 1.4), 7.4, 0, 0.8, 12.8, 1.4, GOLD)
            end
        end
        if #text > 0 then add(0, 14.4, 0, -left * 2 + 5, 0.8, 1.6, GOLD) end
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
    local ROUGH = { Obsidian = true, Marble = true, Rusted = true, Coal = true, Brick = true, Ice = true, Grass = true, Sand = true } -- their pattern spoils the colors
    local function material(need)
        if kind ~= MOST then return kind:gsub(" ", "") .. "Block" end
        local best, most, smooth, some = "PlasticBlock", -1, nil, -1
        for _, name in ipairs(TYPES) do
            local n = name == "Gold" and -1 or free(name .. "Block")
            if n > most then best, most = name .. "Block", n end
            if n > some and not ROUGH[name] then smooth, some = name .. "Block", n end
        end
        return some >= need and smooth or best
    end
    -- The parts of the picked design at the chosen size, how many blocks they cost, and how much glass and neon goes on top of that
    local real, plans = true, {}
    local function plan(block)
        local key = table.concat({ pick, size, text }, "|")
        if plans.key ~= key then plans = { key = key, list = designs[pick](text), scale = size / 100 } end
        local list, cost, special = plans.list, 0, { Glass = 0, Neon = 0 }
        if plans.scale then
            for _, p in ipairs(list) do
                p.at, p.size = p.at * plans.scale, p.size * plans.scale
                p.size = Vector3.new(math.max(p.size.X, 0.1), math.max(p.size.Y, 0.1), math.max(p.size.Z, 0.1))
                p.cost = math.max(p.size.X * p.size.Y * p.size.Z / 8, 1)
            end
            plans.scale = nil
        end
        for _, p in ipairs(list) do
            if p.kind then special[p.kind] += p.cost end
        end
        for sort, amount in pairs(special) do
            if not real or sort .. "Block" == block or amount > free(sort .. "Block") then special[sort] = nil end
        end
        for _, p in ipairs(list) do
            p.block = p.kind and special[p.kind] and p.kind .. "Block" or block
            if p.block == block then cost += p.cost end
        end
        return list, math.ceil(cost), special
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

    local function build(list, zone)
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
            all(batch, function(p) put:InvokeServer(p.block, owned(p.block), zone, zone.CFrame:ToObjectSpace(p.cf), true, p.cf, nil, false) end)
            -- Find out which new block belongs to which part
            local ready, waiting, from = {}, table.clone(batch), os.clock()
            repeat
                task.wait()
                for _, model in ipairs(folder:GetChildren()) do
                    local part = not known[model] and model:FindFirstChild("PPart")
                    local near, off = nil, 0.2 -- the nearest: small details sit very close together
                    for i, p in ipairs(part and waiting or {}) do
                        local d = (part.Position - p.cf.Position).Magnitude
                        if model.Name == p.block and d < off then near, off = i, d end
                    end
                    if near then
                        local p = table.remove(waiting, near)
                        known[model], p.model = true, model
                        table.insert(ready, p)
                        table.insert(built, model)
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
        local _, need = plan("") -- as if every part was made of one block
        local block = material(need)
        local list, cost = plan(block)
        plans = {} -- this list belongs to the build now, the numbers on the screen make their own
        if #list == 0 then return UI:notify("Nothing to build", "Type a text first.", "warning") end
        if cost > free(block) then
            return UI:notify("Not enough blocks", ("%s needs %s, you have %s left of that block. Pick another block or a smaller size."):format(pick, comma(cost), comma(free(block))), "warning", 10)
        end
        if not place(list, zone) then
            return UI:notify("Doesn't fit", "It sticks out of your plot. Make it smaller or move it to the middle.", "warning", 8)
        end
        work("Building", function()
            local name = pick
            local made = build(list, zone)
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

    -- The structures as cards with a small picture, under a large one that turns
    local function new(class, props, parent)
        local obj = Instance.new(class)
        for key, value in pairs(props) do obj[key] = value end
        obj.Parent = parent
        return obj
    end
    local function draw(view, list, most) -- puts a design in a picture and gives back how far the camera must be
        view:ClearAllChildren()
        local low, high = Vector3.new(1e6, 1e6, 1e6), Vector3.new(-1e6, -1e6, -1e6)
        for _, p in ipairs(list) do
            low = Vector3.new(math.min(low.X, p.at.X), math.min(low.Y, p.at.Y), math.min(low.Z, p.at.Z))
            high = Vector3.new(math.max(high.X, p.at.X), math.max(high.Y, p.at.Y), math.max(high.Z, p.at.Z))
        end
        if most and #list > most then -- small pictures only need the large parts
            table.sort(list, function(a, b) return a.size.Magnitude > b.size.Magnitude end)
            list = table.move(list, 1, most, 1, {})
        end
        local world = new("Model", { Name = "Shape" })
        for _, p in ipairs(list) do
            new("Part", {
                Size = p.size, CFrame = CFrame.new(p.at.X, p.at.Y, p.at.Z) * (p.turn or CFrame.new()), Color = p.color, Anchored = true,
                Material = p.kind == "Neon" and Enum.Material.Neon or Enum.Material.SmoothPlastic,
            }, world)
        end
        world.Parent = view
        local camera = new("Camera", { FieldOfView = 40 }, view)
        view.CurrentCamera = camera
        return camera, (low + high) / 2, math.max((high - low).Magnitude / 2, 8) * 2.7
    end
    local function aim(camera, middle, far, angle)
        camera.CFrame = CFrame.lookAt(middle + Vector3.new(math.sin(angle) * 0.88, 0.42, math.cos(angle) * 0.88) * far, middle)
    end
    local function picture(parent, props)
        props.BackgroundTransparency, props.Ambient, props.LightColor, props.LightDirection = 1, Color3.fromRGB(165, 165, 175), Color3.fromRGB(255, 250, 240), Vector3.new(-0.6, -1, -0.7)
        return new("ViewportFrame", props, parent)
    end

    local function themed(obj, prop, token) -- also right away, bindSurface waits for the next theme
        obj[prop] = UI.Theme[token]
        UI:bindSurface(obj, prop, token)
    end

    local picker = tabBuild:addGroup("", true) -- no title, so it can't be folded and my own frames always fit
    local box = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1 }, picker.frame)
    UI:addPad(box, 12, 14, 14, 14)
    new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }, box)
    local stage = new("Frame", { Size = UDim2.new(1, 0, 0, 210), BorderSizePixel = 0, LayoutOrder = 1 }, box)
    UI:addCorner(stage, 8)
    themed(stage, "BackgroundColor3", "InputBg")
    local big = picture(stage, { Size = UDim2.fromScale(1, 1) })
    local function words(parent, pos, size, font, high)
        return new("TextLabel", {
            Size = UDim2.new(1, -24, 0, high), Position = pos, BackgroundTransparency = 1, Text = "", TextXAlignment = Enum.TextXAlignment.Left,
            TextTruncate = Enum.TextTruncate.AtEnd, Font = font, TextSize = size, ZIndex = 3,
        }, parent)
    end
    local title = words(stage, UDim2.fromOffset(12, 10), 18, Enum.Font.BuilderSansBold, 20)
    local about = words(stage, UDim2.fromOffset(12, 30), 12, Enum.Font.BuilderSans, 16)
    themed(title, "TextColor3", "TextPrimary")
    themed(about, "TextColor3", "TextSecondary")
    local function halt() if busy == "build" then stop = true end end
    for i, b in ipairs({ { "Remove", "danger", removeAll }, { "Stop", "default", halt }, { "Build", "accent", start } }) do
        UI:makePillButton(stage, UDim2.fromOffset(66, 28), UDim2.new(1, -4 - i * 72, 1, -38), b[1], b[2], b[3]).ZIndex = 3
    end

    local bar = new("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, LayoutOrder = 2 }, box)
    local cards = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 3 }, box)
    new("UIGridLayout", { CellSize = UDim2.new(1 / 3, -6, 0, 112), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, cards)
    local card, family = {}, "All"
    local function mark() -- the picked card gets the accent color
        for name, c in pairs(card) do
            c.line.Color = name == pick and UI.Theme.Accent or UI.Theme.BorderSoft
            c.line.Thickness = name == pick and 2 or 1
        end
    end
    local function choose(name)
        if not designs[name] then return end
        pick = name
        mark()
    end
    for i, name in ipairs(order) do
        local button = new("TextButton", { Name = name, Text = "", AutoButtonColor = false, BorderSizePixel = 0, LayoutOrder = i }, cards)
        UI:addCorner(button, 8)
        themed(button, "BackgroundColor3", "InputBg")
        local label = words(button, UDim2.new(0, 8, 1, -24), 12, Enum.Font.BuilderSansMedium, 18)
        label.Size, label.Text, label.TextXAlignment = UDim2.new(1, -16, 0, 18), name, Enum.TextXAlignment.Center
        themed(label, "TextColor3", "TextPrimary")
        card[name] = { button = button, line = UI:addStroke(button, "BorderSoft", 1), view = picture(button, { Size = UDim2.new(1, -8, 1, -28), Position = UDim2.fromOffset(4, 4) }) }
        button.Activated:Connect(function()
            choose(name)
            if tabBuild.frame:IsA("ScrollingFrame") then UI:tween(tabBuild.frame, { CanvasPosition = Vector2.zero }, 0.25) end -- back up to the large picture
        end)
        button.MouseEnter:Connect(function() if name ~= pick then card[name].line.Color = UI.Theme.TextSecondary end end)
        button.MouseLeave:Connect(mark)
        tabBuild:registerSearchItem({ title = name, desc = "A structure for the Auto Builder.", group = "Structures", obj = button })
    end
    local tabs, restyle = { "All", "Buildings", "Vehicles", "Figures", "Fun" }, {}
    for i, name in ipairs(tabs) do
        local _, _, style = UI:makePillButton(bar, UDim2.new(1 / #tabs, -5, 1, 0), UDim2.new((i - 1) / #tabs, (i - 1) * 6 / #tabs, 0, 0), name, name == family and "accent" or "default", function()
            family = name
            for _, other in ipairs(tabs) do restyle[other](other == name and "accent" or "default") end
            for design, c in pairs(card) do c.button.Visible = name == "All" or groups[design] == name end
        end)
        restyle[name] = style
    end
    mark()
    UI:onThemeChange(mark, cards)
    UI:registerFlag("design", function() return { idx = table.find(order, pick), label = pick } end, function(v)
        choose(type(v) == "table" and (v.label or order[v.idx]) or type(v) == "number" and order[v] or v)
    end, { idx = 1, label = order[1] })

    local function visible(obj) -- nothing is drawn while another tab is open or the window is hidden
        while obj and obj ~= UI.ScreenGui do
            if obj:IsA("GuiObject") and not obj.Visible then return false end
            obj = obj.Parent
        end
        return obj ~= nil
    end
    local eye, middle, far, shown, angle, todo = nil, nil, nil, nil, 0.6, 1
    UI:loop(1 / 20, function(dt)
        if not visible(box) then return end
        local key = pick .. (pick == "Your Text" and text or "")
        if key ~= shown then
            shown = key
            local list = designs[pick](text)
            eye, middle, far = draw(big, list)
            title.Text = pick
        elseif todo <= #order then -- one small picture at a time, so the game doesn't stutter
            local camera, m, f = draw(card[order[todo]].view, designs[order[todo]]("YOKI"), 110)
            aim(camera, m, f * 0.76, 0.6)
            todo += 1
        end
        angle += math.min(tonumber(dt) or 0.05, 0.1) * 0.35
        aim(eye, middle, far, angle)
    end)

    local group = tabBuild:addGroup("How to Build It", true)
    local names = { MOST }
    for _, name in ipairs(TYPES) do table.insert(names, name == "SmoothWood" and "Smooth Wood" or name) end
    group:addInput("Text", "For the structure Your Text. A to Z, 0 to 9, ! ? - . + and < for a heart.", "YOKI", "YOKI", function(v) text = tostring(v):sub(1, 14) end, "buildText")
    group:addDropdown("Block", "What it is made of. The first choice takes smooth blocks if you have enough, they show the colors best.", names, 1, function(v) kind = v end, "buildBlock")
    group:addToggle("Real Glass and Lights", "Windows get Glass Blocks and lamps get Neon Blocks, when you have enough of them.", true, function(v) real = v end, "buildReal")
    group:addSlider("Size", "Twice the size needs eight times the blocks.", 40, 250, 100, function(v) size = v end, { step = 10, suffix = "%", flag = "buildSize" })
    local grid = group:addStatGrid({
        { id = "state", label = "Now", value = "Ready" }, { id = "cost", label = "Blocks needed", value = "-" }, { id = "have", label = "Blocks you have left", value = "-" },
        { id = "extra", label = "Glass and neon", value = "-" },
    }, 2)
    group:addLabel("Builds only on your own plot. The blocks come back when you remove them. Remove takes away everything this hub built since you opened it, your own blocks stay.")

    local where = tabBuild:addGroup("Where on Your Plot", true)
    where:addSlider("Left or Right", "In studs from the middle.", -100, 100, 0, function(v) side = v end, { flag = "buildSide" })
    where:addSlider("Back or Forward", "Forward is where the plot faces the river.", -120, 120, 0, function(v) ahead = v end, { flag = "buildAhead" })
    where:addSlider("Height", "Studs above the ground.", 0, 200, 0, function(v) up = v end, { flag = "buildUp" })
    where:addSlider("Turn", "In degrees.", 0, 345, 0, function(v) turn = v end, { step = 15, flag = "buildTurn" })

    UI:loop(0.5, function()
        local fine, _, need = pcall(plan, "")
        local block = material(fine and need or 0)
        local ok, list, cost, special = pcall(plan, block)
        local have = free(block)
        grid.set("state", state)
        grid.set("cost", ok and comma(cost) or "-", ok and cost > have and UI.Theme.Danger or UI.Theme.TextPrimary)
        grid.set("have", comma(have))
        grid.set("extra", ok and ((special.Glass or special.Neon) and ("%s glass, %s neon"):format(comma(math.ceil(special.Glass or 0)), comma(math.ceil(special.Neon or 0))) or "Not used") or "-")
        about.Text = state ~= "Ready" and state or ok and ("%s parts, %s blocks"):format(comma(#list), comma(cost)) or ""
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
