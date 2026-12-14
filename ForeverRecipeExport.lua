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


-- Market and learned recipe dashboard (read-only).
local panel=CreateFrame("Frame","ForeverMarketPanel",UIParent,"BasicFrameTemplateWithInset")
panel:SetSize(720,500)
panel:SetPoint("CENTER")
panel:SetMovable(true)
panel:EnableMouse(true)
panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart",panel.StartMoving)
panel:SetScript("OnDragStop",panel.StopMovingOrSizing)
panel:Hide()
local function label(parent,x,y,txt)
  local s=parent:CreateFontString(nil,"OVERLAY","GameFontNormal")
  s:SetPoint("TOPLEFT",x,y); s:SetText(txt); return s
end
label(panel,16,-7,"Forever Market | PvP")
local status=label(panel,18,-65,"")
local heading=label(panel,18,-100,"")
local search=CreateFrame("EditBox",nil,panel,"InputBoxTemplate")
search:SetSize(270,26);search:SetPoint("TOPLEFT",18,-33);search:SetAutoFocus(false)
local function button(txt,x,w,fn)
  local b=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
  b:SetSize(w,26);b:SetPoint("TOPLEFT",x,-33);b:SetText(txt);b:SetScript("OnClick",fn);return b
end
local rows={}
for i=1,14 do
  local s=label(panel,18,-125-(i-1)*23,"")
  s:SetWidth(680);s:SetJustifyH("LEFT");rows[i]=s
end
local mode,page,results="market",1,{}
local function money(v)
  if type(v)~="number" then return "--" end
  local sign=v<0 and "-" or "";v=math.abs(math.floor(v))
  return string.format("%s%dg %02ds %02dc",sign,math.floor(v/10000),math.floor(v/100)%100,v%100)
end
local function draw()
  local pages=math.max(1,math.ceil(#results/14));page=math.max(1,math.min(page,pages))
  for i,s in ipairs(rows) do s:SetText(results[(page-1)*14+i] or "") end
  status:SetText("Results: "..#results.." | Page "..page.."/"..pages.." | Scan: "..(stamp() and date("%d/%m %H:%M",stamp()) or "unknown"))
end
local function refreshPanel()
  results={};page=1
  local q=search:GetText() or "";q=q:lower()
  if mode=="tailoring" then
    heading:SetText("Recipe                         Materials  |  Sale/unit  |  Net profit (5% fee)")
    local latest=ForeverRecipeExportDB and ForeverRecipeExportDB.latest
    local rr={}
    for _,r in ipairs(latest and latest.recipes or {}) do
      if (r.name or ""):lower():find(q,1,true) then
        local cost,known=0,not r.complex and #(r.reagents or {})>0
        for _,m in ipairs(r.reagents or {}) do local p=price(m.itemID);if p and m.count then cost=cost+p*m.count else known=false end end
        local p=price(r.itemID);local profit=known and p and r.outputMin and math.floor(p*r.outputMin*.95)-cost or nil
        rr[#rr+1]={name=r.name or "?",cost=known and cost or nil,p=p,profit=profit}
      end
    end
    table.sort(rr,function(a,b)return (a.profit or -math.huge)>(b.profit or -math.huge) end)
    for _,r in ipairs(rr) do local color=r.profit and (r.profit>=0 and "|cff55dd88" or "|cffff6666") or "|cffaaaaaa"
      results[#results+1]=r.name.."  |  "..money(r.cost).."  |  "..money(r.p).."  |  "..color..money(r.profit).."|r"
    end
    if not latest then results[1]="Open Tailoring and type /frexport first." end
  else
    heading:SetText("Item name / ID / item link                      Last recorded unit price")
    local ids={}
    local id=tonumber(q) or itemID(search:GetText())
    if id then ids[id]=true end
    local m=ForeverRecipeExportDB and ForeverRecipeExportDB.market
    for k in pairs(m and m.tracked or {}) do if tonumber(k) then ids[tonumber(k)]=true end end
    -- Read uncompressed keys from the realm database when available.
    local db=AUCTIONATOR_PRICE_DATABASE
    local realm=db and db[GetRealmName().." "..(UnitFactionGroup("player") or "")]
    if type(realm)=="table" then for k in pairs(realm) do if type(k)=="string" then local n=tonumber(k) or tonumber(k:match("^gr:(%d+)"));if n then ids[n]=true end end end end
    for n in pairs(ids) do
      local name=GetItemInfo(n) or (m and m.tracked and m.tracked[n] and m.tracked[n].name) or ("Item "..n)
      if n==id or (not id and name:lower():find(q,1,true)) then results[#results+1]=name.." (#"..n..")  |  "..money(price(n)) end
    end
    table.sort(results)
    if #results==0 then results[1]="No match in local index. Search by item ID or paste an item link." end
  end
  draw()
end
button("Market",305,85,function()mode="market";refreshPanel()end)
button("Tailoring",395,85,function()mode="tailoring";refreshPanel()end)
button("Refresh",485,85,function()safeMarket();refreshPanel()end)
button("Search",575,90,refreshPanel)
search:SetScript("OnEnterPressed",function(self) self:ClearFocus();refreshPanel()end)
local function nav(txt,x,delta)
  local b=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate");b:SetSize(100,24);b:SetPoint("BOTTOMLEFT",x,15);b:SetText(txt);b:SetScript("OnClick",function()page=page+delta;draw()end)
end
nav("Previous",18,-1);nav("Next",128,1)
SLASH_FOREVERMARKETEXPORT1="/frmarketexport"
SlashCmdList.FOREVERMARKETEXPORT=safeMarket
SlashCmdList.FOREVERMARKET=function()panel:Show();refreshPanel()end
local uiTicker=0
panel:SetScript("OnUpdate",function(_,dt)uiTicker=uiTicker+dt;if uiTicker>=5 then uiTicker=0;local old=page;refreshPanel();page=old;draw()end end)
