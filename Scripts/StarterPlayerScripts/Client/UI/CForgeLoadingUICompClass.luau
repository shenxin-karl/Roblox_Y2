local ContentProvider = game:GetService("ContentProvider")
local FX = _G.FX
FX.Loader:RequireFromParent(script, "Generated.CForgeLoadingView")
local Component = FX.Class("CForgeLoadingUICompClass", "CForgeLoadingView")
local WeaponCount = FX.Loader:RequireShared("Scripts.Game.Shared.ForgeSettings").StartupWeaponCount
local TotalSteps = WeaponCount + 2 -- 客户端组件、服务端同步和每把武器各占一步。

--- 加载页早于玩家对象创建，保留到启动任务全部结束。
function Component:Ctor()
    Component.Super.Ctor(self, nil)
    self._completed = 0
    self.State = { Progress = 0 }
end

--- 只统计已结束的任务，跳过界面不取消后台加载。
function Component:_CompleteStep()
    self._completed += 1
    self.State.Progress = self._completed / TotalSteps
    if self._showing then
        self:RefreshUI()
    end
    if self._completed == TotalSteps then
        self:ClosePage()
        self:Dtor()
    end
end

--- 先绑定跳过按钮并启动动画，图片在后台加载，不阻塞武器请求。
function Component:OpenDuringStartup()
    Component.Super.OnReady(self)
    if not self._dismissed then
        self:BindUIData()
        self:Show()
        self:StartForgeLoop()
        self._showing = true
        local root = self:GetRootNode()
        task.spawn(function()
            local ok, err = pcall(ContentProvider.PreloadAsync, ContentProvider, { root })
            if not ok then
                warn("[ForgeLoadingUI] 图片预加载异常，继续按需加载", err)
            end
        end)
        game:GetService("RunService").Heartbeat:Wait()
    end
    local effects = FX.Loader:Require(script.Parent.Parent, "Player.CForgeEffects")
    --- 每个品质的请求结束时只计一次进度。
    local function onWeaponLoaded()
        self:_CompleteStep()
    end
    for quality = 1, WeaponCount do
        effects.PreloadWeapon(quality, onWeaponLoaded)
    end
end

--- 客户端组件初始化完成。
function Component:OnComponentsLoaded()
    self:_CompleteStep()
end

--- 收起页面并停止演出，后台加载仍由启动入口推进。
function Component:ClosePage()
    self._dismissed = true
    if self._showing then
        self._showing = false
        self:StopForgeLoop()
        self:Hide()
    end
end

--- 响应加载页按钮，保留组件直到后台任务结束。
--- @param action string 界面发出的动作。
--- @param payload table 跳过动作无附加参数。
function Component:OnUIAction(action, payload)
    if action == "Skip" then
        self:ClosePage()
    end
end

--- 服务端同步完成后仍需等待武器加载结束。
function Component:OnServerReady()
    self:_CompleteStep()
end

return Component
