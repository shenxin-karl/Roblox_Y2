-- 月榜显示层：在 PlayerGui 创建 SurfaceGui，场景榜板只作为显示面引用。
local FX, FC = _G.FX, _G.FC
local Text = FX.Text
local FXLoader = FX.Loader
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local GameUtility = FXLoader:RequireShared("Scripts.Game.Shared.GameUtility")
local RankingDataConfig = _G.Provider:GetRankingEnum()
local Component = FX.Class("CLeaderboardUICompClass", "FCUICompClass")
local ViewRangeEpsilon = 0.001

local TranslationTexts = Text.Define("MonthlyLeaderboard", {
    View = "E · View Leaderboard",
    Close = "Close · E",
    Income = "Monthly Income per Second",
    Playtime = "Monthly Playtime",
    Rank = "Rank",
    Player = "Player",
    Score = "Score",
    You = "You",
    IncomeValue = "${value}/s",
    Duration = "{days:int}d {hours:int}h {minutes:int}m",
    ShortDuration = "{minutes:int}m {seconds:int}s",
    Empty = "No rankings yet.",
    Unavailable = "Leaderboard unavailable.",
})
local Panels = {
    {Path = "BlockMeshs.Leaderboard01.橙木空白排行榜.空白深色面板", Title = TranslationTexts.Income,
        Color = Color3.fromRGB(255, 194, 46)},
    {Path = "BlockMeshs.Leaderboard02.橙木空白排行榜.空白深色面板", Title = TranslationTexts.Playtime,
        Color = Color3.fromRGB(110, 235, 245)},
}

--- 收益沿用项目的数值缩写；在线时长保留短会话的秒数。
--- @param kind number 榜单配置索引。
--- @param score number 原始榜单分数。
--- @return string 本地化后的显示值。
local function FormatScore(kind, score)
    if score == nil then
        return "—"
    end
    if RankingDataConfig[kind].Name == "IncomeRate" then
        return Text.Tr(TranslationTexts.IncomeValue, {value = GameUtility.NumberToText(score)})
    end
    if score < 3600 then
        return Text.Tr(TranslationTexts.ShortDuration, {minutes = math.floor(score / 60), seconds = score % 60})
    end
    return Text.Tr(TranslationTexts.Duration, {
        days = math.floor(score / 86400), hours = math.floor(score / 3600) % 24,
        minutes = math.floor(score / 60) % 60,
    })
end

--- 创建只归本组件所有的节点，先设置属性再加入父级。
--- @param className string Roblox 原生实例类型。
--- @param parent Instance 节点的父级。
--- @param properties table 需要设置的实例属性。
--- @return Instance 新建节点。
local function Create(className, parent, properties)
    local node = Instance.new(className)
    for key, value in pairs(properties) do
        node[key] = value
    end
    node.Parent = parent
    return node
end

