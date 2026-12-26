-- parts: 7
-- A small copy of the game: a river that counts stages every 2 seconds inside the cave walls, the chest, and a plot you can build on.
local LP = game:GetService("Players").LocalPlayer
local v3 = Vector3.new
CLASS.TouchTransmitter = {}
local function value(class, name, parent, v) return make(class, name, parent, { Value = v }) end

local data, other = make("Folder", "Data", LP), make("Folder", "OtherData", LP)
local gold, goldBlock = value("IntValue", "Gold", data, 100), value("IntValue", "GoldBlock", data, 5)
value("NumberValue", "Used", goldBlock, 0)
local plastic = value("IntValue", "PlasticBlock", data, 5000)
local used = value("NumberValue", "Used", plastic, 0)
value("NumberValue", "Used", value("IntValue", "WoodBlock", data, 3), 0)
value("IntValue", "ScalingTool", data, 1)
for i = 0, 9 do value("StringValue", "Stage" .. i, other, "") end
local reached = value("StringValue", "End", other, "")

local team = make("Folder", "white", workspace)
team.TeamColor = "White"
value("StringValue", "TeamLeader", team, LP.Name)
LP.Team = team
local zone = make("Part", "WhiteZone", workspace, { Size = v3(251.8, 10.2, 299), CFrame = CFrame.new(-53.5, -18, -345.5) })
make("RemoteEvent", "VoteLaunchRE", zone)
local questNum = value("IntValue", "QuestNum", zone, 0)

local normal = make("Folder", "NormalStages", make("Folder", "BoatStages", workspace))
for i = 1, 10 do
    local wall = make("Model", "TerrainWall", make("Model", "CaveStage" .. i, normal))
    make("Part", "StonePart", wall, { Size = v3(33.8, 236.2, 20), CFrame = CFrame.new(89.2, 74.8, 1369 + 770 * (i - 1)) })
end
local trigger = make("Part", "Trigger", make("Model", "GoldenChest", make("Model", "TheEnd", normal)), { Size = v3(20, 9.5, 18.4), CFrame = CFrame.new(-55.7, -358.7, 9492.4) })

-- the wizard room: five of six books are right, a wrong one hurts
local forest = make("Model", "ForestStage", normal)
local cliff = make("Model", "TerrainWall1", forest)
make("Part", "DirtPart", cliff, { CFrame = CFrame.new(130, 0, 1100) })
local secret = make("Part", "DirtPart", cliff, { CFrame = CFrame.new(195, -18, 1160) })
make("TouchTransmitter", "TouchInterest", secret)
local river = make("Folder", "OtherStages", normal.Parent)
local bad, taken, presses = 0, 0, 0
local lit = Color3.fromRGB(245, 205, 48)
local gemOf = {}
local function openRoom()
    local room = make("Model", "TheWizardRoom", forest)
    local door, shelf = make("Model", "Door", room), make("Model", "Books", room)
    for i = 1, 5 do make("Part", "Gem" .. i, door, { Color = lit }) end
    for i, c in ipairs({ { 181, 155, 230 }, { 0, 182, 0 }, { 4, 175, 236 }, { 255, 0, 0 }, { 255, 0, 191 }, { 225, 220, 77 } }) do
        local book = make("Model", "Book", shelf)
        make("Part", "Cover", book, { Color = Color3.fromRGB(c[1], c[2], c[3]), CFrame = CFrame.new(276, -5, 1180) })
        gemOf[make("ClickDetector", "ClickDetector", book)] = ({ 0, 5, 4, 2, 3, 1 })[i]
    end
end
local solvedGems = 0
fireclickdetector = function(detector)
    local gem = gemOf[detector]
    if gem == 0 then bad += 1 return end
    local room = forest.TheWizardRoom
    task.delay(0.5, function()
        room.Door["Gem" .. gem].Color = Color3.fromRGB(27, 42, 53)
        solvedGems += 1
        if solvedGems == 5 then make("TouchTransmitter", "TouchInterest", make("Part", "PlushieRewardPart", room, { CFrame = CFrame.new(358, -6, 1159) })) end
    end)
end

local folder = make("Folder", LP.Name, make("Folder", "Blocks", workspace))
local pack = LP:FindFirstChild("Backpack") or make("Backpack", "Backpack", LP)
local RF = {}
for _, name in ipairs({ "BuildingTool", "ScalingTool", "PaintingTool", "DeleteTool" }) do RF[name] = make("RemoteFunction", "RF", make("Tool", name, pack)) end
local claim, quest, codes = make("RemoteEvent", "ClaimRiverResultsGold", workspace), make("RemoteEvent", "QuestMakerEvent", workspace), make("RemoteFunction", "CheckCodeFunction", workspace)

