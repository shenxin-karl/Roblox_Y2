-- 武器图鉴与槽位悬浮牌共用的展示品质，不参与锻造或结算。
local WeaponRarity = {}
local common = {Name = "Common", Top = Color3.fromHex("B5C9E9"), Bottom = Color3.fromHex("59698D")}
local uncommon = {Name = "Uncommon", Top = Color3.fromHex("56F36B"), Bottom = Color3.fromHex("168536")}
local stages = {
    {Name = "Rare", Top = Color3.fromHex("39CAFF"), Bottom = Color3.fromHex("1251D9")},
    {Name = "Epic", Top = Color3.fromHex("D276FF"), Bottom = Color3.fromHex("7129CE")},
    {Name = "Legendary", Top = Color3.fromHex("FFD85C"), Bottom = Color3.fromHex("EF780A")},
    {Name = "Mythic", Top = Color3.fromHex("FF7272"), Bottom = Color3.fromHex("C51643")},
}

--- 按首次开放顺序定色，锻造等级提升后旧武器仍保留原品质。
--- @param quality number 武器配置中的品质序号。
--- @return table 品质英文名与从上到下的渐变颜色。
function WeaponRarity.Get(quality)
    if quality <= 2 then
        return common
    elseif quality <= 4 then
        return uncommon
    end
    return stages[(quality - 5) % #stages + 1]
end

return WeaponRarity
