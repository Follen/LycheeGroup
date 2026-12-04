-- Count calls to the actual product renderers through normal page actions.
local Fixture=dofile("tests/ui_fixture.lua")
local function Counter(list)
 local counts={};local wrappers={}
 local function Wrap(render)
  if not wrappers[render] then
   wrappers[render]=function(row,key)
    counts[#counts+1]=key
    return render(row,key)
   end
  end
  return wrappers[render]
 end
 local set=list.SetItems
 list.render=Wrap(list.render)
 function list:SetItems(ids,render,changed)
  return set(self,ids,Wrap(render),changed)
 end
 return counts
end
local function Row(list,key)
 for _,row in ipairs(list.rows) do if row.key==key then return row end end
end
local function PaintedAll(list,calls,message)
 local painted={}
 for _,key in ipairs(calls) do painted[key]=true end
 T.ok(#calls>0,message)
 for _,row in ipairs(list.rows) do
  if row.key then T.ok(painted[row.key],message.." missed "..tostring(row.key)) end
 end
 wipe(calls)
end
local function Drag(f,header)
 local mouse=IsMouseButtonDown
 IsMouseButtonDown=function() return true end
 local left,right=header.columns[header.definitions[1].key],header.columns[header.definitions[2].key]
 local before=left.width
 header:StartDrag(1);f.S.cursorX=f.S.cursorX+(right.width-right.minimum>=18 and 18 or -18)*header:GetEffectiveScale()
 header:UpdateDrag();T.ok(math.abs(before-left.width)>1,"column moved")
 header:StopDrag(true);IsMouseButtonDown=mouse
end

do
 local f=Fixture("enUS",nil,{reduceMotion=true})
 local g=f.G
 for id=1,3 do
  g.apps[id]={id=id,name="Group "..id,categoryID=2,status="applied",result={activity=g.Catalog:GetActivity(2),activityID=2}}
 end
 f.A:Open("find");local p=f.U.pages.find
 local apps=Counter(p.appList)
 g.apps[2].name="Updated group";g:Notify("applications",2);f.U.Motion:Tick(.02)
 T.eq(#apps,1,"single application")
 T.eq(Row(p.appList,2).title:GetText(),"Updated group")
 wipe(apps)
 -- Results publishes a borrowed set and wipes it before the next frame.
 local ids={[1]=true}
 g.apps[1].name="One";g:Notify("results",ids);wipe(ids)
 g.apps[3].name="Three";g:Notify("result",3)
 f.U.Motion:Tick(.02)
 T.same(apps,{1,3});T.eq(Row(p.appList,1).title:GetText(),"One");T.eq(Row(p.appList,3).title:GetText(),"Three")
 wipe(apps);g:Notify("result",3);g:Notify("applications");f.U.Motion:Tick(.02)
 T.same(apps,{1,2,3},"a full notification consumes queued changes")
 wipe(apps);g:Notify("result");g:Notify("applications",2);f.U.Motion:Tick(.02)
 T.same(apps,{1,2,3},"a localized application cannot narrow a pending full refresh")
 wipe(apps);g:Notify("result",1);g.apps[2].name="Back from settings";f.A:Open("settings");f.U.Motion:Tick(.02)
 T.eq(#apps,0,"leaving cancels the pending draw")
 f.A:Open("find");PaintedAll(p.appList,apps,"page reopen");T.eq(Row(p.appList,2).title:GetText(),"Back from settings")
 Drag(f,p.applicationHeader);PaintedAll(p.appList,apps,"application column resize")
 for _,key in ipairs({"fontScale","uiScale"}) do
  f.A:SetSetting(key,key=="uiScale" and 85 or 110)
  PaintedAll(p.appList,apps,key)
 end
 f.U:SetWindowSize(f.U.windowWidth+40,f.U.windowHeight+20);PaintedAll(p.appList,apps,"window resize")
 for id,app in ipairs(g.apps) do app.result.numMembers=id end
 p.applicationHeader.buttons[4]:Fire("OnClick","LeftButton");PaintedAll(p.appList,apps,"application sort preference")
 local moved=p.appList.ids[1];local firstRow=p.appList.rows[1]
 g.apps[moved].result.numMembers=p.applicationHeader.state.descending and 0 or 10
 g:Notify("applications",moved)
 T.eq(p.appList.ids[3],moved);T.eq(firstRow.title:GetText(),g.apps[firstRow.key].name,"rebound title after sorting")
 T.eq(firstRow.cancel.targetKey,firstRow.key,"rebound cancel button")
 local season,normal=Counter(p.seasonCategories),Counter(p.categories)
 p:SelectCategory("2")
 T.eq(#season,0,"season rail");T.eq(#normal,0,"ordinary rail")
 T.ok(Row(p.categories,"2")._selected);T.ok(not Row(p.seasonCategories,"seasonDungeon")._selected)
 p:SelectCategory("seasonDungeon")
 for _,button in ipairs(p.difficultyButtons) do if button.value==8 then button:Fire("OnClick","LeftButton");break end end
 local activities=Counter(p.activities)
 p:ToggleGroupChoice(20)
 T.eq(#activities,1,"dungeon checkbox")
 T.ok(Row(p.activities,20).multiSelect:GetValue());T.ok(p.pickerConfirm:IsShown())
 wipe(activities);local expanded=p.picker:GetHeight()
 p:ToggleGroupChoice(20)
 T.eq(#activities,1);T.ok(not p.pickerConfirm:IsShown());T.ok(p.picker:GetHeight()<expanded)
 T.ok(Row(p.activities,0)._selected,"clearing the final draft restores All")
 wipe(activities);p:ClosePicker();p:SelectCategory("seasonDungeon");PaintedAll(p.activities,activities,"reopen picker")
 for _,button in ipairs(p.difficultyButtons) do if button.value==8 then button:Fire("OnClick","LeftButton");break end end
 PaintedAll(p.activities,activities,"difficulty")
 g.SeasonScores={Begin=function(self,fn) self.changed=fn end,End=function() end,GetRecord=function() return {level=8,score=300} end}
 g:Notify("activities");wipe(activities);g.SeasonScores.changed()
 PaintedAll(p.activities,activities,"season scores");T.eq(Row(p.activities,20).seasonLevel:GetText(),"8")
 f.A:SetSetting("fontScale",120);PaintedAll(p.activities,activities,"visible picker font")
 f.A:Preview("applications");PaintedAll(p.appList,apps,"preview provider")
 T.eq(p.appList.rows[1].title:GetText(),f.U:GetGroup():GetApplication(p.appList.rows[1].key).name)
 f.A:Preview("off");PaintedAll(p.appList,apps,"restore live provider")
 T.eq(Row(p.appList,2).title:GetText(),"Back from settings")
 for line in io.lines("addon/LycheeGroup_Guide/LycheeGroup_Guide.toc") do
  local file=line:match("^%s*(.-)%s*$")
  if file:match("%.lua$") then dofile("addon/LycheeGroup_Guide/"..file) end
 end
 T.ok(f.A.Guide:Open());T.ok(f.A.Guide:Start())
 T.eq(#p.appList.ids,0,"guide clears live applications")
 local guide=f.U:GetGroup()
 T.ok(guide:Apply(guide.recordIDs[1],{damage=true}))
 local guideID=guide.recordIDs[1]
 T.eq(Row(p.appList,guideID).title:GetText(),guide:GetApplication(guideID).name,"guide numeric notification")
 wipe(apps);f.A:Open("find");PaintedAll(p.appList,apps,"return from guide")
 T.eq(Row(p.appList,2).title:GetText(),"Back from settings")
 f.U:Hide(true)
end

-- Use the actual result queue and native status handler. One raid application
-- stays pinned while the search snapshot contains only dungeon results.
do
 local f=Fixture("enUS",nil,{reduceMotion=true,autoJoin=false})
 local g=f.G
 local names={"Dungeon one","Dungeon two","Raid three"}
 local active={1,2,3};local pending={};local checking=true
 C_LFGList.GetApplications=function() return active end
 C_LFGList.GetApplicationInfo=function(id) return id,"applied",pending[id],120 end
 C_LFGList.GetRoleCheckInfo=function() return checking,2 end
 C_LFGList.GetSearchResultInfo=function(id)
  return {activityIDs={id==3 and 1 or 2},name=names[id],numMembers=0,leaderName="Captain-Away"}
 end
 g.Game={frame=CreateFrame("Frame"),RefreshApplicationSubscriptions=function() end}
 function g:HasViews() return true end
 dofile("addon/LycheeGroup_Group/Applications.lua")
 function g:GetApplication(id) return self.Applications:GetApplication(id) end
 function g:GetApplications() return self.Applications:GetApplications() end
 g.Results:BeginSearch(1);g.Results:CommitResults(1,nil,{1,2})
 g.Applications:Restore()
 f.A:Open("find");local p=f.U.pages.find
 p.scopeToggle:Fire("OnClick","LeftButton")
 local calls=Counter(p.appList)
 names[3]="Updated raid";g.Results:QueueUpdate(3);g.Game.frame:Fire("OnUpdate");f.U.Motion:Tick(.02)
 T.same(calls,{3},"outside search category");T.eq(Row(p.appList,3).title:GetText(),"Updated raid")
 wipe(calls);names[1]="Queued dungeon";names[3]="Queued raid"
 g.Results:QueueUpdate(1);g.Results:QueueUpdate(3);g.Game.frame:Fire("OnUpdate");f.U.Motion:Tick(.02)
 T.same(calls,{1,3},"mixed queued results");T.eq(Row(p.appList,1).title:GetText(),"Queued dungeon")
 T.eq(Row(p.appList,3).title:GetText(),"Queued raid")
 wipe(calls);names[3]="Immediate raid";g.Results:OnResultUpdated(3)
 T.same(calls,{3});T.eq(Row(p.appList,3).title:GetText(),"Immediate raid")
 wipe(calls);g.Applications:OnStatusUpdated(2,"applied","applied","New title")
 T.same(calls,{2},"known native status");T.eq(Row(p.appList,2).title:GetText(),"New title")
 wipe(calls);pending[1]="applied";g.Applications:OnStatusUpdated(1,"applied","applied")
 PaintedAll(p.appList,calls,"first pending application")
 T.eq(Row(p.appList,1).status:GetText(),f.A.GroupLocale.waitingForRoles);T.ok(Row(p.appList,1).cancel:IsShown())
 pending[2]="applied";g.Applications:OnStatusUpdated(2,"applied","applied")
 PaintedAll(p.appList,calls,"ambiguous role check");T.eq(Row(p.appList,1).status:GetText(),"Submitting")
 T.ok(not Row(p.appList,1).cancel:IsShown())
 pending[2]=nil;g.Applications:OnStatusUpdated(2,"applied","applied")
 PaintedAll(p.appList,calls,"unambiguous role check");T.ok(Row(p.appList,1).cancel:IsShown())
 local inGroup,isLeader=IsInGroup,UnitIsGroupLeader
 IsInGroup=function() return true end;UnitIsGroupLeader=function() return false end
 dofile("addon/LycheeGroup_Group/Group.lua");local dispatch=f.A.Group.OnEvent;f.A.Group=g
 g.Listing={OnEntryUpdate=function() end};g.Applicants={RefreshList=function() end};g.RefreshPermissions=function() end
 dispatch(g,"PARTY_LEADER_CHANGED");PaintedAll(p.appList,calls,"home party leadership")
 T.ok(not Row(p.appList,1).cancel:IsShown())
 IsInGroup,UnitIsGroupLeader=inGroup,isLeader
 pending[2]="applied"
 T.ok(not g.Applications:Cancel(1),"native resync finds a second pending role check")
 PaintedAll(p.appList,calls,"refused cancel after resync");T.eq(Row(p.appList,1).status:GetText(),"Submitting")
 pending[2]=nil
 checking=false;g.Applications:OnRoleCheckChanged()
 PaintedAll(p.appList,calls,"role check closed");T.ok(not Row(p.appList,1).cancel:IsShown())
 names[3]="Recovered raid";g.Applications:Restore()
 PaintedAll(p.appList,calls,"recovered snapshot");T.eq(Row(p.appList,3).title:GetText(),"Recovered raid")
 f.A:Open("settings",{section="blocks"});local settings=f.U.pages.settings
 dofile("addon/LycheeGroup_Group/Results.lua")
 g.Results:BlockTitle("Blocked title","Anna-Home")
 local blocks=Counter(settings.blocksList)
 names[3]="Blocked title";g.Results:OnResultUpdated(3)
 T.same(blocks,{"Captain-Away"},"auto-block from an application outside search")
 T.eq(settings.blocksCount:GetText(),"2 blocked leaders")
 f.U:Hide(true)
end

-- The list itself detects startup row-height overrides and repaints every
-- bound key, even when the product can identify one changed record.
do
 local theme={schema=1,id="incremental.note.height",revision=1,appearance={main={elements={
  ["notes.record"]={instances={["Bea-Home"]={base={root={height=120}}}}},
 }}}}
 local f=Fixture("enUS",nil,{reduceMotion=true},theme)
 for _,name in ipairs({"Anna","Bea","Cara","Dora"}) do f.A.Notes:Add(name,"Home","match") end
 f.A:Open("notes");local p=f.U.pages.notes;p.search.box:SetText("match")
 local calls=Counter(p.list)
 f.A.Notes:Edit("Dora-Home","new match")
 PaintedAll(p.list,calls,"theme row-height override")
 T.eq(Row(p.list,"Bea-Home"):GetHeight(),120);T.eq(Row(p.list,"Dora-Home").reason:GetText(),"new match")
 p.search.box:SetText("");wipe(calls);f.A.Notes:Edit("Dora-Home","unfiltered")
 PaintedAll(p.list,calls,"unfiltered themed note");T.eq(Row(p.list,"Dora-Home").reason:GetText(),"unfiltered")
 f.U:Hide(true)
end

do
 local f=Fixture("enUS",nil,{reduceMotion=true})
 local notes=f.A.Notes
 for i=1,40 do notes:Add(("Name%02d"):format(i),"Home","match") end
 f.A:Open("notes");local p=f.U.pages.notes;p.search.box:SetText("match")
 local counts=Counter(p.list)
 T.ok(not Row(p.list,"Name40-Home"))
 notes:Edit("Name40-Home","updated offscreen match");T.eq(#counts,0)
 p.list:SetPixelOffset(100000,false)
 T.eq(Row(p.list,"Name40-Home").reason:GetText(),"updated offscreen match")
 T.eq(Row(p.list,"Name40-Home").title:GetText(),"Name40-Home")
 f.U:Hide(true)
end

do
 local f=Fixture("enUS",nil,{reduceMotion=true})
 local notes=f.A.Notes
 for _,name in ipairs({"Anna","Bea","Cara","Dora"}) do notes:Add(name,"Home","match") end
 f.A:Open("notes");local p=f.U.pages.notes
 p.search.box:SetText("match")
 local counts=Counter(p.list)
 f.U.Tooltip:ShowNote(Row(p.list,"Cara-Home"),"Cara-Home")
 notes:Edit("Cara-Home","new match")
 T.eq(#counts,1,"filtered note edit")
 T.eq(Row(p.list,"Cara-Home").reason:GetText(),"new match")
 T.eq(f.U.Tooltip.owner,nil,"the edited note releases its hover details")
 wipe(counts);notes:Add("Cara","Home","match overwrite")
 T.same(counts,{"Cara-Home"},"add may overwrite an existing key")
 T.eq(Row(p.list,"Cara-Home").reason:GetText(),"match overwrite")
 wipe(counts);notes:Edit("Cara-Home","excluded")
 T.eq(#p.list.ids,3);T.ok(not Row(p.list,"Cara-Home"));T.eq(Row(p.list,"Dora-Home").reason:GetText(),"match")
 notes:Merge({{name="Bea",server="Home",timestamp=time()+10,reason="match one"},
              {name="Dora",server="Home",timestamp=time()+20,reason="match two"}})
 T.eq(p.list.rows[1].title:GetText(),"Dora-Home");T.eq(p.list.rows[1].reason:GetText(),"match two")
 T.eq(p.list.rows[2].title:GetText(),"Bea-Home");T.eq(p.list.rows[2].reason:GetText(),"match one")
 wipe(counts);p.search.box:SetText("");PaintedAll(p.list,counts,"search change")
 p:SelectTab("neutral");PaintedAll(p.list,counts,"note tab")
 p.noteHeader.buttons[2]:Fire("OnClick","LeftButton");PaintedAll(p.list,counts,"timestamp sort")
 Drag(f,p.noteHeader);PaintedAll(p.list,counts,"note column resize")
 f.A:SetSetting("fontScale",115);PaintedAll(p.list,counts,"note fonts")
 p:SelectTab("history")
 p:OpenRun({mapName="Dungeon",level=5,members={{name="Quinn",realm="Home",class="MAGE"}}})
 local action=p.historyModal.list.rows[1].action
 T.eq(action:GetText(),f.U.L.record)
 notes:Add("Quinn","Home","after opening");T.eq(action:GetText(),f.U.L.viewNote)
 notes:Remove("Quinn-Home");T.eq(action:GetText(),f.U.L.record)
 notes:Merge({{name="Quinn",server="Home",timestamp=100,reason="imported"}});T.eq(action:GetText(),f.U.L.viewNote)
 f.U:Hide(true)
end

do
 local f=Fixture("enUS",nil,{reduceMotion=true})
 local results=f.G.Results
 for _,name in ipairs({"Anna","Bea","Cara","Dora"}) do results:BlockTitle(name,name.."-Home") end
 f.A:Open("settings",{section="blocks"});local p=f.U.pages.settings
 local counts=Counter(p.blocksList)
 results:RemoveBlockedLeader("Dora-Home")
 T.eq(#counts,0,"remove last block");T.eq(#p.blocksList.ids,3)
 T.eq(p.blocksCount:GetText(),"3 blocked leaders");T.ok(not Row(p.blocksList,"Dora-Home"))
 Drag(f,p.blocksHeader);PaintedAll(p.blocksList,counts,"blocked leader columns")
 f.A:SetSetting("fontScale",110);PaintedAll(p.blocksList,counts,"blocked leader fonts")
 p:SelectSection("general");p:SelectSection("blocks");PaintedAll(p.blocksList,counts,"reopen blocked leaders")
 results:ClearBlockedTitles();T.ok(p.blocksEmpty:IsShown());T.ok(not p.blocksClear:IsEnabled())
 f.U:Hide(true)
end

do
 local f=Fixture("enUS",nil,{reduceMotion=true})
 local roster=f.G:GetRoster()
 function f.G:GetRoster() return roster end
 f.G.listing={activityID=1,name="Raid"}
 f.A:Open("create");local p=f.U.pages.create
 local counts=Counter(p.buffList)
 f.G:Notify("roster")
 T.eq(#counts,0,"unchanged raid roster")
 wipe(counts);roster[2]={name="New rogue",class="ROGUE",assignedRole="DAMAGER"}
 f.G:Notify("roster")
 T.eq(#counts,1,"first rogue")
 T.eq(Row(p.buffList,3).cells[1].label:GetText(),"1 rogue only")
 wipe(counts);p:ToggleBuffClass("ROGUE");T.same(counts,{3})
 T.ok(Row(p.buffList,3).cells[1].active);wipe(counts);f.G:Notify("roster");T.eq(#counts,0)
 f.A:SetSetting("fontScale",115);PaintedAll(p.buffList,counts,"raid buff fonts")
 f.U:SetWindowSize(f.U.windowWidth+40,f.U.windowHeight+32);PaintedAll(p.buffList,counts,"raid buff viewport")
 f.G.listing.activityID=2;f.G:Notify("listing");T.ok(not p.buffArea:IsShown())
 f.G.listing.activityID=1;f.G:Notify("listing");PaintedAll(p.buffList,counts,"return to raid")
 f.A:Open("notes");f.A:Open("create");PaintedAll(p.buffList,counts,"reopen raid")
 f.U:Hide(true)
end
