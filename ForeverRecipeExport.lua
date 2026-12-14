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
  if current~=lastStamp then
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



-- Dashboard 2.4: independent columns, cached names and exact item lookup.
local panel=CreateFrame("Frame","ForeverMarketPanel",UIParent,"BasicFrameTemplateWithInset")
panel:SetSize(920,640);panel:SetPoint("CENTER");panel:SetClampedToScreen(true)
panel:SetMovable(true);panel:EnableMouse(true);panel:RegisterForDrag("LeftButton")
panel:SetScript("OnDragStart",panel.StartMoving);panel:SetScript("OnDragStop",panel.StopMovingOrSizing);panel:Hide()
local function label(parent,x,y,w,txt,style)
 local s=parent:CreateFontString(nil,"OVERLAY",style or "GameFontNormal")
 s:SetPoint("TOPLEFT",x,y);s:SetWidth(w);s:SetJustifyH("LEFT");s:SetText(txt);return s
end
label(panel,16,-7,700,"FOREVER  /  Market & Crafting  |  2.8")
local function strip(x,y,w,h,r,g,b,a)
 local t=panel:CreateTexture(nil,"BACKGROUND");t:SetPoint("TOPLEFT",x,y);t:SetSize(w,h);t:SetColorTexture(r,g,b,a);return t
end
strip(14,-30,892,65,.09,.13,.19,.95)
strip(14,-103,892,65,.13,.19,.25,.95)
strip(14,-176,892,29,.19,.26,.34,.95)
local section=label(panel,24,-39,350,"MARKET","GameFontNormalLarge")
local status=label(panel,25,-113,870,"","GameFontHighlightSmall")
local summary=label(panel,25,-139,870,"","GameFontHighlight")
local hint=label(panel,25,-71,300,"Search items by name, ID or link","GameFontHighlightSmall")
local search=CreateFrame("EditBox",nil,panel,"InputBoxTemplate")
search:SetSize(270,26);search:SetPoint("TOPLEFT",340,-59);search:SetAutoFocus(false)
local function button(txt,x,y,w,fn)
 local b=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
 b:SetSize(w,26);b:SetPoint("TOPLEFT",x,y);b:SetText(txt);b:SetScript("OnClick",fn);return b
end
local cols={60,390,550,720};local widths={315,145,155,165}
local headers={}
for i=1,4 do headers[i]=label(panel,cols[i],-184,widths[i],"");if i>1 then headers[i]:SetJustifyH("RIGHT") end end
local rows={}
for i=1,13 do
 local row=CreateFrame("Button",nil,panel);row:SetPoint("TOPLEFT",15,-208-(i-1)*29);row:SetSize(890,28)
 local bg=row:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints();bg:SetColorTexture(.12,.17,.23,i%2==0 and .85 or .45)
 local hover=row:CreateTexture(nil,"HIGHLIGHT");hover:SetAllPoints();hover:SetColorTexture(.25,.45,.65,.25)
 local r={frame=row}
 r.icon=row:CreateTexture(nil,"ARTWORK");r.icon:SetSize(25,25);r.icon:SetPoint("LEFT",9,0)
 for j=1,4 do r[j]=label(row,cols[j]-15,-7,widths[j],"","GameFontHighlight");if j>1 then r[j]:SetJustifyH("RIGHT") end end
 row:SetScript("OnEnter",function(self) if r.itemID and GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetHyperlink("item:"..r.itemID);GameTooltip:Show() end end)
 row:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
 rows[i]=r
end
local mode,page,results="market",1,{}
local index,names,requested={}, {}, {}
local indexedStamp=nil
local nameQueue,queuePos={},1
local dirtyNames=false
local function resolveName(id)
 local get=(C_Item and C_Item.GetItemInfo) or GetItemInfo
 if get then local ok,n=pcall(get,id);if ok and type(n)=="string" and n~="" then return n end end
 if C_Item and C_Item.GetItemNameByID then local ok,n=pcall(C_Item.GetItemNameByID,id);if ok and type(n)=="string" and n~="" then return n end end