local placed, painted, drop, wrong, tried = 0, 0, 0, 0, 0
local base = NAMECALL
NAMECALL = function(self, ...)
    local a = { ... }
    if self == claim then
        local n = 0
        for i = 0, 9 do
            if other["Stage" .. i].Value ~= "" then n += 8 end
            other["Stage" .. i].Value = ""
        end
        if reached.Value ~= "" then n += 25 end
        reached.Value = ""
        gold.Value += n
    elseif self == RF.BuildingTool then
        if RF.BuildingTool.Parent.Parent ~= LP.Character then wrong += 1 return end -- the tool must be in your hand
        placed += 1
        if placed % 17 == 0 and drop < 5 then drop += 1 return end -- now and then the server leaves one out
        task.delay(0.1, function()
            local model = make("Model", a[1], folder)
            make("Part", "PPart", model, { Size = v3(2, 2, 2), CFrame = a[6] })
            used.Value += 1
        end)
    elseif self == RF.ScalingTool then
        local part = a[1]:FindFirstChild("PPart")
        used.Value += math.max(a[2].X * a[2].Y * a[2].Z / 8, 1) - math.max(part.Size.X * part.Size.Y * part.Size.Z / 8, 1)
        part.Size, part.CFrame = a[2], a[3]
    elseif self == RF.PaintingTool then painted += #a[1]
    elseif self == RF.DeleteTool then
        if a[1].Name == "Mine" then wrong += 1 end
        a[1]:Destroy()
    elseif self == quest then questNum.Value = a[1]
    elseif self == codes then
        tried += 1
        if a[1] == "hi" then gold.Value += 5 return true end
        return false
    end
    return base(self, ...)
end

