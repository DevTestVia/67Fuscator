-- Instruction, Chunk, Constant IR for the VM generator
local IR = {}

local Chunk = {}
Chunk.__index = Chunk

function Chunk.new()
    return setmetatable({
        instructions = {},
        constants = {},
        protos = {},
        numParams = 0,
        numUpvalues = 0,
        isVararg = false,
        maxStackSize = 0,
        source = "",
    }, Chunk)
end

function Chunk:addInstruction(op, a, b, c)
    local ins = { op = op, a = a or 0, b = b or 0, c = c or 0 }
    table.insert(self.instructions, ins)
    return ins
end

function Chunk:addConstant(value)
    table.insert(self.constants, value)
    return #self.constants
end

local Constant = {}
Constant.__index = Constant

function Constant.new(t, value)
    return setmetatable({ type = t, value = value }, Constant)
end

IR.Chunk = Chunk
IR.Constant = Constant

return IR
