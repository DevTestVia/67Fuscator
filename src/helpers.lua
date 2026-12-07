local Helpers = {}

Helpers.B36_CHARS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

function Helpers.toBase36(n)
    if n == 0 then return "0" end
    local s = ""
    while n > 0 do
        local rem = n % 36
        s = Helpers.B36_CHARS:sub(rem + 1, rem + 1) .. s
        n = math.floor(n / 36)
    end
    return s
end

function Helpers.bit_xor(a, b)
    local p, c = 1, 0
    while a > 0 and b > 0 do
        local ra, rb = a % 2, b % 2
        if ra ~= rb then c = c + p end
        a, b, p = (a - ra) / 2, (b - rb) / 2, p * 2
    end
    if a < b then a = b end
    while a > 0 do
        local ra = a % 2
        if ra > 0 then c = c + p end
        a, p = (a - ra) / 2, p * 2
    end
    return c
end

function Helpers.makeRandIdent(prefix)
    local p = prefix or "_v"
    return p .. tostring(math.random(100, 999))
end

function Helpers.shuffleList(list)
    for i = #list, 2, -1 do
        local j = math.random(1, i)
        list[i], list[j] = list[j], list[i]
    end
    return list
end

return Helpers
