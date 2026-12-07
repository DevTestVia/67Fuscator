local CFF = {}

function CFF.generate(blocks, stateVar)
    local count = #blocks
    local uniqueNums = {}
    local used = {}
    while #uniqueNums < (count + 1) do
        local r = math.random(1, 999)
        if not used[r] then
            used[r] = true
            table.insert(uniqueNums, r)
        end
    end

    local exitState = uniqueNums[count + 1]
    local stateItems = {}
    for i = 1, count do
        local nxt = (i == count) and exitState or uniqueNums[i + 1]
        table.insert(stateItems, {
            state = uniqueNums[i],
            code = blocks[i] .. ";" .. stateVar .. "=" .. nxt .. ";"
        })
    end
    table.insert(stateItems, { state = exitState, code = "break;" })
    table.sort(stateItems, function(a, b) return a.state < b.state end)

    local function buildTree(list)
        if #list == 1 then
            return list[1].code
        elseif #list == 2 then
            return "if " .. stateVar .. "<=" .. list[1].state .. " then " .. list[1].code .. " else " .. list[2].code .. " end"
        else
            local mid = math.floor(#list / 2)
            local left, right = {}, {}
            for i = 1, mid do table.insert(left, list[i]) end
            for i = mid + 1, #list do table.insert(right, list[i]) end
            return "if " .. stateVar .. "<=" .. list[mid].state .. " then " .. buildTree(left) .. " else " .. buildTree(right) .. " end"
        end
    end

    return "local " .. stateVar .. "=" .. uniqueNums[1] .. " while true do " .. buildTree(stateItems) .. " end"
end

return CFF
