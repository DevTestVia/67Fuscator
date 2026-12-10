local Parser = {}

local PRECEDENCE = {
    ["or"] = 1, ["and"] = 2,
    ["=="] = 3, ["~="] = 3, ["<"] = 3, ["<="] = 3, [">"] = 3, [">="] = 3,
    [".."] = 4, ["+"] = 5, ["-"] = 5, ["*"] = 6, ["/"] = 6, ["//"] = 6, ["%"] = 6,
    ["^"] = 8
}

local COMPOUND = {
    ["+="] = "+", ["-="] = "-", ["*="] = "*", ["/="] = "/",
    ["//="] = "//", ["%="] = "%", ["^="] = "^", ["..="] = ".."
}

function Parser.Parse(tokens)
    local position = 1
    local function peek(offset) return tokens[position + (offset or 0)] or tokens[#tokens] end
    local function fail(msg, tok) tok = tok or peek() error(("Parser (Line %d): %s near '%s'"):format(tok.line, msg, tok.raw), 0) end
    local function consume(expected)
        local tok = peek()
        if expected and tok.raw ~= expected then fail("expected '" .. expected .. "'", tok) end
        position = position + 1
        return tok
    end
    local function accept(raw) if peek().raw == raw then return consume() end return nil end
    local function identifier()
        local tok = peek()
        if tok.type ~= "IDENT" then fail("expected identifier", tok) end
        return consume().raw
    end

    local parseExpression, parseBlock, parseFunctionBody
    local function expressionList()
        local list = { parseExpression(0) }
        while accept(",") do list[#list + 1] = parseExpression(0) end
        return list
    end

    local function parseTable()
        consume("{")
        local fields = {}
        while peek().raw ~= "}" do
            if peek().type == "EOF" then fail("unterminated table constructor") end
            local field
            if accept("[") then
                local k = parseExpression(0)
                consume("]")
                consume("=")
                field = { kind = "keyed", key = k, value = parseExpression(0) }
            elseif peek().type == "IDENT" and peek(1).raw == "=" then
                local k = identifier()
                consume("=")
                field = { kind = "keyed", key = { kind = "string", value = k }, value = parseExpression(0) }
            else
                field = { kind = "array", value = parseExpression(0) }
            end
            fields[#fields + 1] = field
            if peek().raw ~= "}" and not accept(",") and not accept(";") then
                fail("expected ',' or ';' delimiter")
            end
        end
        consume("}")
        return { kind = "table", fields = fields }
    end

    local function parseArguments()
        if accept("(") then
            local args = {}
            if peek().raw ~= ")" then args = expressionList() end
            consume(")")
            return args
        elseif peek().raw == "{" then
            return { parseTable() }
        elseif peek().type == "STRING" then
            return { { kind = "string", value = consume().value } }
        end
        fail("expected function call arguments")
    end

    local function parsePrimary()
        local tok = peek()
        if tok.type == "NUMBER" then
            consume()
            return { kind = "number", value = tok.value }
        elseif tok.type == "STRING" then
            consume()
            return { kind = "string", value = tok.value }
        elseif tok.raw == "nil" then
            consume()
            return { kind = "nil" }
        elseif tok.raw == "true" or tok.raw == "false" then
            consume()
            return { kind = "boolean", value = tok.raw == "true" }
        elseif tok.raw == "function" then
            consume()
            return parseFunctionBody(false)
        elseif tok.raw == "{" then
            return parseTable()
        elseif tok.type == "IDENT" then
            consume()
            return { kind = "variable", name = tok.raw }
        elseif accept("(") then
            local inner = parseExpression(0)
            consume(")")
            return { kind = "group", expression = inner }
        end
        fail("unexpected expression token", tok)
    end

    local function parseSuffixed()
        local expr = parsePrimary()
        while true do
            if accept(".") then
                expr = { kind = "index", object = expr, key = { kind = "string", value = identifier() } }
            elseif accept("[") then
                local k = parseExpression(0)
                consume("]")
                expr = { kind = "index", object = expr, key = k }
            elseif accept(":") then
                local method = identifier()
                expr = { kind = "methodcall", object = expr, method = method, arguments = parseArguments() }
            elseif peek().raw == "(" or peek().raw == "{" or peek().type == "STRING" then
                expr = { kind = "call", callee = expr, arguments = parseArguments() }
            else
                break
            end
        end
        return expr
    end

    parseExpression = function(minPrec)
        local left
        local cur = peek().raw
        if cur == "not" or cur == "-" or cur == "#" then
            consume()
            left = { kind = "unary", operator = cur, expression = parseExpression(7) }
        else
            left = parseSuffixed()
        end

        while true do
            local op = peek().raw
            local prec = PRECEDENCE[op]
            if not prec or prec < minPrec then break end
            consume()
            local right = parseExpression(prec + ((op == "^" or op == "..") and 0 or 1))
            left = { kind = "binary", operator = op, left = left, right = right }
        end
        return left
    end

    parseFunctionBody = function(method)
        consume("(")
        local params = {}
        if method then params[#params + 1] = "self" end
        if peek().raw ~= ")" then
            while true do
                params[#params + 1] = identifier()
                if not accept(",") then break end
            end
        end
        consume(")")
        local body = parseBlock({ ["end"] = true })
        consume("end")
        return { kind = "function", parameters = params, body = body }
    end

    local function parseStatement()
        local tok = peek()
        local raw = tok.raw

        if raw == "do" then
            consume()
            local b = parseBlock({ ["end"] = true })
            consume("end")
            return { kind = "block", body = b }
        elseif raw == "break" then
            consume()
            return { kind = "break" }
        elseif raw == "continue" then
            consume()
            return { kind = "continue" }
        elseif raw == "local" then
            consume()
            if accept("function") then
                local name = identifier()
                return { kind = "localfunction", name = name, value = parseFunctionBody(false) }
            end
            local names = { identifier() }
            while accept(",") do names[#names + 1] = identifier() end
            local values = {}
            if accept("=") then values = expressionList() end
            return { kind = "local", names = names, values = values }
        elseif raw == "function" then
            consume()
            local target = { kind = "variable", name = identifier() }
            while accept(".") do
                target = { kind = "index", object = target, key = { kind = "string", value = identifier() } }
            end
            local method = false
            if accept(":") then
                target = { kind = "index", object = target, key = { kind = "string", value = identifier() } }
                method = true
            end
            return { kind = "assign", targets = { target }, values = { parseFunctionBody(method) } }
        elseif raw == "if" then
            consume()
            local clauses = {}
            local cond = parseExpression(0)
            consume("then")
            clauses[#clauses + 1] = { condition = cond, body = parseBlock({ ["elseif"] = true, ["else"] = true, ["end"] = true }) }
            while accept("elseif") do
                cond = parseExpression(0)
                consume("then")
                clauses[#clauses + 1] = { condition = cond, body = parseBlock({ ["elseif"] = true, ["else"] = true, ["end"] = true }) }
            end
            local elseBody
            if accept("else") then elseBody = parseBlock({ ["end"] = true }) end
            consume("end")
            return { kind = "if", clauses = clauses, elseBody = elseBody }
        elseif raw == "while" then
            consume()
            local cond = parseExpression(0)
            consume("do")
            local b = parseBlock({ ["end"] = true })
            consume("end")
            return { kind = "while", condition = cond, body = b }
        elseif raw == "repeat" then
            consume()
            local b = parseBlock({ ["until"] = true })
            consume("until")
            return { kind = "repeat", body = b, condition = parseExpression(0) }
        elseif raw == "for" then
            consume()
            local firstName = identifier()
            if peek().raw == "=" then
                consume("=")
                local startVal = parseExpression(0)
                consume(",")
                local endVal = parseExpression(0)
                local stepVal
                if accept(",") then stepVal = parseExpression(0) end
                consume("do")
                local b = parseBlock({ ["end"] = true })
                consume("end")
                return { kind = "numericfor", name = firstName, initial = startVal, limit = endVal, step = stepVal, body = b }
            else
                local names = { firstName }
                while accept(",") do names[#names + 1] = identifier() end
                consume("in")
                local iterators = expressionList()
                consume("do")
                local b = parseBlock({ ["end"] = true })
                consume("end")
                return { kind = "genericfor", names = names, iterators = iterators, body = b }
            end
        elseif raw == "return" then
            consume()
            local values = {}
            if peek().raw ~= ";" and peek().raw ~= "end" and peek().raw ~= "else" and peek().raw ~= "elseif" and peek().raw ~= "until" and peek().type ~= "EOF" then
                values = expressionList()
            end
            return { kind = "return", values = values }
        else
            local first = parseSuffixed()
            if peek().raw == "=" or peek().raw == "," then
                local targets = { first }
                while accept(",") do targets[#targets + 1] = parseSuffixed() end
                consume("=")
                return { kind = "assign", targets = targets, values = expressionList() }
            elseif COMPOUND[peek().raw] then
                local op = COMPOUND[consume().raw]
                local rhs = parseExpression(0)
                return {
                    kind = "assign",
                    targets = { first },
                    values = { { kind = "binary", operator = op, left = first, right = rhs } }
                }
            elseif first.kind == "call" or first.kind == "methodcall" then
                return { kind = "callstatement", expression = first }
            end
            fail("unexpected statement syntax")
        end
    end

    parseBlock = function(stopTokens)
        local body = {}
        while peek().type ~= "EOF" and not stopTokens[peek().raw] do
            if accept(";") then else
                local stmt = parseStatement()
                body[#body + 1] = stmt
                if stmt.kind == "return" then
                    while accept(";") do end
                    break
                end
            end
        end
        return body
    end

    return parseBlock({})
end

return Parser
