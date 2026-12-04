-- Offline Lua 5.1. Run the same probe against both product trees.
local fixture=dofile("tests/ui_fixture.lua")

do
 local f=fixture("enUS",nil,{reduceMotion=true})
 f.A:Open("find");local p=f.U.pages.find
 p:SelectCategory("seasonDungeon");p:ClosePicker()
 local binds=0
 local set=p.activities.SetItems
 function p.activities:SetItems(...) binds=binds+1;return set(self,...) end
 for i=1,20 do f.G:Notify("activities") end
 local hidden=binds
 p:SelectCategory("seasonDungeon")
 assert(p.picker:IsVisible() and p.activityMap[20] and #p.activities.ids>0)
 print(("find hiddenBinds=%d reopenBinds=%d"):format(hidden,binds-hidden))
 f.U:Hide(true)
end

do
 local f=fixture("enUS",nil,{reduceMotion=true})
 local g=f.G;g.listing={activityID=2,name="Editing"}
 for id=1,30 do
  g.applicants[id]={id=id,status="applied",displayOrderID=id,members={{name="Member"..id,class="MAGE",assignedRole="DAMAGER"}}}
 end
 f.A:Open("create");local p=f.U.pages.create
 p.editListing:Fire("OnClick","LeftButton");assert(p.formFrame:IsVisible() and not p.manage:IsVisible())
 local scans,renders=0,0
 local read,render=g.GetApplicants,p.RenderBatches
 function g:GetApplicants(...) scans=scans+1;return read(self,...) end
 function p:RenderBatches(...) renders=renders+1;return render(self,...) end
 for id=1,10 do g.applicants[id]=nil;g:Notify("applicants") end
 local hiddenScans,hiddenRenders=scans,renders
 p.formCancel:Fire("OnClick","LeftButton");assert(p.manage:IsVisible() and #p.appIDs==20 and p.appIDs[1]==11)
 print(("create hiddenScans=%d hiddenRenders=%d resumeScans=%d"):format(hiddenScans,hiddenRenders,scans-hiddenScans))
 f.U:Hide(true)
end

do
 local f=fixture("enUS",nil,{reduceMotion=true})
 local notes=f.A.Notes
 for id=1,1000 do
  assert(notes:Add(("Member%04d"):format(id),"Home","Ready for next run",nil,"Fire",{type="positive",class="MAGE",specID=63}))
 end
 f.A:Open("notes");local p=f.U.pages.notes
 p:OpenTransfer("export")
 -- Sample reachable memory with the last Base64 chunks present, immediately
 -- before allocating the final string. This is one checkpoint, not a peak.
 local concat,live,before=table.concat
 table.concat=function(parts,...)
  if parts[1]=="LN-" then
   collectgarbage("collect")
   live=collectgarbage("count")-before
  end
  return concat(parts,...)
 end
 collectgarbage("collect");before=collectgarbage("count")
 p:DoExport();table.concat=concat
 local text=p.tBox.box:GetText()
 local records=assert(f.U.Transfer.Decode(text));assert(#records==1000 and records[1000].name=="Member1000")
 print(("notes records=%d outputBytes=%d liveBeforeConcatKiB=%.3f"):format(#records,#text,assert(live)))
 f.U:Hide(true)
end
