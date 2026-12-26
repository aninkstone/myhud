local _, NS = ...

local CustomProvider = {
    displayName = "自定义 Lua 函数",
    supportedKinds = { icon = true },
    schema = {
        { key = "customCode", label = "自定义触发函数", type = "code" },
    },
}

function CustomProvider.GetSubscriptions()
    return {
        "PLAYER_TARGET_CHANGED",
        "PLAYER_REGEN_DISABLED",
        "PLAYER_REGEN_ENABLED",
        { event = "UNIT_HEALTH", unit = "player" },
        { event = "UNIT_HEALTH", unit = "target" },
        { event = "UNIT_MAXHEALTH", unit = "target" },
        { event = "UNIT_POWER_UPDATE", unit = "player" },
        { event = "UNIT_MAXPOWER", unit = "player" },
        { event = "UNIT_DISPLAYPOWER", unit = "player" },
        { event = "UNIT_AURA", unit = "player" },
        { event = "UNIT_AURA", unit = "target" },
        "SPELL_UPDATE_COOLDOWN",
        "SPELL_UPDATE_CHARGES",
        "SPELL_UPDATE_USABLE",
        "UPDATE_SHAPESHIFT_FORM",
    }
end

local function CompileCode(frame, codeText)
    if frame._compiledSource == codeText then
        return frame._compiledFn, frame._compileError
    end

    frame._compiledSource = codeText
    frame._compiledFn = nil
    frame._compileError = nil

    if not codeText or codeText == "" then
        return nil, "脚本为空"
    end

    local chunk, syntaxErr = loadstring(codeText)
    if not chunk then
        frame._compileError = syntaxErr
        return nil, syntaxErr
    end

    local ok, fn = pcall(chunk)
    if ok and type(fn) == "function" then
        frame._compiledFn = fn
        return fn, nil
    end

    frame._compileError = "脚本必须 return 一个 function"
    return nil, frame._compileError
end

function CustomProvider.ValidateCode(codeText)
    if not codeText or codeText == "" then
        return false, "脚本不能为空"
    end

    local chunk, syntaxErr = loadstring(codeText)
    if not chunk then
        return false, syntaxErr
    end

    local ok, fn = pcall(chunk)
    if not ok then
        return false, tostring(fn)
    end

    if type(fn) ~= "function" then
        return false, "必须 return function(cfg, state, Compat, frame) ... end"
    end

    return true, nil
end

function CustomProvider.Evaluate(cfg, state, frame)
    state.icon = NS.Compat.GetSpellIcon(cfg.spell)
    state.outerAlpha = 1
    state.innerAlpha = 1
    state.desaturate = false
    state.highlight = false

    local fn = CompileCode(frame, cfg.customCode)
    if not fn then
        state.active = false
        return
    end

    local ok, result = pcall(fn, cfg, state, NS.Compat, frame)
    if ok and result then
        state.active = true
        state.highlight = true
    else
        state.active = false
    end
end

NS.RegisterProvider("custom", CustomProvider)
