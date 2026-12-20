local FX = _G.FX
local Preview = FX.Class("COreFusionPreview", "COreFusionView")
local ores = {
    { "Quartz", "rbxassetid://128956824179291" },
    { "Copper", "rbxassetid://114300429682466" },
    { "Iron", "rbxassetid://108582095576984" },
    { "Jade", "rbxassetid://123515923243912" },
    { "Azurite", "rbxassetid://78590289832107" },
    { "Amethyst", "rbxassetid://92958202288191" },
    { "Topaz", "rbxassetid://135104162778155" },
    { "Rose Quartz", "rbxassetid://123168706330099" },
}
local mutations = {
    { "Normal", nil, Color3.fromRGB(142, 149, 172) },
    { "Poison", "rbxassetid://82654871547747", Color3.fromRGB(147, 255, 99) },
    { "Inferno", "rbxassetid://135316051778860", Color3.fromRGB(255, 139, 70) },
    { "Frost", "rbxassetid://74291867447858", Color3.fromRGB(98, 230, 255) },
    { "Storm", "rbxassetid://100580763193644", Color3.fromRGB(255, 217, 80) },
    { "Rainbow", "rbxassetid://101455415103241", Color3.fromRGB(255, 142, 211) },
    { "Astral", "rbxassetid://111616851412146", Color3.fromRGB(189, 146, 255) },
    { "Eclipse", "rbxassetid://118182815368293", Color3.fromRGB(227, 174, 255) },
}

-- 仅供预览的矿石堆叠。
-- @param level number 等级
-- @param grade number 变异序号
-- @param count number 件数
-- @return table 模拟数据
local function makeOre(level, grade, count)
    local info = mutations[grade]
    return {
        id = level * 10 + grade,
        mutation = if grade == 1 then "No Mutation" else info[1],
        name = ores[level][1] .. " Ore",
        level = level,
        grade = grade,
        multiplier = ({1, 1.5, 2, 3, 5, 8, 15, 20})[grade],
        image = ores[level][2],
        badge = info[2],
        color = info[3],
        count = count,
        eligible = grade < #mutations,
    }
end

-- 准备可滚动背包。
function Preview:OnReady()
    self.Config = { cost = 3, output = 1 }
    Preview.Super.OnReady(self)
    self.State = { ores = {}, slots = {} }
    for group = 0, 2 do
        for level = 8, 1, -1 do
            local grade = if group == 0 then 1 else (level + group * 3) % 7 + 2
            table.insert(self.State.ores, makeOre(level, grade, 2 + (level + grade) % 7))
        end
    end
    self:BindUIData()
    self:Show()
end

-- 预览固定升一档，实际结果由服务端返回。
-- @param action string 界面动作
-- @param payload table 矿石或槽位标识
function Preview:OnUIAction(action, payload)
    local state = self.State
    if action == "Add" then
        state.slots[payload.slot] = payload.id
    elseif action == "Remove" then
        state.slots[payload.slot] = nil
    elseif action == "Fuse" then
        for i, ore in ipairs(state.ores) do
            if ore.id == payload.id then
                state.before = makeOre(ore.level, ore.grade, self.Config.cost)
                state.result = makeOre(ore.level, ore.grade + 1, self.Config.output)
                ore.count -= self.Config.cost
                if ore.count == 0 then
                    table.remove(state.ores, i)
                end
                break
            end
        end
        local found = false
        for _, ore in ipairs(state.ores) do
            if ore.id == state.result.id then
                ore.count += self.Config.output
                found = true
            end
        end
        if not found then
            table.insert(state.ores, 1, state.result)
        end
        state.slots = {}
    elseif action == "Continue" then
        state.before = nil
        state.result = nil
    elseif action == "Close" then
        state.slots = {}
        self:Hide()
        return
    end
    self:RefreshUI()
end

return Preview