local AstOptimizer = {}

local function isConstant(node)
    return node.kind == "number" or node.kind == "string" or node.kind == "boolean" or node.kind == "nil"
end

local function isTruthy(node)
    if node.kind == "nil" then return false end
    if node.kind == "boolean" then return node.value == true end
    return true
end

function AstOptimizer.OptimizeExpr(expr)
    if not expr then return nil end
    local k = expr.kind

    if k == "group" then
        local inner = AstOptimizer.OptimizeExpr(expr.expression)
        if isConstant(inner) then return inner end
        expr.expression = inner
        return expr
    elseif k == "unary" then
        local sub = AstOptimizer.OptimizeExpr(expr.expression)
        expr.expression = sub
        if isConstant(sub) then
            if expr.operator == "not" then
                return { kind = "boolean", value = not isTruthy(sub) }
            elseif expr.operator == "-" and sub.kind == "number" then
                return { kind = "number", value = -sub.value }
            elseif expr.operator == "#" and sub.kind == "string" then
                return { kind = "number", value = #sub.value }
            end
        end
        return expr
    elseif k == "binary" then
        local l = AstOptimizer.OptimizeExpr(expr.left)
        local r = AstOptimizer.OptimizeExpr(expr.right)
        expr.left = l
        expr.right = r

        if expr.operator == "and" then
            if isConstant(l) then
                return isTruthy(l) and r or l
            end
        elseif expr.operator == "or" then
            if isConstant(l) then
                return isTruthy(l) and l or r
            end
        end

        if isConstant(l) and isConstant(r) then
            local op = expr.operator
            if l.kind == "number" and r.kind == "number" then
                local n1, n2 = l.value, r.value
                local folded = nil
                if op == "+" then folded = n1 + n2
                elseif op == "-" then folded = n1 - n2
                elseif op == "*" then folded = n1 * n2
                elseif op == "/" and n2 ~= 0 then folded = n1 / n2
                elseif op == "//" and n2 ~= 0 then folded = math.floor(n1 / n2)
                elseif op == "%" and n2 ~= 0 then folded = n1 % n2
                elseif op == "^" then folded = n1 ^ n2
                elseif op == "<" then return { kind = "boolean", value = n1 < n2 }
                elseif op == "<=" then return { kind = "boolean", value = n1 <= n2 }
                elseif op == ">" then return { kind = "boolean", value = n1 > n2 }
                elseif op == ">=" then return { kind = "boolean", value = n1 >= n2 }
                end
                if folded and folded == folded and math.abs(folded) ~= math.huge then
                    return { kind = "number", value = folded }
                end
            end
            if op == ".." and (l.kind == "string" or l.kind == "number") and (r.kind == "string" or r.kind == "number") then
                return { kind = "string", value = tostring(l.value) .. tostring(r.value) }
            end
            if op == "==" then
                if l.kind == r.kind then return { kind = "boolean", value = l.value == r.value } end
            elseif op == "~=" then
                if l.kind == r.kind then return { kind = "boolean", value = l.value ~= r.value } end
            end
        end
        return expr
    elseif k == "table" then
        for _, f in ipairs(expr.fields) do
            f.value = AstOptimizer.OptimizeExpr(f.value)
            if f.key then f.key = AstOptimizer.OptimizeExpr(f.key) end
        end
        return expr
    elseif k == "index" then
        expr.object = AstOptimizer.OptimizeExpr(expr.object)
        expr.key = AstOptimizer.OptimizeExpr(expr.key)
        return expr
    elseif k == "call" or k == "methodcall" then
        if expr.callee then expr.callee = AstOptimizer.OptimizeExpr(expr.callee) end
        if expr.object then expr.object = AstOptimizer.OptimizeExpr(expr.object) end
        for i, a in ipairs(expr.arguments) do expr.arguments[i] = AstOptimizer.OptimizeExpr(a) end
        return expr
    elseif k == "function" then
        expr.body = AstOptimizer.OptimizeBlock(expr.body)
        return expr
    end
    return expr
end

function AstOptimizer.OptimizeBlock(body)
    local out = {}
    for _, stmt in ipairs(body) do
        local k = stmt.kind
        if k == "block" then
            stmt.body = AstOptimizer.OptimizeBlock(stmt.body)
            out[#out + 1] = stmt
        elseif k == "local" then
            for i, v in ipairs(stmt.values) do stmt.values[i] = AstOptimizer.OptimizeExpr(v) end
            out[#out + 1] = stmt
        elseif k == "localfunction" then
            stmt.value = AstOptimizer.OptimizeExpr(stmt.value)
            out[#out + 1] = stmt
        elseif k == "assign" then
            for i, t in ipairs(stmt.targets) do stmt.targets[i] = AstOptimizer.OptimizeExpr(t) end
            for i, v in ipairs(stmt.values) do stmt.values[i] = AstOptimizer.OptimizeExpr(v) end
            out[#out + 1] = stmt
        elseif k == "callstatement" then
            stmt.expression = AstOptimizer.OptimizeExpr(stmt.expression)
            out[#out + 1] = stmt
        elseif k == "return" then
            for i, v in ipairs(stmt.values) do stmt.values[i] = AstOptimizer.OptimizeExpr(v) end
            out[#out + 1] = stmt
            break
        elseif k == "while" then
            local cond = AstOptimizer.OptimizeExpr(stmt.condition)
            if not (isConstant(cond) and not isTruthy(cond)) then
                stmt.condition = cond
                stmt.body = AstOptimizer.OptimizeBlock(stmt.body)
                out[#out + 1] = stmt
            end
        elseif k == "repeat" then
            stmt.body = AstOptimizer.OptimizeBlock(stmt.body)
            stmt.condition = AstOptimizer.OptimizeExpr(stmt.condition)
            out[#out + 1] = stmt
        elseif k == "numericfor" then
            stmt.initial = AstOptimizer.OptimizeExpr(stmt.initial)
            stmt.limit = AstOptimizer.OptimizeExpr(stmt.limit)
            if stmt.step then stmt.step = AstOptimizer.OptimizeExpr(stmt.step) end
            stmt.body = AstOptimizer.OptimizeBlock(stmt.body)
            out[#out + 1] = stmt
        elseif k == "genericfor" then
            for i, v in ipairs(stmt.iterators) do stmt.iterators[i] = AstOptimizer.OptimizeExpr(v) end
            stmt.body = AstOptimizer.OptimizeBlock(stmt.body)
            out[#out + 1] = stmt
        elseif k == "if" then
            local preserved = {}
            local resolved = false
            for _, clause in ipairs(stmt.clauses) do
                clause.condition = AstOptimizer.OptimizeExpr(clause.condition)
                if isConstant(clause.condition) then
                    if isTruthy(clause.condition) then
                        clause.body = AstOptimizer.OptimizeBlock(clause.body)
                        preserved[#preserved + 1] = clause
                        resolved = true
                        break
                    end
                else
                    clause.body = AstOptimizer.OptimizeBlock(clause.body)
                    preserved[#preserved + 1] = clause
                end
            end
            if resolved then
                if #preserved == 1 and isConstant(preserved[1].condition) and isTruthy(preserved[1].condition) then
                    out[#out + 1] = { kind = "block", body = preserved[1].body }
                else
                    stmt.clauses = preserved
                    stmt.elseBody = nil
                    out[#out + 1] = stmt
                end
            elseif #preserved == 0 then
                if stmt.elseBody then
                    out[#out + 1] = { kind = "block", body = AstOptimizer.OptimizeBlock(stmt.elseBody) }
                end
            else
                if stmt.elseBody then stmt.elseBody = AstOptimizer.OptimizeBlock(stmt.elseBody) end
                stmt.clauses = preserved
                out[#out + 1] = stmt
            end
        else
            out[#out + 1] = stmt
        end
    end
    return out
end

return AstOptimizer
