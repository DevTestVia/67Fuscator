local VMGen = require("vmgen")
local Minifier = require("minifier")

local Engine = {}

function Engine.Obfuscate(inputPath, outputPath)
    local f = io.open(inputPath, "rb")
    if not f then error("cannot open " .. inputPath) end
    local source = f:read("*a")
    f:close()

    local out, tokens, ops = VMGen.Obfuscate(source)

    local o = io.open(outputPath, "wb")
    o:write(out)
    o:close()
    return tokens, ops
end

function Engine.Minify(inputPath, outputPath)
    local f = io.open(inputPath, "rb")
    if not f then error("cannot open " .. inputPath) end
    local source = f:read("*a")
    f:close()

    local out = Minifier.Minify(source)
    local o = io.open(outputPath, "wb")
    o:write(out)
    o:close()
    return #out
end

return Engine
