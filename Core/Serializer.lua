local _, NS = ...

local Serializer = {}
NS.Serializer = Serializer

local PREFIX = "!MYHUD1:"
local B64_CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local B64_ENC = {}
local B64_DEC = {}
for i = 1, #B64_CHARS do
    local ch = string.sub(B64_CHARS, i, i)
    B64_ENC[i - 1] = ch
    B64_DEC[ch] = i - 1
end

local function Base64Encode(data)
    local out = {}
    local len = #data
    local i = 1

    while i <= len do
        local b1 = string.byte(data, i)
        local b2 = string.byte(data, i + 1)
        local b3 = string.byte(data, i + 2)

        local n1 = math.floor(b1 / 4)
        local n2 = ((b1 % 4) * 16) + (b2 and math.floor(b2 / 16) or 0)
        local n3 = b2 and (((b2 % 16) * 4) + (b3 and math.floor(b3 / 64) or 0)) or nil
        local n4 = b3 and (b3 % 64) or nil

        table.insert(out, B64_ENC[n1])
        table.insert(out, B64_ENC[n2])
        table.insert(out, n3 and B64_ENC[n3] or "=")
        table.insert(out, n4 and B64_ENC[n4] or "=")

        i = i + 3
    end

    return table.concat(out)
end

local function Base64Decode(str)
    local clean = string.gsub(str, "%s+", "")
    local out = {}
    local len = #clean
    local i = 1

    while i <= len do
        local c1 = string.sub(clean, i, i)
        local c2 = string.sub(clean, i + 1, i + 1)
        local c3 = string.sub(clean, i + 2, i + 2)
        local c4 = string.sub(clean, i + 3, i + 3)

        local v1 = B64_DEC[c1]
        local v2 = B64_DEC[c2]
        if v1 == nil or v2 == nil then
            return nil, "Base64 字符无效"
        end

        local v3 = (c3 ~= "=" and c3 ~= "") and B64_DEC[c3] or nil
        local v4 = (c4 ~= "=" and c4 ~= "") and B64_DEC[c4] or nil

        local b1 = (v1 * 4) + math.floor(v2 / 16)
        table.insert(out, string.char(b1))

        if v3 ~= nil then
            local b2 = ((v2 % 16) * 16) + math.floor(v3 / 4)
            table.insert(out, string.char(b2))
            if v4 ~= nil then
                local b3 = ((v3 % 4) * 64) + v4
                table.insert(out, string.char(b3))
            end
        end

        i = i + 4
    end

    return table.concat(out), nil
end

local function SerializeValue(val, out)
    local t = type(val)
    if t == "nil" then
        table.insert(out, "Z")
    elseif t == "boolean" then
        table.insert(out, val and "B1" or "B0")
    elseif t == "number" then
        table.insert(out, "N" .. tostring(val) .. ";")
    elseif t == "string" then
        table.insert(out, "S" .. tostring(#val) .. ":" .. val)
    elseif t == "table" then
        table.insert(out, "T{")
        for k, v in pairs(val) do
            local kt = type(k)
            local vt = type(v)
            if (kt == "string" or kt == "number") and (vt == "string" or vt == "number" or vt == "boolean" or vt == "table") then
                SerializeValue(k, out)
                SerializeValue(v, out)
            end
        end
        table.insert(out, "}")
    end
end

local function DeserializeValue(str, pos)
    local tag = string.sub(str, pos, pos)
    if tag == "Z" then
        return nil, pos + 1, nil
    elseif tag == "B" then
        local ch = string.sub(str, pos + 1, pos + 1)
        return (ch == "1"), pos + 2, nil
    elseif tag == "N" then
        local semi = string.find(str, ";", pos + 1, true)
        if not semi then
            return nil, pos, "数字格式损坏"
        end
        local num = tonumber(string.sub(str, pos + 1, semi - 1))
        if num == nil then
            return nil, pos, "无效数字"
        end
        return num, semi + 1, nil
    elseif tag == "S" then
        local colon = string.find(str, ":", pos + 1, true)
        if not colon then
            return nil, pos, "字符串长度损坏"
        end
        local len = tonumber(string.sub(str, pos + 1, colon - 1))
        if not len or len < 0 then
            return nil, pos, "字符串长度无效"
        end
        local s = string.sub(str, colon + 1, colon + len)
        return s, colon + len + 1, nil
    elseif tag == "T" then
        if string.sub(str, pos + 1, pos + 1) ~= "{" then
            return nil, pos, "表起始标记缺失"
        end
        local tbl = {}
        local p = pos + 2
        local strLen = #str
        while p <= strLen do
            if string.sub(str, p, p) == "}" then
                return tbl, p + 1, nil
            end
            local k, nextP, err1 = DeserializeValue(str, p)
            if err1 then
                return nil, p, err1
            end
            local v, nextP2, err2 = DeserializeValue(str, nextP)
            if err2 then
                return nil, nextP, err2
            end
            if k ~= nil then
                tbl[k] = v
            end
            p = nextP2
        end
        return nil, p, "表未正确闭合"
    end

    return nil, pos, "未知数据标记: " .. tostring(tag)
end

function Serializer.Encode(tbl)
    local out = {}
    SerializeValue(tbl, out)
    local raw = table.concat(out)
    return PREFIX .. Base64Encode(raw)
end

function Serializer.Decode(encodedStr)
    if not encodedStr or type(encodedStr) ~= "string" then
        return nil, "导入字符串为空"
    end

    local trimmed = string.gsub(encodedStr, "^%s*(.-)%s*$", "%1")
    if string.sub(trimmed, 1, #PREFIX) ~= PREFIX then
        return nil, "不是有效的 MyHUD 导入字符串（需以 !MYHUD1: 开头）"
    end

    local payload = string.sub(trimmed, #PREFIX + 1)
    local raw, b64Err = Base64Decode(payload)
    if not raw then
        return nil, b64Err or "解码失败"
    end

    local data, _, parseErr = DeserializeValue(raw, 1)
    if parseErr then
        return nil, parseErr
    end

    if type(data) ~= "table" then
        return nil, "解析结果不是有效的配置表"
    end

    return data, nil
end
