local _, NS = ...

local EventBus = {}
NS.EventBus = EventBus

local globalListeners = {}
local globalFrame = CreateFrame("Frame")

local unitFrames = {}
local unitListeners = {}

local function DispatchList(list, event, ...)
    if not list then
        return
    end

    for i = 1, #list do
        local callback = list[i]
        if callback then
            callback(event, ...)
        end
    end
end

globalFrame:SetScript("OnEvent", function(self, event, ...)
    DispatchList(globalListeners[event], event, ...)
end)

local function EnsureUnitFrame(unit)
    local frame = unitFrames[unit]
    if frame then
        return frame
    end

    frame = CreateFrame("Frame")
    unitFrames[unit] = frame
    unitListeners[unit] = {}

    frame:SetScript("OnEvent", function(self, event, ...)
        local map = unitListeners[unit]
        if map then
            DispatchList(map[event], event, ...)
        end
    end)

    return frame
end

function EventBus.Subscribe(event, callback, unit)
    if not event or not callback then
        return
    end

    if unit and unit ~= "" then
        local uFrame = EnsureUnitFrame(unit)
        local map = unitListeners[unit]
        if not map[event] then
            map[event] = {}
            uFrame:RegisterUnitEvent(event, unit)
        end
        table.insert(map[event], callback)
        return
    end

    if not globalListeners[event] then
        globalListeners[event] = {}
        globalFrame:RegisterEvent(event)
    end
    table.insert(globalListeners[event], callback)
end

function EventBus.ClearAll()
    globalFrame:UnregisterAllEvents()
    globalListeners = {}

    for unit, uFrame in pairs(unitFrames) do
        uFrame:UnregisterAllEvents()
        unitListeners[unit] = {}
    end
end
