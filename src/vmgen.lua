local Helpers = require("src.helpers")
local CFF = require("src.cff")
local ISA = require("src.isa")
local Lexer = require("src.lexer")
local Parser = require("src.parser")
local Serializer = require("src.serializer")

local VMGen = {}

local function lzwCompressUppercase(str)
    if #str == 0 then return "" end
    local dict = {}
    for i = 0, 255 do dict[string.char(i)] = i end
    local dictSize = 256
    local w = ""
    local codes = {}
    for i = 1, #str do
        local c = str:sub(i, i)
        local wc = w .. c
        if dict[wc] then
            w = wc
        else
            table.insert(codes, dict[w])
            dict[wc] = dictSize
            dictSize = dictSize + 1
            w = c
        end
    end
    if w ~= "" then table.insert(codes, dict[w]) end
    local out = {}
    for _, code in ipairs(codes) do
        local b36 = Helpers.toBase36(code)
        local len36 = Helpers.toBase36(#b36)
        table.insert(out, len36 .. b36)
    end
    return table.concat(out):upper()
end

function VMGen.Obfuscate(sourceCode)
    if #sourceCode == 0 then return "", 0, 0 end

    local seed = math.random(15, 235)
    local ISA_TABLE = ISA.new()

    local tokens = Lexer.Tokenize(sourceCode)
    local rootProto, fusedCount = Parser.Compile(tokens, ISA_TABLE)
    local rawBytecode = Serializer.Serialize(rootProto, seed)

    local checksum = 123456789
    for i = 1, #rawBytecode do
        checksum = (checksum * 31 + string.byte(rawBytecode, i)) % 1000000007
    end

    local keys = {}
    for i = 1, math.random(4, 7) do table.insert(keys, math.random(35, 245)) end
    local xored = {}
    for i = 1, #rawBytecode do
        xored[i] = string.char(Helpers.bit_xor(string.byte(rawBytecode, i), keys[(i - 1) % #keys + 1]))
    end

    local payload = lzwCompressUppercase(table.concat(xored))
    local keyListStr = "{" .. table.concat(keys, ",") .. "}"

    local v_state   = Helpers.makeRandIdent("bb")
    local v_r_state = Helpers.makeRandIdent("bk")
    local v_bd_st   = Helpers.makeRandIdent("bn")
    local v_h_state = Helpers.makeRandIdent("bh")
    local v_bc      = Helpers.makeRandIdent("bc")
    local v_bd      = Helpers.makeRandIdent("bd")
    local v_be      = Helpers.makeRandIdent("be")
    local v_bf      = Helpers.makeRandIdent("bf")
    local v_bg      = Helpers.makeRandIdent("bg")
    local v_bh      = Helpers.makeRandIdent("bh")
    local v_bi      = Helpers.makeRandIdent("bi")
    local v_bj      = Helpers.makeRandIdent("bj")
    local v_bl      = Helpers.makeRandIdent("bl")
    local v_bm      = Helpers.makeRandIdent("bm")
    local v_bn      = Helpers.makeRandIdent("bn")
    local v_ca      = Helpers.makeRandIdent("ca")
    local v_cb      = Helpers.makeRandIdent("cb")
    local v_cc      = Helpers.makeRandIdent("cc")
    local v_ptr     = Helpers.makeRandIdent("p")
    local v_u8      = Helpers.makeRandIdent("u8")
    local v_u16     = Helpers.makeRandIdent("u16")
    local v_readP   = Helpers.makeRandIdent("rdP")
    local v_stk     = Helpers.makeRandIdent("cstk")
    local v_curP    = Helpers.makeRandIdent("curP")
    local v_ip      = Helpers.makeRandIdent("ip")
    local v_R       = Helpers.makeRandIdent("R")
    local v_U       = Helpers.makeRandIdent("U")
    local v_ins     = Helpers.makeRandIdent("ins")
    local v_op      = Helpers.makeRandIdent("op")
    local v_chk     = Helpers.makeRandIdent("chk")

    local bd_blocks = {
        "if " .. v_bg .. ">#" .. v_bc .. " then return nil end " .. v_bl .. "=v(g(" .. v_bc .. "," .. v_bg .. "," .. v_bg .. "),36) if not " .. v_bl .. " then return nil end",
        v_bg .. "=" .. v_bg .. "+1",
        v_bm .. "=v(g(" .. v_bc .. "," .. v_bg .. "," .. v_bg .. "+" .. v_bl .. "-1),36)",
        v_bg .. "=" .. v_bg .. "+" .. v_bl
    }
    local bd_cff = CFF.generate(bd_blocks, v_bd_st)

    local r_blocks = {
        v_bf .. "," .. v_bj .. "," .. v_be .. "='','',{} " .. v_bi .. "={} " .. v_bh .. "=256 for i=0," .. v_bh .. "-1 do " .. v_bi .. "[i]=f(i) end",
        v_bg .. "=1 " .. v_bd .. "=function() local " .. v_bl .. "," .. v_bm .. " " .. bd_cff .. " return " .. v_bm .. " end",
        v_bf .. "=f(" .. v_bd .. "()) " .. v_be .. "[1]=" .. v_bf,
        "while " .. v_bg .. "<=#" .. v_bc .. " do local " .. v_bn .. "=" .. v_bd .. "() if not " .. v_bn .. " then break end if " .. v_bi .. "[" .. v_bn .. "] then " .. v_bj .. "=" .. v_bi .. "[" .. v_bn .. "] else " .. v_bj .. "=" .. v_bf .. "..g(" .. v_bf .. ",1,1) end;" .. v_be .. "[#" .. v_be .. "+1]=" .. v_bj .. ";" .. v_bi .. "[" .. v_bh .. "]=" .. v_bf .. "..g(" .. v_bj .. ",1,1);" .. v_bh .. "=" .. v_bh .. "+1;" .. v_bf .. "=" .. v_bj .. " end"
    }
    local r_cff = CFF.generate(r_blocks, v_r_state)

    local h_blocks = {
        "r,v=1,0",
        "while a>0 and j>0 do local bc,bd=a%2,j%2 if bc~=bd then v=v+r end a,j,r=(a-bc)/2,(j-bd)/2,r*2 end",
        "if a<j then a=j end while a>0 do local bc=a%2 if bc>0 then v=v+r end a,r=(a-bc)/2,r*2 end"
    }
    local h_cff = CFF.generate(h_blocks, v_h_state)

    local main_blocks = {
        "y,f,g,q,j,w,m,n,z,v,u=string.byte,string.char,string.sub,table.concat,math.ldexp,(getfenv and getfenv()) or _ENV or _G,setmetatable,select,unpack or table.unpack,tonumber,next",
        "h=function(a,j) local r,v " .. h_cff .. " return v end",
        "r=function(" .. v_bc .. ") local " .. v_bd .. "," .. v_be .. "," .. v_bf .. "," .. v_bg .. "," .. v_bh .. "," .. v_bi .. "," .. v_bj .. " " .. r_cff .. " return q(" .. v_be .. ") end",
        "ba=r(a)"
    }
    local main_cff = CFF.generate(main_blocks, v_state)

    local handlers = {
        { op = ISA_TABLE.OP_LOADK,             code = "local k=" .. v_curP .. ".K[" .. v_ins .. "[3]];local dst=" .. v_R .. "[" .. v_ins .. "[2]];if type(dst)=='table' and dst._isCell then dst.val=k else " .. v_R .. "[" .. v_ins .. "[2]]=k end;" },
        { op = ISA_TABLE.OP_LOADBOOL,          code = "local b=(" .. v_ins .. "[3]~=0);local dst=" .. v_R .. "[" .. v_ins .. "[2]];if type(dst)=='table' and dst._isCell then dst.val=b else " .. v_R .. "[" .. v_ins .. "[2]]=b end;" },
        { op = ISA_TABLE.OP_LOADNIL,           code = "local dst=" .. v_R .. "[" .. v_ins .. "[2]];if type(dst)=='table' and dst._isCell then dst.val=nil else " .. v_R .. "[" .. v_ins .. "[2]]=nil end;" },
        { op = ISA_TABLE.OP_MOVE,              code = "local s=V(" .. v_R .. "[" .. v_ins .. "[3]]);local dst=" .. v_R .. "[" .. v_ins .. "[2]];if type(dst)=='table' and dst._isCell then dst.val=s else " .. v_R .. "[" .. v_ins .. "[2]]=s end;" },
        { op = ISA_TABLE.OP_GETGLOBAL,         code = "local nm=" .. v_curP .. ".K[" .. v_ins .. "[3]];" .. v_R .. "[" .. v_ins .. "[2]]=w[nm] or _G[nm];" },
        { op = ISA_TABLE.OP_SETGLOBAL,         code = "local nm=" .. v_curP .. ".K[" .. v_ins .. "[3]];w[nm]=V(" .. v_R .. "[" .. v_ins .. "[2]]);" },
        { op = ISA_TABLE.OP_GETUPVAL,          code = "local up=" .. v_U .. "[" .. v_ins .. "[3]];" .. v_R .. "[" .. v_ins .. "[2]]=V(up);" },
        { op = ISA_TABLE.OP_SETUPVAL,          code = "local s=V(" .. v_R .. "[" .. v_ins .. "[3]]);local up=" .. v_U .. "[" .. v_ins .. "[2]];if type(up)=='table' and up._isCell then up.val=s else " .. v_U .. "[" .. v_ins .. "[2]]=s end;" },
        { op = ISA_TABLE.OP_NEWTABLE,          code = "" .. v_R .. "[" .. v_ins .. "[2]]={};" },
        { op = ISA_TABLE.OP_GETTABLE,          code = "" .. v_R .. "[" .. v_ins .. "[2]]=V(" .. v_R .. "[" .. v_ins .. "[3]])[V(" .. v_R .. "[" .. v_ins .. "[4]])];" },
        { op = ISA_TABLE.OP_SETTABLE,          code = "V(" .. v_R .. "[" .. v_ins .. "[2]])[V(" .. v_R .. "[" .. v_ins .. "[3]])]=V(" .. v_R .. "[" .. v_ins .. "[4]]);" },
        { op = ISA_TABLE.OP_ADD,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=V(" .. v_R .. "[" .. v_ins .. "[3]])+V(" .. v_R .. "[" .. v_ins .. "[4]]);" },
        { op = ISA_TABLE.OP_SUB,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=V(" .. v_R .. "[" .. v_ins .. "[3]])-V(" .. v_R .. "[" .. v_ins .. "[4]]);" },
        { op = ISA_TABLE.OP_MUL,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=V(" .. v_R .. "[" .. v_ins .. "[3]])*V(" .. v_R .. "[" .. v_ins .. "[4]]);" },
        { op = ISA_TABLE.OP_DIV,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=V(" .. v_R .. "[" .. v_ins .. "[3]])/V(" .. v_R .. "[" .. v_ins .. "[4]]);" },
        { op = ISA_TABLE.OP_MOD,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=V(" .. v_R .. "[" .. v_ins .. "[3]])%V(" .. v_R .. "[" .. v_ins .. "[4]]);" },
        { op = ISA_TABLE.OP_POW,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=V(" .. v_R .. "[" .. v_ins .. "[3]])^V(" .. v_R .. "[" .. v_ins .. "[4]]);" },
        { op = ISA_TABLE.OP_CONCAT,            code = "" .. v_R .. "[" .. v_ins .. "[2]]=tostring(V(" .. v_R .. "[" .. v_ins .. "[3]])) .. tostring(V(" .. v_R .. "[" .. v_ins .. "[4]]));" },
        { op = ISA_TABLE.OP_NOT,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=not V(" .. v_R .. "[" .. v_ins .. "[3]]);" },
        { op = ISA_TABLE.OP_UNM,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=-V(" .. v_R .. "[" .. v_ins .. "[3]]);" },
        { op = ISA_TABLE.OP_LEN,               code = "" .. v_R .. "[" .. v_ins .. "[2]]=#V(" .. v_R .. "[" .. v_ins .. "[3]]);" },
        { op = ISA_TABLE.OP_EQ,                code = "" .. v_R .. "[" .. v_ins .. "[2]]=(V(" .. v_R .. "[" .. v_ins .. "[3]])==V(" .. v_R .. "[" .. v_ins .. "[4]]));" },
        { op = ISA_TABLE.OP_LT,                code = "" .. v_R .. "[" .. v_ins .. "[2]]=(V(" .. v_R .. "[" .. v_ins .. "[3]])<V(" .. v_R .. "[" .. v_ins .. "[4]]));" },
        { op = ISA_TABLE.OP_LE,                code = "" .. v_R .. "[" .. v_ins .. "[2]]=(V(" .. v_R .. "[" .. v_ins .. "[3]])<=V(" .. v_R .. "[" .. v_ins .. "[4]]));" },
        { op = ISA_TABLE.OP_JUMP,              code = "" .. v_ip .. "=" .. v_ins .. "[2];" },
        { op = ISA_TABLE.OP_JUMPIFNOT,         code = "if not V(" .. v_R .. "[" .. v_ins .. "[2]]) then " .. v_ip .. "=" .. v_ins .. "[3] end;" },
        {
            op = ISA_TABLE.OP_CLOSURE,
            code = "local proto=" .. v_curP .. ".P[" .. v_ins .. "[3]];local upv={};for i=1,#proto.U do local d=proto.U[i];if d[1]==1 then local rVal=" .. v_R .. "[d[2]];if type(rVal)~='table' or not rVal._isCell then local cell={val=rVal,_isCell=true};" .. v_R .. "[d[2]]=cell;upv[i]=cell else upv[i]=rVal end else upv[i]=" .. v_U .. "[d[2]] end end;" .. v_R .. "[" .. v_ins .. "[2]]={_vm=true,P=proto,U=upv};"
        },
        {
            op = ISA_TABLE.OP_CALL,
            -- DEBUG: print('CALL: fn=', type(V(R[ins[2]])), V(R[ins[2]]));
            code = "print('DEBUG CALL: fn=', type(V(" .. v_R .. "[" .. v_ins .. "[2]])), V(" .. v_R .. "[" .. v_ins .. "[2]]));local fn=V(" .. v_R .. "[" .. v_ins .. "[2]]);local na=" .. v_ins .. "[3];local nr=" .. v_ins .. "[4];if type(fn)=='table' and fn._vm then " ..
                   v_stk .. "[#" .. v_stk .. "+1]={P=" .. v_curP .. ",ip=" .. v_ip .. ",R=" .. v_R .. ",U=" .. v_U .. ",d=" .. v_ins .. "[2],r=nr};local nR={};for i=1,na do nR[i-1]=V(" .. v_R .. "[" .. v_ins .. "[2]+i]) end;" ..
                   v_curP .. "=fn.P;" .. v_ip .. "=1;" .. v_R .. "=nR;" .. v_U .. "=fn.U;else local args={};for i=1,na do args[i]=V(" .. v_R .. "[" .. v_ins .. "[2]+i]) end;local rets={fn(z(args,1,na))};for i=1,nr do " .. v_R .. "[" .. v_ins .. "[2]+i-1]=rets[i] end end;"
        },
        {
            op = ISA_TABLE.OP_RETURN,
            code = "local rets={};for i=1," .. v_ins .. "[3] do rets[i]=V(" .. v_R .. "[" .. v_ins .. "[2]+i-1]) end;if #" .. v_stk .. "==0 then return z(rets,1," .. v_ins .. "[3]) else local fr=" .. v_stk .. "[#" .. v_stk .. "];" .. v_stk .. "[#" .. v_stk .. "]=nil;" ..
                   v_curP .. "=fr.P;" .. v_ip .. "=fr.ip;" .. v_R .. "=fr.R;" .. v_U .. "=fr.U;for i=1,fr.r do " .. v_R .. "[fr.d+i-1]=rets[i] end end;"
        },
        { op = ISA_TABLE.OP_HALT,              code = "break;" },
        {
            op = ISA_TABLE.OP_FUSED_SETGLOBAL_K,
            code = "local val=" .. v_curP .. ".K[" .. v_ins .. "[2]];local nm=" .. v_curP .. ".K[" .. v_ins .. "[3]];w[nm]=val;"
        },
        {
            op = ISA_TABLE.OP_FUSED_ADDK,
            code = "" .. v_R .. "[" .. v_ins .. "[2]]=V(" .. v_R .. "[" .. v_ins .. "[3]])+" .. v_curP .. ".K[" .. v_ins .. "[4]];"
        }
    }

    local vmArchitectureChoice = math.random(1, 2)
    local executionDispatcher = ""

    if vmArchitectureChoice == 1 then
        table.sort(handlers, function(a, b) return a.op < b.op end)
        local function buildDispatchTree(list)
            if #list == 1 then
                return list[1].code
            elseif #list == 2 then
                return "if " .. v_op .. "==" .. list[1].op .. " then " .. list[1].code .. " else " .. list[2].code .. " end"
            else
                local mid = math.floor(#list / 2)
                local left, right = {}, {}
                for i = 1, mid do table.insert(left, list[i]) end
                for i = mid + 1, #list do table.insert(right, list[i]) end
                return "if " .. v_op .. "<=" .. list[mid].op .. " then " .. buildDispatchTree(left) .. " else " .. buildDispatchTree(right) .. " end"
            end
        end
        executionDispatcher = "while true do local " .. v_ins .. "=" .. v_curP .. ".I[" .. v_ip .. "];if not " .. v_ins .. " then break end;" .. v_ip .. "=" .. v_ip .. "+1;local " .. v_op .. "=" .. v_ins .. "[1];" .. buildDispatchTree(handlers) .. " end"
    else
        Helpers.shuffleList(handlers)
        local bucket1, bucket2, bucket3 = {}, {}, {}
        for idx, h in ipairs(handlers) do
            if idx <= 10 then table.insert(bucket1, h)
            elseif idx <= 20 then table.insert(bucket2, h)
            else table.insert(bucket3, h) end
        end
        local function buildBucketChain(list)
            local parts = {}
            for idx, h in ipairs(list) do
                local kw = (idx == 1) and "if " or "elseif "
                table.insert(parts, kw .. v_op .. "==" .. h.op .. " then " .. h.code)
            end
            table.insert(parts, "end")
            return table.concat(parts, " ")
        end
        executionDispatcher = "while true do local " .. v_ins .. "=" .. v_curP .. ".I[" .. v_ip .. "];if not " .. v_ins .. " then break end;" .. v_ip .. "=" .. v_ip .. "+1;local " .. v_op .. "=" .. v_ins .. "[1];" ..
            "if " .. v_op .. "%3==0 then " .. buildBucketChain(bucket1) .. " elseif " .. v_op .. "%3==1 then " .. buildBucketChain(bucket2) .. " else " .. buildBucketChain(bucket3) .. " end end"
    end

    local vmEngine = " local " .. v_ca .. "=" .. keyListStr .. " local " .. v_cb .. "={}for i=1,#ba do " .. v_cb .. "[i]=f(h(y(ba,i,i)," .. v_ca .. "[(i-1)%#" .. v_ca .. "+1]))end local " .. v_cc .. "=q(" .. v_cb .. ")" ..
        " local " .. v_chk .. "=123456789 for i=1,# " .. v_cc .. " do " .. v_chk .. "=(" .. v_chk .. "*31+y(" .. v_cc .. ",i))%1000000007 end;" ..
        " local " .. v_ptr .. "=1 " ..
        "local function " .. v_u8 .. "() local b=y(" .. v_cc .. "," .. v_ptr .. ") or 0 " .. v_ptr .. "=" .. v_ptr .. "+1 return b end " ..
        "local function " .. v_u16 .. "() local b1,b2=y(" .. v_cc .. "," .. v_ptr .. ") or 0,y(" .. v_cc .. "," .. v_ptr .. "+1) or 0 " .. v_ptr .. "=" .. v_ptr .. "+2 return b1*256+b2 end " ..
        "local function " .. v_readP .. "() local pr={np=" .. v_u8 .. "(),mr=" .. v_u8 .. "(),U={},K={},I={},P={}} " ..
        "for i=1," .. v_u16 .. "() do pr.U[i]={" .. v_u8 .. "()," .. v_u16 .. "()} end " ..
        "for i=1," .. v_u16 .. "() do local t=" .. v_u8 .. "();local ck=(" .. seed .. "*17+i*31)%251+3;" ..
        "if t==1 then local l=" .. v_u16 .. "();local raw=g(" .. v_cc .. "," .. v_ptr .. "," .. v_ptr .. "+l-1);" .. v_ptr .. "=" .. v_ptr .. "+l;local t2={};for j=1,#raw do t2[j]=f((y(raw,j)-ck-j)%256) end;pr.K[i]=v(q(t2)) " ..
        "elseif t==2 then local l=" .. v_u16 .. "();local raw=g(" .. v_cc .. "," .. v_ptr .. "," .. v_ptr .. "+l-1);" .. v_ptr .. "=" .. v_ptr .. "+l;local t2={};for j=1,#raw do t2[j]=f((y(raw,j)-ck-j)%256) end;pr.K[i]=q(t2) " ..
        "elseif t==3 then pr.K[i]=(" .. v_u8 .. "()==1) else pr.K[i]=nil end end " ..
        "for i=1," .. v_u16 .. "() do pr.I[i]={" .. v_u8 .. "()," .. v_u16 .. "()," .. v_u16 .. "()," .. v_u8 .. "()} end " ..
        "for i=1," .. v_u16 .. "() do pr.P[i]=" .. v_readP .. "() end return pr end " ..
        "local rootP=" .. v_readP .. "() print('DEBUG codes:', #rootP.I) local " .. v_stk .. "={} " ..
        "local " .. v_curP .. "," .. v_ip .. "," .. v_R .. "," .. v_U .. "=rootP,1,{},{} " ..
        "local function V(x) return (type(x)=='table' and x._isCell) and x.val or x end " ..
        executionDispatcher

    local signature = "do return(function(a)local b,c,d,e,f,g,h,i,j,k,l,m,n,o,p,q,r,s,t,u,v,w,x,y,z,ba "
    return signature .. main_cff .. vmEngine .. " end)('" .. payload .. "');end", #tokens, #rootProto.code, fusedCount, (vmArchitectureChoice == 1 and "BinaryTree" or "MultiBucket")
end

return VMGen
