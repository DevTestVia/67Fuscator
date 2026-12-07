local Parser = {}

local PRECEDENCE = {
    ["or"] = 1, ["and"] = 2,
    ["=="] = 3, ["~="] = 3, ["<"] = 3, ["<="] = 3, [">"] = 3, [">="] = 3,
    [".."] = 4, ["+"] = 5, ["-"] = 5,
    ["*"] = 6, ["/"] = 6, ["%"] = 6, ["^"] = 7
}

local function newProtoContext(parent)
    return {
        parent = parent,
        code = {},
        constants = {},
        constMap = {},
        protos = {},
        upvalues = {},
        locals = {},
        numParams = 0,
        nextReg = 0,
        maxReg = 0
    }
end

local function allocReg(ctx)
    local r = ctx.nextReg
    ctx.nextReg = ctx.nextReg + 1
    if ctx.nextReg > ctx.maxReg then
        ctx.maxReg = ctx.nextReg
    end
    return r
end

local function addConstant(ctx, val)
    local key = type(val) .. ":" .. tostring(val)
    if ctx.constMap[key] then return ctx.constMap[key] end
    table.insert(ctx.constants, val)
    local idx = #ctx.constants
    ctx.constMap[key] = idx
    return idx
end

local function emit(ctx, op, a, b, c)
    table.insert(ctx.code, { op = op, a = a or 0, b = b or 0, c = c or 0 })
    return #ctx.code
end

