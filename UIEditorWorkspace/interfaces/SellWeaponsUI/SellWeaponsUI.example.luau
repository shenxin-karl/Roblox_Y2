local FX = _G.FX
local CSellWeaponsPreview = FX.Class("CSellWeaponsPreview", "CSellWeaponsView")

-- 仅在编辑器提供样例库存。
-- @param owner table 模拟宿主
function CSellWeaponsPreview:Ctor(owner)
    CSellWeaponsPreview.Super.Ctor(self, owner)
    self.State = { items = {
        {
            id = "s0", name = "Steel Blade", level = 24, rarity = "Epic",
            mutation = "Frost", color = Color3.fromRGB(174, 83, 255),
            icon = "rbxassetid://116034100288426", value = 4800, price = "$4,800",
        },
        {
            id = "s1", name = "Longsword", level = 16, rarity = "Rare",
            mutation = "Gold", color = Color3.fromRGB(48, 154, 255),
            icon = "rbxassetid://114045323972770", value = 2200, price = "$2,200",
        },
        {
            id = "s2", name = "Iron Sword", level = 12, rarity = "Uncommon",
            mutation = "Silver", color = Color3.fromRGB(61, 210, 110),
            icon = "rbxassetid://72237625079956", value = 950, price = "$950",
        },
        {
            id = "s3", name = "Steel Blade", level = 10, rarity = "Rare",
            mutation = "Storm", color = Color3.fromRGB(48, 154, 255),
            icon = "rbxassetid://116034100288426", value = 720, price = "$720",
        },
        {
            id = "s4", name = "Longsword", level = 8, rarity = "Rare",
            mutation = "Toxic", color = Color3.fromRGB(48, 154, 255),
            icon = "rbxassetid://114045323972770", value = 540, price = "$540",
        },
        {
            id = "s5", name = "Iron Sword", level = 3, rarity = "Common",
            mutation = nil, color = Color3.fromRGB(142, 159, 182),
            icon = "rbxassetid://72237625079956", value = 110, price = "$110",
        },
    }, total = "$9,320" }
end

-- 初始化预览。
function CSellWeaponsPreview:OnReady()
    CSellWeaponsPreview.Super.OnReady(self)
    self:BindUIData()
    self:Show()
end

-- 按 ID 更新预览，不进行真实交易。
-- @param action string 单卖或全部出售
-- @param payload table 武器实例
function CSellWeaponsPreview:OnUIAction(action, payload)
    local ids = action == "Sell" and { payload.id } or payload.ids
    local total = 0
    for index = #self.State.items, 1, -1 do
        local item = self.State.items[index]
        if table.find(ids, item.id) then
            table.remove(self.State.items, index)
        else
            total += item.value
        end
    end
    self.State.total = "$" .. tostring(total)
    self:RefreshUI()
end

return CSellWeaponsPreview