-- Parse luac5.1 binary output into Chunk IR
local IR = require("bytecode.ir")
local Opcodes = require("bytecode.opcodes")

local Reader = {}

local function readByte(f)
    local b = f:read(1)
    if not b then error("unexpected EOF") end
    return string.byte(b)
end

local function readU32(f)
    local b = f:read(4)
    if not b or #b < 4 then error("unexpected EOF") end
    local b1, b2, b3, b4 = string.byte(b, 1, 4)
    return b1 + b2*256 + b3*65536 + b4*16777216
end

local function readString(f)
    local len = readU32(f)
    if len == 0 then return nil end
    local s = f:read(len - 1)
    f:read(1)
    return s
end

local function readDouble(f)
    -- Lua 5.1 number is 8 bytes (double), little-endian
    local b = f:read(8)
    if not b or #b < 8 then error("unexpected EOF") end
    local b1, b2, b3, b4, b5, b6, b7, b8 = string.byte(b, 1, 8)
    local lo = b1 + b2*256 + b3*65536 + b4*16777216
    local hi = b5 + b6*256 + b7*65536 + b8*16777216
    local sign = (hi >= 2147483648) and -1 or 1
    if sign < 0 then hi = hi - 2147483648 end
    local exp = math.floor(hi / 1048576)
    local mant = (hi % 1048576) * 4294967296 + lo
    if exp == 0 then return 0 end
    if exp == 2047 then return 0/0 end
    return sign * (1 + mant / 2^52) * 2^(exp - 1023)
end

local function readFunction(f)
    local chunk = IR.Chunk.new()
    chunk.source = readString(f) or ""
    local lineDefined = readU32(f)
    local lastLineDefined = readU32(f)
    chunk.numUpvalues = readByte(f)
    chunk.numParams = readByte(f)
    chunk.isVararg = readByte(f) ~= 0
    chunk.maxStackSize = readByte(f)

    local numInstructions = readU32(f)
    for i = 1, numInstructions do
        local raw = readU32(f)
        local op = raw % 64
        local a = math.floor(raw / 64) % 256
        local c = math.floor(raw / 16384) % 512
        local b = math.floor(raw / 8388608) % 512
        -- Lua 5.1 ABC: op:6, A:8, C:9, B:9
        -- raw layout: op(6) | A(8) | C(9) | B(9)
        chunk.instructions[i] = { op = op, a = a, b = b, c = c }
    end

    local numConstants = readU32(f)
    for i = 1, numConstants do
        local t = readByte(f)
        if t == 0 then
            chunk.constants[i] = { type = "nil" }
        elseif t == 1 then
            chunk.constants[i] = { type = "boolean", value = readByte(f) ~= 0 }
        elseif t == 3 then
            chunk.constants[i] = { type = "number", value = readDouble(f) }
        elseif t == 4 then
            chunk.constants[i] = { type = "string", value = readString(f) }
        else
            error("unknown constant type: " .. t)
        end
    end

    local numProtos = readU32(f)
    for i = 1, numProtos do
        chunk.protos[i] = readFunction(f)
    end

    -- Debug info (skip)
    local numLineInfo = readU32(f)
    f:read(numLineInfo * 4)
    local numLocals = readU32(f)
    for i = 1, numLocals do
        readString(f); readU32(f); readU32(f)
    end
    local numUpvalueNames = readU32(f)
    for i = 1, numUpvalueNames do readString(f) end

    return chunk
end

function Reader.Read(path)
    local f = io.open(path, "rb")
    if not f then error("cannot open " .. path) end
    local header = f:read(12)
    if not header or header:sub(1, 4) ~= "\27Lua" then
        error("not a luac file")
    end
    if string.byte(header, 5) ~= 0x51 then
        error("expected Lua 5.1 bytecode")
    end
    local chunk = readFunction(f)
    f:close()
    return chunk
end

return Reader
