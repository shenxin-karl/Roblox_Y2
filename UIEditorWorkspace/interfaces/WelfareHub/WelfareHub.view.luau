--[[
State 增加 groupClaimed、groupAmount。ClaimGroup 由业务处理。
福利中心统一接入契约（每日钻石 / 签到 / 在线 / 任务）

【一、公共约定与完整数据结构】
  Config、State 均为完整表，以下标为必填的字段无默认值。
  Status = "Locked" | "Claimable" | "Claimed"，分别为未满足 / 可领取 / 已领取。
  View 只展示业务提供的 status，不从进度或奖励数量推导真实资格。
  所有金额/时长均为原始数值，不传拼接后的数量文案；名称/提示为原文，
  View 内按 Text.TrSource 或 Text.Tr 查询。ID 不翻译。

【二、Config：完整配置】
  diamonds: table，必填。
    rewardId: string，必填；稳定每日钻石奖励业务 ID。
    loginAmount: number，必填；登录奖励钻石数量。
    passes: {Pass}，按展示顺序提供周卡，可为空，超过两张时横向滚动。
    上述数值仅用于说明卡，View 不据此计算可领数量或资格。
  groups: {Group}，必填有序连续数组；online/signin/task 各一组，kind 不重复。
    Group.kind: "online" | "signin" | "task"，必填；分组稳定标识。
    Group.page: string，必填；与 kind 固定对应
      online="OnlineBox"、signin="SignInBox"、task="TasksBox"。
    Group.columns: number，必填；正整数列数，task 使用 1。
    Group.gapX / Group.gapY: number，均必填；横/纵间距，单位逻辑像素。
    Group.items: {Item}，必填有序连续数组，可为空 {}。
      Item.id: string，必填；组内唯一稳定奖励/任务条目 ID。
      Item.reward: Reward，必填；不是条目自身的身份。
        Reward.type: string，必填；游戏奖励类型，由接入查询方法解释。
        Reward.id: string，必填；该 type 下的物品/货币配置 ID。
        Reward.amount: number，必填；原始奖励数量，单位由 type/id 决定；
          任务数量按整数显示，业务须提供与奖励规则一致的数量。
      online 项另必填 minutes: number，正数，在线门槛，单位分钟。
      signin 项另必填 day: number，正整数，第几天。
      task 项另必填 title: string，任务名称原文；
        target: number，目标值；单位由任务定义，<=0 显示空条与 —。
      featured: boolean，可选，省略 false；仅签到使用的双行大奖。
        true 时还必填 badge: string（标记原文）、color: {number, number, number}
        （RGB 三个分量，各 0..255）；当前布局只有一个大奖槽，至多一项。

【三、State：Render 的完整输入】
  diamonds: table，必填。
    amount: number，必填；服务端确认的本日��领钻石数，单位钻石。
    status: Status，必填；不由 amount 推导，0 不自动禁用 Claimable。
    error: string，可选，省略 nil；仅 Claimable 时显示，
      按钮为 Retry；Locked/Claimed 使用各自提示。
  onlineMinutes: number，必填；在线分钟数，允许小数分钟。
  signInDay: number，必填；当前签到天序号，单位天。
  entries: {[kind: string]: {[entryId: string]: Entry}}，必填两层字典。
    kind 对应 groups[].kind，entryId 对应同组 items[].id，
    不是 reward.id；所有配置分组及其条目必须有状态，不自动当作 Locked。
    Entry.status: Status，必填。
    Entry.current: number，task 必填；当前进度，与 Item.target 同单位。
    Entry.error: string，可选，省略 nil；Claimable 时按钮�� Retry，
      但列表条目不显示错误原文。
    Entry.label: string，可选，省略 nil；仅 Locked 时作为自定义按钮原文。
      不传时 task 显示 Locked、online 显示剩余 mm:ss、
      signin 按 day-signInDay 显示 Tomorrow / In N days / Locked。
  error/label 的空字符串在 Luau 中仍有效；要恢复默认行为应设 nil。
  空组须同时提供 items={} 与 entries[kind]={}；即使页面未打开也须有完整数据。
  没有全局 open/loading 字段；异步未就绪时延后 BindUIData/Show。

【四、最小完整数据（接入 Ctor 调用父构造之后）】
  self.Config = {
      diamonds = { rewardId = "daily_diamonds", loginAmount = 100,
          passes = {{name = "Pass A", amount = 50, remaining = 0, claimedToday = false},
                    {name = "Pass B", amount = 100, remaining = 0, claimedToday = false}} },
      groups = {
          { kind = "online", page = "OnlineBox", columns = 3,
            gapX = 16, gapY = 12, items = {} },
          { kind = "signin", page = "SignInBox", columns = 3,
            gapX = 9, gapY = 12, items = {} },
          { kind = "task", page = "TasksBox", columns = 1, gapX = 0, gapY = 9,
            items = { { id = "collect", title = "Collect Cash", target = 100,
                reward = { type = "Currency", id = "Gold", amount = 20 } } } },
      },
  }
  self.State = {
      diamonds = { amount = 100, status = "Claimable" },
      onlineMinutes = 0, signInDay = 1,
      entries = { online = {}, signin = {},
          task = { collect = { status = "Claimable", current = 100 } } },
  }

【初始化与刷新】
  游戏接入类继承 CWelfareView。
  接入 Ctor(owner) 先调用自身类的 Super.Ctor(self, owner)，再准备下例数据。
  接入 OnReady() 先调用自身类的 Super.OnReady(self)，再依次
  self:BindUIData()、self:Show()；父 OnReady 负责绑定节点，OnShow 会刷新。
  GetUIConfig() 默认返回 self.Config；GetUIState() 默认返回 self.State。
  RefreshUI() 调用 Render(GetUIState())，输入是完整快照，不合并增量，
  不自动补齐业务字段。可修改已有表或替换整表，但每次刷新须满足完整契约。
  后续先更新 Config/State，再 self:RefreshUI()；异步未就绪按本页规则处理。
  无需覆写 Render 或手动重复调用 OnReady；业务类覆写生命周期时须保留父调用。

【五、必需/可选覆写与动作】
  必需 GetRewardDisplay(reward: Reward) -> { name: string | TextDefinition, icon: string }。
    配置名称传原文，脚本声明的名称传 Text.Define 生成的 Key/Source 定义。
    icon 只能 "Coin" | "Gem" | "Egg"，表示设计图标类别，
    不是 Roblox 资源地址。例如 Currency/Gold -> { name="Cash", icon="Coin" }。
    游戏按 type/id 查询真实配置；查询缺失应明确报错，不返回上一奖励结果。
  可选 FormatReward(name: string | TextDefinition, amount: number) -> string。
    默认返回已翻译的 名称 ×数量，保留原始数量；覆写也须返回最终展示文本。
    Coin 使用独立钱图标与金额节点，任务另有数量节点，不全部由此方法控制。
  必需 OnUIAction(action: string, payload: table)，无返回值；默认报错。
    Claim -> { kind: "online" | "signin" | "task", rewardId: string }；
      rewardId 对应该组 Item.id，不是 Item.reward.id。
    ClaimDiamonds -> { rewardId: string }；对应 Config.diamonds.rewardId。
    没有 Close 或 SelectTab 动作；关闭直接 Hide，页签切换由 View 本地处理。
  必需 FormatNumber(value: number) -> string，全部数量统一经此格式化。
    游戏接入复用统一数量格式器，返回不带加号的显示数量；如 259、1.04K。
    Render 内调用，无父实现调用要求，不修改业务数值。
  GetRewardDisplay 可返回 image:string?，View 替换对应奖励图片节点，省略沿用设计占位。
  Config.allowUnavailableAction:boolean?，true 灰色未达标或已领取按钮仍允许点击解释原因。
  diamonds/Entry.errorText:string? 最终译文，优先于error原文。
    Pass.name:string 原文；amount:number 每日钻石；remaining:number 剩余领取天数；claimedToday:boolean 今日已领。
  Render / RenderButton / RenderDiamonds 继承，不能在接入层重复展示。
  父类默认 GetUIConfig/GetUIState 已可读取上述数据。
  点击时按业务 ID 发送请求。成功时展示服务端同步的领取状态与数值。
  收到失败结果时保留真实数值及资格，更新 error 并刷新。
  真实业务重新校验日期、资格及领取幂等，并执行发放/持久化。
  钻石状态跨打开/重建须保持当天真实结果；跨天由业务更新完整状态。

【六、页签、列表与计时】
  每次 Show 默认打开每日钻石。
  签到仅在 Show 时检查：非空组的全部配置项均 Claimed 才隐藏该页签；
  空组不算完成，不能只检查 signInDay 或最后一天状态。
  页签红点只读完整状态：存在配置项 Claimable 才显示；
  浏览不清红点，状态变化后 RefreshUI 更新。
  Templates 始终隐藏；分组首次访问时克隆，以 kind/Item.id 复用和清理。
  非当前分组不执行 SyncItems，配置增删在下次访问该分组时同步。
  运行期保持 groups 的 kind/page 及已存在条目的原型分档稳定：
  minutes/day 跨颜色档改变但 ID 不变时不会自动重建原型；featured 改变会重建。
  在线卡按 minutes <15 / <45 / <60 / >=60 分档；
  未解锁在线卡左上角显示剩余分秒，签到卡显示明天或剩余天数；
  可领取及已领取时恢复分钟门槛或日期，底部只保留领取状态提示。
  普通签到按 day <3 / <6 / >=6 分档，大签到使用独立双行原型。
  在线与签到奖励图标背后的放射光芒由 View 管理，24 秒匀速旋转一周；
  切页或关闭时暂停，重开继续，移除条目时释放，不改变领取状态。
  在线总进度取大于 onlineMinutes 的最小门槛，全部达成则用最大门槛；
  空组显示 No rewards；进度宽度截断，原始数据不变。
  无本地倒计时器，游戏须更新 onlineMinutes 并刷新，不能只初始化一次。

【七、资源边界】
  Coin 使用项目钞票图，Gem 使用设计钻石图，Egg 使用设计占位；
  GetRewardDisplay 返回 icon 类别不会加载真实道具图，返回额外图片字段也不消费。
  任务 EggIconBox.RewardIconImg、在线/签到 EggIconBox 的正式贴图
  尚无本 View 数据字段绑定；当前仍用原型占位，不承诺按 reward.id 自动替换。
  若需不同道具各自的图片，应另行实现明确图片绑定接口，不能仅填一个未读取字段。
  ScreenGui 实际名为 WelfareUI，现有类名 CWelfareView 不随文档目录改名。
  真实业务、资源权限及设备显示需在 Roblox 中另行验证。
]]
local FX = _G.FX
local Loader = FX.Loader
local Text = Loader:RequireShared("Scripts.Framework.Shared.Core.FXText")
local CWelfareView = FX.Class("CWelfareView", "CUIView")

