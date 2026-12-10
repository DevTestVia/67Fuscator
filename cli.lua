package.path = "./?.lua;./src/?.lua;" .. package.path
local Engine = require("engine")

local inputPath = arg[1]
local outputPath = arg[2]
local mode = arg[3] or "obfuscate"

if not inputPath or not outputPath then
    print("Usage: lua5.1 cli.lua <input.lua> <output.lua> [obfuscate|minify]")
    os.exit(1)
end

if mode == "minify" then
    local ok, result = pcall(Engine.Minify, inputPath, outputPath)
    if not ok then
        print("Minify failed: " .. tostring(result))
        os.exit(1)
    end
    print("Minified " .. inputPath .. " -> " .. outputPath .. " (" .. result .. " bytes)")
else
    local ok, tokens, ops = pcall(Engine.Obfuscate, inputPath, outputPath)
    if not ok then
        print("Obfuscation failed: " .. tostring(tokens))
        os.exit(1)
    end
    print(string.format("Obfuscated %d tokens | %d ops -> %s", tokens, ops, outputPath))
end
