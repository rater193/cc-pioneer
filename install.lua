-- Pioneer Colony 0.4 | GitHub installer
-- Config ---------------------------------------------------------------------
local option=({...})[1]
local programPath = "/pioneer.lua"
local startupPath = "/startup.lua"
local launcher = '-- Pioneer managed startup\nshell.run("/pioneer.lua")\n'
local sourceUrl = "https://raw.githubusercontent.com/rater193/cc-pioneer/main/pioneer.lua"
local expectedSize = 68588

-- Functions / download -------------------------------------------------------
-- Check the response before touching the installed program or startup files.
local function downloadProgram()
    assert(http and http.get, "Enable HTTP for raw.githubusercontent.com")
    local response, reason, failure = http.get(sourceUrl)
    if not response then
        if failure then failure.close() end
        error("Pioneer download failed: " .. tostring(reason), 0)
    end
    local contents = response.readAll()
    response.close()
    contents = (contents or ""):gsub("\r\n", "\n")
    assert(#contents == expectedSize and contents:match("^%-%- Pioneer Colony 0%.4 |"),
        "Unexpected Pioneer version or incomplete download")
    return contents
end

-- Functions / installation ---------------------------------------------------
local function installNewFile(path,contents)
    local temp=path..".pioneer-install"
    assert(not fs.exists(path),"Existing file protected: "..path)
    assert(not fs.exists(temp),"Inspect interrupted install: "..temp)
    local file=assert(fs.open(temp,"w"))
    file.write(contents)
    file.close()
    local check=assert(fs.open(temp,"r"))
    local copy=check.readAll()
    check.close()
    assert(copy==contents and load(copy),"Could not verify "..temp)
    fs.move(temp,path)
end

-- Main logic / keep existing startup and navigation data intact ---------------
assert(turtle and turtle.craft and turtle.getEquippedLeft,"Use a modern Crafty Mining Turtle")
local left,right=turtle.getEquippedLeft(),turtle.getEquippedRight()
assert((left and left.name=="minecraft:diamond_pickaxe") or
    (right and right.name=="minecraft:diamond_pickaxe"),"Equip a diamond pickaxe")
assert(not fs.exists("/.pioneer-child"),"Already a child turtle")
local source = downloadProgram()
assert(load(source))
if fs.exists("/.pioneer-state") then
    local saved=assert(fs.open("/.pioneer-state","r"))
    local colony=assert(textutils.unserialize(saved.readAll()))
    saved.close()
    assert(colony.role=="founder" and colony.id==os.getComputerID(),"Check founder identity")
    assert(not colony.finished and (not colony.placingChild or colony.growthStarted),"Finish legacy child with existing code")
end
if fs.exists(programPath) then
    local old=assert(fs.open(programPath,"r"))
    local previous=old.readAll()
    old.close()
    if previous~=source then
        assert(previous:match("^%-%- Pioneer Colony 0%.[12] | Founder and first child") or previous:match("^%-%- Pioneer Colony 0%.3 | Home and industry") or previous:match("^%-%- Pioneer Colony 0%.3%.1 | Home and industry"),"Other program protected")
        local backup="/pioneer-before-04.bak"
        assert(not fs.exists(backup),"Backup already exists")
        local staged="/.pioneer-04.tmp"
        installNewFile(staged,source)
        fs.move(programPath,backup)
        local ok,err=pcall(fs.move,staged,programPath)
        if not ok then fs.move(backup,programPath) error(err) end
    end
else
    installNewFile(programPath,source)
end
if fs.exists("/startup.lua") then
    local startup=fs.open("/startup.lua","r")
    local managed=startup.readAll():gsub("\r","")==launcher
    startup.close()
    if managed then return shell.run(programPath,option or "") end
end
if fs.exists("/startup") or fs.exists(startupPath) then
    print("Existing startup preserved.")
    print("Run pioneer after each reboot.")
    print("Enter to start setup.")
    read()
else
    installNewFile(startupPath,launcher)
end
shell.run(programPath,option or "")
