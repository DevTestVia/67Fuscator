local Lexer = {}

local KEYWORDS = {
    ["and"] = true, ["break"] = true, ["do"] = true, ["else"] = true,
    ["elseif"] = true, ["end"] = true, ["false"] = true, ["for"] = true,
    ["function"] = true, ["if"] = true, ["in"] = true, ["local"] = true,
    ["nil"] = true, ["not"] = true, ["or"] = true, ["repeat"] = true,
    ["return"] = true, ["then"] = true, ["true"] = true, ["until"] = true,
    ["while"] = true
}

local function parseStringLiteral(rawLit)
    local loader = loadstring or load
    if loader then
        local ok, res = pcall(function()
            local fn = loader("return " .. rawLit)
            return fn and fn()
        end)
        if ok and type(res) == "string" then return res end
    end
    local first = rawLit:sub(1, 1)
    if first == "[" then
        local eq = rawLit:match("^%[(=*)%[")
        if eq then
            local inner = rawLit:sub(#eq + 3, -(#eq + 3))
            if inner:sub(1, 1) == "\n" then inner = inner:sub(2) end
            return inner
        end
    end
    local inner = rawLit:sub(2, -2)
    return inner:gsub("\\n", "\n"):gsub("\\t", "\t"):gsub("\\r", "\r"):gsub("\\\\", "\\"):gsub("\\" .. first, first)
end

function Lexer.Tokenize(source)
    local tokens = {}
    local i = 1
    local len = #source

    local function push(tType, rawVal, decodedVal)
        table.insert(tokens, {
            type = tType,
            raw = rawVal,
            value = decodedVal ~= nil and decodedVal or rawVal
        })
    end

    while i <= len do
        local c = source:sub(i, i)
        if c:match("%s") then
            i = i + 1
        elseif c == "-" and source:sub(i, i + 1) == "--" then
            local eq = source:sub(i + 2):match("^%[(=*)%[")
            if eq then
                local closePat = "%]" .. eq .. "%]"
                local _, closeEnd = source:find(closePat, i + 4 + #eq)
                i = closeEnd and (closeEnd + 1) or (len + 1)
            else
                local nl = source:find("\n", i + 2)
                i = nl and (nl + 1) or (len + 1)
            end
        elseif c == "[" and source:sub(i):match("^%[(=*)%[") then
            local eq = source:sub(i):match("^%[(=*)%[")
            local closePat = "%]" .. eq .. "%]"
            local _, closeEnd = source:find(closePat, i + #eq + 2)
            if closeEnd then
                local raw = source:sub(i, closeEnd)
                push("STRING", raw, parseStringLiteral(raw))
                i = closeEnd + 1
            else
                push("SYMBOL", c)
                i = i + 1
            end
        elseif c == '"' or c == "'" then
            local quote = c
            local startIdx = i
            i = i + 1
            local escaped = false
            while i <= len do
                local ch = source:sub(i, i)
                if ch == "\\" and not escaped then
                    escaped = true
                elseif ch == quote and not escaped then
                    break
                else
                    escaped = false
                end
                i = i + 1
            end
            local raw = source:sub(startIdx, i)
            push("STRING", raw, parseStringLiteral(raw))
            i = i + 1
        elseif c:match("%d") or (c == "." and source:sub(i + 1, i + 1):match("%d")) then
            local startIdx = i
            if source:sub(i, i + 1):match("^0[xX]") then
                i = i + 2
                while i <= len and source:sub(i, i):match("[%da-fA-F_]") do i = i + 1 end
            else
                while i <= len and source:sub(i, i):match("[%d_]") do i = i + 1 end
                if i <= len and source:sub(i, i) == "." and source:sub(i, i + 1) ~= ".." then
                    i = i + 1
                    while i <= len and source:sub(i, i):match("[%d_]") do i = i + 1 end
                end
            end
            local raw = source:sub(startIdx, i - 1)
            push("NUMBER", raw, tonumber(raw))
        elseif c:match("[%a_]") then
            local startIdx = i
            while i <= len and source:sub(i, i):match("[%w_]") do i = i + 1 end
            local word = source:sub(startIdx, i - 1)
            if KEYWORDS[word] then
                push("KEYWORD", word)
            else
                push("IDENT", word)
            end
        else
            local two = source:sub(i, i + 1)
            if two == "==" or two == "~=" or two == "<=" or two == ">=" or two == ".." or two == "//" then
                push("OPERATOR", two)
                i = i + 2
            else
                push("SYMBOL", c)
                i = i + 1
            end
        end
    end

    push("EOF", "")
    return tokens
end

return Lexer