local TranslationTexts = Text.Define("WelfareHub", {
    Minutes = "{minutes:int} min",
    Day = "Day {day:int}",
    TaskProgress = "{current:int} / {target:int}",
    Locked = "Locked",
    CheckedIn = "Checked In",
    Claimed = "Claimed",
    Retry = "Retry",
    CheckIn = "Check In",
    Claim = "Claim",
    ClaimAll = "Claim All ({count:int})",
    Tomorrow = "Tomorrow",
    DaysUntil = "In {days:int} days",
    Countdown = "{minutes}:{seconds}",
    Join = "Join Group & Claim",
    DiamondAmount = "×{amount} Diamonds",
    DiamondBonus = "+{amount} Diamonds",
    NoDiamonds = "No diamonds available today",
    DiamondsClaimed = "Today's diamonds claimed · Come back tomorrow",
    ReadyToClaim = "Ready to claim",
    DailyLogin = "Daily Login · Day {day:int}",
    NoRewards = "No rewards",
    AllMilestones = "All milestones reached!",
    OnlineProgress = "{current:int} / {target:int} min",
    NoOnlineRewards = "No online rewards available",
    NextReward = "Next reward in {time}",
    RewardAmount = "{name} ×{amount}",
    TaskQuantity = "x{amount}",
    MoneyAmount = "{amount}",
    DailyAmount = "+{value} Diamonds per day",
    PassTomorrow = "Next claim tomorrow",
    PassRemaining = "{days:int} claims left · {status}",
    PassInactive = "No weekly pass active.",
})