--- 榜板文字由组件翻译，避免自动翻译玩家名和已本地化的文案。
--- @param parent Instance 文字所属节点。
--- @param position UDim2 文字在父级中的位置。
--- @param size UDim2 文字占用尺寸。
--- @param color Color3 文字颜色。
--- @param textSize number 最大字号。
--- @return TextLabel 新建文字节点。
local function Label(parent, position, size, color, textSize)
    local label = Create("TextLabel", parent, {
        AutoLocalize = false, Text = "", BackgroundTransparency = 1,
        Position = position, Size = size, Font = Enum.Font.FredokaOne,
        TextColor3 = color, TextScaled = true, TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Create("UITextSizeConstraint", label, {MinTextSize = 18, MaxTextSize = textSize})
    return label
end

--- 使用相同的列布局展示榜头、普通条目和固定个人行。
--- @param parent Instance 列表或榜板背景。
--- @param position UDim2 行位置。
--- @param order number 用于列表排序的行号。
--- @param background Color3 行背景。
--- @param color Color3 行文字颜色。
--- @return table 行容器和名次、玩家、分数列。
local function CreateRow(parent, position, order, background, color)
    local frame = Create("Frame", parent, {
        Position = position, Size = UDim2.new(1, 0, 0, 78), LayoutOrder = order,
        BackgroundColor3 = background, BorderSizePixel = 0,
    })
    return {
        Frame = frame,
        Rank = Label(frame, UDim2.fromScale(0.02, 0), UDim2.fromScale(0.15, 1), color, 36),
        Player = Label(frame, UDim2.fromScale(0.18, 0), UDim2.fromScale(0.45, 1), color, 38),
        Score = Label(frame, UDim2.fromScale(0.64, 0), UDim2.fromScale(0.34, 1), color, 36),
    }
end

--- 按安全区可用尺寸缩放两个按钮；手机保留至少 44 像素高度，电脑沿用设计尺寸。
function Component:RefreshViewControlsSize()
    local available = self._viewUI.AbsoluteSize
    local scale = math.clamp(math.min(available.X / 1280, available.Y / 720), 44 / 64, 1)
    for index, button in ipairs({self._viewButton, self._closeButton}) do
        button.Size = UDim2.new(0.32, 0, 0, 64 * scale)
        button:FindFirstChildOfClass("UISizeConstraint").MaxSize = Vector2.new(320 * scale, 64 * scale)
        button:FindFirstChildOfClass("UITextSizeConstraint").MaxTextSize = math.floor(28 * scale)
    end
end

--- 查看按钮位于右侧，退出按钮根据榜板投影选择右侧或底部。
--- 查看范围包含边界，按面板局部坐标判定时需容纳坐标转换的浮点误差。
function Component:BindCameraView()
    self._viewUI = Create("ScreenGui", self._playerGui, {
        Name = "LeaderboardViewControls", ResetOnSpawn = false, DisplayOrder = 30,
    })
    self._viewButton = Create("TextButton", self._viewUI, {
        Name = "View", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(0.92, 0.65),
        Size = UDim2.new(0.32, 0, 0, 64), BackgroundColor3 = Color3.fromRGB(255, 194, 46), BorderSizePixel = 0,
        TextColor3 = Color3.fromRGB(64, 38, 15), Font = Enum.Font.FredokaOne, TextSize = 28,
        AutoLocalize = false, Visible = false, TextScaled = true, Text = Text.Tr(TranslationTexts.View),
    })
    Create("UITextSizeConstraint", self._viewButton, {MinTextSize = 1, MaxTextSize = 28})
    Create("UISizeConstraint", self._viewButton, {MaxSize = Vector2.new(320, 64)})
    Create("UICorner", self._viewButton, {CornerRadius = UDim.new(0, 14)})
    Create("UIStroke", self._viewButton, {Color = Color3.fromRGB(255, 225, 139), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border})
    self:TrackConnection(self._viewButton.Activated:Connect(function()
        self:EnterView()
    end))
    self._closeButton = Create("TextButton", self._viewUI, {
        Name = "Close", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.9),
        Size = UDim2.new(0.32, 0, 0, 64), BackgroundColor3 = Color3.fromRGB(255, 194, 46), BorderSizePixel = 0,
        TextColor3 = Color3.fromRGB(64, 38, 15), Font = Enum.Font.FredokaOne, TextSize = 28,
        AutoLocalize = false, Visible = false, Modal = true, TextScaled = true, Text = Text.Tr(TranslationTexts.Close),
    })
    Create("UITextSizeConstraint", self._closeButton, {MinTextSize = 1, MaxTextSize = 28})
    Create("UISizeConstraint", self._closeButton, {MaxSize = Vector2.new(320, 64)})
    Create("UICorner", self._closeButton, {CornerRadius = UDim.new(0, 14)})
    Create("UIStroke", self._closeButton, {Color = Color3.fromRGB(255, 225, 139), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border})
    self:RefreshViewControlsSize()
    self:TrackConnection(self._viewUI:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        self:RefreshViewControlsSize()
    end))
    self:TrackConnection(self._closeButton.Activated:Connect(function()
        self:ExitView()
    end))
    self:TrackConnection(UserInputService.InputBegan:Connect(function(input, processed)
        if processed or input.KeyCode ~= Enum.KeyCode.E then
            return
        end
        if self._cameraState then
            self:ExitView()
        else
            self:EnterView()
        end
    end))
    local elapsed = 0
    self:TrackConnection(RunService.Heartbeat:Connect(function(deltaTime)
        elapsed += deltaTime
        if elapsed < 0.1 then
            return
        end
        elapsed = 0
        local character = self:GetPlayerCharacter()
        local root = character and FXLoader:Find(character, "HumanoidRootPart")
        local humanoid = character and character:FindFirstChildOfClass("Humanoid")
        local activeNear = false
        self._nearBoard = nil
        local nearestDistance = math.huge
        for index, board in pairs(self._boards) do
            local panel = board.Panel
            local near = false
            if root and humanoid and humanoid.Health > 0 and panel:IsDescendantOf(workspace) then
                local point = panel.CFrame:PointToObjectSpace(root.Position)
                local bottom = -panel.Size.Y / 2
                near = math.abs(point.X) <= panel.Size.X / 2 + 3 + ViewRangeEpsilon
                    and math.abs(point.Y - bottom) <= 9 + ViewRangeEpsilon
                    and point.Z >= -ViewRangeEpsilon
                    and point.Z <= 14 + ViewRangeEpsilon
            end
            if near then
                local distance = (root.Position - panel.Position).Magnitude
                if distance < nearestDistance then
                    nearestDistance = distance
                    self._nearBoard = board
                end
            end
            if panel == self._panel then
                activeNear = near
            end
        end
        if self._cameraState and (not activeNear or workspace.CurrentCamera ~= self._cameraState.Camera) then
            self:ExitView()
        end
        self._viewButton.Visible = self._nearBoard ~= nil and not self._cameraState
    end))
