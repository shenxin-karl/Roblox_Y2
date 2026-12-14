-- 空闲重进只传送本人，落点由新服的基地出生流程决定。
local FX, FS = _G.FX, _G.FS
local Storage = FS.PlayerKVDataManager
local Teleports = game:GetService("TeleportService")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local Comp = FX.Class("SIdleRejoinCompClass", "FSPlayerCompClass")

--- 返回玩家组件名。
--- @return string 组件协作名。
function Comp:GetCompName()
    return "SIdleRejoinComp"
end

--- 绑定本次登录，只处理属于当前传送的异步失败。
function Comp:OnPlayerLogin()
    self._player = self:GetPlayerNode()
    self._session = Storage:GetSessionToken(self:GetPlayerId())
    self._nextRequest = 0
    self:TrackConnection(Teleports.TeleportInitFailed:Connect(function(player, result, message, placeId, options)
        local attempt = self._attempt
        if player ~= self._player or placeId ~= game.PlaceId or not attempt or not attempt.id then
            return
        end
        local data = options and options:GetTeleportData()
        if type(data) == "table" and data.IdleRejoinId == attempt.id then
            self:Retry(attempt, message)
        end
    end))
end

--- 存档让出后必须确认玩家实例、组件归属与存档会话均未变化。
--- @return boolean 是否仍可为本人发起传送。
function Comp:IsActive()
    local id = self:GetPlayerId()
    return self._player ~= nil and self:GetPlayerNode() == self._player
        and FS.PlayerManager:GetPlayerObject(id) == self:GetPlayerObject()
        and Storage:IsSessionActive(id, self._session)
end

--- 取消仅使待执行工作失效，不中断存档或已经发出的平台传送。
--- @param action any 客户端请求类型。
function Comp:Request(action)
    if action == "Cancel" then
        self._attempt = nil
    elseif action == "Request" and self:IsActive() and not RunService:IsStudio()
        and not self._attempt and not self._busy and os.clock() >= self._nextRequest then
        self._nextRequest = os.clock() + 60
        self._attempt = {count = 1, nextAt = os.clock()}
    end
end

--- 每次失败只安排一次重试，含首次共三次。
--- @param attempt table 原传送记录。
--- @param reason string 平台错误或超时原因。
function Comp:Retry(attempt, reason)
    if self._attempt ~= attempt then
        return
    end
    warn("[IdleRejoin] Teleport failed", self:GetPlayerId(), reason)
    self._attempt = nil
    if attempt.count < 3 and self:IsActive() then
        self._attempt = {count = attempt.count + 1, nextAt = os.clock() + 20}
    end
end

--- 每次传送前保存最新进度，保存失败时留在当前服务器。
--- @param attempt table 本次尝试的唯一记录。
function Comp:SaveAndRejoin(attempt)
    local ok, saved = pcall(Storage.Save, Storage, self:GetPlayerId(), self._session)
    if self._attempt ~= attempt or not self:IsActive() then
        return
    end
    if not ok or not saved then
        self._attempt = nil
        warn("[IdleRejoin] Save failed", self:GetPlayerId(), saved)
        return
    end
    attempt.id = HttpService:GenerateGUID(false)
    attempt.deadline = os.clock() + 45
    local options = Instance.new("TeleportOptions")
    options:SetTeleportData({IdleRejoinId = attempt.id})
    local success, message = pcall(Teleports.TeleportAsync, Teleports, game.PlaceId, {self._player}, options)
    if not success then
        self:Retry(attempt, message)
    end
end

--- 框架每秒检查等待与超时，异步保存不阻塞其他组件。
--- @param serverTime number 框架时间，间隔按单调时钟计算。
function Comp:OnUpdate(serverTime)
    local attempt = self._attempt
    if not attempt or self._busy or not self:IsActive() then
        return
    end
    if attempt.deadline then
        if os.clock() >= attempt.deadline then
            self:Retry(attempt, "Timeout")
        end
    elseif os.clock() >= attempt.nextAt then
        self._busy = true
        FX.Task:Spawn(function()
            self:SaveAndRejoin(attempt)
            self._busy = false
        end)
    end
end

--- 让离服前尚未返回的保存结果失效。
function Comp:OnPlayerLogout()
    self._attempt = nil
    self._player = nil
end

return Comp
