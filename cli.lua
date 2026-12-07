package.path = "./?.lua;./src/?.lua;" .. package.path
local Engine = require("engine")

local inputPath = arg[1]
local outputPath = arg[2]
local mode = arg[3] or "obfuscate"

if not inputPath or not outputPath then
    print("Usage: lua5.1 cli.lua <input.lua> <output.lua> [obfuscate|minify]")
    os.exit(1)
end

local f = io.open(inputPath, "rb")
if not f then
    print("Error: cannot open " .. inputPath)
    os.exit(1)
end
local source = f:read("*a")
f:close()

if mode == "minify" then
    local out = Engine.Minify(source)
    local o = io.open(outputPath, "wb")
    o:write(out)
    o:close()
    print(string.format("Minified %d -> %d bytes", #source, #out))
else
    local ok, result, tokens, ops, fused, arch = pcall(Engine.Obfuscate, source)
    if not ok then
        print("Obfuscation failed: " .. tostring(result))
        os.exit(1)
    end
    local o = io.open(outputPath, "wb")
    o:write(result)
    o:close()
    print(string.format("Obfuscated %s | %d tokens | %d ops | %d fused", arch, tokens, ops, fused))
end
