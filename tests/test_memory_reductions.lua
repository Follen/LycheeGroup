local fixture=dofile("tests/ui_fixture.lua")

do
 local f=fixture("enUS",nil,{reduceMotion=true})
 local a,p=f.A,f.U.pages.settings
 a:Open("settings")
 T.eq(p.controls.font,nil);T.eq(p.controls.channelVolume,nil)
 local guide=a.GuideEntry.settingsRow
 T.eq(p.panels.general.rows[5],guide)
 a:SetSetting("fontScale",130);f.U:SetWindowSize(1,1)
 T.ok(a.API.Theme:Activate("lycheegroup.frosted"))
 f.U:Hide(true)
 T.eq(p.panels.interface,nil);T.eq(p.themeReloadHint,nil)
 a:Open("settings",{section="notifications"})
 T.ok(p.frame.events.CVAR_UPDATE);T.eq(p.controls.channelVolume.widget.value,p:GetChannelVolume())
 p:SelectSection("interface")
 T.eq(p.frame.events.CVAR_UPDATE,nil);T.eq(p.controls.fontScale.widget.value,130)
 T.ok(p.themeReloadHint:IsVisible());T.eq(p.reloadLanguage:GetParent(),p.panels.interface)
 p:SelectSection("blocks");T.ok(p.blocksEmpty:IsVisible())
 p:SelectSection("general");T.eq(p.panels.general.rows[5],guide);T.eq(#p.panels.general.rows,5)
 T.ok(not p.reloadLanguage:IsVisible())
 f.U:Hide(true)
end

do
 local f=fixture("enUS",{rememberFilters=true,find={category="seasonDungeon",
  categoryPrefs={seasonDungeon={groupKeys={[20]=true},difficultyID=8,selected=true}}}},{reduceMotion=true})
 local a,g,p=f.A,f.G,f.U.pages.find
 a:Open("find");p:SelectCategory("seasonDungeon");p:ClosePicker()
 T.eq(g.filters.difficultyID,8);T.ok(g.filters.groupKeys[20])
 local calls=0
 local set=p.activities.SetItems
 function p.activities:SetItems(ids,render,changedKeys)
  calls=calls+1;T.eq(changedKeys,nil,"reopening must repaint all activity rows")
  return set(self,ids,render,changedKeys)
 end
 local available=C_LFGList.GetAvailableActivities
 C_LFGList.GetAvailableActivities=function(category,...)
  if category==2 then return {3} end
  return available(category,...)
 end
 g.Catalog:Invalidate()
 for i=1,20 do g:Notify("activities") end
 T.eq(calls,0);T.eq(g.filters.groupKeys,nil);T.eq(g.filters.difficultyID,nil)
 p:SelectCategory("seasonDungeon")
 T.eq(calls,1);T.eq(#p.activityMap[20].variants,1)
 T.eq(p.activityMap[20].variants[1].id,3)
 p:SelectCategory("2");p:ClosePicker()
 C_LFGList.GetAvailableCategories=function() return {3} end
 calls=0;g.Catalog:Invalidate();g:Notify("activities")
 T.eq(calls,0);T.eq(g.filters.category,"seasonDungeon","hidden picker uses the live category fallback")
 p:SelectCategory("seasonDungeon");T.eq(calls,1)
 local old=setmetatable({p.catMap.seasonDungeon,p.activityMap[20]},{__mode="v"})
 T.ok(old[1] and old[2])
 a:Open("settings");g.Catalog:Invalidate();collectgarbage("collect")
 T.eq(old[1],nil,"leaving releases invalidated catalog categories")
 T.eq(old[2],nil,"leaving releases invalidated catalog groups")
 a:Open("find");p:SelectCategory("seasonDungeon")
 T.eq(p.catMap.seasonDungeon,g.Catalog:GetCategory("seasonDungeon"))
 T.eq(p.activityMap[20],g.Catalog:GetGroup("seasonDungeon",20))
 f.U:Hide(true)
end

do
 local f=fixture("enUS",nil,{reduceMotion=true})
 local a,g,p=f.A,f.G,f.U.pages.create
 g.listing={activityID=2,name="Recruiting"}
 for id=1,30 do
  g.applicants[id]={id=id,displayOrderID=id,status="applied",members={{name="Member"..id,class="MAGE",assignedRole="DAMAGER"}}}
 end
 a:Open("create")
 p:SetBatchOffset(120,false);p.editListing:Fire("OnClick","LeftButton")
 T.ok(p.formFrame:IsVisible());T.ok(not p.manage:IsVisible())
 local scans,renders=0,0
 local read,render=g.GetApplicants,p.RenderBatches
 function g:GetApplicants() scans=scans+1;return read(self) end
 function p:RenderBatches() renders=renders+1;return render(self) end
 for id=1,10 do g.applicants[id]=nil;g:Notify("applicants") end
 T.eq(scans,0);T.eq(renders,0)
 p.formCancel:Fire("OnClick","LeftButton")
 T.eq(scans,1);T.ok(renders>0);T.eq(p.appIDs[1],11);T.eq(#p.appIDs,20)
 T.eq(p.batchScroll:GetVerticalScroll(),120,"edit/cancel preserves the previous scroll offset")
 p.editListing:Fire("OnClick","LeftButton")
 a:Open("create",{applicantID=16});T.ok(p.formFrame:IsVisible())
 scans=0;p.formCancel:Fire("OnClick","LeftButton")
 T.eq(scans,1);T.eq(p.batchScroll:GetVerticalScroll(),p.batchTops[p.batchLayouts[16].index])
 T.eq(p.targetApplicantID,nil)
 f.U:Hide(true)
end

do
 local f=fixture("enUS",nil,{reduceMotion=true})
 f.A:Open("notes")
 local p,notes,transfer=f.U.pages.notes,f.A.Notes,f.U.Transfer
 local fields={"name","server","timestamp","reason","classSpec","type","class","specID"}
 local values={"中文","Home",123,'first\n"quoted"\\end',"",false,"MAGE",63}
 local keys,stored,expected={},{},{}
 for mask=0,255 do
  local key="record"..mask
  local r={privateField="never exported"}
  for bit,field in ipairs(fields) do if math.floor(mask/2^(bit-1))%2==1 then r[field]=values[bit] end end
  keys[#keys+1]=key;stored[key]=r
  expected[#expected+1]={name=r.name,server=r.server,timestamp=r.timestamp,
   reason=r.reason,classSpec=r.classSpec,type=r.type,class=r.class,specID=r.specID}
 end
 table.insert(keys,5,"removed")
 function notes:List() return keys end
 function notes:Find(key) return stored[key] end
 p:DoExport()
 local output=p.tBox.box:GetText()
 T.eq(output,transfer.Encode(expected),"preserve the legacy bytes for every combination of the eight fields")
 T.same(transfer.Decode(output),expected)
 T.eq(p.tStatus:GetText(),f.U.L.count:format(#expected))
 T.eq(select("#",transfer.Encode(expected)),1,"public Encode returns exactly one value")
 p:CloseTransfer();keys={"removed"};p:DoExport()
 T.eq(p.tStatus:GetText(),f.U.L.empty);T.eq(p.tBox.box:GetText(),"")
 f.U:Hide(true)
end

do
 local f=fixture("enUS",nil,{reduceMotion=true})
 local a,c=f.A,f.A.Configuration
 T.eq(c.definitions["settings.find.categories.seasonDungeon.minRating"],c.definitions["settings.find.categories.2.minRating"],"find preferences share immutable field definitions across categories")
 T.eq(a:PlayerKey("  Alice  "),"Alice-Home")
 T.eq(a:PlayerKey("  Alice  "),"Alice-Home","repeated PlayerKey calls reuse the bounded cache")
 T.eq(a:PlayerKey("Alice-Other"),"Alice-Other")
 T.eq(a:PlayerKey("Alice","Other Realm"),"Alice-OtherRealm")
 T.eq(a.Notes:GetCounts(),0)
 T.eq(a.Notes:Find("Alice-Home"),nil,"empty notes lookup returns nil")
 local ok=a.Notes:Add("Alice","Home","Good")
 T.ok(ok)
 T.eq(a.Notes:Find("Alice-Home").reason,"Good","notes lookup resumes once records exist")
 f.U:Hide(true)
end

do
 local base=dofile("tests/stubs.lua");base.Install({locale="enUS",realm="Home"})
 local stub=dofile("tests/ui_stubs.lua");stub.Install()
 _G.LycheeUI=nil
 local libraryPrivate={}
 for _,file in ipairs({"Core.lua","Theme.lua","Motion.lua","Styles.lua","Components.lua","Layouts.lua","Responsive.lua","Elements.lua","Native.lua","Menu.lua"}) do assert(loadfile("addon/LycheeGroup/Libs/LycheeUI/"..file))("LycheeGroup",libraryPrivate) end
 _G.LycheeGroup=nil;_G.LycheeGroupDB=nil;_G.LycheeGroupPrefsDB=nil
 for _,file in ipairs({"Locale.lua","Theme/Defaults.lua","Theme/Elements.lua","Theme/FindElements.lua","Core.lua","Configuration.lua","Appearance.lua","FindPreferences.lua","Theme/Import.lua","Specializations.lua","Fonts.lua","BrandMotion.lua","ActivityLabels.lua","Floating.lua","API.lua"}) do dofile("addon/LycheeGroup/"..file) end
 local a=LycheeGroup
 local origNorm,origName=_G.GetNormalizedRealmName,_G.GetRealmName
 _G.GetNormalizedRealmName=function() return nil end
 _G.GetRealmName=function() return nil end
 T.eq(a:PlayerKey("Alice"),nil,"missing local realm does not poison PlayerKey cache")
 _G.GetNormalizedRealmName=origNorm;_G.GetRealmName=origName
 T.eq(a:PlayerKey("Alice"),"Alice-Home","PlayerKey recovers once local realm becomes available")
 a:LoadDB()
 T.eq(a.RuntimeTheme.scopes.main,nil,"default startup defers main theme scope compilation until accessed")
 T.ok(a.RuntimeTheme.scopes.floating~=nil,"startup compiles the floating scope")
 a.Floating:Build()
 T.eq(a.Floating.panelBuilt,nil,"floating startup defers panel widget construction until hover")
 T.eq(a.Floating.panel:IsShown(),false)
 T.ok(a.Appearance:GetResolvedTheme("main").width>0,"first main scope read compiles the main theme on demand")
 T.ok(a.RuntimeTheme.scopes.main~=nil)
end