-- 暴露只读文案定义，供接入子类通过 self.BaseViewTranslationTexts 复用。
CWelfareView.BaseViewTranslationTexts = TranslationTexts

-- 局部条目只管理自身克隆与连接，不执行整屏适配。
local RewardRow = {}
RewardRow.__index = RewardRow

-- 绑定一个条目；点击时读取最新配置中的稳定业务 ID。
-- @param view table 所属页面
-- @param group table 分组配置
-- @param root Instance 页面创建的克隆节点
-- @return table 条目展示对象
function RewardRow.Attach(view, group, root)
    local row = setmetatable({ View = view, Kind = group.kind, Root = root }, RewardRow)
    if group.kind == "online" or group.kind == "signin" then
        row.Glow = Loader:Here(root, "RewardGlowBox")
        -- 原生游戏负责播放局部动画；没有引擎服务的制作环境保留设计静态效果。
        if game then
            row.GlowTween = game:GetService("TweenService"):Create(
                row.Glow,
                TweenInfo.new(24, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1),
                { Rotation = 360 }
            )
        end
    end
    row.Button = Loader:Here(root, "ClaimBtn")
    row.Connection = row.Button.Activated:Connect(function()
        view:EmitUIAction("Claim", { kind = row.Kind, rewardId = row.Config.id })
    end)
    return row
end

-- 仅在显隐状态变化时播放或暂停，避免定时刷新重置旋转相位。
-- @param active boolean 页面已打开且当前正在显示本分组。
function RewardRow:SetGlowActive(active)
    if not self.GlowTween or self._glowActive == active then
        return
    end
    self._glowActive = active
    if active then
        self.GlowTween:Play()
    else
        self.GlowTween:Pause()
    end
end

