local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local RemotesFolder = ReplicatedStorage:WaitForChild("RemotesFolder")
local AdminEvent = RemotesFolder:WaitForChild("AdminPanelRunCommand")
local CaptionEvent = RemotesFolder:WaitForChild("Caption")
local CurrentRooms = workspace:WaitForChild("CurrentRooms")

local replaceKey = Enum.KeyCode.R -- Manual failsafe: Replace stalled room
local skipKey = Enum.KeyCode.T    -- Manual failsafe: Skip room
local batteryInterval = 480       -- 480 seconds = 8 minutes per Battery Pack drop
local supplyInterval = 300        -- 300 seconds = 5 minutes per random item drop
local debounce = false

local randomItemPool = {
    "Flashlight",
    "Lighter",
    "Lockpick",
    "Vitamins",
    "BandagePack",
    "Bulklight",
    "Glowstick",
    "StarlightBottle",
    "Smoothie",
    "Shears",
    "Drive_EGG",
}

local function showCaption(text)
    if firesignal then
        firesignal(CaptionEvent.OnClientEvent, text, "normal")
    else
        print(text)
    end
end

local function getAllPlayersMap()
    local map = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        map[plr.Name] = plr.Name
    end
    return map
end

local function waitForNextRoom()
    local generated = false
    local waitConn = CurrentRooms.ChildAdded:Connect(function()
        generated = true
    end)

    local waitElapsed = 0
    while not generated and waitElapsed < 5 do
        waitElapsed += task.wait(0.1)
    end
    if waitConn then waitConn:Disconnect() end

    task.wait(0.5)
end

-- Wait until your character and starting room are fully loaded
if not LocalPlayer.Character then
    LocalPlayer.CharacterAdded:Wait()
end
while #CurrentRooms:GetChildren() == 0 do
    task.wait(0.1)
end
task.wait(1)

-- Step 1: Teleport to 1300
AdminEvent:FireServer(
    "SkipToRoomNumber",
    {
        SkipToRoom = "1300"
    }
)

CurrentRooms:WaitForChild("1300", 10)
task.wait(1)

-- Step 2: Fire LiveReplaceRoom to break past Z-50
AdminEvent:FireServer("LiveReplaceRoom", {})
waitForNextRoom()

-- Step 3: Fire SkipRoom twice to get out of the broken sealed elevator
AdminEvent:FireServer("SkipRoom", {})
waitForNextRoom()

AdminEvent:FireServer("SkipRoom", {})
waitForNextRoom()

-- Ignore all startup/elevator doors so the 2-door counter starts cleanly from 0
for _, room in ipairs(CurrentRooms:GetChildren()) do
    local door = room:FindFirstChild("Door")
    if door then
        door:SetAttribute("CountedDoor", true)
    end
end

-- Step 4: Give all players starting gear
AdminEvent:FireServer(
    "Give Items",
    {
        Players = getAllPlayersMap(),
        Items = {
            ObjectScanner = "ObjectScanner",
            Drive_Flashlight = "Drive_Flashlight",
            BatteryPack = "BatteryPack"
        }
    }
)

showCaption("Beyond The Archives active! Battery Pack every 8m | Random item every 5m.")

-- Step 5a: Give all players a Battery Pack every 8 minutes
task.spawn(function()
    while true do
        task.wait(batteryInterval)
        AdminEvent:FireServer(
            "Give Items",
            {
                Players = getAllPlayersMap(),
                Items = {
                    BatteryPack = "BatteryPack"
                }
            }
        )
        showCaption("Battery Resupply: Everyone received a Battery Pack!")
    end
end)

-- Step 5b: Give all players a random item every 5 minutes
task.spawn(function()
    while true do
        task.wait(supplyInterval)
        local chosenItem = randomItemPool[math.random(1, #randomItemPool)]
        AdminEvent:FireServer(
            "Give Items",
            {
                Players = getAllPlayersMap(),
                Items = {
                    [chosenItem] = chosenItem
                }
            }
        )
        showCaption("5-Minute Supply Drop: Everyone received " .. chosenItem .. "!")
    end
end)

-- Step 6: Only fire LiveReplaceRoom every 2 doors after startup
local doorsOpened = 0

task.spawn(function()
    while task.wait(0.2) do
        if debounce then continue end

        local triggered = false
        for _, room in ipairs(CurrentRooms:GetChildren()) do
            local door = room:FindFirstChild("Door")
            local canGo = door and door:FindFirstChild("CanGo")
            if canGo and canGo:IsA("BasePart") and not door:GetAttribute("CountedDoor") then
                for _, plr in ipairs(Players:GetPlayers()) do
                    local char = plr.Character
                    local root = char and char:FindFirstChild("HumanoidRootPart")
                    if root and (root.Position - canGo.Position).Magnitude < 7 then
                        door:SetAttribute("CountedDoor", true)
                        doorsOpened += 1
                        triggered = true

                        if doorsOpened % 2 == 0 then
                            debounce = true
                            task.wait(1)
                            AdminEvent:FireServer("LiveReplaceRoom", {})
                            waitForNextRoom()
                            task.wait(1)
                            debounce = false
                        end
                        break
                    end
                end
            end
            if triggered then break end
        end
    end
end)

-- Manual failsafe keybinds (R and T) for the host
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed or debounce then return end

    if input.KeyCode == replaceKey then
        debounce = true
        showCaption("Replacing stalled room...")
        AdminEvent:FireServer("LiveReplaceRoom", {})
        waitForNextRoom()
        debounce = false
    elseif input.KeyCode == skipKey then
        debounce = true
        showCaption("Skipping room...")
        AdminEvent:FireServer("SkipRoom", {})
        waitForNextRoom()
        debounce = false
    end
end)
