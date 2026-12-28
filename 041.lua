-- Pioneer Colony 0.4.1 | Founder and child installer
-- Config ---------------------------------------------------------------------
local option=({...})[1]
local programPath = "/pioneer.lua"
local startupPath = "/startup.lua"
local launcher = '-- Pioneer managed startup\nshell.run("/pioneer.lua")\n'
local source = [====[-- Pioneer Colony 0.4.1 | Home and industry | CC:Tweaked
-- Config ---------------------------------------------------------------------
-- The founder faces +Z. Right is +X. Keep the origin chunk and its eight
-- neighbours ticking. Start on solid ground with an empty chest above and
-- another behind. Reserve the work area and the mining volume for Pioneer.
local Config = {
    coalY = 96, searchAttempts = 3, ironY = 16, diamondY = -54, searchSeconds = 600,
    maxLaneX = 29, maxLaneZ = 29, returnReserve = 60,
    childCoal = 8, statePath = "/.pioneer-state",
    sourcePath = "/pioneer.lua"
}

-- Persisted position, current operation and production checkpoints ------------
local state
local statePath = Config.statePath
local arguments = {...}
local computerID = os.getComputerID()
local directions = {"forward", "right", "back", "left"}
local offsetsX, offsetsZ = {0,1,0,-1}, {1,0,-1,0}
local motion = {F=turtle.forward, B=turtle.back, U=turtle.up, D=turtle.down,
                L=turtle.turnLeft, R=turtle.turnRight}
local inverse = {F="B", U="D", D="U", L="R", R="L"}
local mineFailure
local startedSearch
local lastDisplay = 0
local ensure,produceSand

-- Recipes and resource names --------------------------------------------------
local function mc(id) return "minecraft:" .. id end
local function cc(id) return "computercraft:" .. id end
local drive, floppy, computer, robot = cc("disk_drive"), cc("disk"), cc("computer_normal"), cc("turtle_normal")
local coal, pick, bench, stone = mc("coal"), mc("diamond_pickaxe"), mc("crafting_table"), mc("stone")
local furnace, iron, glass = mc("furnace"), mc("iron_ingot"), mc("glass")
local red, diamond, pane = mc("redstone"), mc("diamond"), mc("glass_pane")
local cobble, raw, sand, cane = mc("cobblestone"), mc("raw_iron"), mc("sand"), mc("sugar_cane")
local boards, logs, stick, chest, paper = mc("oak_planks"), mc("oak_log"), mc("stick"), mc("chest"), mc("paper")
local recipes = {
    [boards]={"L........",L=logs}, [stick]={"P..P.....",P=boards},
    [bench]={"PP.PP....",P=boards}, [chest]={"PPPP.PPPP",P=boards},
    [paper]={"CCC......",C=cane}, [pane]={"GGGGGG...",G=glass},
    [furnace]={"CCCC.CCCC",C=cobble},
    [drive]={"SSSSRSSRS",S=stone,R=red},
    [floppy]={"PR.......",P=paper,R=red},
    [computer]={"SSSSRSSGS",S=stone,R=red,G=pane},
    [robot]={"IIIICIIHI",I=iron,C=computer,H=chest},
    [pick]={"DDD.S..S.",D=diamond,S=stick}
}
local smelts = {[stone]=cobble,[iron]=raw,[glass]=sand}
local grid = {1,2,3,5,6,7,9,10,11}
local miningTargets = {[cobble]=true,[raw]=true,[diamond]=true,[red]=true,[coal]=true}
local kept = {[coal]=24,[cobble]=24,[raw]=16,[red]=20,[diamond]=16,[logs]=8,[boards]=24,
              [sand]=12,[cane]=6,[stick]=4,[paper]=3,[pane]=16,[iron]=16,[glass]=8,[stone]=16,
              [drive]=1,[floppy]=1,[computer]=1,[robot]=1,[pick]=1,[bench]=1,[chest]=1,[furnace]=1}
local charcoal=mc("charcoal")
kept[charcoal]=24
-- A full starting stack of each supply stays available while reproducing.
-- Reserve sizes after commissioning leave room for the industrial recipes.
local function starterSupply(item)
    return item==logs or item==boards or item==coal or item==sand or item==cane
        or item==red or item==iron or item==diamond or item==cobble
end
local usefulOre = {}
for _, ore in ipairs({"coal","iron","diamond","redstone"}) do
    usefulOre[mc(ore.."_ore")] = true
    usefulOre[mc("deepslate_"..ore.."_ore")] = true
end

-- FTB Evolution 2 / installed recipe profiles --------------------------------
local function ft(id) return "ftbic:"..id end
local copper,rawCopper=mc("copper_ingot"),mc("raw_copper")
local tin,rawTin=ft("tin_ingot"),ft("tin_raw_ore")
local metal,rubber,slime=ft("industrial_grade_metal"),ft("rubber"),mc("slime_ball")
local generator,electric=ft("basic_generator"),ft("powered_furnace")
local cable,battery,circuit=ft("lv_cable"),ft("lv_battery"),ft("electronic_circuit")
local ironOven=ft("iron_furnace")
local copperOven="ironfurnaces:copper_furnace"
local machineBlock,fuse,mill=ft("machine_block"),ft("fuse"),ft("macerator")
local flint=mc("flint")
local powered={[electric]=true,[ft("advanced_powered_furnace")]=true,["enderio:alloy_smelter"]=true}
local function isOven(name)
    return name==furnace or name==ironOven or powered[name] or name:match("^ironfurnaces:%w+_furnace$")
end
for _,name in ipairs({copper,rawCopper,tin,rawTin,metal,rubber,slime,generator,electric,cable,battery,
        circuit,ironOven,copperOven,machineBlock,fuse,mill,flint}) do kept[name]=24 end
kept[mc("gravel")]=12
smelts[copper],smelts[tin],smelts[metal],smelts[rubber]=rawCopper,rawTin,iron,slime
miningTargets[rawCopper],miningTargets[rawTin]=true,true
for _,name in ipairs({mc("copper_ore"),mc("deepslate_copper_ore"),ft("tin_stone_ore"),ft("tin_deepslate_ore")}) do
    usefulOre[name]=true
end
recipes[copperOven]={"CCCCFCCCC",C=copper,F=furnace}
recipes[ironOven]={".I.I.IIFI",I=iron,F=furnace}
recipes[cable]={"RRRCCCRRR",R=rubber,C=copper}
recipes[battery]={".C.TRTTRT",C=cable,T=tin,R=red}
recipes[generator]={".B.MMM.F.",B=battery,M=metal,F=ironOven}
recipes[circuit]={"CCCRMRCCC",C=cable,M=metal,R=red}
recipes[electric]={".C.RFR...",C=circuit,R=red,F=ironOven}
recipes[fuse]={"GGGMMMGGG",G=glass,M=metal}
recipes[machineBlock]={"MMMMFMMMM",M=metal,F=fuse}
recipes[mill]={"FFFSMS.C.",F=flint,S=cobble,M=machineBlock,C=circuit}


-- Functions / durable storage and console -------------------------------------
local function readFile(path)
    local file = assert(fs.open(path,"r"))
    local text = file.readAll()
    file.close()
    return text
end

local function writeFile(path,text)
    local file = assert(fs.open(path,"w"))
    file.write(text)
    file.close()
end

-- Commit the next complete record before replacing the previous generation.
local function save()
    local temp = statePath..".new"
    writeFile(temp,textutils.serialize(state,{compact=true}))
    if fs.exists(statePath) then fs.delete(statePath) end
    fs.move(temp,statePath)
end

local function loadState()
    local temp = statePath..".new"
    if fs.exists(temp) and not fs.exists(statePath) then
        assert(textutils.unserialize(readFile(temp)), "Damaged state. Do not reset position.")
        fs.move(temp,statePath)
    end
    if fs.exists(statePath) then
        state = assert(textutils.unserialize(readFile(statePath)), "Invalid position file")
        assert(state.id==computerID, "State belongs to another turtle")
    end
end

local function display(title,details)
    term.clear()
    term.setCursorPos(1,1)
    print("PIONEER 0.4.1 /  #"..computerID)
    print(title)
    if state then
        if state.role=="founder" then print(state.benchTest and "BENCH / mining disabled" or "SURVIVAL / mining enabled") end
        print(("X%d Y%d Z%d   %s"):format(state.x,state.y,state.z,directions[state.heading+1]))
        print("Fuel "..tostring(turtle.getFuelLevel()))
    end
    print("")
    print(details or "")
end

local function pauseForHelp(message)
    display("Assistance required",message.."\n\nFix it, then press Enter.")
    repeat local _,key=os.pullEvent("key") until key==keys.enter
end

local function fuel()
    local level=turtle.getFuelLevel()
    return level=="unlimited" and math.huge or level
end

-- Functions / movement journal and reverse path -------------------------------
local function projectedPosition(action)
    local sign=action=="F" and 1 or action=="B" and -1 or 0
    return state.x+offsetsX[state.heading+1]*sign,
        state.y+(action=="U" and 1 or action=="D" and -1 or 0),
        state.z+offsetsZ[state.heading+1]*sign
end

local function commitMotion()
    local action=state.pending
    state.x,state.y,state.z=projectedPosition(action)
    if action=="R" then state.heading=(state.heading+1)%4 end
    if action=="L" then state.heading=(state.heading+3)%4 end
    if state.reversing then
        state.trail=state.trail:sub(1,-2)
    elseif inverse[action]==state.trail:sub(-1) then
        state.trail=state.trail:sub(1,-2)
    else
        state.trail=state.trail..action
    end
    state.pending,state.reversing=nil,nil
    save()
end

local function move(action,returning)
    local x,y,z=projectedPosition(action)
    assert(x>=-16 and x<=31 and z>=-16 and z<=31 and y>=-63 and y<=319,"Outside territory")
    state.pending,state.reversing=action,returning
    save()
    local success,reason=motion[action]()
    if success then commitMotion()
    else state.pending,state.reversing=nil,nil save() end
    return success,reason
end

-- CraftOS cannot atomically save a file and move. Never guess on a power cut.
local function recoverMotion()
    if not state.pending then return end
    local names={F="forward",B="back",L="turn left",R="turn right",U="up",D="down"}
    display("Last confirmed pose above","Interrupted: "..names[state.pending]..
        "\nDid this action finish?\nCheck before answering. Y/N")
    while true do
        local _,key=os.pullEvent("key")
        if key==keys.y then commitMotion() return end
        if key==keys.n then state.pending,state.reversing=nil,nil save() return end
    end
end

local function returnHome()
    if #state.trail>0 then display("Retracing path","Returning to assistance station") end
    while #state.trail>0 do
        local action=inverse[state.trail:sub(-1)]
        local ok,reason=move(action,true)
        if not ok then
            if fuel()==0 then
                for slot=1,16 do
                    local stack=turtle.getItemDetail(slot)
                    if stack and (stack.name==coal or stack.name==mc("charcoal")) then turtle.select(slot) if turtle.refuel(1) then break end end
                end
            end
            if fuel()==0 or reason~="Out of fuel" then
                pauseForHelp("Return "..action.." blocked.\n"..tostring(reason).."\nClear path or add fuel here.")
            end
        end
    end
    local homeX=state.deployed and (state.ordinal==1 and -6 or -3) or 0
    assert(state.x==homeX and state.z==(state.deployed and 1 or 0) and state.y==state.originY and state.heading==0,"Check home pose")
end

local function travel(route)
    for action in route:gmatch(".") do
        local ok,reason=move(action)
        if not ok then returnHome() return false,reason end
    end
    return true
end

-- Functions / inventory and assistance ----------------------------------------
local function count(item)
    local total=0
    for slot=1,16 do
        local stack=turtle.getItemDetail(slot)
        if stack and stack.name==item then total=total+stack.count end
    end
    return total
end

local function selectItem(item)
    for slot=1,16 do
        local stack=turtle.getItemDetail(slot)
        if stack and stack.name==item then turtle.select(slot) return slot end
    end
end

local function freeSlots()
    local free=0
    for slot=1,16 do if turtle.getItemCount(slot)==0 then free=free+1 end end
    return free
end

local function isChest(inspect)
    local ok,block=inspect()
    return ok and (block.name==chest or block.name==mc("trapped_chest") or block.name==mc("barrel")
        or block.name:match("^sophisticatedstorage:[%w_]*chest$") or block.name:match("^sophisticatedstorage:[%w_]*barrel$"))
end

local function retrieveSupplies()
    assert(isChest(turtle.inspectUp),"Replace work chest above home")
    turtle.select(1)
    while turtle.suckUp() do end
end

-- Keep only the working supply. Never drop into air when storage is missing.
local function unload()
    local remaining={}
    -- Secondary bulk storage at X+1, Z-2 is optional. Store dirt and
    -- rock there first; leave valuable drops for the rear player chest.
    if state.bulkReady and fuel()>20 and #state.workers>=2 then
        if travel("RFRF") and isChest(turtle.inspect) then
            local reserve=22
            for slot=1,16 do
                local stack=turtle.getItemDetail(slot)
                if stack then
                    local keep=0
                    if stack.name==cobble then
                        keep=math.min(reserve,stack.count)
                        reserve=reserve-keep
                    end
                    if stack.name==cobble or stack.name==mc("cobbled_deepslate") or stack.name==mc("dirt")
                        or stack.name==mc("tuff") or stack.name==mc("granite") or stack.name==mc("diorite")
                        or stack.name==mc("andesite") or stack.name=="xycraft_world:kivi" then
                        turtle.select(slot)
                        if stack.count>keep and isChest(turtle.inspect) then turtle.drop(stack.count-keep) end
                    end
                end
            end
        end
        returnHome()
    end
    assert(travel("RR"))
    for slot=1,16 do
        local stack=turtle.getItemDetail(slot)
        if stack then
            local limit=remaining[stack.name] or kept[stack.name] or 0
            if #state.workers<2 and starterSupply(stack.name) then
                limit=remaining[stack.name] or 64
            elseif #state.workers>=2 then
                if stack.name==logs or stack.name==sand or stack.name==coal or stack.name==red then
                    limit=remaining[stack.name] or 64
                end
                if stack.name==paper or stack.name==pane or stack.name==cane or stack.name==stick or
                   stack.name==boards then limit=0 end
            end
            local excess=stack.count-limit
            remaining[stack.name]=math.max(0,-excess)
            if excess>0 then
                turtle.select(slot)
                while not isChest(turtle.inspect) or not turtle.drop(excess) do
                    returnHome()
                    pauseForHelp("Empty or replace the chest behind home.")
                    assert(travel("RR"))
                end
            end
        end
    end
    returnHome()
end

local function requestItem(item,quantity,reason)
    while count(item)<quantity do
        if state.workers and #state.workers==2 and not state.batch and not state.milling and not state.pending then
            error("Deferred "..item.." x"..(quantity-count(item)),0)
        end
        local canMine=miningTargets[item] and not state.placingChild
        local hint=canMine and (state.benchTest and "M: enable mining" or "R: retry mining") or ""
        display("Assistance required", (reason or "Supply needed").."\n"..item.."\nMissing "..(quantity-count(item))..
            "  /  total "..quantity.."\nPut in turtle. Auto-resumes.\n"..hint)
        if canMine then
            local timer=os.startTimer(1)
            while true do
                local event,key=os.pullEvent()
                if event=="timer" and key==timer then break end
                if event=="key" and ((state.benchTest and key==keys.m) or
                    (not state.benchTest and key==keys.r)) then
                    state.benchTest=false
                    save()
                    return
                end
            end
        else sleep(1) end
    end
end

local function checkFuel(minimum)
    while fuel()<minimum do
        display("Fuel needed","Add coal to founder.\nMinimum fuel: "..minimum)
        if selectItem(mc("charcoal")) or selectItem(coal) then turtle.refuel(1) else sleep(1) end
    end
end

-- Functions / bounded prospecting ---------------------------------------------
-- Dig only common terrain and exposed ores. Avoid containers, unknown blocks,
-- fluids and the column beneath the assistance station.
-- Natural Kivi interrupted the original Y136 colony's iron shaft.
local terrain={["xycraft_world:kivi"]=true}
for _,name in ipairs({"stone","deepslate","dirt","grass_block","tuff","granite","andesite",
    "diorite","gravel","sand","sandstone","calcite","clay","mud","dripstone_block"}) do
    terrain[mc(name)]=true
end

local function noteBlock(block,side)
    local x,y,z=projectedPosition(side)
    state.observations[#state.observations+1]={x=x,y=y,z=z,name=block.name}
    if #state.observations>96 then table.remove(state.observations,1) end
end

local function mineStep(action)
    local inspect=action=="D" and turtle.inspectDown or turtle.inspect
    local dig=action=="D" and turtle.digDown or turtle.dig
    if os.epoch("utc")-startedSearch>Config.searchSeconds*1000 then return false,"Search time reached" end
    if fuel()<=#state.trail+Config.returnReserve then return false,"Return fuel reserved" end
    for attempt=1,8 do
        if freeSlots()<2 then return false,"Inventory nearly full" end
        local seen,block=inspect()
        if not seen then return move(action) end
        if not terrain[block.name] and not usefulOre[block.name] and not block.name:match("_ore$") then
            noteBlock(block,action)
            return false,"Obstacle: "..block.name
        end
        if usefulOre[block.name] then noteBlock(block,action) end
        if not dig() then return false,"Dig blocked" end
        if block.name==mc("gravel") or block.name==sand then sleep(0.4) end
    end
    return false,"Falling blocks"
end

local function sampleOre(side,inspect,dig)
    local seen,block=inspect()
    if seen and usefulOre[block.name] and freeSlots()>=2 then
        noteBlock(block,side)
        dig()
    end
end

local function sampleWalls()
    sampleOre("U",turtle.inspectUp,turtle.digUp)
    sampleOre("D",turtle.inspectDown,turtle.digDown)
    for _,turn in ipairs({"L","R"}) do
        assert(move(turn))
        sampleOre("F",turtle.inspect,turtle.dig)
        assert(move(inverse[turn]))
    end
end

-- Each search reuses the shaft two blocks right of the dock and walks
-- parallel lanes. A failed or interrupted trip leaves a reversible trail.
local function prospect(item,quantity,attempt)
    local level=(item==diamond or item==red) and Config.diamondY or Config.ironY
    -- Check higher coal deposits before spending fuel on a deep iron run.
    -- The alternate shafts are offset forward inside the loaded area.
    if item==rawCopper then level=48 end
    if item==rawTin then level=32 end
    if item==coal then level=math.max(1,math.min(state.originY-4,Config.coalY)-(attempt-1)*12) end
    if item==cobble then level=math.max(Config.ironY,state.originY-32*attempt) end
    -- Offset later surveys vertically instead of walking the same spent
    -- tunnel forever. Never step into bedrock or dig the surface station.
    if item~=coal and item~=cobble then
        local shift=(state.surveys and state.surveys[item] or 0)*3+attempt-1
        level=level+(level<0 and 3 or -3)*(shift%6)
    end
    level=math.min(state.originY-3,level)
    if level < -62 then return "Starting too deep" end
    checkFuel(2*(state.originY-level)+Config.returnReserve+160)
    display("Prospecting "..item,"Target Y "..level.." / try "..attempt)
    local offset=3*(attempt-1)
    local approachRoute="RFFL"..string.rep("F",offset)
    if not travel(approachRoute) then return "Surface path blocked" end
    while state.y>level and count(item)<quantity do
        local ok,reason=mineStep("D")
        if not ok then return reason end
        if item==coal and state.y<state.originY-2 then sampleWalls() end
    end
    local forward=true
    local distance=0
    while count(item)<quantity do
        distance=distance+1
        if distance>72 then return "Sector checked" end
        if state.y==level then sampleWalls() end
        if count(item)>=quantity then break end
        if os.clock()-lastDisplay>2 then
            lastDisplay=os.clock()
            display("Prospecting",item.." "..count(item).."/"..quantity)
        end
        if (forward and state.z>=Config.maxLaneZ) or (not forward and state.z<=0) then
            if state.x+3>Config.maxLaneX then return "Survey complete" end
            local turn=forward and "R" or "L"
            assert(move(turn))
            for step=1,3 do
                local ok,reason=mineStep("F")
                if not ok then return reason end
            end
            assert(move(turn))
            forward=not forward
        else
            local ok,reason=mineStep("F")
            if not ok then return reason end
        end
    end
end

-- Functions / crafting workspace ---------------------------------------------
-- Park ingredients in row four, store everything else overhead, then
-- populate the actual 3x3 crafting grid. Recover the work chest on restart.
local function craftOne(product,recipe,ingredients)
    display("Manufacturing",product)
    assert(isChest(turtle.inspectUp),"Work chest missing")
    local function store(slot,amount)
        turtle.select(slot)
        assert(isChest(turtle.inspectUp) and turtle.dropUp(amount),"Work chest full")
    end
    -- Clear unrelated low slots first, even with a full inventory.
    for slot=1,12 do
        local stack=turtle.getItemDetail(slot)
        if stack and not ingredients[stack.name] then store(slot) end
    end
    for slot=13,16 do
        local stack=turtle.getItemDetail(slot)
        if stack then
            if ingredients[stack.name] then
                turtle.select(slot)
                for target=1,12 do
                    if turtle.getItemCount(target)==0 then turtle.transferTo(target) break end
                end
                assert(turtle.getItemCount(slot)==0,"Free more crafting slots")
            else store(slot) end
        end
    end
    local held,slots={},{}
    local nextSlot=13
    for slot=1,12 do
        local stack=turtle.getItemDetail(slot)
        if stack then
            local name=stack.name
            local needed=(ingredients[name] or 0)-(held[name] or 0)
            if needed>0 then
                if not slots[name] then slots[name]=nextSlot nextSlot=nextSlot+1 end
                local amount=math.min(stack.count,needed)
                turtle.select(slot)
                assert(turtle.transferTo(slots[name],amount),"Ingredient transfer failed")
                held[name]=(held[name] or 0)+amount
            end
            if turtle.getItemCount(slot)>0 then store(slot) end
        end
    end
    for cell=1,9 do
        local name=recipe[recipe[1]:sub(cell,cell)]
        if name then
            turtle.select(assert(slots[name]))
            assert(turtle.transferTo(grid[cell],1),"Grid blocked")
        end
    end
    turtle.select(16)
    local ok=turtle.craft(1)
    local made=count(product)>0
    retrieveSupplies()
    if not ok or not made then
        requestItem(product,count(product)+1,"Recipe differs. Supply result")
    end
end

-- Survey from the side without breaking or replacing a block in the bay.
-- Coordinates are relative to the founder's placement and original heading.
local furnaceSites={
    {route="LF",label="2 left"},
    {route="LFLFR",label="2 left, 1 back"},
    {route="RFFRFL",label="3 right, 1 back"},
    {route="RFFRFFL",label="3 right, 2 back"}
}

local function selectFurnaceSite()
    checkFuel(100)
    local firstProblem
    for _,site in ipairs(furnaceSites) do
        local problem
        if travel(site.route) then
            local occupied,block=turtle.inspect()
            if occupied and not isOven(block.name) then
                problem=block.name
            else
                local below,floor=turtle.inspectDown()
                if below and not terrain[floor.name] and not usefulOre[floor.name] then
                    problem="below: "..floor.name
                elseif turtle.inspectUp() or not move("U") then
                    problem="access blocked above"
                else
                    local covered,roof=turtle.inspect()
                    if covered then problem="above: "..roof.name end
                end
            end
            returnHome()
            if not problem then
                state.furnaceRoute=site.route
                state.furnaceSite=site.label
                state.serviceClear=false
                state.skippedSite=firstProblem
                save()
                display("Furnace: "..site.label,firstProblem and ("Skipped "..firstProblem) or "Work area ready")
                return occupied
            end
        else
            problem="path blocked"
        end
        firstProblem=firstProblem or (site.label.." / "..problem)
    end
    return nil,firstProblem
end


-- Approach from the side for fuel, above for input and below for extraction.
-- A saved batch survives shutdown. Never load a second batch on a timeout.
local function approach(route)
    checkFuel(30)
    while not travel(route) do
        pauseForHelp("Work path blocked.\nRoute from home: "..route.."\nL/R turn, F forward, U/D up/down.")
    end
end

-- Carve two service spaces under the furnace before fueling it. The
-- work area belongs to the colony, but refuse to dig non-terrain blocks.
local function clearFurnaceAccess()
    if state.serviceClear then return end
    approach(state.furnaceRoute or "LF")
    for _,action in ipairs({"D","F"}) do
        local inspect=action=="D" and turtle.inspectDown or turtle.inspect
        local dig=action=="D" and turtle.digDown or turtle.dig
        local seen,block=inspect()
        if seen and not state.benchTest and (terrain[block.name] or usefulOre[block.name]) then dig() end
        local blocked,obstacle=inspect()
        if blocked or not move(action) then
            returnHome()
            error("Below furnace "..(state.furnaceSite or "2 left")..": "..(blocked and obstacle.name or "path blocked"),0)
        end
    end
    returnHome()
    state.serviceClear=true
    save()
end

local function prepareFurnace()
    approach(state.furnaceRoute or "LF")
    local seen,block=turtle.inspect()
    if not seen and (selectItem(copperOven) or selectItem(furnace)) then turtle.place() seen,block=turtle.inspect() end
    returnHome()
    if not seen or not isOven(block.name) then
        state.installingFurnace=false
        save()
        error("Furnace "..(state.furnaceSite or "2 left")..": "..(seen and block.name or "placement failed"),0)
    end
    state.ovenName=block.name
    state.furnaceReady=true
    save()
end

local function collectBatch()
    local batch=state.batch
    if not batch then return end
    if count(batch.item)<batch.total then
        approach((batch.route or state.furnaceRoute or "LF").."DF")
        local ok,block=turtle.inspectUp()
        if ok and isOven(block.name) then
            local deadline=os.epoch("utc")+batch.amount*22000+18000
            while count(batch.item)<batch.total and os.epoch("utc")<deadline do
                display("Smelting",batch.item.." "..count(batch.item).."/"..batch.total)
                turtle.select(1)
                turtle.suckUp(batch.total-count(batch.item))
                if count(batch.item)<batch.total then sleep(2) end
            end
        end
        returnHome()
    end
    if count(batch.item)<batch.total then
        if batch.route=="LFLFFR" then state.electricOnline=false save() end
        requestItem(batch.item,batch.total,"Check furnace. Supply output")
    end
    state.batch=nil
    save()
end

local function smeltBatch(item,total)
    clearFurnaceAccess()
    local amount=math.ceil((total-count(item))/(item==rubber and 8 or 1))
    if item==rubber then total=count(item)+amount*8 end
    local ingredient=smelts[item]
    local route=state.electricOnline and "LFLFFR" or state.furnaceRoute or "LF"
    if state.electricOnline then
        approach("LFLFFFR")
        local seen,unit=turtle.inspect()
        if seen and unit.name==generator and selectItem(coal) then turtle.drop(1) end
        returnHome()
    end
    approach(route)
    local ok,block=turtle.inspect()
    if not ok or not isOven(block.name) then returnHome() error("Missing smelter: "..(state.electricOnline and "power bay" or state.furnaceSite or "2 left"),0) end
    state.ovenName=block.name
    if not powered[block.name] then
        assert(selectItem(coal))
        if not turtle.drop(math.ceil(amount/8)) then returnHome() error("Check furnace fuel slot") end
    end
    returnHome()
    approach(route.."UF")
    local present,below=turtle.inspectDown()
    if not present or below.name~=block.name then returnHome() error("Furnace missing") end
    state.batch={item=item,total=total,amount=amount,route=route}
    save()
    local remaining=amount
    while remaining>0 and selectItem(ingredient) do
        local before=count(ingredient)
        if not turtle.dropDown(remaining) then break end
        remaining=remaining-(before-count(ingredient))
        if before==count(ingredient) then break end
    end
    returnHome()
    collectBatch()
end

-- Use the first suitable vanilla log found while founding the settlement.
-- Keep one timber species to avoid mixed grids in bootstrap crafting.
local woodTypes={oak=true,spruce=true,birch=true,jungle=true,acacia=true,dark_oak=true,
    cherry=true,mangrove=true,pale_oak=true}
local function chooseWood(species)
    if not woodTypes[species] then return end
    recipes[boards]=nil
    logs,boards=mc(species.."_log"),mc(species.."_planks")
    kept[logs],kept[boards]=8,24
    recipes[boards]={"L........",L=logs}
    recipes[stick].P,recipes[chest].P,recipes[bench].P=boards,boards,boards
    smelts[charcoal]=logs
    state.wood=species
end

-- Home / surface collection ----------------------------------------------------
-- Short scouting routes leave the mining shafts alone. A blocked branch is
-- abandoned and retraced. Never chop unknown blocks to reach a surface item.
local function gatherSurface(item,goal)
    local routes={"RFFL","LFR","RFFFFFL","LFRFLFFR","RFFFFFFFFL","RFFFFFFFFFFFL"}
    if not state.placingDrive then table.insert(routes,1,"") end
    local deadline=os.epoch("utc")+120000
    local function harvest(inspect,dig)
        if count(item)>=goal or freeSlots()==0 then return false end
        local seen,block=inspect()
        if seen and state.findTimber and item==logs and not state.wood and count(logs)==0 then
            local species=block.name:match("^minecraft:(.+)_log$")
            if species and woodTypes[species] then
                chooseWood(species)
                item=logs
                save()
            end
        end
        if not seen or block.name~=item then return false end
        return dig()
    end
    for _,route in ipairs(routes) do
        if fuel()<110 or os.epoch("utc")>=deadline then break end
        display("Surface search",item.." "..count(item).."/"..goal)
        if travel(route) then
            for step=1,15 do
                if fuel()<=#state.trail+Config.returnReserve or os.epoch("utc")>=deadline then break end
                if item==sand then harvest(turtle.inspectDown,turtle.digDown) end
                if item==logs then harvest(turtle.inspectUp,turtle.digUp) end
                local trunk=harvest(turtle.inspect,turtle.dig)
                if item==logs and trunk and count(logs)<goal and move("F") then
                    for rise=1,7 do
                        if count(logs)>=goal or not harvest(turtle.inspectUp,turtle.digUp) then break end
                        if not move("U") then break end
                    end
                    break
                end
                for _,turn in ipairs({"L","R"}) do
                    if count(item)>=goal then break end
                    assert(move(turn))
                    if item==logs and harvest(turtle.inspect,turtle.dig) then
                        if move("F") then
                            for rise=1,7 do
                                if count(logs)>=goal or not harvest(turtle.inspectUp,turtle.digUp) then break end
                                if not move("U") then break end
                            end
                        end
                        break
                    elseif item~=logs then harvest(turtle.inspect,turtle.dig) end
                    assert(move(inverse[turn]))
                end
                if state.heading~=0 or count(item)>=goal or turtle.inspect() or not move("F") then break end
            end
        end
        returnHome()
        if count(item)>=goal then break end
    end
end

-- Without storage there is no place to park stray items during crafting.
-- Use a clean inventory to turn four logs into a pair of chests in bulk.
local function bootstrapChests()
    state.findTimber=false
    if not state.wood then
        for slot=1,16 do
            local stack=turtle.getItemDetail(slot)
            if stack then
                local species=stack.name:match("^minecraft:(.+)_log$")
                if species and woodTypes[species] then chooseWood(species) break end
            end
        end
    end
    local top=isChest(turtle.inspectUp)
    assert(travel("RR"))
    local rear=isChest(turtle.inspect)
    returnHome()
    if top and rear then return end
    if not top and not rear and count(chest)==0 then
        local function only(item)
            for slot=1,16 do
                local stack=turtle.getItemDetail(slot)
                if stack and stack.name~=item then return false end
            end
            return true
        end
        if only(logs) and count(logs)<=4 then
            if count(logs)<4 then
                state.findTimber=true
                gatherSurface(logs,4)
                state.findTimber=false
            end
            while count(logs)<4 and count(chest)==0 and only(logs) do
                display("Building home","Need "..(4-count(logs)).." "..(state.wood or "oak").." logs or 2 chests.\nInsert into turtle.")
                sleep(1)
            end
            if only(logs) and count(logs)==4 then
                for slot=2,16 do
                    if turtle.getItemCount(slot)>0 then turtle.select(slot) turtle.transferTo(1) end
                end
                turtle.select(1)
                assert(turtle.craft(4),"Check oak plank recipe")
            end
        end
        if only(boards) and count(boards)==16 then
            for slot=1,15 do
                if turtle.getItemCount(slot)>0 then turtle.select(slot) turtle.transferTo(16) end
            end
            turtle.select(16)
            for _,slot in ipairs({1,2,3,5,7,9,10,11}) do assert(turtle.transferTo(slot,2)) end
            assert(turtle.craft(2),"Check chest recipe")
        end
    end
    local function placeStorage(inspect,place)
        if isChest(inspect) then return end
        assert(not inspect(),"Clear chest space above or behind")
        assert(selectItem(chest) and place(),"Provide empty chest above or behind")
        assert(isChest(inspect),"Check storage placement")
    end
    if not top then
        if not selectItem(chest) then
            while not isChest(turtle.inspectUp) and count(chest)<1 do
                display("Home workspace","Place chest above me or\ninsert a chest in my inventory.")
                sleep(1)
            end
        end
        placeStorage(turtle.inspectUp,turtle.placeUp)
    end
    if not rear then
        if count(chest)==0 then
            if count(boards)<8 and count(logs)<2 then gatherSurface(logs,2) end
            if count(boards)<8 and count(logs)<2 then
                while count(logs)<2 and count(chest)==0 do
                    display("Building warehouse","Insert 2 "..(state.wood or "oak").." logs or 1 chest.")
                    sleep(1)
                end
            end
            if not selectItem(chest) then ensure(chest,1) end
        end
        assert(travel("RR"))
        placeStorage(turtle.inspect,turtle.place)
        returnHome()
    end
end


-- Starter inventory / dedicated wood and sand supply -------------------------
-- This bin is separate from the work chest and player output. It is added
-- only after both miners have departed, using leftover construction wood.
local function visitDepot(refill)
    if not state.depot or fuel()<12 or not travel("RFL") then return false end
    if not isChest(turtle.inspect) then
        returnHome()
        return false
    end
    if refill then
        -- A turtle takes the first available stack. Hold it while reading
        -- the remaining supply, then return excess without using the floor.
        turtle.select(1)
        for i=1,6 do
            if freeSlots()<2 or not turtle.suck() then break end
        end
    end
    for _,item in ipairs({logs,sand}) do
        local excess=count(item)-(item==logs and 16 or 12)
        while excess>0 and selectItem(item) and isChest(turtle.inspect) do
            local before=count(item)
            if not turtle.drop(excess) then break end
            local sent=before-count(item)
            if sent<=0 then break end
            excess=excess-sent
        end
    end
    returnHome()
    return true
end

local function prepareDepot()
    if state.depot or state.depotChecked then return end
    if count(chest)==0 and count(boards)<8 and count(logs)<4 then return end
    if not travel("RFL") then return end
    local occupied=turtle.inspect()
    returnHome()
    -- Avoid taking over storage the player already placed.
    if occupied then state.depotChecked=true save() return end
    ensure(chest,1)
    if travel("RFL") then
        if not turtle.inspect() and selectItem(chest) and turtle.place() then
            state.depot=isChest(turtle.inspect)
            save()
        end
        returnHome()
    end
    if state.depot then visitDepot(false) end
end

-- Keep coal available for the original furnace and generators. Charcoal
-- powers movement and can be delivered directly to a docked worker.
local function makeTravelFuel()
    if count(charcoal)>=8 or freeSlots()<2 or state.batch then return end
    if count(logs)<12 then visitDepot(true) end
    if count(logs)<12 or count(coal)<1 or not state.furnaceReady then return end
    if powered[state.ovenName] and not state.electricOnline then return end
    display("Renewing travel fuel","Smelting 8 logs into charcoal")
    smeltBatch(charcoal,count(charcoal)+8)
end


-- A collection trip uses the space above the original furnace. Collect
-- from known worker bins, and offer coal only to our own worker at its dock.
local function collectWorkerSupplies()
    if fuel()<100 or not state.workers or #state.workers==0 then return end
    if os.epoch("utc")-(state.lastCollection or 0)<60000 then return end
    state.lastCollection=os.epoch("utc")
    for index,id in ipairs(state.workers) do
        local distance=index==1 and 6 or 3
        if travel("LFU"..string.rep("F",distance-1).."R") then
            if isChest(turtle.inspect) then
                turtle.select(1)
                for stack=1,10 do
                    if freeSlots()<3 or not turtle.suck() then break end
                end
                if (count(charcoal)>4 or count(coal)>10) and not turtle.inspectDown() and move("D") then
                    local member=peripheral.wrap("front")
                    if member and member.getID and member.getID()==id then
                        if count(charcoal)>4 and selectItem(charcoal) then
                            turtle.drop(math.min(4,count(charcoal)-4))
                        elseif selectItem(coal) then
                            turtle.drop(math.min(4,count(coal)-10))
                        end
                    end
                end
            end
            returnHome()
            unload()
        end
    end
end


-- Functions / resource planning ----------------------------------------------
-- Resolve dependencies from physical inventory. The recipe order is stable:
-- all components are prepared before clearing the crafting workspace.
ensure=function(item,quantity)
    if (item==logs or item==sand) and count(item)<quantity then visitDepot(true) end
    if miningTargets[item] and count(item)<quantity and #state.workers>=2 then collectWorkerSupplies() end
    while count(item)<quantity do
        if recipes[item] then
            local recipe=recipes[item]
            local ingredients,order={},{}
            for symbol in recipe[1]:gmatch("[^.]") do
                local name=recipe[symbol]
                if not ingredients[name] then order[#order+1]=name end
                ingredients[name]=(ingredients[name] or 0)+1
            end
            -- Fuses consume the same industrial metal as the casing.
            -- Finish the subcomponent before reserving the eight outer ingots.
            if item==machineBlock then order={fuse,metal} end
            for _,name in ipairs(order) do ensure(name,ingredients[name]) end
            craftOne(item,recipe,ingredients)
        elseif smelts[item] then
            local amount=quantity-count(item)
            local inputs=math.ceil(amount/(item==rubber and 8 or 1))
            checkFuel(80)
            ensure(smelts[item],inputs)
            if state.electricOnline or not powered[state.ovenName] then ensure(coal,math.ceil(inputs/8)) end
            smeltBatch(item,quantity)
        elseif miningTargets[item] and not state.benchTest then
            startedSearch=os.epoch("utc")
            -- Gather enough for upcoming batches when possible. A smaller
            -- haul is sufficient if it covers the current recipe.
            local target=quantity
            if item==coal then target=math.max(quantity,16) end
            if item==cobble then target=math.max(quantity,22) end
            if item==raw then target=math.max(quantity,14) end
            for attempt=1,Config.searchAttempts do
                if freeSlots()<3 then unload() end
                if freeSlots()<3 then mineFailure="Need more free slots" break end
                mineFailure=prospect(item,target,attempt)
                returnHome()
                unload()
                if count(item)>=quantity then break end
                if mineFailure=="Search time reached" or mineFailure=="Return fuel reserved" then break end
            end
            if count(item)<quantity then
                state.surveys=state.surveys or {}
                state.surveys[item]=(state.surveys[item] or 0)+1
                save()
                requestItem(item,quantity,mineFailure or "Supply missing material")
            end
        else
            if item==flint and state.originY> -60 then
                for attempt=1,90 do
                    if count(flint)>=quantity or not selectItem(mc("gravel")) or turtle.inspect() then break end
                    if not turtle.place() then break end
                    local seen,block=turtle.inspect()
                    if not seen or block.name~=mc("gravel") then break end
                    if not turtle.dig() then break end
                end
            end
            if item==sand and state.millBuilt then produceSand(quantity-count(item)) end
            if count(item)<quantity and (item==logs or item==sand or item==cane) then gatherSurface(item,item==logs and math.max(6,quantity) or quantity) end
            if count(item)<quantity then requestItem(item,quantity,"Missing resource") end
        end
    end
end

-- Functions / first generation commissioning ---------------------------------
-- Place the drive at Z=2. The child sits between it and the founder, so
-- the child's front and back remain free of upgrades after calibration.
local function installBootDisk()
    checkFuel(30)
    if not travel("F") then error("Clear first block forward") end
    local seen,block=turtle.inspect()
    if not seen and selectItem(drive) then
        state.placingDrive=true
        save()
        assert(turtle.place(),"Cannot place drive")
        sleep(0.4)
        seen,block=turtle.inspect()
    end
    assert(seen and block.name==drive and state.placingDrive,"Reserved boot bay obstructed")
    local device=assert(peripheral.wrap("front"),"Drive offline")
    if not device.isDiskPresent() then
        assert(selectItem(floppy) and turtle.drop(1),"Insert new blank disk")
    end
    local mount
    for tick=1,30 do
        mount=device.getMountPath()
        if mount then break end
        sleep(0.1)
    end
    assert(mount,"Floppy did not mount")
    local marker=fs.combine(mount,".pioneer-founder")
    if #fs.list(mount)==0 then writeFile(marker,tostring(computerID)) end
    assert(fs.exists(marker) and readFile(marker)==tostring(computerID),"Use a blank dedicated floppy")
    local source=readFile(Config.sourcePath)
    local program=fs.combine(mount,"pioneer.lua")
    writeFile(program,source)
    assert(readFile(program)==source,"Disk copy failed")
    -- Only bootstrap a blank turtle at the reserved bay. The founder can
    -- itself reboot beside this drive during commissioning.
    local loader=[=[
local parent,originY,ordinal=FOUNDER_ID,HOME_Y,MINER_NUMBER
if not turtle then return end
if os.getComputerID()==parent then return shell.run("/pioneer.lua") end
local path="/pioneer.lua"
if fs.exists("/startup") or (fs.exists("/startup.lua") and not fs.exists("/.pioneer-child")) then
    print("Existing startup protected")
    return
end
local source=fs.combine(fs.getDir(shell.getRunningProgram()),"pioneer.lua")
if not fs.exists("/.pioneer-child") then
    assert(not fs.exists(path) and not fs.exists("/.pioneer-state"),"Existing computer protected")
    local file=assert(fs.open("/.pioneer-child","w"))
    file.write(tostring(parent))
    file.close()
end
local owner=fs.open("/.pioneer-child","r")
local id=tonumber(owner.readAll())
owner.close()
assert(id==parent,"Different colony")
if not fs.exists(path) then fs.copy(source,path) end
if not fs.exists("/.pioneer-state") then
    shell.run(path,"child",tostring(parent),tostring(originY),tostring(ordinal))
else
    shell.run(path)
end
]=]
    loader=loader:gsub("FOUNDER_ID",tostring(computerID)):gsub("HOME_Y",tostring(state.originY)):gsub("MINER_NUMBER",tostring(#state.workers+1))
    assert(load(loader))
    local boot=fs.combine(mount,"startup.lua")
    writeFile(boot,loader)
    assert(readFile(boot)==loader,"Boot verification failed")
    state.diskVersion="0.4"
    state.diskReady=true
    save()
    returnHome()
end

local function readyLabel(id) return "Pioneer Ready "..id end

-- Colony jobs / separate shafts and storage -----------------------------------
-- The far miner leaves first. After deployment neither job crosses the
-- founder's mine at positive X. A worker only digs inside its own strip.
local function workMiner()
    recoverMotion()
    local distance=state.ordinal==1 and 6 or 3
    if not state.deployed then
        if not state.released then
            display("Ready for dispatch","Waiting for founder signal")
            while not redstone.getInput("front") do sleep(0.25) end
            state.released=true
            save()
        end
        -- Resume a partially completed, straight trip from the nursery.
        if state.heading==2 then assert(move("R")) end
        assert((state.heading==3 or (state.heading==0 and state.x==-distance)) and state.z==1,"Check deployment heading")
        while state.x > -distance do
            if not move("F") then
                display("Worker path blocked","Clear path left of nursery.")
                sleep(4)
            end
        end
        if state.heading==3 then assert(move("R")) end
        state.trail=""
        state.deployed=true
        state.length=0
        save()
    end
    returnHome()
    while true do
        if not isChest(turtle.inspectUp) then
            if not turtle.inspectUp() and selectItem(chest) then turtle.placeUp() end
            if not isChest(turtle.inspectUp) then pauseForHelp("Need a chest above worker dock") end
        else
            local level=math.min(state.originY-4,state.ordinal==1 and Config.coalY or Config.ironY)
            level=math.max(-60,level-math.floor(state.length/24)*4)
            local steps=state.length%24+1
            local reserve=2*(state.originY-level+steps+6)+Config.returnReserve
            while fuel()<reserve and (selectItem(charcoal) or selectItem(coal)) do
                if not turtle.refuel(1) then break end
            end
            local full=false
            for slot=1,16 do
                if turtle.getItemCount(slot)>0 then
                    turtle.select(slot)
                    if not isChest(turtle.inspectUp) or not turtle.dropUp() or turtle.getItemCount(slot)>0 then full=true break end
                end
            end
            if full then
                display("Warehouse full","Waiting at worker dock")
                sleep(10)
            elseif state.length>=96 or level<=-60 and state.length>=24 then
                display("Sector surveyed","Stock available above dock.")
                return
            elseif fuel()<reserve then
                display("Refuel worker","Insert coal. Need "..reserve.." fuel.")
                sleep(5)
            else
                display("Mining sector "..state.ordinal,"Target Y "..level.." / shift "..state.length)
                startedSearch=os.epoch("utc")
                local ok,reason=true,nil
                while state.y>level and ok do ok,reason=mineStep("D") end
                while ok and state.z<25 do
                    ok,reason=mineStep("F")
                    if ok then
                        sampleWalls()
                        state.length=math.max(state.length,math.floor(state.length/24)*24+state.z-1)
                        if state.z==25 then break end
                    end
                    if fuel()<=#state.trail+Config.returnReserve+4 then break end
                end
                returnHome()
                save()
                if not ok and reason~="Inventory nearly full" then
                    display("Sector blocked",tostring(reason).."\nRetry in 60 seconds")
                    sleep(60)
                end
            end
        end
    end
end


local function runChild()
    if not fs.exists("/startup.lua") and not fs.exists("/startup") then
        writeFile("/startup.lua",'-- Pioneer managed startup\nshell.run("/pioneer.lua")\n')
    end
    if not state.ready then
        display("Calibrating","Looking for founder #"..state.parent)
        local found=false
        for scan=1,12 do
            local parent=peripheral.wrap("front")
            if parent and parent.getID and parent.getID()==state.parent then found=true break end
            sleep(0.25)
            assert(turtle.turnRight())
        end
        assert(found,"Leave founder adjacent. Reboot child.")
        state.heading=2
        save()
        -- A pre-equipped child can have its pick on either side. Never
        -- swap out an installed upgrade or consume a duplicate tool.
        local function hasUpgrade(name)
            local left,right=turtle.getEquippedLeft(),turtle.getEquippedRight()
            return (left and left.name==name) or (right and right.name==name)
        end
        local function fitMissingUpgrade(name)
            if hasUpgrade(name) then return end
            local equip
            if not turtle.getEquippedLeft() then equip=turtle.equipLeft
            elseif not turtle.getEquippedRight() then equip=turtle.equipRight end
            assert(equip,"Free one upgrade slot for "..name.." and reboot")
            assert(selectItem(name),"Supply "..name.." and reboot")
            assert(equip(),"Could not equip "..name)
        end
        fitMissingUpgrade(pick)
        if not turtle.craft then fitMissingUpgrade(bench) end
        assert(hasUpgrade(pick),"Check diamond pickaxe and reboot")
        assert(turtle.craft,"Reboot to activate crafting table")
        if fuel()==0 then assert(selectItem(coal) and turtle.refuel(Config.childCoal),"Add coal and reboot") end
        assert(fuel()>0 and fs.exists("/startup.lua"),"Child startup incomplete")
        state.ready=true
        save()
    end
    os.setComputerLabel(readyLabel(computerID))
    workMiner()
end

-- Only the new turtle placed by this founder may receive the reserved tools.
local function commission()
    local present,block=turtle.inspect()
    if not state.placingChild then
        assert(not present,"Clear the first block forward")
        assert(selectItem(robot),"Missing new turtle")
        state.placingChild=true
        save()
    end
    if not present then
        assert(not state.childID and selectItem(robot),"Restore original child")
        assert(turtle.place(),"Cannot deploy turtle")
        sleep(0.5)
        present,block=turtle.inspect()
    end
    assert(present and block.name==robot,"Check child bay")
    local child=assert(peripheral.wrap("front"),"Child peripheral missing")
    local id=child.getID()
    -- A never-booted block may report -1 until turnOn allocates its ID.
    assert(not state.childID or state.childID==id,"Child ID changed")
    if id>=0 then state.childID=id end
    save()
    if child.getLabel()==readyLabel(id) then return end
    if not state.delivered then state.delivered={} end
    for _,name in ipairs({pick,bench,chest,coal}) do
        if not state.delivered[name] then
            local amount=name==coal and Config.childCoal or 1
            -- On a power cut between drop and checkpoint, check the child
            -- manually before sending another high-value tool.
            if state.sending==name then
                display("Check child inventory",name.." x"..amount.."\nAlready delivered? Y/N")
                while true do
                    local _,key=os.pullEvent("key")
                    if key==keys.y then state.delivered[name]=true break end
                    if key==keys.n then break end
                end
            end
            if not state.delivered[name] then
                requestItem(name,amount)
                state.sending=name
                save()
                local remaining=amount
                while remaining>0 do
                    assert(selectItem(name) and child.getID()==id,"Check child")
                    local before=count(name)
                    assert(turtle.drop(remaining),"Cannot supply child")
                    assert(count(name)<before,"Child transfer blocked")
                    remaining=remaining-(before-count(name))
                end
                state.delivered[name]=true
            end
            state.sending=nil
            save()
        end
    end
    display("Starting child #"..id,"Waiting for software, heading,\nupgrades and fuel checks.")
    if not child.isOn() then child.turnOn() end
    while child.getID()<0 do sleep(0.25) end
    id=child.getID()
    assert(not state.childID or state.childID==id,"Unexpected turtle at boot")
    state.childID=id
    save()
    while child.getLabel()~=readyLabel(id) do
        sleep(2)
        display("Waiting for child #"..id,"Check child screen if stalled.\nCheck disk startup setting.\nReboot child to retry.")
    end
end

-- Functions / founder setup and production ------------------------------------
local function initialize()
    if arguments[1]=="child" then
        assert(fs.exists("/.pioneer-child"))
        local y=assert(tonumber(arguments[3]))
        state={role="child",ordinal=tonumber(arguments[4]) or 1,id=computerID,parent=assert(tonumber(arguments[2])),originY=y,
               x=0,y=y,z=1,heading=2,trail="",observations={}}
    else
        local y
        repeat
            display("Founder setup","Enter turtle block Y (-59 to 318)")
            y=tonumber(read())
        until y and y%1==0 and y>=-59 and y<=318
        state={role="founder",id=computerID,originY=y,x=0,y=y,z=0,heading=0,trail="",
               observations={},benchTest=false,workers={}}
    end
    save()
end

-- Home / expansion and power --------------------------------------------------
-- Preserve the original furnace. A second bay behind it can take over
-- once a powered furnace has produced an actual test item.
local function installAt(route,item)
    approach(route)
    local seen,block=turtle.inspect()
    returnHome()
    if seen then assert(block.name==item,"Occupied work bay: "..block.name) return end
    ensure(item,1)
    approach(route)
    assert(selectItem(item) and turtle.place(),"Cannot place "..item)
    returnHome()
end

local function supplyGenerator()
    ensure(coal,2)
    approach("LFLFFFR")
    local seen,block=turtle.inspect()
    if seen and block.name==generator and selectItem(coal) then turtle.drop(2) end
    returnHome()
end

-- Optional powered processing. No second batch on failure. The input is
-- recoverable from the machine. A failed test leaves the original oven active.
-- Two verified FTBIc processing steps supply sand for future glass.
-- Keep one persistent input ticket per stage. If power or sided access is
-- unavailable, leave any input in place rather than duplicating the job.
local function millBatch(input,output,amount)
    local route="LFLFFFFR"
    local ticket=state.milling
    if not ticket then
        assert(count(input)>=amount,"Missing milling stock")
        approach(route)
        for _,action in ipairs({"D","F"}) do
            local inspect=action=="D" and turtle.inspectDown or turtle.inspect
            local dig=action=="D" and turtle.digDown or turtle.dig
            local found,material=inspect()
            if found and terrain[material.name] then dig() end
            if inspect() or not move(action) then returnHome() return false end
        end
        returnHome()
        approach(route.."UF")
        local exists,unit=turtle.inspectDown()
        if not exists or unit.name~=mill then returnHome() return false end
        ticket={input=input,output=output,goal=count(output)+amount}
        state.milling=ticket
        save()
        if not selectItem(input) or not turtle.dropDown(amount) then
            state.milling=nil
            save()
            returnHome()
            return false
        end
        returnHome()
    end
    approach(route.."DF")
    local deadline=os.epoch("utc")+amount*15000+15000
    while count(ticket.output)<ticket.goal and os.epoch("utc")<deadline do
        local exists,unit=turtle.inspectUp()
        if not exists or unit.name~=mill then break end
        turtle.select(1)
        if not turtle.suckUp(ticket.goal-count(ticket.output)) then sleep(2) end
    end
    returnHome()
    local success=count(ticket.output)>=ticket.goal
    state.milling=nil
    state.millOnline=success
    save()
    return success
end

produceSand=function(amount)
    if not state.millBuilt or state.millOnline==false then return false end
    amount=math.min(amount,8)
    local gravel=mc("gravel")
    if state.milling then
        local ticket=state.milling
        if not millBatch(ticket.input,ticket.output,amount) then return false end
        if ticket.output==sand then return true end
    end
    if count(gravel)<amount then ensure(cobble,amount) end
    supplyGenerator()
    if count(gravel)<amount and not millBatch(cobble,gravel,amount) then return false end
    return millBatch(gravel,sand,amount)
end


local function testPowerLine()
    ensure(cobble,1)
    supplyGenerator()
    approach("LFLFFR")
    local ok,block=turtle.inspect()
    assert(ok and block.name==electric,"Electric furnace missing")
    for _,action in ipairs({"D","F"}) do
        local inspect=action=="D" and turtle.inspectDown or turtle.inspect
        local dig=action=="D" and turtle.digDown or turtle.dig
        local found,material=inspect()
        if found and terrain[material.name] then dig() end
        assert(not inspect() and move(action),"Clear below electric furnace")
    end
    returnHome()
    if not state.testLoaded then
        approach("LFLFFRUF")
        local present,oven=turtle.inspectDown()
        assert(present and oven.name==electric,"Check electric furnace")
        assert(selectItem(cobble) and turtle.dropDown(1),"Set electric input on top")
        state.testLoaded=true
        save()
        returnHome()
    end
    approach("LFLFFRDF")
    local before=count(stone)
    for attempt=1,20 do
        local present,oven=turtle.inspectUp()
        if not present or oven.name~=electric then break end
        turtle.select(1)
        if turtle.suckUp(1) and count(stone)>before then break end
        sleep(2)
    end
    returnHome()
    state.electricOnline=count(stone)>before
    save()
end

local function advanceIndustry()
    if not state.generatorBuilt then
        display("Industrial power","Building basic generator")
        installAt("LFLFFFR",generator)
        state.generatorBuilt=true
        save()
    end
    if not state.powerTested then
        display("Electric processing","Building powered furnace")
        installAt("LFLFFR",electric)
        testPowerLine()
        state.powerTested=true
        save()
    end
    if not state.millBuilt then
        display("Ore processing","Building macerator")
        installAt("LFLFFFFR",mill)
        state.millBuilt=true
        save()
    end
    if not state.millTested then
        state.millOnline=produceSand(1)
        state.millTested=true
        save()
    end
end

-- Player stock comes first. Count the live rear chest when it exposes
-- list(); otherwise rotate through jobs and let physical inserts set limits.
local playerTargets={
    {iron,128,8},{red,128,16},{diamond,32,3},{copper,96,8},{coal,96,8},
    {tin,48,6},{glass,32,6},{metal,24,4},{cobble,128,16}
}
local function deliver(item,amount)
    if amount<=0 then return 0 end
    assert(travel("RR"))
    local before=count(item)
    while amount>0 and isChest(turtle.inspect) and selectItem(item) do
        local start=count(item)
        if not turtle.drop(amount) then break end
        local sent=start-count(item)
        if sent<=0 then break end
        amount=amount-sent
    end
    returnHome()
    local moved=before-count(item)
    state.shipped=(state.shipped or 0)+moved
    save()
    return moved
end

local function produceForPlayer()
    collectWorkerSupplies()
    local counts={}
    assert(travel("RR"))
    local store=peripheral.wrap("front")
    if store and store.list then
        for _,stack in pairs(store.list()) do counts[stack.name]=(counts[stack.name] or 0)+stack.count end
    end
    returnHome()
    for offset=1,#playerTargets do
        local index=((state.nextProduct or 0)+offset-1)%#playerTargets+1
        local target=playerTargets[index]
        local item=target[1]
        local need=math.min(target[3],target[2]-(counts[item] or 0))
        if need>0 then
            state.nextProduct=index
            save()
            -- Retain a working buffer for smelting, fuel and maintenance.
            local reserve=item==coal and 12 or item==iron and 4 or item==cobble and 6 or 0
            display("Producing for player",item.." x"..need.."\nDelivered "..(state.shipped or 0))
            ensure(item,need+reserve)
            if deliver(item,math.min(need,count(item)-reserve))==0 then
                display("Output full","Empty the chest behind home.")
                sleep(20)
            end
            return
        end
    end
    display("Stock targets met","Checking again in 30 seconds.\nDelivered "..(state.shipped or 0))
    sleep(30)
end

-- A missing high-tier component must not idle a developed home. Fail only
-- that objective, keep a visible note and revisit the tech line periodically.
local function maintainColony()
    local nextUpgrade=0
    while true do
        if fuel()<1000 and fuel()>=100 then collectWorkerSupplies() end
        if fuel()>=100 and count(charcoal)<4 then makeTravelFuel() end
        checkFuel(250)
        if not state.millTested and os.epoch("utc")>=nextUpgrade then
            local ok,reason=pcall(advanceIndustry)
            if not ok then
                if not tostring(reason):find("Deferred ",1,true) then error(reason,0) end
                state.blockedTech=tostring(reason):match("Deferred (.+)")
                save()
            else state.blockedTech=nil save() end
            nextUpgrade=os.epoch("utc")+300000
        end
        local ok,reason=pcall(produceForPlayer)
        if not ok then
            if not tostring(reason):find("Deferred ",1,true) then error(reason,0) end
            display("Returning to supply work",tostring(reason):match("Deferred (.+)")..
                "\nTech: "..(state.blockedTech or "running").."\nNext resource in 10 seconds")
            sleep(10)
        end
    end
end


local function runFounder()
    recoverMotion()
    returnHome()
    state.benchTest=false
    if state.wood then chooseWood(state.wood) end
    state.workers=state.workers or {}
    if state.finished and not state.growthStarted then
        display("Legacy child at dock","Keep this completed home intact.\nUse a fresh founder for growth.")
        return
    end
    if state.placingChild and state.diskVersion~="0.3" and state.diskVersion~="0.4" then
        error("Legacy commissioning in progress. Finish with previous version.")
    end
    state.growthStarted=true
    save()
    assert(turtle.craft,"Need crafting table upgrade")
    local left,right=turtle.getEquippedLeft(),turtle.getEquippedRight()
    assert((left and left.name==pick) or (right and right.name==pick),"Need mining upgrade")
    checkFuel(100)
    bootstrapChests()
    smelts[charcoal]=logs
    retrieveSupplies()
    unload()
    while #state.workers<2 do
        display("Starter supplies reserved","Preparing miner "..(#state.workers+1).."/2\nIron "..count(iron).."   Diamonds "..count(diamond))
        -- Reuse a spare chest or make one from surplus wood once the
        -- work chest exists. Do not stall the first birth for a bulk bin.
        if not state.bulkReady and not state.placingChild then
            if count(chest)==0 and (count(logs)>=2 or count(boards)>=8) then ensure(chest,1) end
            if travel("RFRF") then
                if not turtle.inspect() and selectItem(chest) then turtle.place() end
                state.bulkReady=isChest(turtle.inspect)
                save()
                returnHome()
            end
        end
        if not state.placingChild then
            collectBatch()
            if not state.furnaceReady then
                if not state.installingFurnace then
                    local existing,reason=selectFurnaceSite()
                    if existing==nil then
                        error("No open furnace site.\n"..reason.."\nNeed clear space at furnace height and above.",0)
                    end
                    if not existing and not selectItem(copperOven) and not selectItem(furnace) then
                        if count(copper)>=8 then ensure(copperOven,1) else ensure(furnace,1) end
                    end
                    state.installingFurnace=true
                    save()
                end
                prepareFurnace()
            end
            if not state.diskReady or state.diskVersion~="0.4" then
                if not state.placingDrive then ensure(drive,1) ensure(floppy,1) end
                installBootDisk()
            end
            ensure(robot,1)
            ensure(pick,1)
            ensure(bench,1)
            ensure(chest,1)
            checkFuel(20)
            ensure(coal,Config.childCoal)
        end
        if not state.bulkReady and not state.placingChild then
            -- A spare log pair makes dedicated overflow storage possible.
            if count(logs)>=2 or count(boards)>=8 then
                ensure(chest,2)
                if travel("RFRF") then
                    if not turtle.inspect() and selectItem(chest) then turtle.place() end
                    state.bulkReady=isChest(turtle.inspect)
                    save()
                    returnHome()
                end
            end
        end
        if not state.dispatch then
            commission()
            state.dispatch=true
            save()
        end
        -- Acknowledge only after the worker ID is durable. Wait for the bay
        -- to clear before rewriting the disk for the next member.
        redstone.setOutput("front",true)
        sleep(1)
        while turtle.inspect() do
            display("Dispatching miner","Clear the row six left of child")
            sleep(2)
        end
        redstone.setOutput("front",false)
        table.insert(state.workers,state.childID)
        state.childID,state.dispatch,state.placingChild,state.delivered=nil,nil,nil,nil
        state.diskReady=false
        save()
        sleep(3)
        -- Keep all starter supplies reserved through the second dispatch.
        -- A reboot restores worker IDs and resumes only the unfinished work.
    end
    collectBatch()
    prepareDepot()
    unload()
    makeTravelFuel()
    maintainColony()
end

-- Main logic ------------------------------------------------------------------
-- Restore the durable role before continuing the current production stage.
assert(turtle,"Install on a Crafty Mining Turtle")
loadState()
if not state then initialize() end
if state.role=="child" then
    runChild()
else
    -- Existing founders retain their coordinates and production ledger.
    if not os.getComputerLabel() then os.setComputerLabel("Pioneer Founder "..computerID) end
    while true do
        local ok,reason=pcall(runFounder)
        if ok then break end
        if tostring(reason):find("Terminated",1,true) then error(reason,0) end
        if state.pending then error(reason,0) end
        returnHome()
        pauseForHelp(tostring(reason))
    end
end
]====]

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
local isChild=fs.exists("/.pioneer-child")
if isChild then
    assert(fs.exists("/.pioneer-state") and fs.exists(programPath),"Missing child files")
end
assert(load(source))
if fs.exists("/.pioneer-state") then
    local saved=assert(fs.open("/.pioneer-state","r"))
    local colony=assert(textutils.unserialize(saved.readAll()))
    saved.close()
    assert(colony.id==os.getComputerID(),"Check turtle identity")
    if isChild then
        local marker=assert(fs.open("/.pioneer-child","r"))
        local parent=tonumber(marker.readAll())
        marker.close()
        assert(colony.role=="child" and parent and colony.parent==parent,"Check child identity")
        assert(not colony.ready and not colony.deployed and not colony.pending,"Only repair a docked child")
    else
        assert(colony.role=="founder","Check founder identity")
    end
    assert(not colony.finished and (not colony.placingChild or colony.growthStarted),"Finish legacy child with existing code")
end
if fs.exists(programPath) then
    local old=assert(fs.open(programPath,"r"))
    local previous=old.readAll()
    old.close()
    if previous~=source then
        assert(previous:match("^%-%- Pioneer Colony 0%.4 | Home and industry") or previous:match("^%-%- Pioneer Colony 0%.[12] | Founder and first child") or previous:match("^%-%- Pioneer Colony 0%.3 | Home and industry") or previous:match("^%-%- Pioneer Colony 0%.3%.1 | Home and industry"),"Other program protected")
        local backup="/pioneer-before-041.bak"
        assert(not fs.exists(backup),"Backup already exists")
        local staged="/.pioneer-041.tmp"
        installNewFile(staged,source)
        fs.move(programPath,backup)
        local ok,err=pcall(fs.move,staged,programPath)
        if not ok then fs.move(backup,programPath) error(err) end
    end
else
    installNewFile(programPath,source)
end
if isChild then return shell.run(programPath) end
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
