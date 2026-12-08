-- 方形环路传送带：服务端清除固定输送，客户端仅在玩家行走时提供定向加速。
local FX = _G.FX
local FXLoader = FX.Loader
local Service = {}

--- 在玩家进入前清除承载面固定推力，并同步当前地图是否有环路传送带。
function Service.Init()
    local conveyor = FXLoader:FindFromWorkspace("Decorations.SquareConveyor")
    workspace:SetAttribute("SquareConveyorAvailable", conveyor ~= nil)
    if not conveyor then
        return
    end
    local decks = FXLoader:Here(conveyor, "Decks")
    for index = 1, 8 do
        local deck = FXLoader:Here(decks, string.format("%02d", index))
        deck.AssemblyLinearVelocity = Vector3.zero
    end
end

return Service
