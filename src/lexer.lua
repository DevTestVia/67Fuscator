local Lexer = {}

local KEYWORDS = {
    ["and"] = true, ["break"] = true, ["continue"] = true, ["do"] = true,
    ["else"] = true, ["elseif"] = true, ["end"] = true, ["export"] = true,
    ["false"] = true, ["for"] = true, ["function"] = true, ["if"] = true,
    ["in"] = true, ["local"] = true, ["nil"] = true, ["not"] = true,
    ["or"] = true, ["repeat"] = true, ["return"] = true, ["then"] = true,
    ["true"] = true, ["type"] = true, ["until"] = true, ["while"] = true
}

local ESCAPES = {
    a = "\a", b = "\b", f = "\f", n = "\n",
    r = "\r", t = "\t", v = "\v",
    ["\\"] = "\\", ["'"] = "'", ['"'] = '"'
}

local function lexerError(line, message)
    error(("Lexer (Line %d): %s"):format(line, message), 0)
end

local function longBracketEquals(source, position)
    if source:sub(position, position) ~= "[" then return nil end
    local j = position + 1
    while source:sub(j, j) == "=" do j = j + 1 end
    if source:sub(j, j) == "[" then return j - position - 1 end
    return nil
end

local function decodeQuoted(raw, line)
    local output = {}
    local i = 2
    local last = #raw - 1
    while i <= last do
        local character = raw:sub(i, i)
        if character ~= "\\" then
            output[#output + 1] = character
            i = i + 1
        else
            i = i + 1
            local escape = raw:sub(i, i)
            if escape == "z" then
                i = i + 1
                while i <= last and raw:sub(i, i):match("%s") do i = i + 1 end
            elseif escape == "x" then
                local hex = raw:sub(i + 1, i + 2)
                if not hex:match("^[%da-fA-F][%da-fA-F]$") then
                    lexerError(line, "invalid hexadecimal string escape")
                end
                output[#output + 1] = string.char(tonumber(hex, 16))
                i = i + 3
            elseif escape:match("%d") then
                local digits = escape
                local j = i + 1
                while #digits < 3 and raw:sub(j, j):match("%d") do
                    digits = digits .. raw:sub(j, j)
                    j = j + 1
                end
                local byte = tonumber(digits)
                if byte > 255 then lexerError(line, "decimal escape exceeds 255") end
                output[#output + 1] = string.char(byte)
                i = j
            elseif escape == "\n" then
                output[#output + 1] = "\n"
                i = i + 1
            elseif escape == "\r" then
                if raw:sub(i + 1, i + 1) == "\n" then i = i + 1 end
                output[#output + 1] = "\n"
                i = i + 1
            else
                local decoded = ESCAPES[escape]
                if not decoded then lexerError(line, "unsupported string escape \\" .. escape) end
                output[#output + 1] = decoded
                i = i + 1
            end
        end
    end
    return table.concat(output)
end

function Lexer.Tokenize(source)
    local tokens = {}
    local i, line, length = 1, 1, #source

    local function push(tokenType, raw, value, tokenLine)
        tokens[#tokens + 1] = {
            type = tokenType,
            raw = raw,
            value = value,
            line = tokenLine
        }
    end

    local function advanceThrough(lastIndex)
        local segment = source:sub(i, lastIndex)
        local _, newlines = segment:gsub("\n", "")
        line = line + newlines
        i = lastIndex + 1
    end

    local function scanDigits(pattern)
        local count = 0
        while i <= length and source:sub(i, i):match(pattern) do
            if source:sub(i, i) ~= "_" then count = count + 1 end
            i = i + 1
        end
        return count
    end

    while i <= length do
        local character = source:sub(i, i)
        local tokenLine = line

        if character:match("%s") then
            if character == "\n" then line = line + 1 end
            i = i + 1
        elseif source:sub(i, i + 1) == "--" then
            local equalsCount = longBracketEquals(source, i + 2)
            if equalsCount ~= nil then
                local closing = "]" .. string.rep("=", equalsCount) .. "]"
                local closeStart = source:find(closing, i + equalsCount + 4, true)
                if not closeStart then lexerError(line, "unterminated comment") end
                advanceThrough(closeStart + #closing - 1)
            else
                local nextLine = source:find("[\r\n]", i + 2)
                advanceThrough(nextLine and (nextLine - 1) or length)
            end
        elseif character == "[" and longBracketEquals(source, i) ~= nil then
            local equalsCount = longBracketEquals(source, i)
            local closing = "]" .. string.rep("=", equalsCount) .. "]"
            local closeStart = source:find(closing, i + equalsCount + 2, true)
            if not closeStart then lexerError(line, "unterminated long string") end
            local lastIndex = closeStart + #closing - 1
            local raw = source:sub(i, lastIndex)
            local content = raw:sub(equalsCount + 3, #raw - equalsCount - 2)
            if content:sub(1, 2) == "\r\n" then
                content = content:sub(3)
            elseif content:sub(1, 1) == "\n" or content:sub(1, 1) == "\r" then
                content = content:sub(2)
            end
            push("STRING", raw, content, tokenLine)
            advanceThrough(lastIndex)
        elseif character == '"' or character == "'" then
            local quote = character
            local startIndex = i
            i = i + 1
            while i <= length do
                local current = source:sub(i, i)
                if current == "\\" then
                    i = i + (source:sub(i + 1, i + 1) == "\r" and source:sub(i + 2, i + 2) == "\n" and 3 or 2)
                elseif current == quote then
                    break
                elseif current == "\n" or current == "\r" then
                    lexerError(tokenLine, "newline in quoted string")
                else
                    i = i + 1
                end
            end
            if i > length then lexerError(tokenLine, "unterminated string") end
            local raw = source:sub(startIndex, i)
            push("STRING", raw, decodeQuoted(raw, tokenLine), tokenLine)
            local _, newlines = raw:gsub("\n", "")
            line = line + newlines
            i = i + 1
        elseif character:match("%d") or (character == "." and source:sub(i + 1, i + 1):match("%d")) then
            local startIndex = i
            local firstTwo = source:sub(i, i + 1):lower()
            local base = 10
            if firstTwo == "0x" then
                base = 16
                i = i + 2
                scanDigits("[%da-fA-F_]")
            elseif firstTwo == "0b" then
                base = 2
                i = i + 2
                scanDigits("[01_]")
            else
                if character == "." then
                    i = i + 1
                    scanDigits("[%d_]")
                else
                    scanDigits("[%d_]")
                    if source:sub(i, i) == "." and source:sub(i, i + 1) ~= ".." then
                        i = i + 1
                        scanDigits("[%d_]")
                    end
                end
                if source:sub(i, i):match("[eE]") then
                    i = i + 1
                    if source:sub(i, i):match("[+-]") then i = i + 1 end
                    scanDigits("[%d_]")
                end
            end
            local raw = source:sub(startIndex, i - 1)
            local cleaned = raw:gsub("_", "")
            local value = (base == 2) and tonumber(cleaned:sub(3), 2) or tonumber(cleaned)
            if value == nil then lexerError(tokenLine, "malformed number " .. raw) end
            push("NUMBER", raw, value, tokenLine)
        elseif character:match("[%a_]") then
            local startIndex = i
            repeat i = i + 1 until i > length or not source:sub(i, i):match("[%w_]")
            local word = source:sub(startIndex, i - 1)
            push(KEYWORDS[word] and "KEYWORD" or "IDENT", word, word, tokenLine)
        else
            local three = source:sub(i, i + 2)
            local two = source:sub(i, i + 1)
            local op
            if three == "//=" or three == "..=" then
                op = three
            elseif two == "==" or two == "~=" or two == "<=" or two == ">=" or two == ".." or two == "//"
                or two == "+=" or two == "-=" or two == "*=" or two == "/=" or two == "%=" or two == "^=" then
                op = two
            end
            if op then
                push("OPERATOR", op, op, tokenLine)
                i = i + #op
            else
                push("SYMBOL", character, character, tokenLine)
                i = i + 1
            end
        end
    end

    push("EOF", "<eof>", nil, line)
    return tokens
end

return Lexer
