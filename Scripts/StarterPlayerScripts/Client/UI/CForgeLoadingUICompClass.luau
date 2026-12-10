local FX = _G.FX
FX.Loader:RequireFromParent(script, "Generated.CForgeLoadingView")
local Component = FX.Class("CForgeLoadingUICompClass", "CForgeLoadingView")

--- 加载页早于玩家对象创建，由启动入口持有至握手结束。
function Component:Ctor()
    Component.Super.Ctor(self, nil)
    self.State = { Progress = 1 / 3 }
end

--- 独立等待界面复制，不阻塞客户端组件初始化或服务端握手。
function Component:OpenDuringStartup()
    if self._finished or self._dismissed then
        return
    end
    Component.Super.OnReady(self)
    if self._finished or self._dismissed then
        return
    end
    self:BindUIData()
    self:Show()
    self:StartForgeLoop()
    self._showing = true
end

--- 框架与玩家组件均已初始化，最后一个阶段是服务端初始同步。
function Component:OnComponentsLoaded()
    self.State.Progress = 2 / 3
    if self._showing then
        self:RefreshUI()
    end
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

--- 响应加载页按钮，保留组件直到真实握手完成。
--- @param action string 界面发出的动作。
--- @param payload table 跳过动作无附加参数。
function Component:OnUIAction(action, payload)
    if action == "Skip" then
        self:ClosePage()
    end
end

--- 服务端初始同步完成后释放组件，并阻止晚到的加载页弹出。
function Component:Finish()
    self._finished = true
    self:ClosePage()
    self:Dtor()
end

return Component