local function resolveVariable(ctx, name)
    for i = #ctx.locals, 1, -1 do
        if ctx.locals[i].name == name then
            return { scope = "LOCAL", reg = ctx.locals[i].reg }
        end
    end
    if ctx.parent then
        local up = resolveVariable(ctx.parent, name)
        if up then
            if up.scope == "LOCAL" then
                table.insert(ctx.upvalues, { isLocal = true, index = up.reg, name = name })
                return { scope = "UPVAL", index = #ctx.upvalues }
            elseif up.scope == "UPVAL" then
                table.insert(ctx.upvalues, { isLocal = false, index = up.index, name = name })
                return { scope = "UPVAL", index = #ctx.upvalues }
            end
        end
    end
    return { scope = "GLOBAL", name = name }
end

local function runInstructionFusion(ctx, ISA)
    local oldCode = ctx.code
    local newCode = {}
    local remap = {}
    local i = 1
    local fusedCount = 0
    local jumpTargets = {}
    for _, ins in ipairs(oldCode) do
        if ins.op == ISA.OP_JUMP then jumpTargets[ins.a] = true
        elseif ins.op == ISA.OP_JUMPIFNOT then jumpTargets[ins.b] = true end
    end
    while i <= #oldCode do
        local ins1 = oldCode[i]
        local ins2 = oldCode[i + 1]
        if ins2 and not jumpTargets[i + 1] and ins1.op == ISA.OP_LOADK and ins2.op == ISA.OP_SETGLOBAL and ins1.a == ins2.a then
            table.insert(newCode, { op = ISA.OP_FUSED_SETGLOBAL_K, a = ins1.b, b = ins2.b, c = 0 })
            remap[i] = #newCode; remap[i + 1] = #newCode; i = i + 2; fusedCount = fusedCount + 1
        elseif ins2 and not jumpTargets[i + 1] and ins1.op == ISA.OP_LOADK and ins2.op == ISA.OP_ADD and ins1.a == ins2.c then
            table.insert(newCode, { op = ISA.OP_FUSED_ADDK, a = ins2.a, b = ins2.b, c = ins1.b })
            remap[i] = #newCode; remap[i + 1] = #newCode; i = i + 2; fusedCount = fusedCount + 1
        else
            table.insert(newCode, ins1)
            remap[i] = #newCode
            i = i + 1
        end
    end
    remap[#oldCode + 1] = #newCode + 1
    for _, ins in ipairs(newCode) do
        if ins.op == ISA.OP_JUMP then ins.a = remap[ins.a] or ins.a
        elseif ins.op == ISA.OP_JUMPIFNOT then ins.b = remap[ins.b] or ins.b end
    end
    ctx.code = newCode
    for _, child in ipairs(ctx.protos) do
        fusedCount = fusedCount + runInstructionFusion(child, ISA)
    end
    return fusedCount
end

function Parser.Compile(tokens, ISA)
    local pos = 1
    local function peek(offset)
        return tokens[pos + (offset or 0)] or { type = "EOF", raw = "" }
    end
    local function consume(expected)
        local t = peek()
        if expected and t.raw ~= expected then
            error("[Parser Error]: Expected '" .. expected .. "', got '" .. tostring(t.raw) .. "'")
        end
        pos = pos + 1
        return t
    end

    local parseExpr, parseStatementBlock

    local function parsePrimary(ctx)
        local tok = peek()
        if tok.type == "NUMBER" then
            consume()
            local r = allocReg(ctx)
            local k = addConstant(ctx, tok.value)
            emit(ctx, ISA.OP_LOADK, r, k, 0)
            return r
        elseif tok.type == "STRING" then
            consume()
            local r = allocReg(ctx)
            local k = addConstant(ctx, tok.value)
            emit(ctx, ISA.OP_LOADK, r, k, 0)
            return r
        elseif tok.raw == "true" or tok.raw == "false" then
            consume()
            local r = allocReg(ctx)
            emit(ctx, ISA.OP_LOADBOOL, r, tok.raw == "true" and 1 or 0, 0)
            return r
        elseif tok.raw == "nil" then
            consume()
            local r = allocReg(ctx)
            emit(ctx, ISA.OP_LOADNIL, r, 0, 0)
            return r
        elseif tok.raw == "{" then
            consume("{")
            local r = allocReg(ctx)
            emit(ctx, ISA.OP_NEWTABLE, r, 0, 0)
            local listIdx = 1
            while peek().raw ~= "}" and peek().type ~= "EOF" do
                if peek().raw == "[" then
                    consume("[")
                    local keyReg = parseExpr(ctx, 0)
                    consume("]")
                    consume("=")
                    local valReg = parseExpr(ctx, 0)
                    emit(ctx, ISA.OP_SETTABLE, r, keyReg, valReg)
                elseif peek().type == "IDENT" and peek(1).raw == "=" then
                    local id = consume().raw
                    consume("=")
                    local k = addConstant(ctx, id)
                    local kr = allocReg(ctx)
                    emit(ctx, ISA.OP_LOADK, kr, k, 0)
                    local valReg = parseExpr(ctx, 0)
                    emit(ctx, ISA.OP_SETTABLE, r, kr, valReg)
                else
                    local k = addConstant(ctx, listIdx)
                    listIdx = listIdx + 1
                    local kr = allocReg(ctx)
                    emit(ctx, ISA.OP_LOADK, kr, k, 0)
                    local valReg = parseExpr(ctx, 0)
                    emit(ctx, ISA.OP_SETTABLE, r, kr, valReg)
                end
                if peek().raw == "," or peek().raw == ";" then consume() end
            end
            consume("}")
            return r
        elseif tok.raw == "function" then
            consume("function")
            local childCtx = newProtoContext(ctx)
            consume("(")
            while peek().raw ~= ")" and peek().type ~= "EOF" do
                local param = consume().raw
                local pReg = allocReg(childCtx)
                table.insert(childCtx.locals, { name = param, reg = pReg })
                childCtx.numParams = childCtx.numParams + 1
                if peek().raw == "," then consume(",") end
            end
            consume(")")
            parseStatementBlock(childCtx, { ["end"] = true })
            consume("end")
            emit(childCtx, ISA.OP_RETURN, 0, 0, 0)
            table.insert(ctx.protos, childCtx)
            local protoId = #ctx.protos
            local r = allocReg(ctx)
            emit(ctx, ISA.OP_CLOSURE, r, protoId, 0)
            return r
        elseif tok.type == "IDENT" then
            local id = consume().raw
            local var = resolveVariable(ctx, id)
            local r = allocReg(ctx)
            if var.scope == "LOCAL" then
                emit(ctx, ISA.OP_MOVE, r, var.reg, 0)
            elseif var.scope == "UPVAL" then
                emit(ctx, ISA.OP_GETUPVAL, r, var.index, 0)
            else
                local k = addConstant(ctx, id)
                emit(ctx, ISA.OP_GETGLOBAL, r, k, 0)
            end
            return r
        elseif tok.raw == "(" then
            consume("(")
            local r = parseExpr(ctx, 0)
            consume(")")
            return r
        else
            error("[Parser Error]: Unexpected token near: " .. tostring(tok.raw))
        end
    end

    local function parsePostfix(ctx)
        local baseReg = parsePrimary(ctx)
        while true do
            local nextTok = peek()
            if nextTok.raw == "(" then
                consume("(")
                local args = {}
                while peek().raw ~= ")" and peek().type ~= "EOF" do
                    table.insert(args, parseExpr(ctx, 0))
                    if peek().raw == "," then consume(",") end
                end
                consume(")")
                local callBase = allocReg(ctx)
                emit(ctx, ISA.OP_MOVE, callBase, baseReg, 0)
                for _, argReg in ipairs(args) do
                    local dest = allocReg(ctx)
                    emit(ctx, ISA.OP_MOVE, dest, argReg, 0)
                end
                emit(ctx, ISA.OP_CALL, callBase, #args, 1)
                baseReg = callBase
            elseif nextTok.raw == "." then
                consume(".")
                local field = consume().raw
                local k = addConstant(ctx, field)
                local kr = allocReg(ctx)
                emit(ctx, ISA.OP_LOADK, kr, k, 0)
                local r = allocReg(ctx)
                emit(ctx, ISA.OP_GETTABLE, r, baseReg, kr)
                baseReg = r
            elseif nextTok.raw == ":" then
                consume(":")
                local method = consume().raw
                consume("(")
                local args = {}
                while peek().raw ~= ")" and peek().type ~= "EOF" do
                    table.insert(args, parseExpr(ctx, 0))
                    if peek().raw == "," then consume(",") end
                end
                consume(")")
                local k = addConstant(ctx, method)
                local kr = allocReg(ctx)
                emit(ctx, ISA.OP_LOADK, kr, k, 0)
                local fnReg = allocReg(ctx)
                emit(ctx, ISA.OP_GETTABLE, fnReg, baseReg, kr)
                local callBase = allocReg(ctx)
                emit(ctx, ISA.OP_MOVE, callBase, fnReg, 0)
                local selfReg = allocReg(ctx)
                emit(ctx, ISA.OP_MOVE, selfReg, baseReg, 0)
                for _, aReg in ipairs(args) do
                    local d = allocReg(ctx)
                    emit(ctx, ISA.OP_MOVE, d, aReg, 0)
                end
                emit(ctx, ISA.OP_CALL, callBase, #args + 1, 1)
                baseReg = callBase
            elseif nextTok.raw == "[" then
                consume("[")
                local idxReg = parseExpr(ctx, 0)
                consume("]")
                local r = allocReg(ctx)
                emit(ctx, ISA.OP_GETTABLE, r, baseReg, idxReg)
                baseReg = r
            else
                break
            end
        end
        return baseReg
    end

    parseExpr = function(ctx, minPrec)
        local leftReg
        if peek().raw == "not" or peek().raw == "-" or peek().raw == "#" then
            local op = consume().raw
            local subReg = parseExpr(ctx, 8)
            leftReg = allocReg(ctx)
            if op == "not" then
                emit(ctx, ISA.OP_NOT, leftReg, subReg, 0)
            elseif op == "-" then
                emit(ctx, ISA.OP_UNM, leftReg, subReg, 0)
            elseif op == "#" then
                emit(ctx, ISA.OP_LEN, leftReg, subReg, 0)
            end
        else
            leftReg = parsePostfix(ctx)
        end

        while true do
            local opTok = peek()
            local prec = PRECEDENCE[opTok.raw]
            if not prec or prec < minPrec then break end
            consume()
            local rightReg = parseExpr(ctx, prec + 1)
            local resReg = allocReg(ctx)
            local rawOp = opTok.raw

            if rawOp == "+" then emit(ctx, ISA.OP_ADD, resReg, leftReg, rightReg)
            elseif rawOp == "-" then emit(ctx, ISA.OP_SUB, resReg, leftReg, rightReg)
            elseif rawOp == "*" then emit(ctx, ISA.OP_MUL, resReg, leftReg, rightReg)
            elseif rawOp == "/" then emit(ctx, ISA.OP_DIV, resReg, leftReg, rightReg)
            elseif rawOp == "%" then emit(ctx, ISA.OP_MOD, resReg, leftReg, rightReg)
            elseif rawOp == "^" then emit(ctx, ISA.OP_POW, resReg, leftReg, rightReg)
            elseif rawOp == ".." then emit(ctx, ISA.OP_CONCAT, resReg, leftReg, rightReg)
            elseif rawOp == "==" then emit(ctx, ISA.OP_EQ, resReg, leftReg, rightReg)
            elseif rawOp == "<" then emit(ctx, ISA.OP_LT, resReg, leftReg, rightReg)
            elseif rawOp == "<=" then emit(ctx, ISA.OP_LE, resReg, leftReg, rightReg)
            elseif rawOp == ">=" then emit(ctx, ISA.OP_LE, resReg, rightReg, leftReg)
            elseif rawOp == ">" then emit(ctx, ISA.OP_LT, resReg, rightReg, leftReg)
            elseif rawOp == "~=" then
                emit(ctx, ISA.OP_EQ, resReg, leftReg, rightReg)
                emit(ctx, ISA.OP_NOT, resReg, resReg, 0)
            end
            leftReg = resReg
        end
        return leftReg
    end

    parseStatementBlock = function(ctx, endTokens)
        while peek().type ~= "EOF" and not (endTokens and endTokens[peek().raw]) do
            local tok = peek()
            if tok.raw == ";" then
                consume(";")
            elseif tok.raw == "do" then
                consume("do")
                parseStatementBlock(ctx, { ["end"] = true })
                consume("end")
            elseif tok.raw == "local" then
                consume("local")
                if peek().raw == "function" then
                    consume("function")
                    local name = consume().raw
                    local locReg = allocReg(ctx)
                    table.insert(ctx.locals, { name = name, reg = locReg })
                    local childCtx = newProtoContext(ctx)
                    consume("(")
                    while peek().raw ~= ")" and peek().type ~= "EOF" do
                        local param = consume().raw
                        local pReg = allocReg(childCtx)
                        table.insert(childCtx.locals, { name = param, reg = pReg })
                        childCtx.numParams = childCtx.numParams + 1
                        if peek().raw == "," then consume(",") end
                    end
                    consume(")")
                    parseStatementBlock(childCtx, { ["end"] = true })
                    consume("end")
                    emit(childCtx, ISA.OP_RETURN, 0, 0, 0)
                    table.insert(ctx.protos, childCtx)
                    emit(ctx, ISA.OP_CLOSURE, locReg, #ctx.protos, 0)
                else
                    local names = {}
                    while true do
                        table.insert(names, consume().raw)
                        if peek().raw == "," then consume(",") else break end
                    end
                    local values = {}
                    if peek().raw == "=" then
                        consume("=")
                        while true do
                            table.insert(values, parseExpr(ctx, 0))
                            if peek().raw == "," then consume(",") else break end
                        end
                    end
                    for idx, name in ipairs(names) do
                        local locReg = allocReg(ctx)
                        table.insert(ctx.locals, { name = name, reg = locReg })
                        if values[idx] then
                            emit(ctx, ISA.OP_MOVE, locReg, values[idx], 0)
                        else
                            emit(ctx, ISA.OP_LOADNIL, locReg, 0, 0)
                        end
                    end
                end
            elseif tok.raw == "return" then
                consume("return")
                local rets = {}
                while peek().type ~= "EOF" and not (endTokens and endTokens[peek().raw]) and peek().raw ~= ";" do
                    table.insert(rets, parseExpr(ctx, 0))
                    if peek().raw == "," then consume(",") else break end
                end
                local base = allocReg(ctx)
                for idx, r in ipairs(rets) do
                    local dest = (idx == 1) and base or allocReg(ctx)
                    emit(ctx, ISA.OP_MOVE, dest, r, 0)
                end
                emit(ctx, ISA.OP_RETURN, base, #rets, 0)
            elseif tok.raw == "if" then
                consume("if")
                local condReg = parseExpr(ctx, 0)
                consume("then")
                local jmpIdx = emit(ctx, ISA.OP_JUMPIFNOT, condReg, 0, 0)
                parseStatementBlock(ctx, { ["elseif"] = true, ["else"] = true, ["end"] = true })
                local exitJmps = {}
                while peek().raw == "elseif" do
                    table.insert(exitJmps, emit(ctx, ISA.OP_JUMP, 0, 0, 0))
                    ctx.code[jmpIdx].b = #ctx.code + 1
                    consume("elseif")
                    condReg = parseExpr(ctx, 0)
                    consume("then")
                    jmpIdx = emit(ctx, ISA.OP_JUMPIFNOT, condReg, 0, 0)
                    parseStatementBlock(ctx, { ["elseif"] = true, ["else"] = true, ["end"] = true })
                end
                if peek().raw == "else" then
                    table.insert(exitJmps, emit(ctx, ISA.OP_JUMP, 0, 0, 0))
                    ctx.code[jmpIdx].b = #ctx.code + 1
                    consume("else")
                    parseStatementBlock(ctx, { ["end"] = true })
                else
                    ctx.code[jmpIdx].b = #ctx.code + 1
                end
                consume("end")
                local targetPC = #ctx.code + 1
                for _, ej in ipairs(exitJmps) do
                    ctx.code[ej].a = targetPC
                end
            elseif tok.raw == "while" then
                consume("while")
                local loopTop = #ctx.code + 1
                local condReg = parseExpr(ctx, 0)
                consume("do")
                local jmpExit = emit(ctx, ISA.OP_JUMPIFNOT, condReg, 0, 0)
                parseStatementBlock(ctx, { ["end"] = true })
                consume("end")
                emit(ctx, ISA.OP_JUMP, loopTop, 0, 0)
                ctx.code[jmpExit].b = #ctx.code + 1
            elseif tok.raw == "for" then
                consume("for")
                local loopVar = consume().raw
                consume("=")
                local startReg = parseExpr(ctx, 0)
                consume(",")
                local endReg = parseExpr(ctx, 0)
                local stepReg
                if peek().raw == "," then
                    consume(",")
                    stepReg = parseExpr(ctx, 0)
                else
                    stepReg = allocReg(ctx)
                    local k = addConstant(ctx, 1)
                    emit(ctx, ISA.OP_LOADK, stepReg, k, 0)
                end
                consume("do")
                local curReg = allocReg(ctx)
                emit(ctx, ISA.OP_MOVE, curReg, startReg, 0)
                table.insert(ctx.locals, { name = loopVar, reg = curReg })
                local loopTop = #ctx.code + 1
                local cmpReg = allocReg(ctx)
                emit(ctx, ISA.OP_LE, cmpReg, curReg, endReg)
                local exitJmp = emit(ctx, ISA.OP_JUMPIFNOT, cmpReg, 0, 0)
                parseStatementBlock(ctx, { ["end"] = true })
                consume("end")
                emit(ctx, ISA.OP_ADD, curReg, curReg, stepReg)
                emit(ctx, ISA.OP_JUMP, loopTop, 0, 0)
                ctx.code[exitJmp].b = #ctx.code + 1
            else
                local name = peek().raw
                if peek(1).raw == "=" then
                    consume()
                    consume("=")
                    local valReg = parseExpr(ctx, 0)
                    local var = resolveVariable(ctx, name)
                    if var.scope == "LOCAL" then
                        emit(ctx, ISA.OP_MOVE, var.reg, valReg, 0)
                    elseif var.scope == "UPVAL" then
                        emit(ctx, ISA.OP_SETUPVAL, var.index, valReg, 0)
                    else
                        local k = addConstant(ctx, name)
                        emit(ctx, ISA.OP_SETGLOBAL, valReg, k, 0)
                    end
                else
                    parseExpr(ctx, 0)
                end
            end
        end
    end

    local rootCtx = newProtoContext(nil)
    parseStatementBlock(rootCtx, nil)
    emit(rootCtx, ISA.OP_HALT, 0, 0, 0)
    local fused = runInstructionFusion(rootCtx, ISA)
    return rootCtx, fused
end

return Parser
