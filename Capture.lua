local _, addon = ...

-- Keep links intact for item tooltips, but ignore chat color and history labels.
local function clean(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
        :gsub("^|HlootHistory:[^|]*|h.-|h:?%s*", ""))
end

-- Translate the client's localized printf templates, including reordered %2$s fields.
local function matcher(template)
    if not template then return function() end end
    template = clean(template)
    local pattern, order, start = "^", {}, 1
    local function literal(s)
        return (s:gsub("(%W)", "%%%1"))
    end
    while true do
        local first, last, position, kind = template:find("%%(%d*)%$?([sd])", start)
        if not first then break end
        pattern = pattern .. literal(template:sub(start, first - 1))
            .. (kind == "d" and "(%d+)" or "(.+)")
        order[#order + 1] = tonumber(position) or (#order + 1)
        start = last + 1
    end
    pattern = pattern .. literal(template:sub(start)) .. "$"
    return function(text)
        local fields = { text:match(pattern) }
        if not fields[1] then return end
        local args = {}
        for i, value in ipairs(fields) do args[order[i]] = value end
        return unpack(args)
    end
end

local manual = matcher(RANDOM_ROLL_RESULT)
local need = matcher(LOOT_ROLL_ROLLED_NEED)
local bonus = matcher(LOOT_ROLL_ROLLED_NEED_ROLE_BONUS)
local greed = matcher(LOOT_ROLL_ROLLED_GREED)

function addon.isPlayer(name)
    if not name then return false end
    name = name:match("|Hplayer:([^:|]+)") or name
    -- Forever's second UnitName result is a surname, not a realm.
    local first, surname = UnitName("player")
    if name == YOU or name == GetUnitName("player", true) then return true end
    return surname and surname ~= "" and name == first .. " " .. surname
end

-- The checkout tracer also needs other players and nonstandard ranges.
function addon.manualRoll(message)
    return manual(clean(message))
end

local function parse(event, text)
    if event == "CHAT_MSG_SYSTEM" then
        local name, value, low, high = addon.manualRoll(text)
        if low == "1" and high == "100" and addon.isPlayer(name) then
            return "Manual", tonumber(value)
        end
        return
    end

    text = clean(text)
    local kind = "Need"
    -- Match the longer role-bonus suffix before the generic player field.
    local value, item, name = bonus(text)
    if not value then value, item, name = need(text) end
    if not value then
        kind = "Greed"
        value, item, name = greed(text)
    end
    if addon.isPlayer(name) then return kind, tonumber(value), item end
end

local recent = {}
function addon.capture(event, message)
    local kind, value, item = parse(event, message)
    if not value or value < 1 or value > 100 then return end

    -- One local result per history ID. Equal rolls without IDs are legitimate.
    local id = item and message:match("|HlootHistory:(%d+)|h")
    if id and id ~= "0" then
        for _, previous in ipairs(recent) do
            if previous == id then return end
        end
        recent[#recent + 1] = id
        if #recent > 64 then table.remove(recent, 1) end
    end
    return { kind = kind, value = value, item = item, handle = id ~= "0" and tonumber(id) or nil }
end