function GAME_TEST(UI, check)
    local char, hum, root = spawnChar(LP, 0)
    if PART == 1 then
        -- the server looks every 2 seconds, and the Gold Block and the respawn come after the chest
        local alive, spent = true, false
        task.spawn(function()
            while alive do
                task.wait(2)
                local p = root.Position
                local at = math.floor((p.Z - 1369) / 770) + 1
                if not spent and p.Y > -30 and at >= 1 and at <= 9 and (at == 1 or other["Stage" .. at - 1].Value ~= "") then
                    if p.X < 72.3 or p.X > 106.1 then wrong += 1 end -- seen outside the wall
                    other.Stage0.Value = "Stage0"
                    other["Stage" .. at].Value = "GearStage"
                elseif not spent and (p - trigger.Position).Magnitude < 8 and other.Stage9.Value ~= "" then
                    reached.Value, spent = "EndReached", true
                    task.delay(6, function() goldBlock.Value += 1 end)
                    task.delay(11, function()
                        char, hum, root = spawnChar(LP, 0)
                        spent = false
                    end)
                end
            end
        end)
        UI:setFlag("goldFarm", true)
        run(80)
        check("two whole runs pay", gold.Value >= 278 and goldBlock.Value >= 7, gold.Value .. " gold, " .. goldBlock.Value .. " blocks")
        check("never seen outside the walls", wrong == 0, wrong)
        UI:setFlag("goldFarm", false)
        run(1)
        check("goes home afterwards", math.abs(root.Position.Z + 345.5) < 150, tostring(root.Position.Z))
        alive = false
        run(3)
    elseif PART == 5 then
        local function press(title, text) -- the button with this text in the row with this title
            for _, obj in ipairs(UI.ScreenGui:GetDescendants()) do
                if obj:IsA("TextLabel") and obj.Text == title then
                    local row = obj.Parent
                    for _ = 1, 3 do
                        for _, b in ipairs(row and row:GetDescendants() or {}) do
                            if b:IsA("TextButton") and b.Text == text then b.Activated:Fire() return true end
                        end
                        row = row and row.Parent
                    end
                end
            end
            return false
        end
        local function near(part) return (root.Position - part.Position).Magnitude < 8 end
        local alive = true
        task.spawn(function()
            while alive do
                task.wait(0.1)
                if near(secret) and not forest:FindFirstChild("TheWizardRoom") then openRoom() end
                local prize = forest:FindFirstChild("PlushieRewardPart", true)
                if prize and near(prize) then taken += 1 end
                for _, chest in ipairs(river:GetDescendants()) do
                    if chest.Name == "ChestPart" and near(chest) then presses += 1 end
                end
            end
        end)
        check("Do It can be pressed", press("Wizard Room", "Do It"))
        run(30)
        check("the five right books open the door", solvedGems == 5 and bad == 0, solvedGems .. " gems, " .. bad .. " wrong")
        check("the plushie is touched", taken > 5, taken)
        check("goes home after the wizard room", math.abs(root.Position.Z + 345.5) < 150, tostring(root.Position.Z))
        UI:setFlag("eggGrab", true)
        run(3)
        local home = root.Position
        local tribe = make("Model", "TribeStage", river)
        local hut = make("Part", "PPart", make("Model", "Hut2", tribe), { CFrame = CFrame.new(-154, 47, 7162) })
        make("BindableEvent", "BreakEvent", hut)
        make("TouchTransmitter", "TouchInterest", make("Part", "ChestPart", make("Model", "TreasureSmall", tribe), { CFrame = CFrame.new(0, 20, 7143) }))
        run(8)
        check("an open chest is touched", presses > 5, presses)
        check("and it comes back", (root.Position - home).Magnitude < 5, tostring(root.Position))
        local was = presses
        run(8)
        check("only once", presses == was, presses - was)
        UI:setFlag("eggGrab", false)
        press("Locked Hut", "Go")
        run(0.5)
        check("Go brings you to the wall that breaks", (root.Position - hut.Position).Magnitude < 40, tostring(root.Position))
        UI:setFlag("fly", false)
        alive = false
        run(1)
    else
        make("Part", "PPart", make("Model", "Mine", folder), { CFrame = CFrame.new(500, 0, 0) })
        local function press(name) -- the button with this text
            for _, obj in ipairs(UI.ScreenGui:GetDescendants()) do
                if obj:IsA("TextButton") and obj.Text == name then obj.Activated:Fire() return true end
            end
            return false
        end
        for _, name in ipairs(({
            [2] = { "Castle", "Pyramid", "House", "Rocket", "Pirate Ship", "Ferris Wheel", "Rainbow Helix" },
            [3] = { "Spiral Staircase", "Heart", "Eiffel Tower", "Windmill", "Lighthouse", "Christmas Tree", "Snowman" },
            [4] = { "Robot", "Race Car", "Airplane", "Dragon", "Treehouse", "Your Text" },
            [6] = { "Cathedral", "Modern Villa", "Pagoda Temple", "Colosseum" },
            [7] = { "Clock Tower", "Neon City", "Steam Train", "Battleship", "Roller Coaster", "Carousel" },
        })[PART]) do
            UI:setFlag("design", name)
            run(0.2)
            local before = placed
            check("Build can be pressed", press("Build"))
            local same, was = 0, -1 -- until nothing was added for 4 seconds
            while same < 4 do
                run(1)
                local now = #folder:GetChildren()
                same, was = now == was and same + 1 or 0, now
            end
            local count, low = #folder:GetChildren() - 1, 1e9
            for _, model in ipairs(folder:GetChildren()) do
                if model.Name == "PlasticBlock" then low = math.min(low, model.PPart.Position.Y) end
            end
            check(name .. " is built", count >= 15 and count <= placed - before, ("%d parts of %d requests"):format(count, placed - before))
            check(name .. " stands on the ground", low > -13 and low < -5, low)
            check(name .. " costs less than 5,000", used.Value < 5000, used.Value)
            print("     " .. name, count .. " parts", math.ceil(used.Value) .. " blocks")
            press("Remove")
            run(8)
            check(name .. " is removed, your own block stays", #folder:GetChildren() == 1 and folder:GetChildren()[1].Name == "Mine", #folder:GetChildren())
            used.Value = 0
        end
        check("the tool was in the hand every time", wrong == 0, wrong)
        check("everything is painted", painted > 300, painted)
        local before = placed
        UI:setFlag("buildSide", 100)
        UI:setFlag("design", "Castle")
        press("Build")
        run(2)
        check("does not build past the edge of the plot", placed == before, placed - before)
        UI:setFlag("buildSide", 0)
        plastic.Value = 50
        press("Build")
        run(2)
        check("does not start without enough blocks", placed == before, placed - before)
        press("Redeem")
        run(22)
        check("tries the codes", tried == 6 and gold.Value == 105, tried)
    end
end
