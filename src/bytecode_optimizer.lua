local BytecodeOptimizer = {}

function BytecodeOptimizer.Optimize(proto, ISA)
    for _, child in ipairs(proto.protos) do
        BytecodeOptimizer.Optimize(child, ISA)
    end

    local code = proto.code

    for _ = 1, 4 do
        local incoming = {}
        for _, ins in ipairs(code) do
            if ins.op == ISA.OP_JUMP then
                incoming[ins.a] = (incoming[ins.a] or 0) + 1
            elseif ins.op == ISA.OP_JUMPIF or ins.op == ISA.OP_JUMPIFNOT then
                incoming[ins.b] = (incoming[ins.b] or 0) + 1
            end
        end

        for i = 1, #code - 2 do
            local ins = code[i]
            local nextIns = code[i + 1]
            if ins.op == ISA.OP_JUMPIFNOT and ins.b == i + 2 and nextIns.op == ISA.OP_JUMP and not incoming[i + 1] then
                ins.op = ISA.OP_JUMPIF
                ins.b = nextIns.a
                nextIns.op = "NOP"
            elseif ins.op == ISA.OP_JUMPIF and ins.b == i + 2 and nextIns.op == ISA.OP_JUMP and not incoming[i + 1] then
                ins.op = ISA.OP_JUMPIFNOT
                ins.b = nextIns.a
                nextIns.op = "NOP"
            end
        end

        for i = 1, #code do
            local ins = code[i]
            if ins.op == ISA.OP_JUMP and ins.a == i + 1 then
                ins.op = "NOP"
            elseif (ins.op == ISA.OP_JUMPIF or ins.op == ISA.OP_JUMPIFNOT) and ins.b == i + 1 then
                ins.op = "NOP"
            elseif ins.op == ISA.OP_MOVE and ins.a == ins.b then
                ins.op = "NOP"
            end
        end

        local function chase(target, seen)
            seen = seen or {}
            while target <= #code and not seen[target] do
                seen[target] = true
                local ins = code[target]
                if not ins then break end
                if ins.op == ISA.OP_JUMP then
                    target = ins.a
                elseif ins.op == "NOP" then
                    target = target + 1
                else
                    break
                end
            end
            return target
        end

        for _, ins in ipairs(code) do
            if ins.op == ISA.OP_JUMP then ins.a = chase(ins.a)
            elseif ins.op == ISA.OP_JUMPIF or ins.op == ISA.OP_JUMPIFNOT then ins.b = chase(ins.b) end
        end

        local reachable = {}
        local queue = { 1 }
        reachable[1] = true
        while #queue > 0 do
            local pc = table.remove(queue)
            local ins = code[pc]
            if ins and ins.op ~= "NOP" then
                local isTerminal = (ins.op == ISA.OP_JUMP or ins.op == ISA.OP_RETURN or ins.op == ISA.OP_HALT)
                local target = nil
                if ins.op == ISA.OP_JUMP then target = ins.a
                elseif ins.op == ISA.OP_JUMPIF or ins.op == ISA.OP_JUMPIFNOT then target = ins.b end

                if target and not reachable[target] and target <= #code then
                    reachable[target] = true
                    queue[#queue + 1] = target
                end
                if not isTerminal then
                    local nxt = pc + 1
                    while nxt <= #code and code[nxt].op == "NOP" do nxt = nxt + 1 end
                    if nxt <= #code and not reachable[nxt] then
                        reachable[nxt] = true
                        queue[#queue + 1] = nxt
                    end
                end
            end
        end

        for i = 1, #code do
            if not reachable[i] then code[i].op = "NOP" end
        end

        local newCode = {}
        local remap = {}
        local count = 1
        for oldPC = 1, #code do
            if code[oldPC].op ~= "NOP" then
                remap[oldPC] = count
                count = count + 1
            end
        end
        remap[#code + 1] = count

        for oldPC = #code, 1, -1 do
            if code[oldPC].op == "NOP" then remap[oldPC] = remap[oldPC + 1] or count end
        end

        for oldPC = 1, #code do
            local ins = code[oldPC]
            if ins.op ~= "NOP" then
                if ins.op == ISA.OP_JUMP then ins.a = remap[ins.a] or ins.a
                elseif ins.op == ISA.OP_JUMPIF or ins.op == ISA.OP_JUMPIFNOT then ins.b = remap[ins.b] or ins.b end
                newCode[#newCode + 1] = ins
            end
        end
        code = newCode
        proto.code = code
    end

    local usedConstants = {}
    for _, ins in ipairs(proto.code) do
        if ins.op == ISA.OP_LOADK or ins.op == ISA.OP_GETGLOBAL or ins.op == ISA.OP_SETGLOBAL then
            usedConstants[ins.b] = true
        end
    end
    local newConstants = {}
    local constRemap = {}
    for oldIdx, val in ipairs(proto.constants) do
        if usedConstants[oldIdx] then
            newConstants[#newConstants + 1] = val
            constRemap[oldIdx] = #newConstants
        end
    end
    for _, ins in ipairs(proto.code) do
        if ins.op == ISA.OP_LOADK or ins.op == ISA.OP_GETGLOBAL or ins.op == ISA.OP_SETGLOBAL then
            ins.b = constRemap[ins.b] or ins.b
        end
    end
    proto.constants = newConstants

    local threeRegOps = {
        [ISA.OP_GETTABLE] = true, [ISA.OP_SETTABLE] = true,
        [ISA.OP_ADD] = true, [ISA.OP_SUB] = true, [ISA.OP_MUL] = true,
        [ISA.OP_DIV] = true, [ISA.OP_IDIV] = true, [ISA.OP_MOD] = true,
        [ISA.OP_POW] = true, [ISA.OP_CONCAT] = true,
        [ISA.OP_EQ] = true, [ISA.OP_LT] = true, [ISA.OP_LE] = true
    }
    local twoRegOps = {
        [ISA.OP_MOVE] = true, [ISA.OP_SETUPVAL] = true,
        [ISA.OP_NOT] = true, [ISA.OP_UNM] = true, [ISA.OP_LEN] = true
    }

    local maxUsedReg = 0
    local function mark(r)
        if type(r) == "number" and r >= 0 and r < 1000 then
            maxUsedReg = math.max(maxUsedReg, r)
        end
    end
    for _, ins in ipairs(proto.code) do
        local op = ins.op
        if op ~= ISA.OP_JUMP and op ~= ISA.OP_HALT then
            mark(ins.a)
        end
        if twoRegOps[op] then
            mark(ins.b)
        elseif threeRegOps[op] then
            mark(ins.b)
            mark(ins.c)
        elseif op == ISA.OP_CALL then
            for r = ins.a, ins.a + ins.b do mark(r) end
        elseif op == ISA.OP_RETURN then
            for r = ins.a, ins.a + ins.b - 1 do mark(r) end
        end
    end
    proto.maxReg = maxUsedReg + 1
end

return BytecodeOptimizer
