local function itemID(link)
  return type(link)=="string" and tonumber(link:match("item:(%d+)")) or nil
end
local function price(id)
  if id and Auctionator and Auctionator.API and Auctionator.API.v1 and Auctionator.API.v1.GetAuctionPriceByItemID then
    local ok,p=pcall(Auctionator.API.v1.GetAuctionPriceByItemID,"ForeverRecipeExport",id)
    if ok and type(p)=="number" and p>0 then return p end
  end
end
local function legacyScan()
  if not GetTradeSkillLine or not GetNumTradeSkills then error("Classic trade skill API unavailable") end
  local profession,rank,maxRank=GetTradeSkillLine()
  if not profession or profession=="UNKNOWN" or GetNumTradeSkills()==0 then error("Open Tailoring first") end
  if ExpandTradeSkillSubClass then
    for i=GetNumTradeSkills(),1,-1 do
      local _,kind=GetTradeSkillInfo(i)
      if kind=="header" or kind=="subheader" then pcall(ExpandTradeSkillSubClass,i) end
    end
  end
  local result={profession=profession,rank=rank,maxRank=maxRank,scannedAt=time(),realm=GetRealmName(),faction=UnitFactionGroup("player"),recipes={}}
  for i=1,GetNumTradeSkills() do
    local name,kind=GetTradeSkillInfo(i)
    if name and kind~="header" and kind~="subheader" then
      local link=GetTradeSkillItemLink(i)
      local id=itemID(link)
      local low,high=1,1
      if GetTradeSkillNumMade then low,high=GetTradeSkillNumMade(i) end
      local recipe={name=name,itemID=id,outputMin=low,outputMax=high,price=price(id),reagents={}}
      if GetTradeSkillRecipeLink then recipe.recipeLink=GetTradeSkillRecipeLink(i) end
      if GetTradeSkillCooldown then recipe.cooldownRemaining=GetTradeSkillCooldown(i) end
      for j=1,GetTradeSkillNumReagents(i) do
        local rn,_,count=GetTradeSkillReagentInfo(i,j)
        local rid=itemID(GetTradeSkillReagentItemLink(i,j))
        table.insert(recipe.reagents,{name=rn,itemID=rid,count=count,price=price(rid)})
      end
      table.insert(result.recipes,recipe)
    end
  end
  if #result.recipes==0 then error("No recipes visible") end
  ForeverRecipeExportDB=ForeverRecipeExportDB or {}
  ForeverRecipeExportDB.latest=result
  print("Forever Recipe Export: "..#result.recipes.." recipes exported. Type /reload to save.")
end
local function scan()
  local api=C_TradeSkillUI
  if not api or not api.GetAllRecipeIDs then return legacyScan() end
  local prof=api.GetBaseProfessionInfo and api.GetBaseProfessionInfo()
  local ids=api.GetAllRecipeIDs()
  if not prof or not ids or #ids==0 then error("Open Tailoring and wait for recipes to load") end
  local result={profession=prof.professionName or prof.name,rank=prof.skillLevel,maxRank=prof.maxSkillLevel,scannedAt=time(),realm=GetRealmName(),faction=UnitFactionGroup("player"),recipes={},unlearned={}}
  for _,id in ipairs(ids) do
    local info=api.GetRecipeInfo(id)
    local schematic=api.GetRecipeSchematic(id,false)
    if info and schematic then
      local r={name=info.name,recipeID=id,itemID=schematic.outputItemID,outputMin=schematic.quantityMin,outputMax=schematic.quantityMax,reagents={},learned=info.learned,complex=false}
      if not r.itemID and api.GetRecipeItemLink then r.itemID=itemID(api.GetRecipeItemLink(id)) end
      if api.GetRecipeCooldown then local ok,cd=pcall(api.GetRecipeCooldown,id); if ok and type(cd)=="number" then r.cooldownRemaining=cd end end
      for _,slot in ipairs(schematic.reagentSlotSchematics or {}) do
        local choices=slot.reagents or {}
        if slot.required~=false then
          if #choices==1 and choices[1].itemID and slot.quantityRequired then
            local rid=choices[1].itemID
            local name=GetItemInfo and GetItemInfo(rid)
            table.insert(r.reagents,{itemID=rid,name=name or tostring(rid),count=slot.quantityRequired})
          else r.complex=true end
        end
      end
      if info.learned then table.insert(result.recipes,r) else table.insert(result.unlearned,r) end
    end
  end
  if #result.recipes==0 then error("No learned recipes found; open Tailoring and retry") end
  ForeverRecipeExportDB=ForeverRecipeExportDB or {}
  ForeverRecipeExportDB.latest=result
  print("Forever Export: "..#result.recipes.." learned recipes; "..#result.unlearned.." unlearned recipes exported.")
end
SLASH_FOREVERRECIPEEXPORT1="/frexport"
SlashCmdList.FOREVERRECIPEEXPORT=function()
  local ok,err=pcall(scan)
  if not ok then print("Forever Recipe Export: "..tostring(err)) end
end

-- Keep an independent read-only snapshot of Auctionator's saved market data.
local function copyData(value, seen)
  if type(value) ~= "table" then
    if type(value)=="string" or type(value)=="number" or type(value)=="boolean" then return value end
    return nil
  end
  seen=seen or {}
  if seen[value] then return nil end
  seen[value]=true
  local out={}
  for k,v in pairs(value) do
    if type(k)=="string" or type(k)=="number" then out[k]=copyData(v,seen) end
  end
  seen[value]=nil
  return out
end
local function market()
  ForeverRecipeExportDB=ForeverRecipeExportDB or {}
  local db=AUCTIONATOR_PRICE_DATABASE
  if type(db)~="table" then error("Auctionator price database unavailable; enable Auctionator and scan first") end
  local key=GetRealmName().." "..(UnitFactionGroup("player") or "")
  local snapshot={exportedAt=time(),realm=GetRealmName(),faction=UnitFactionGroup("player"),lastScan=AUCTIONATOR_SAVEDVARS and AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan,priceDatabase=copyData(db),tracked={}}
  local tracked={ [14342]="Mooncloth",[14256]="Felcloth",[14047]="Runecloth",[14046]="Runecloth Bag",[14048]="Bolt of Runecloth",[14341]="Rune Thread",[14227]="Ironweb Spider Silk",[12803]="Living Essence",[7082]="Essence of Air",[7078]="Essence of Fire",[7080]="Essence of Water",[7068]="Elemental Fire",[11176]="Dream Dust",[16204]="Illusion Dust",[14344]="Large Brilliant Shard",[4338]="Mageweave Cloth",[4306]="Silk Cloth" }
  local latest=ForeverRecipeExportDB.latest
  if latest and latest.realm==snapshot.realm and latest.faction==snapshot.faction then
    for _,r in ipairs(latest.recipes or {}) do
      if r.itemID then tracked[r.itemID]=r.name end
      for _,m in ipairs(r.reagents or {}) do if m.itemID then tracked[m.itemID]=m.name or tostring(m.itemID) end end
    end
    for _,r in ipairs(latest.recipes or {}) do
      r.price=price(r.itemID)
      local cost,known=0,not r.complex
      for _,m in ipairs(r.reagents or {}) do
        m.price=price(m.itemID)
        if m.price and m.count then cost=cost+m.price*m.count else known=false end
      end
      r.materialCost=known and cost or nil
      r.estimatedProfit=nil
      if known and r.price and r.outputMin and r.itemID and #r.reagents>0 then r.estimatedProfit=math.floor(r.price*r.outputMin*0.95)-cost end
    end
    latest.pricesRefreshedAt=time()
  end
  for id,name in pairs(tracked) do snapshot.tracked[id]={name=name,price=price(id)} end
  ForeverRecipeExportDB.market=snapshot
  print("Forever Export: market snapshot saved in memory. /reload to write to disk.")
end
local function safeMarket()
  local ok,err=pcall(market)
  if not ok then print("Forever Export: "..tostring(err)) end
end
SLASH_FOREVERMARKET1="/frmarket"
SlashCmdList.FOREVERMARKET=safeMarket
SlashCmdList.FOREVERRECIPEEXPORT=function()
  local ok,err=pcall(scan)
  if not ok then print("Forever Export: "..tostring(err)); return end
  safeMarket()
end
-- Poll scan marker and refresh on close/logout, including immediate reload.
local lastStamp, elapsed, pending = nil, 0, nil
local frame=CreateFrame("Frame")
local function stamp()
  return AUCTIONATOR_SAVEDVARS and AUCTIONATOR_SAVEDVARS.TimeOfLastBrowseScan
end
local function refresh(force)
  local current=stamp()
  if not current or current==0 then return end
  if force or current~=lastStamp then
    local ok,err=pcall(market)
    if ok then lastStamp=current; return true end
    print("Forever Export: automatic refresh failed: "..tostring(err))
  end
end
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:RegisterEvent("AUCTION_HOUSE_CLOSED")
frame:SetScript("OnEvent",function(_,event)
  if event=="PLAYER_LOGIN" then
    pending=2
  elseif event=="PLAYER_LOGOUT" then
    refresh(true)
  elseif event=="AUCTION_HOUSE_CLOSED" then
    pending=2
  end
end)
frame:SetScript("OnUpdate",function(_,dt)
  elapsed=elapsed+dt
  if pending then
    pending=pending-dt
    if pending<=0 then pending=nil; refresh(true); elapsed=0; return end
  end
  if elapsed>=2 then elapsed=0; refresh(false) end
end)
SLASH_FOREVERSTATUS1="/frstatus"
SlashCmdList.FOREVERSTATUS=function()
  local m=ForeverRecipeExportDB and ForeverRecipeExportDB.market
  print("Forever Export: Auctionator scan="..tostring(stamp()).." | exported scan="..tostring(m and m.lastScan).." | exported at="..tostring(m and m.exportedAt))
end
