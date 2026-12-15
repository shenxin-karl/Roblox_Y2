-- 矿场摊位共用交互与本地提示，摊位以 Atomic 模式整体流入。
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local FX, FC = _G.FX, _G.FC
local Stall = {}
Stall.__index = Stall

--- 绑定本地玩家的摊位入口，离开流送范围后保留提示资格。
--- @param owner table 所属业务界面组件。
--- @param tag string 摊位交互点唯一标签。
--- @param caption table 交互按钮翻译定义。
--- @param open function 打开对应界面的回调。
--- @param closeOnRemoval boolean? 仅限必须在摊位操作的界面，流出时关闭。
--- @return table 由业务组件持有的摊位绑定。
function Stall.Bind(owner, tag, caption, open, closeOnRemoval)
    local self = setmetatable({ interactions = owner:RequireComponent("CInteractionUI") }, Stall)
    local function refreshText()
        if self.prompt then
            self.interactions:SetState(self.prompt, FX.Text.Tr(caption), true, true)
        end
    end
    --- 重新流入时读取新实例的初始位置，避免动画偏移累积。
    --- @param prompt ProximityPrompt 柜台上的交互点。
    local function attach(prompt)
        if self.prompt == prompt then
            return
        end
        local model = prompt.Parent.Parent
        self.prompt = prompt
        self.alert = model.Floor.StallSign.Alert
        self.rest = self.alert.Position
        self.motion = TweenService:Create(self.alert, TweenInfo.new(
            0.48, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true
        ), {Position = self.rest - UDim2.fromScale(0, 0.16)})
        self.interactions:Register(prompt, model.Name, prompt.Name, 1, Enum.KeyCode.E, open, Enum.KeyCode.ButtonX)
        refreshText()
        self:SetAlert(self.active == true)
    end
    owner:TrackConnection(CollectionService:GetInstanceAddedSignal(tag):Connect(attach))
    owner:TrackConnection(CollectionService:GetInstanceRemovedSignal(tag):Connect(function(prompt)
        if self.prompt == prompt then
            self:Detach()
            if closeOnRemoval then
                owner:Hide()
            end
        end
    end))
    owner:TrackConnection(FC.Localization.Changed:Connect(refreshText))
    for index, prompt in ipairs(CollectionService:GetTagged(tag)) do
        attach(prompt)
    end
    return self
end

--- 仅在可见期间循环轻跳，重复数据通知不重启动画。
--- @param active boolean 当前玩家是否满足提示条件。
function Stall:SetAlert(active)
    self.active = active
    if not self.alert or self.alert.Visible == active then
        return
    end
    self.alert.Visible = active
    if active then
        self.motion:Play()
    else
        self.motion:Cancel()
        self.alert.Position = self.rest
    end
end

--- 实例流出或组件销毁时解除交互并停止动画。
function Stall:Detach()
    if self.prompt then
        self.interactions:Unregister(self.prompt)
        self.motion:Destroy()
        self.alert.Visible = false
        self.alert.Position = self.rest
        self.prompt, self.alert, self.motion = nil, nil, nil
    end
end

return Stall
