local Serializer = {}

local function packU8(n) return string.char(n % 256) end
local function packU16(n) return string.char(math.floor(n / 256) % 256, n % 256) end

function Serializer.Serialize(proto, seed)
    local chunks = {}
    table.insert(chunks, packU8(proto.numParams))
    table.insert(chunks, packU8(proto.maxReg))

    table.insert(chunks, packU16(#proto.upvalues))
    for _, u in ipairs(proto.upvalues) do
        table.insert(chunks, packU8(u.isLocal and 1 or 0))
        table.insert(chunks, packU16(u.index))
    end

    table.insert(chunks, packU16(#proto.constants))
    for idx, k in ipairs(proto.constants) do
        local constKey = (seed * 17 + idx * 31) % 251 + 3
        if type(k) == "number" then
            table.insert(chunks, packU8(1))
            local s = tostring(k)
            local enc = {}
            for j = 1, #s do
                enc[j] = string.char((string.byte(s, j) + constKey + j) % 256)
            end
            table.insert(chunks, packU16(#enc))
            table.insert(chunks, table.concat(enc))
        elseif type(k) == "string" then
            table.insert(chunks, packU8(2))
            local enc = {}
            for j = 1, #k do
                enc[j] = string.char((string.byte(k, j) + constKey + j) % 256)
            end
            table.insert(chunks, packU16(#enc))
            table.insert(chunks, table.concat(enc))
        elseif type(k) == "boolean" then
            table.insert(chunks, packU8(3))
            table.insert(chunks, packU8(k and 1 or 0))
        else
            table.insert(chunks, packU8(0))
        end
    end

    table.insert(chunks, packU16(#proto.code))
    for _, ins in ipairs(proto.code) do
        local a = ins.a < 0 and (65536 + ins.a) or ins.a
        local b = ins.b < 0 and (65536 + ins.b) or ins.b
        local c = ins.c < 0 and (65536 + ins.c) or ins.c
        table.insert(chunks, packU8(ins.op))
        table.insert(chunks, packU16(a))
        table.insert(chunks, packU16(b))
        table.insert(chunks, packU8(c % 256))
    end

    table.insert(chunks, packU16(#proto.protos))
    for _, p in ipairs(proto.protos) do
        table.insert(chunks, Serializer.Serialize(p, seed))
    end

    return table.concat(chunks)
end

return Serializer