-- 使用项目查询结果展示奖励，按业务状态控制按钮，不判断真实领取资格。
-- @param config table 当前条目配置
-- @param state table 当前条目状态
function RewardRow:Update(config, state)
    self.Config = config
    local root = self.Root
    local display = self.View:GetRewardDisplay(config.reward)
    local rewardText = self.View:FormatReward(display.name, config.reward.amount)
    local isMoney = display.icon == "Coin"
    local moneyBox = Loader:Here(root, "MoneyRewardBox")
    moneyBox.Visible = isMoney
    Loader:Here(moneyBox, "AmountTxt").Text = Text.Tr(TranslationTexts.MoneyAmount, {
        amount = self.View:FormatNumber(config.reward.amount),
    })
    local rewardLabel = Loader:Here(root, "RewardTxt")
    rewardLabel.Visible = not isMoney
    rewardLabel.Text = rewardText
    if self.Kind == "task" then
        Loader:Here(root, "QuantityTxt").Text = Text.Tr(TranslationTexts.TaskQuantity, {
            amount = self.View:FormatNumber(config.reward.amount),
        })
        Loader:Here(root, "GemIconBox").Visible = display.icon == "Gem"
        Loader:Here(root, "EggIconBox").Visible = display.icon == "Egg"
        Loader:Here(root, "TaskNameTxt").Text = Text.TrSource(config.title)
        local bar = Loader:Here(root, "ProgressBarImg")
        local target = config.target
        local ratio = 0
        if target > 0 then
            ratio = math.clamp(state.current / target, 0, 1)
        end
        Loader:Here(bar, "ProgressFillImg").Size = UDim2.fromScale(ratio, 1)
        local progressTxt = Loader:Here(bar, "ProgressTxt")
        if target > 0 then
            progressTxt.Text = Text.Tr(TranslationTexts.TaskProgress, {
                current = state.current,
                target = target,
            })
        else
            progressTxt.Text = "—"
        end
    else
        local text
        if self.Kind == "online" then
            text = Text.Tr(TranslationTexts.Minutes, {
                minutes = config.minutes,
            })
        else
            text = Text.Tr(TranslationTexts.Day, {
                day = config.day,
            })
        end
        if state.status == "Locked" then
            if self.Kind == "online" then
                local seconds = math.max(0, math.ceil((config.minutes - self.View:GetUIState().onlineMinutes) * 60))
                text = Text.Tr(TranslationTexts.Countdown, {
                    minutes = string.format("%02d", math.floor(seconds / 60)),
                    seconds = string.format("%02d", seconds % 60),
                })
            elseif state.label then
                text = Text.TrSource(state.label)
            else
                local days = config.day - self.View:GetUIState().signInDay
                if days == 1 then
                    text = Text.Tr(TranslationTexts.Tomorrow)
                elseif days > 1 then
                    text = Text.Tr(TranslationTexts.DaysUntil, {
                        days = days,
                    })
                end
            end
        end
        local timeTxt = Loader:Here(root, self.Kind == "online" and "TimeTxt" or "DayTxt")
        timeTxt.Text = text
        assert(display.icon == "Coin" or display.icon == "Gem" or display.icon == "Egg", "Unsupported reward icon: " .. tostring(display.icon))
        for _, icon in ipairs({ "Coin", "Gem", "Egg" }) do
            Loader:Here(root, icon .. "IconBox").Visible = display.icon == icon and not isMoney
        end
    end
    local label = Text.Tr(TranslationTexts.Locked)
    if state.status == "Claimed" then
        if self.Kind == "signin" then
            label = Text.Tr(TranslationTexts.CheckedIn)
        else
            label = Text.Tr(TranslationTexts.Claimed)
        end
    elseif state.status == "Claimable" then
        if state.errorText or state.error then
            label = Text.Tr(TranslationTexts.Retry)
        else
            label = Text.Tr(TranslationTexts.ReadyToClaim)
        end
    elseif state.status == "Locked" then
        if self.Kind == "online" or self.Kind == "signin" then
            label = ""
        elseif state.label then
            label = Text.TrSource(state.label)
        end
    else
        error("Unknown reward status: " .. tostring(state.status))
    end
    self.View:RenderButton(self.Button, label, state.status == "Claimable",
        self.View:GetUIConfig().allowUnavailableAction == true)
    if self.Kind == "online" or self.Kind == "signin" then
        Loader:Here(root, "StatusTxt").Text = label
    end
    if display.icon == "Gem" or display.icon == "Egg" then
        local box = Loader:Here(root, display.icon .. "IconBox")
        local image = Loader:Here(box, "RewardImage")
        image.Image = display.image or ""
        image.Visible = display.image ~= nil and display.image ~= ""
        Loader:Here(box, "RewardIconImg").Visible = not image.Visible
    end
    if self.Kind == "online" or self.Kind == "signin" then
        local claimed = state.status == "Claimed"
        local claimable = state.status == "Claimable"
        Loader:Here(root, "ClaimedTxt").Visible = claimed
        local isGrand = config.featured == true
        if self.Kind == "online" then
            isGrand = config.minutes >= 60
            Loader:Here(root, "BadgeTxt").Visible = isGrand and not claimed
        end
        local stroke = Loader:Here(root, "UIStroke")
        stroke.Color = Color3.fromRGB(15, 29, 36)
        stroke.Thickness = 2
        if isGrand then
            stroke.Color = Color3.fromRGB(255, 207, 101)
            stroke.Thickness = 3
        end
        if claimable then
            stroke.Color = Color3.fromRGB(145, 255, 90)
            stroke.Thickness = 3
        elseif claimed then
            self.Button.BackgroundColor3 = Color3.fromRGB(84, 100, 105)
            Loader:Here(self.Button, "BottomEdgeImg").BackgroundColor3 = Color3.fromRGB(36, 48, 54)
        else
            self.Button.BackgroundColor3 = Color3.fromRGB(63, 91, 112)
            Loader:Here(self.Button, "BottomEdgeImg").BackgroundColor3 = Color3.fromRGB(25, 46, 63)
        end
    end
end

-- 释放条目拥有的事件与克隆根；不删除页面设计模板。
function RewardRow:Destroy()
    if self.GlowTween then
        self.GlowTween:Cancel()
        self.GlowTween = nil
    end
    self.Connection:Disconnect()
    self.Root:Destroy()
end