end

--- 仅在本地隐藏角色及装备特效，并监听查看期间新增或移出的装备。
function Component:HideCharacterForView()
    local character = self:GetPlayerCharacter()
    self._characterVisuals = {}
    if not character then
        return
    end
    --- 保存节点原有显示状态；透明度控制器或特效刷新不能重新显示遮挡物。
    --- @param node Instance 当前角色的后代节点。
    local function HideNode(node)
        if self._characterVisuals[node] then
            return
        end
        local property, hiddenValue
        if node:IsA("BasePart") then
            property, hiddenValue = "LocalTransparencyModifier", 1
        elseif node:IsA("Decal") then
            property, hiddenValue = "Transparency", 1
        elseif node:IsA("ParticleEmitter") or node:IsA("Trail") or node:IsA("Beam")
            or node:IsA("BillboardGui") or node:IsA("SurfaceGui") or node:IsA("Highlight")
            or node:IsA("Light") or node:IsA("Fire") or node:IsA("Smoke") or node:IsA("Sparkles") then
            property, hiddenValue = "Enabled", false
        else
            return
        end
        local visual = {Property = property, Value = node[property]}
        self._characterVisuals[node] = visual
        node[property] = hiddenValue
        visual.Connection = node:GetPropertyChangedSignal(property):Connect(function()
            if node[property] ~= hiddenValue then
                node[property] = hiddenValue
            end
        end)
        if node:IsA("ParticleEmitter") or node:IsA("Trail") then
            node:Clear()
        end
    end
    self._characterAddedConnection = character.DescendantAdded:Connect(HideNode)
    self._characterRemovingConnection = character.DescendantRemoving:Connect(function(node)
        self:RestoreCharacterVisual(node)
    end)
    for index, node in ipairs(character:GetDescendants()) do
        HideNode(node)
    end
end

--- 退出查看或装备离开角色时，释放强制隐藏监听并恢复该节点原有显示状态。
--- @param node Instance 曾由本组件临时隐藏的角色节点。
function Component:RestoreCharacterVisual(node)
    local visual = self._characterVisuals[node]
    if not visual then
        return
    end
    visual.Connection:Disconnect()
    self._characterVisuals[node] = nil
    node[visual.Property] = visual.Value
end