end
local function remember(id,name)
 id=tonumber(id);if not id or id<1 then return end
 if not index[id] then index[id]=true;nameQueue[#nameQueue+1]=id end;if type(name)=="string" and name~="" and name~=tostring(id) then names[id]=name end
end
local function addKey(k)
 if type(k)=="number" then remember(k)
 elseif type(k)=="string" then remember(tonumber(k) or tonumber(k:match("^gr:(%d+)")) or tonumber(k:match("^item:(%d+)"))) end
end

-- Read CBOR map keys structurally, rather than searching arbitrary binary bytes.
local function packedKeys(blob)
 local p=1
 local function read(n)
  if p+n-1>#blob then error("truncated CBOR") end
  local v=0;for i=1,n do v=v*256+blob:byte(p);p=p+1 end;return v
 end
 local function node(depth,root)
  if depth>40 then error("CBOR nesting") end
  local b=read(1);local kind=math.floor(b/32);local a=b%32
  local n=a
  if a>=24 and a<=27 then n=read(2^(a-24)) elseif a>=28 then error("unsupported CBOR") end
  if kind==2 or kind==3 then
   if p+n-1>#blob then error("truncated string") end
   local v=blob:sub(p,p+n-1);p=p+n;return v
  elseif kind==4 then if n>#blob then error("invalid array") end;for i=1,n do node(depth+1,false) end
  elseif kind==5 then
   if n>#blob then error("invalid map") end
   for i=1,n do local k=node(depth+1,false);if root then addKey(k) end;node(depth+1,false) end
  elseif kind==6 then return node(depth+1,false)
  elseif kind==0 then return n
  end
 end
 pcall(function() while p<=#blob do node(0,true) end end)
end

local function buildIndex()
 index={};nameQueue={};queuePos=1;requested={}
 local db=AUCTIONATOR_PRICE_DATABASE
 local key=Auctionator and Auctionator.State and Auctionator.State.CurrentRealm
 if not key and Auctionator and Auctionator.Variables and Auctionator.Variables.GetConnectedRealmRoot then
  local ok,k=pcall(Auctionator.Variables.GetConnectedRealmRoot);if ok then key=k end
 end
 key=key or (GetRealmName().." "..(UnitFactionGroup("player") or ""))
 local function readRealm(realm)
  if type(realm)=="string" then
   if C_EncodingUtil and C_EncodingUtil.DeserializeCBOR then
    local ok,data=pcall(C_EncodingUtil.DeserializeCBOR,realm)
    if ok and type(data)=="table" then realm=data else packedKeys(realm);return end
   else packedKeys(realm);return end
  end
  if type(realm)=="table" then
   for k,v in pairs(realm) do
    if type(k)=="string" or (type(k)=="number" and type(v)=="table") then addKey(k) end
    if type(k)=="number" and type(v)=="string" then packedKeys(v) end
   end
  end
 end
 local realm=db and db[key]
 if not realm and db then realm=db[GetRealmName().." "..(UnitFactionGroup("player") or "")] end
 readRealm(realm)
 local live=Auctionator and Auctionator.Database
 if type(live)=="table" then
  for _,t in pairs(live) do
   if type(t)=="table" then
    for k,v in pairs(t) do if type(v)=="table" and (v.m or v.h or v.l or v.a) then addKey(k) end end
   end
  end
 end
 indexedStamp=stamp()
 dirtyNames=true
end
local function money(v)
 if type(v)~="number" then return "|cff999999--|r" end
 local sign=v<0 and "-" or "";v=math.abs(math.floor(v))
 return string.format("%s%d|cffffd100g|r %02d|cffc8c8c8s|r %02d|cffc77c48c|r",sign,math.floor(v/10000),math.floor(v/100)%100,v%100)
end
local function quote(id,link)
 local api=Auctionator and Auctionator.API and Auctionator.API.v1
 if link and api and api.GetAuctionPriceByItemLink then
  local ok,p=pcall(api.GetAuctionPriceByItemLink,"ForeverRecipeExport",link)
  if ok and type(p)=="number" and p>0 then return p end
 end
 local p=price(id)
 if p then return p end
 local db=Auctionator and Auctionator.Database
 if db and type(db.GetPrice)=="function" then
  local ok,v=pcall(db.GetPrice,db,tostring(id))
  if ok and type(v)=="number" and v>0 then return v end
 end
end
local function draw()
 local pages=math.max(1,math.ceil(#results/13));page=math.max(1,math.min(page,pages))
 for i,r in ipairs(rows) do local v=results[(page-1)*13+i] or {};for j=1,4 do r[j]:SetText(v[j] or "") end; local texture=v.id and GetItemIcon and GetItemIcon(v.id);r.icon:SetTexture(texture or (v.id and 134400 or nil));r.itemID=v.id;r.frame:SetShown(v.id~=nil or v[1]~=nil);end
 status:SetText((Auctionator and "|cff55dd88Auctionator loaded|r" or "|cffff6666Auctionator missing|r").."   |   Last scan: "..(stamp() and date("%d/%m %H:%M",stamp()) or "unknown").."   |   Results: "..#results.."   |   Page "..page.."/"..pages)
end
local function refreshPanel(reset)
 if reset then page=1 end
 if indexedStamp~=stamp() then buildIndex() end
 results={}
 local raw=search:GetText() or "";local q=raw:lower():match("^%s*(.-)%s*$")
 if mode=="market" then
  section:SetText("MARKET");hint:SetText("Search by name, ID or item link");headers[1]:SetText("ITEM");headers[2]:SetText("ITEM ID");headers[3]:SetText("UNIT PRICE");headers[4]:SetText("STATUS")
  local id=itemID(raw) or tonumber(q)
  if id then remember(id);names[id]=names[id] or resolveName(id) end
  local found={}
  local pendingNames=0
  for n in pairs(index) do
   local name=names[n]
   if name then names[n]=name else pendingNames=pendingNames+1 end
   if n==id or (not id and name and (q=="" or name:lower():find(q,1,true))) then
    local p=quote(n,n==id and raw:find("item:",1,true) and raw or nil)
    if true then found[#found+1]={n=n,name=name or ("Name pending #"..n),p=p} end
   end
  end
  table.sort(found,function(a,b) if a.name==b.name then return a.n<b.n end;return a.name<b.name end)
  for _,r in ipairs(found) do results[#results+1]={r.name,tostring(r.n),money(r.p),r.p and "|cff55dd88Recorded|r" or "|cff999999No price|r",id=r.n} end
  local total=0;for _ in pairs(index) do total=total+1 end
  summary:SetText("Indexed: "..total.." items | Names pending: "..pendingNames.." | Last recorded prices, not live offers.")
 else
  section:SetText("MY TAILORING");hint:SetText("Search your learned recipes");headers[1]:SetText("RECIPE");headers[2]:SetText("MATERIAL COST");headers[3]:SetText("SALE / CRAFT");headers[4]:SetText("NET PROFIT")
  local latest=ForeverRecipeExportDB and ForeverRecipeExportDB.latest;local rr={};local profitable=0
  for _,r in ipairs(latest and latest.recipes or {}) do
   if (r.name or ""):lower():find(q,1,true) then
    local cost,known=0,not r.complex and #(r.reagents or {})>0
    for _,m in ipairs(r.reagents or {}) do local p=quote(m.itemID);if p and m.count then cost=cost+p*m.count else known=false end end
    local p=quote(r.itemID);local sale=p and r.outputMin and p*r.outputMin
    local profit=known and sale and math.floor(sale*.95)-cost or nil
    if profit and profit>0 then profitable=profitable+1 end
    rr[#rr+1]={name=r.name or "?",id=r.itemID,cost=known and cost or nil,sale=sale,profit=profit}
   end
  end
  table.sort(rr,function(a,b)return (a.profit or -math.huge)>(b.profit or -math.huge) end)
  for _,r in ipairs(rr) do local c=r.profit and (r.profit>=0 and "|cff55dd88" or "|cffff6666") or "|cff999999";results[#results+1]={r.name,money(r.cost),money(r.sale),c..money(r.profit).."|r",id=r.id} end
  summary:SetText(latest and ("Profitable: "..profitable.." / "..#rr.."   |   5% auction fee assumed; missing prices excluded.") or "Open Tailoring and type /frexport to import recipes.")
 end
 draw()
end
button("Market",340,-32,130,function()mode="market";search:SetText("");refreshPanel(true)end)
button("My Tailoring",478,-32,132,function()mode="tailoring";search:SetText("");refreshPanel(true)end)
button("Search",620,-59,85,function()search:ClearFocus();refreshPanel(true)end)
button("Refresh",715,-59,85,function()safeMarket();buildIndex();refreshPanel(true)end)
button("Clear",810,-59,85,function()search:SetText("");refreshPanel(true)end)
button("< Previous",20,-600,110,function()page=page-1;draw()end)
button("Next >",140,-600,110,function()page=page+1;draw()end)
search:SetScript("OnEnterPressed",function(self)self:ClearFocus();refreshPanel(true)end)
search:SetScript("OnEscapePressed",function(self)self:ClearFocus()end)
SLASH_FOREVERMARKETEXPORT1="/frmarketexport";SlashCmdList.FOREVERMARKETEXPORT=safeMarket
SlashCmdList.FOREVERMARKET=function()panel:Show();buildIndex();refreshPanel(true)end
label(panel,430,-607,460,"Hover over an item to inspect it.","GameFontHighlightSmall")
-- Bounded item requests; never sort or query all prices every two seconds.
local tick, redrawTick=0,0
panel:SetScript("OnUpdate",function(_,dt)
 tick=tick+dt;redrawTick=redrawTick+dt
 if tick<0.25 then return end;tick=0
 if mode=="market" then
  for i=1,20 do
   local id=nameQueue[queuePos];if not id then break end;queuePos=queuePos+1
   if not names[id] then
    local n=resolveName(id)
    if n then names[id]=n;dirtyNames=true
    elseif C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID,id) end
   end
  end
 end
 if not search:HasFocus() and redrawTick>=5 then
  redrawTick=0
  if indexedStamp~=stamp() or dirtyNames then dirtyNames=false;refreshPanel(false) end
 end
end)
local itemEvents=CreateFrame("Frame")
local function onItem(_,event,id,success)
 if success and index[id] and not names[id] then
  local n=resolveName(id);if n then names[id]=n;dirtyNames=true end
 end
end
pcall(itemEvents.RegisterEvent,itemEvents,"GET_ITEM_INFO_RECEIVED")
pcall(itemEvents.RegisterEvent,itemEvents,"ITEM_DATA_LOAD_RESULT")
itemEvents:SetScript("OnEvent",onItem)