-- 绑定设计节点；页签和关闭由展示层维护，不发送业务请求。
function CWelfareView:OnReady()
    self.Root = Loader:PlayerGui("WelfareUI")
    -- 仅关闭主动翻译的具体动态文本；原型克隆继承设置，静态节点保持自动本地化。
    self.Rows = {}
    self.PassList = Loader:Here(self.Root, "PopupPanelImg.DiamondsBox.PassList")
    self.PassBoxes = {Loader:Here(self.PassList, "PremiumBonusImg"), Loader:Here(self.PassList, "FriendsBonusImg")}
    self:TrackCleanup(function()
        for index = #self.PassBoxes, 3, -1 do
            self.PassBoxes[index]:Destroy()
        end
    end)
    -- 原生越界弹性只在 Roblox 中提供；三个奖励列表到边界即停止。
    if game then
        for index, pageName in ipairs({ "OnlineBox", "SignInBox", "TasksBox" }) do
            local container = Loader:Here(self.Root, "PopupPanelImg." .. pageName .. ".ItemsBox")
            container.ElasticBehavior = Enum.ElasticBehavior.Never
        end
    end
    self.ActiveTab = "diamonds"
    local tabs = { { "free", "FreeTabBtn" }, { "diamonds", "DiamondsTabBtn" }, { "signin", "SignInTabBtn" }, { "online", "OnlineTabBtn" }, { "task", "TasksTabBtn" } }
    for _, tab in ipairs(tabs) do
        self:TrackConnection(Loader:Here(self.Root, "TabsBox." .. tab[2]).Activated:Connect(function()
            self.ActiveTab = tab[1]
            self:RefreshUI()
        end))
    end
    self:TrackConnection(Loader:Here(self.Root, "PopupPanelImg.FreeBox.JoinGroupBtn").Activated:Connect(function()
        self:EmitUIAction("ClaimGroup", {})
    end))
    self:TrackConnection(Loader:Here(self.Root, "PopupPanelImg.DiamondsBox.ClaimBtn").Activated:Connect(function()
        -- 点击发送稳定奖励 ID，数量与资格由业务层确认。
        self:EmitUIAction("ClaimDiamonds", { rewardId = self:GetUIConfig().diamonds.rewardId })
    end))
    for _, pageName in ipairs({ "OnlineBox", "SignInBox" }) do
        self:TrackConnection(Loader:Here(self.Root, "PopupPanelImg." .. pageName .. ".PageClaimBtn").Activated:Connect(function()
            self:ClaimActiveRewards()
        end))
    end
    self:TrackConnection(Loader:Here(self.Root, "TitleBox.CloseSurfaceImg").Activated:Connect(function()
        self:Hide()
    end))
end

-- 打开时确定本次页签显隐；领取后的刷新保留当前页，下次打开才隐藏。
function CWelfareView:OnShow()
    self._glowVisible = true
    local state = self:GetUIState()
    local allSignInClaimed = false
    for _, group in ipairs(self:GetUIConfig().groups) do
        if group.kind == "signin" then
            allSignInClaimed = #group.items > 0
            for _, config in ipairs(group.items) do
                local entry = assert(state.entries.signin[config.id], "Missing sign-in state: " .. config.id)
                if entry.status ~= "Claimed" then
                    allSignInClaimed = false
                    break
                end
            end
        end
    end
    Loader:Here(self.Root, "TabsBox.SignInTabBtn").Visible = not allSignInClaimed
    self.ActiveTab = "diamonds"
    self:RefreshUI()
end

-- 关闭完成时暂停奖励光芒，克隆及旋转相位留给下次打开复用。
function CWelfareView:OnHide()
    self._glowVisible = false
    self:RefreshRewardGlows()
end

-- 分组条目缓存继续复用；隐藏页和关闭窗口不保留运行中的旋转动画。
function CWelfareView:RefreshRewardGlows()
    for kind, rows in pairs(self.Rows) do
        local active = self._glowVisible == true and self.ActiveTab == kind
        for id, row in pairs(rows) do
            row:SetGlowActive(active)
        end
    end
end

-- 游戏接入必须提供奖励展示查询。
-- @param reward table 原始奖励类型、ID 与数量
-- @return table name 和当前模板支持的 icon（Coin/Gem/Egg）
function CWelfareView:GetRewardDisplay(reward)
    error("Welfare integration must implement GetRewardDisplay")
end

-- 可选覆写的奖励显示格式，不修改原始奖励数据，返回已翻译文本。
-- @param name string | table 配置原文或脚本文案定义
-- @param amount number 原始数量
-- @return string 显示文本
function CWelfareView:FormatReward(name, amount)
    return Text.Tr(TranslationTexts.RewardAmount, {
        name = if type(name) == "table" then Text.Tr(name) else Text.TrSource(name),
        amount = self:FormatNumber(amount),
    })
end

-- 统一数量格式化扩展点，不影响奖励计算和资格。
-- @param value number 原始数量。
-- @return string 展示数量。
function CWelfareView:FormatNumber(value)
    error("Welfare integration must implement FormatNumber using the game number formatter")
end

-- 领取动作必须由游戏接入实现。
-- @param action string Claim或 ClaimDiamonds
-- @param payload table Claim 为 kind/rewardId；钻石为 rewardId，见文件头
function CWelfareView:OnUIAction(action, payload)
    error("Welfare integration must implement OnUIAction")
end

