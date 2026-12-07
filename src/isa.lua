local ISA = {}

function ISA.new()
    local usedOps = {}
    local function newOp()
        while true do
            local op = math.random(10, 250)
            if not usedOps[op] then
                usedOps[op] = true
                return op
            end
        end
    end

    return {
        OP_LOADK              = newOp(),
        OP_LOADBOOL           = newOp(),
        OP_LOADNIL            = newOp(),
        OP_MOVE               = newOp(),
        OP_GETGLOBAL          = newOp(),
        OP_SETGLOBAL          = newOp(),
        OP_GETUPVAL           = newOp(),
        OP_SETUPVAL           = newOp(),
        OP_NEWTABLE           = newOp(),
        OP_GETTABLE           = newOp(),
        OP_SETTABLE           = newOp(),
        OP_ADD                = newOp(),
        OP_SUB                = newOp(),
        OP_MUL                = newOp(),
        OP_DIV                = newOp(),
        OP_MOD                = newOp(),
        OP_POW                = newOp(),
        OP_CONCAT             = newOp(),
        OP_NOT                = newOp(),
        OP_UNM                = newOp(),
        OP_LEN                = newOp(),
        OP_EQ                 = newOp(),
        OP_LT                 = newOp(),
        OP_LE                 = newOp(),
        OP_JUMP               = newOp(),
        OP_JUMPIFNOT          = newOp(),
        OP_CLOSURE            = newOp(),
        OP_CALL               = newOp(),
        OP_RETURN             = newOp(),
        OP_HALT               = newOp(),
        OP_FUSED_SETGLOBAL_K  = newOp(),
        OP_FUSED_ADDK         = newOp()
    }
end

return ISA