--- 隐藏主界面、本人角色和原生背包，仅保留退出按钮；以显示面正面为镜头轴居中取景。
function Component:EnterView()
    if self._cameraState or not self._nearBoard then
        return
    end
    local camera = workspace.CurrentCamera
    if not camera then
        return
    end
    local mainUI = self:GetPlayerObject():RequireComponent("CMainUIComp")
    self._panel = self._nearBoard.Panel
    self._cameraState = {
        Camera = camera, Type = camera.CameraType, Subject = camera.CameraSubject,
        CFrame = camera.CFrame, Focus = camera.Focus,
        MainUIVisible = mainUI:GetRootNode().Visible,
        BackpackEnabled = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack),
    }
    self:GetPlayerObject():RequireComponent("FCCommonUIComp"):HideTooltips()
    mainUI:Hide()
    StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
    self:HideCharacterForView()
    camera.CameraType = Enum.CameraType.Scriptable
    self._viewButton.Visible = false
    self._closeButton.Visible = true
    -- 仅阻止角色移动与跳跃，保留鼠标和触屏滚动、点击。
    ContextActionService:BindActionAtPriority("LeaderboardViewMovement", function()
        return Enum.ContextActionResult.Sink
    end, false, 3000, table.unpack(Enum.PlayerActions:GetEnumItems()))
    self._cameraConnection = RunService.RenderStepped:Connect(function(deltaTime)
        local panel = self._panel
        local viewport = camera.ViewportSize
        local available = self._viewUI.AbsoluteSize
        local button = self._closeButton.AbsoluteSize
        local margin = 12
        local boardWidth = viewport.Y * panel.Size.X / panel.Size.Y
        local height = viewport.Y
        if boardWidth + 2 * (button.X + 2 * margin) <= available.X then
            self._closeButton.Position = UDim2.new(1, -margin - button.X / 2, 0.65, 0)
        else
            self._closeButton.Position = UDim2.new(0.5, 0, 1, -margin - button.Y / 2)
            -- 镜头保持居中，底部为按钮留出整行，顶部留出对称空间。
            height = math.max(1, viewport.Y - 2 * (button.Y + 2 * margin))
        end
        local worldPerPixel = math.max(panel.Size.Y / height, panel.Size.X / math.max(1, available.X))
        local distance = worldPerPixel * viewport.Y / (2 * math.tan(math.rad(camera.FieldOfView / 2))) * 1.08
        local target = panel.CFrame:PointToWorldSpace(Vector3.new(0, 0, panel.Size.Z / 2))
        local position = target + panel.CFrame.ZVector * distance
        local frame = CFrame.lookAt(position, target, panel.CFrame.UpVector)
        camera.CFrame = camera.CFrame:Lerp(frame, 1 - math.exp(-12 * deltaTime))
        camera.Focus = CFrame.new(target)
    end)
end

--- 手动退出、离远、死亡或组件销毁时恢复原有主界面、背包和镜头，解除移动限制。
function Component:ExitView()
    local state = self._cameraState
    if not state then
        return
    end
    self._cameraState = nil
    if self._characterAddedConnection then
        self._characterAddedConnection:Disconnect()
        self._characterRemovingConnection:Disconnect()
        self._characterAddedConnection = nil
        self._characterRemovingConnection = nil
    end
    for node, visual in pairs(self._characterVisuals) do
        self:RestoreCharacterVisual(node)
    end
    self._characterVisuals = nil
    self._cameraConnection:Disconnect()
    self._cameraConnection = nil
    ContextActionService:UnbindAction("LeaderboardViewMovement")
    state.Camera.CFrame = state.CFrame
    state.Camera.Focus = state.Focus
    state.Camera.CameraSubject = state.Subject
    state.Camera.CameraType = state.Type
    self._closeButton.Visible = false
    if state.MainUIVisible then
        self:GetPlayerObject():RequireComponent("CMainUIComp"):Show()
    end
    StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, state.BackpackEnabled)
end

--- 两块板共用一份布局；挂在 PlayerGui 才能让场景榜板上的列表接收输入。
--- @param kind number 榜单配置索引。
--- @param panel BasePart 已复制到客户端的场景显示面。
--- @return table 展示节点和榜单缓存。
function Component:CreateBoard(kind, panel)
    local style = Panels[kind]
    local gui = Create("SurfaceGui", self._playerGui, {
        Name = RankingDataConfig[kind].Name, Adornee = panel, Face = Enum.NormalId.Back,
        SizingMode = Enum.SurfaceGuiSizingMode.FixedSize, CanvasSize = Vector2.new(720, 912),
        LightInfluence = 0, MaxDistance = 180, ZOffset = 0.02, Active = true, ResetOnSpawn = false,
    })
    local root = Create("Frame", gui, {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(39, 27, 27), BorderSizePixel = 0,
    })
    local body = Create("Frame", root, {
        BackgroundTransparency = 1, Position = UDim2.fromScale(0.04, 0), Size = UDim2.fromScale(0.92, 1),
    })
    local list = Create("ScrollingFrame", body, {
        Position = UDim2.fromOffset(0, 174), Size = UDim2.new(1, 0, 0, 620),
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y, ScrollBarThickness = 10,
        VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar, Active = true,
        BackgroundTransparency = 1, BorderSizePixel = 0,
    })
    Create("UIListLayout", list, {SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4)})
    return {
        Gui = gui, Panel = panel, List = list, Rows = {}, NextRefresh = 0,
        Title = Label(body, UDim2.fromOffset(0, 10), UDim2.new(1, 0, 0, 76), style.Color, 54),
        Status = Label(body, UDim2.fromOffset(0, 174), UDim2.new(1, 0, 0, 78), style.Color, 34),
        Header = CreateRow(body, UDim2.fromOffset(0, 90), 0, Color3.fromRGB(68, 45, 38), style.Color),
        Personal = CreateRow(body, UDim2.fromOffset(0, 810), 0, style.Color, Color3.fromRGB(43, 28, 18)),
    }