-- 按稳定 ID 增删、排序和更新条目；未变化条目保留节点与连接。
-- @param group table 分组、布局和有序条目
-- @param states table 以业务 ID 索引的展示状态
function CWelfareView:SyncItems(group, states)
    local page = Loader:Here(self.Root, "PopupPanelImg." .. group.page)
    local template = Loader:Here(self.Root, "Templates." .. group.page .. "TemplateImg")
    local container = Loader:Here(page, "ItemsBox")
    template.Visible = false
    local rows = self.Rows[group.kind] or {}
    self.Rows[group.kind] = rows
    local keep = {}
    local width, height = template.Size.X.Offset, template.Size.Y.Offset
    -- 有跨行大奖时保留右侧专列，其余签到按每行实际卡片数居中。
    local centerRows = group.kind == "signin"
    if centerRows then
        for index, item in ipairs(group.items) do
            if item.featured then
                centerRows = false
                break
            end
        end
    end
    local normalIndex, bottom = 0, 0
    for index, config in ipairs(group.items) do
        assert(not keep[config.id], "Duplicate reward ID: " .. config.id)
        keep[config.id] = true
        local row = rows[config.id]
        if row and row.Featured ~= (config.featured == true) then
            row.Release()
            rows[config.id] = nil
            row = nil
        end
        if not row then
            local itemTemplate = template
            if group.kind == "online" then
                local templateName = "OnlineBoxTemplateImg"
                if config.minutes >= 60 then
                    templateName = "OnlineGrandTemplateImg"
                elseif config.minutes >= 45 then
                    templateName = "OnlinePurpleTemplateImg"
                elseif config.minutes >= 15 then
                    templateName = "OnlineBlueTemplateImg"
                end
                itemTemplate = Loader:Here(self.Root, "Templates." .. templateName)
            elseif group.kind == "signin" then
                local templateName = "SignInBoxTemplateImg"
                if config.featured then
                    templateName = "SignInGrandTemplateImg"
                elseif config.day >= 6 then
                    templateName = "SignInPurpleTemplateImg"
                elseif config.day >= 3 then
                    templateName = "SignInBlueTemplateImg"
                end
                itemTemplate = Loader:Here(self.Root, "Templates." .. templateName)
            end
            local root = itemTemplate:Clone()
            root.Name = "Item_" .. config.id .. "Img"
            root.Parent = container
            root.Visible = true
            row = RewardRow.Attach(self, group, root)
            row.Featured = config.featured == true
            row.Release = self:TrackCleanup(function()
                row:Destroy()
            end)
            rows[config.id] = row
        end
        local root = row.Root
        local x = (normalIndex % group.columns) * (width + group.gapX)
        local y = math.floor(normalIndex / group.columns) * (height + group.gapY)
        if config.featured then
            x, y = group.columns * (width + group.gapX), 0
            root.Size = UDim2.fromOffset(width, height * 2 + group.gapY)
            self:StyleFeatured(root, config)
        else
            normalIndex = normalIndex + 1
        end
        if centerRows then
            local rowStart = math.floor((index - 1) / group.columns) * group.columns
            local count = math.min(group.columns, #group.items - rowStart)
            local rowWidth = count * width + (count - 1) * group.gapX
            root.Position = UDim2.new(0.5, x - rowWidth / 2, 0, y + 2)
        else
            root.Position = UDim2.fromOffset(x + 2, y + 2)
        end
        root.LayoutOrder = index
        bottom = math.max(bottom, y + root.Size.Y.Offset)
        row:Update(config, assert(states[config.id], "Missing reward state: " .. group.kind .. "/" .. config.id))
    end
    for id, row in pairs(rows) do
        if not keep[id] then
            row.Release()
            rows[id] = nil
        end
    end
    local canvasSize = UDim2.fromOffset(0, bottom + 3)
    -- 仅内容高度变化时更新画布，避免计时与领取刷新干扰滚动。
    if container.CanvasSize ~= canvasSize then
        container.CanvasSize = canvasSize
    end
    -- 保留当前滚动位置；画布缩短时由 ScrollingFrame 按实际窗口范围限制。
end

-- 当前在线/签到页统一领取所有可领条目；每个条目仍发送原有 Claim 契约。
function CWelfareView:ClaimActiveRewards()
    local state = self:GetUIState()
    for _, group in ipairs(self:GetUIConfig().groups) do
        if group.kind == self.ActiveTab then
            local entries = assert(state.entries[group.kind], "Missing group state: " .. group.kind)
            for _, config in ipairs(group.items) do
                local entry = assert(entries[config.id], "Missing reward state: " .. group.kind .. "/" .. config.id)
                if entry.status == "Claimable" then
                    self:EmitUIAction("Claim", { kind = group.kind, rewardId = config.id })
                end
            end
            return
        end
    end
end

-- 底部主按钮只表达当前页的可领状态，具体资格仍来自业务 State。
function CWelfareView:RenderPageAction(group, states)
    local page = Loader:Here(self.Root, "PopupPanelImg." .. group.page)
    local button = Loader:Here(page, "PageClaimBtn")
    local claimableCount = 0
    local allClaimed = #group.items > 0
    for _, config in ipairs(group.items) do
        local entry = assert(states[config.id], "Missing reward state: " .. group.kind .. "/" .. config.id)
        if entry.status == "Claimable" then
            claimableCount = claimableCount + 1
        end
        if entry.status ~= "Claimed" then
            allClaimed = false
        end
    end
    local label = Text.Tr(TranslationTexts.Locked)
    if claimableCount > 0 then
        if group.kind == "signin" then
            label = Text.Tr(TranslationTexts.CheckIn)
        else
            label = Text.Tr(TranslationTexts.ClaimAll, {
                count = claimableCount,
            })
        end
    elseif allClaimed then
        label = Text.Tr(group.kind == "signin" and TranslationTexts.CheckedIn or TranslationTexts.Claimed)
    end
    self:RenderButton(button, label, claimableCount > 0)
end

-- 大奖布局保存在独立设计原型，只更新配置指定的颜色与标记。
-- @param row Instance 克隆条目
-- @param config table 大奖外观配置
function CWelfareView:StyleFeatured(row, config)
    row.BackgroundColor3 = Color3.fromRGB(config.color[1], config.color[2], config.color[3])
    local label = Loader:Here(row, "WeeklyTxt")
    label.Visible, label.Text = true, Text.TrSource(config.badge)
end

-- 保留风格按钮表面，只更新状态。
-- @param button Instance 点击节点
-- @param label string? 已翻译的动态文字；nil 保留静态节点文案
-- @param enabled boolean 视觉上是否具备资格。
-- @param allowAction boolean? 允许点击解释原因，不改变灰色视觉。
function CWelfareView:RenderButton(button, label, enabled, allowAction)
    self:SetButtonEnabled(button, enabled or allowAction == true)
    button.BackgroundColor3 = enabled and Color3.fromRGB(103, 237, 20) or Color3.fromRGB(99, 128, 121)
    local buttonTxt = Loader:Here(button, "ButtonTxt")

    if label then
        buttonTxt.Text = label
    end
    Loader:Here(button, "BottomEdgeImg").BackgroundColor3 = enabled and Color3.fromRGB(34, 90, 7) or Color3.fromRGB(38, 62, 54)
end

-- 每日钻石使用服务端完整状态；说明卡不参与奖励结算。
-- @param state table amount、status 及可选 error
function CWelfareView:RenderDiamonds(state)
    local config = self:GetUIConfig().diamonds
    local page = Loader:Here(self.Root, "PopupPanelImg.DiamondsBox")
    page.Visible = self.ActiveTab == "diamonds"
    local amountTxt = Loader:Here(page, "AmountTxt")
    local loginAmountTxt = Loader:Here(page, "LoginBonusImg.AmountTxt")
    local statusTxt = Loader:Here(page, "StatusTxt")
    amountTxt.Text = Text.Tr(TranslationTexts.DiamondAmount, {
        amount = self:FormatNumber(state.amount),
    })
    loginAmountTxt.Text = Text.Tr(TranslationTexts.DiamondBonus, {
        amount = self:FormatNumber(config.loginAmount),
    })
    local count = #config.passes
    local boxes = self.PassBoxes
    self.PassList.Visible = count > 0
    boxes[1].Visible = count >= 1
    boxes[2].Visible = count >= 2
    for index = #boxes, math.max(count, 2) + 1, -1 do
        boxes[index]:Destroy()
        boxes[index] = nil
    end
    local stride = boxes[2].Position.X.Offset - boxes[1].Position.X.Offset
    local width = self.PassList.Size.X.Offset + math.max(0, count - 2) * stride
    self.PassList.CanvasSize = UDim2.fromOffset(width, 0)
    for index, pass in ipairs(config.passes) do
        local box = boxes[index]
        if not box then
            box = boxes[1]:Clone()
            box.Name = "Pass" .. index .. "Img"
            box.Position = UDim2.fromOffset(boxes[1].Position.X.Offset + (index - 1) * stride, boxes[1].Position.Y.Offset)
            box.Parent = self.PassList
            boxes[index] = box
        end
        Loader:Here(box, "TitleTxt").Text = Text.TrSource(pass.name)
        Loader:Here(box, "AmountTxt").Text = Text.Tr(TranslationTexts.DailyAmount, {value = self:FormatNumber(pass.amount)})
        local hint = Text.Tr(TranslationTexts.PassInactive)
        if pass.remaining > 0 then
            hint = Text.Tr(TranslationTexts.PassRemaining, {
                days = pass.remaining,
                status = Text.Tr(pass.claimedToday and TranslationTexts.PassTomorrow or TranslationTexts.ReadyToClaim),
            })
        end
        Loader:Here(box, "HintTxt").Text = hint
    end
    local label = Text.Tr(TranslationTexts.Locked)
    local hint = Text.Tr(TranslationTexts.NoDiamonds)
    if state.status == "Claimed" then
        label = Text.Tr(TranslationTexts.Claimed)
        hint = Text.Tr(TranslationTexts.DiamondsClaimed)
    elseif state.status == "Claimable" then
        label = Text.Tr(TranslationTexts.Claim)
        hint = Text.Tr(TranslationTexts.ReadyToClaim)
        if state.errorText or state.error then
            label = Text.Tr(TranslationTexts.Retry)
            hint = state.errorText or Text.TrSource(state.error)
        end
    elseif state.status ~= "Locked" then
        error("Unknown diamond status: " .. tostring(state.status))
    end
    statusTxt.Text = hint
    self:RenderButton(Loader:Here(page, "ClaimBtn"), label, state.status == "Claimable",
        self:GetUIConfig().allowUnavailableAction == true)
    local tab = Loader:Here(self.Root, "TabsBox.DiamondsTabBtn")
    Loader:Here(tab, "RedDotImg").Visible = state.status == "Claimable"
    self:RenderButton(tab, nil, true)
    if self.ActiveTab ~= "diamonds" then
        tab.BackgroundColor3 = Color3.fromRGB(99, 128, 121)
        Loader:Here(tab, "BottomEdgeImg").BackgroundColor3 = Color3.fromRGB(38, 62, 54)
    end
end

-- 接入提供状态，View 只组织页面和条目展示，不改根节点的显隐。
-- @param state table 完整 State：diamonds、entries、onlineMinutes、signInDay，见文件头
function CWelfareView:Render(state)
    self:RenderDiamonds(state.diamonds)
    local free = Loader:Here(self.Root, "PopupPanelImg.FreeBox")
    free.Visible = self.ActiveTab == "free"
    local freeTab = Loader:Here(self.Root, "TabsBox.FreeTabBtn")
    self:RenderButton(freeTab, nil, self.ActiveTab == "free", true)
    Loader:Here(freeTab, "RedDotImg").Visible = not state.groupClaimed
    Loader:Here(free, "AmountTxt").Text = self:FormatNumber(state.groupAmount)
    self:RenderButton(Loader:Here(free, "JoinGroupBtn"),
        Text.Tr(state.groupClaimed and TranslationTexts.Claimed or TranslationTexts.Join), not state.groupClaimed)
    local tabs = { online = "OnlineTabBtn", signin = "SignInTabBtn", task = "TasksTabBtn" }
    for _, group in ipairs(self:GetUIConfig().groups) do
        Loader:Here(self.Root, "PopupPanelImg." .. group.page).Visible = self.ActiveTab == group.kind
        local button = Loader:Here(self.Root, "TabsBox." .. tabs[group.kind])
        local hasClaimable = false
        local entries = assert(state.entries[group.kind], "Missing group state: " .. group.kind)
        for _, config in ipairs(group.items) do
            local entry = assert(entries[config.id], "Missing reward state: " .. group.kind .. "/" .. config.id)
            if entry.status == "Claimable" then
                hasClaimable = true
                break
            end
        end
        Loader:Here(button, "RedDotImg").Visible = hasClaimable
        self:RenderButton(button, nil, true)
        if self.ActiveTab ~= group.kind then
            button.BackgroundColor3 = Color3.fromRGB(99, 128, 121)
            Loader:Here(button, "BottomEdgeImg").BackgroundColor3 = Color3.fromRGB(38, 62, 54)
        end
        if self.ActiveTab == group.kind then
            local groupStates = assert(state.entries[group.kind], "Missing group state: " .. group.kind)
            self:SyncItems(group, groupStates)
            if group.kind == "online" or group.kind == "signin" then
                self:RenderPageAction(group, groupStates)
            end
        end
    end
    for _, group in ipairs(self:GetUIConfig().groups) do
        if group.kind == "online" then
            self:RenderOnlineProgress(group, state)
        end
    end
    local signInHeadingTxt = Loader:Here(self.Root, "PopupPanelImg.SignInBox.HeadingTxt")
    signInHeadingTxt.Text = Text.Tr(TranslationTexts.DailyLogin, {
        day = state.signInDay,
    })
    self:RefreshRewardGlows()
end

-- 下一档按分钟阈值查询，不依赖配置顺序；空组与全部达成都有明确展示。
-- @param group table 在线奖励配置分组
-- @param state table 完整福利状态，onlineMinutes 单位为分钟
function CWelfareView:RenderOnlineProgress(group, state)
    local page = Loader:Here(self.Root, "PopupPanelImg.OnlineBox")
    local bar = Loader:Here(page, "ProgressBarImg")
    local nextMinutes = nil
    local lastMinutes = 0
    for _, config in ipairs(group.items) do
        lastMinutes = math.max(lastMinutes, config.minutes)
        if config.minutes > state.onlineMinutes and (not nextMinutes or config.minutes < nextMinutes) then
            nextMinutes = config.minutes
        end
    end
    local target = nextMinutes or lastMinutes
    local ratio = 0
    if target > 0 then
        ratio = math.clamp(state.onlineMinutes / target, 0, 1)
    end
    Loader:Here(bar, "ProgressFillImg").Size = UDim2.fromScale(ratio, 1)
    local progress = Text.Tr(TranslationTexts.NoRewards)
    local hint = Text.Tr(TranslationTexts.AllMilestones)
    if target > 0 then
        progress = Text.Tr(TranslationTexts.OnlineProgress, {
            current = math.floor(state.onlineMinutes),
            target = target,
        })
    else
        hint = Text.Tr(TranslationTexts.NoOnlineRewards)
    end
    if nextMinutes then
        local seconds = math.max(0, math.ceil((nextMinutes - state.onlineMinutes) * 60))
        hint = Text.Tr(TranslationTexts.NextReward, {
            time = string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60),
        })
    end
    local progressTxt = Loader:Here(bar, "ProgressTxt")
    local subtitleTxt = Loader:Here(page, "SubtitleTxt")
    progressTxt.Text = progress
    subtitleTxt.Text = hint
end

return CWelfareView
