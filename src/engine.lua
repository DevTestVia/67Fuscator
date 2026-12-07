local VMGen = require("src.vmgen")
local Minifier = require("src.minifier")

local Engine = {}

function Engine.Obfuscate(source)
    return VMGen.Obfuscate(source)
end

function Engine.Minify(source)
    return Minifier.Minify(source)
end

return Engine