end

--- 根据真实榜单刷新现有行；复用行节点，刷新时保留玩家的滚动位置。
--- @param kind number 榜单配置索引。
--- @param board table 本地榜板节点和缓存。
function Component:Render(kind, board)
    local data = board.Data
    local rows = data and data.itemData or {}
    local status = if data then TranslationTexts.Empty elseif board.Requested then TranslationTexts.Unavailable else nil
    board.Title.Text = Text.Tr(Panels[kind].Title)
    board.Header.Rank.Text = Text.Tr(TranslationTexts.Rank)
    board.Header.Player.Text = Text.Tr(TranslationTexts.Player)
    board.Header.Score.Text = Text.Tr(TranslationTexts.Score)
    board.Status.Visible = #rows == 0 and status ~= nil
    board.Status.Text = if status then Text.Tr(status) else ""
    board.Personal.Rank.Text = data and data.myNo and tostring(data.myNo) or "—"
    board.Personal.Player.Text = Text.Tr(TranslationTexts.You)
    board.Personal.Score.Text = FormatScore(kind, data and data.myScore)

    for index, entry in ipairs(rows) do
        local row = board.Rows[index]
        if not row then
            local color = index % 2 == 0 and Color3.fromRGB(48, 33, 31) or Color3.fromRGB(59, 41, 37)
            row = CreateRow(board.List, UDim2.new(), index, color, Panels[kind].Color)
            board.Rows[index] = row
        end
        row.Frame.Visible = true
        row.Rank.Text = tostring(entry.rankNo)
        row.Player.Text = entry.playerName
        row.Score.Text = FormatScore(kind, entry.rankScore)
    end
    for index = #rows + 1, #board.Rows do
        board.Rows[index].Frame.Visible = false
    end
end

--- @return string 玩家内的榜板组件名。
function Component:GetCompName()
    return "CLeaderboardUIComp"
end

--- 榜板可能随场景流送进出；只为当前存在的面板挂载界面及定时拉取全服榜。
function Component:OnReady()
    self._playerGui = FXLoader:Here(self:GetPlayerNode(), "PlayerGui", math.huge)
    self._boards = {}
    self:BindCameraView()
    self:TrackConnection(FC.Localization.Changed:Connect(function()
        self._viewButton.Text = Text.Tr(TranslationTexts.View)
        self._closeButton.Text = Text.Tr(TranslationTexts.Close)
        for kind, board in pairs(self._boards) do
            self:Render(kind, board)
        end
    end))
    self._refreshTask = task.defer(function()
        while true do
            for kind, style in ipairs(Panels) do
                local panel = FXLoader:Find(workspace, style.Path)
                local board = self._boards[kind]
                if board and board.Panel ~= panel then
                    board.Gui:Destroy()
                    self._boards[kind], board = nil, nil
                end
                if panel and not board then
                    board = self:CreateBoard(kind, panel)
                    self._boards[kind] = board
                    self:Render(kind, board)
                end
                if board and os.clock() >= board.NextRefresh then
                    local ok, result = pcall(FX.Network.InvokeServer, FX.Network,
                        "C2S_RankingData", 2, kind, 1, RankingDataConfig[kind].MaxCount)
                    board.Data = ok and result or nil
                    board.Requested = true
                    board.NextRefresh = os.clock() + (board.Data and 30 or 5)
                    self:Render(kind, board)
                end
            end
            task.wait(2)
        end
    end)
end

--- 销毁本组件创建的界面并解除监听，不改动地图模型。
function Component:Dtor()
    self:ExitView()
    if self._viewUI then
        self._viewUI:Destroy()
    end
    if self._refreshTask then
        task.cancel(self._refreshTask)
    end
    for index, board in pairs(self._boards or {}) do
        board.Gui:Destroy()
    end
    Component.Super.Dtor(self)
end

return Component
