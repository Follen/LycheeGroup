local fixture=dofile("tests/ui_fixture.lua")
local function Top(region) local p={region:GetPoint()};return -p[#p] end
local function Left(region) local p={region:GetPoint()};return p[#p-1] end
local function Bottom(region) return Top(region)+region:GetHeight() end

for _,locale in ipairs({"zhCN","enUS"}) do
 local f=fixture(locale,nil,{reduceMotion=true})
 local a,u,g=f.A,f.U,f.G
 local listing={activityID=locale=="zhCN" and 2 or 1,name="Evening run"}
 g.listing,g.manageListing,g.manageApplicants=listing,false,false
 a:Open("create")
 local page,tip,theme=u.pages.create,u.Tooltip,u.Theme
 local comment,hit=page.sComment,page.sCommentHit
 local function SetComment(value)
  listing.comment=value
  g:Notify("listing")
 end
 local function CheckTooltipClosed()
  T.eq(tip:IsOwned(hit),false)
  T.ok(not tip.text or not tip.text:IsShown())
 end
 local function HoverFullText()
  T.ok(hit:IsVisible())
  T.eq(comment:IsTruncated(),true)
  hit:Fire("OnEnter")
  T.ok(tip:IsOwned(hit) and tip.text:IsVisible())
  T.eq(tip.text.lines[1]:GetText(),listing.comment)
  T.eq(tip.text.lines[1]:GetWidth(),380)
 end
 local function CheckEmpty()
  T.eq(comment:GetText(),"");T.eq(comment:IsShown(),false);T.eq(hit:IsShown(),false)
  T.eq(page.manageCommentOffset,0);T.eq(page.sCommentTruncated,false)
  T.eq(Top(page.applicantsHeading),70);T.eq(Top(page.appCount),73)
  T.eq(Top(page.roleFilterSurface),114);T.eq(Top(page.sortChoice),110)
  T.eq(Top(page.manageNotice),162);T.eq(Top(page.applicantTable),167)
  T.eq(Top(page.batchScroll),194);T.eq(Top(page.batchSlider),194)
  CheckTooltipClosed()
 end
 CheckEmpty()
 local viewportBottom=Bottom(page.batchScroll)
 local function CheckHeader(leader)
  T.ok(comment:IsVisible() and hit:IsVisible());T.eq(comment:GetText(),listing.comment)
  T.eq(hit:IsMouseEnabled(),false);T.eq(hit.mouseMotionEnabled,true)
  T.eq(page.editListing:IsShown(),leader);T.eq(page.cancelListing:IsShown(),leader)
  T.ok(page.listingFavorite:IsVisible())
  local content=page.manage:GetWidth()
  local summary=leader and content-116-page.cancelListing:GetWidth()-8-page.editListing:GetWidth()
                      or content-theme.createSMetaTopleftX-theme.createListingFavoriteWidth-12
  T.near(page.sMeta:GetWidth(),summary,.001);T.near(page.sName:GetWidth(),summary,.001)
  T.near(comment:GetWidth(),content-theme.createSMetaTopleftX,.001)
  T.eq(Left(comment),Left(page.sMeta));T.eq(Left(comment),Left(page.sName))
  T.ok(Top(comment)>Bottom(page.sIcon) and Top(comment)>Bottom(page.sName))
  T.ok(Top(comment)>Bottom(page.listingFavorite))
  T.eq(Top(hit),Top(comment));T.eq(Left(hit),Left(comment));T.eq(hit:GetWidth(),comment:GetWidth())
  T.eq(hit:GetHeight(),math.max(comment:GetLineHeight(),math.ceil(comment:GetStringHeight())))
  T.ok(Top(page.applicantsHeading)>=Bottom(hit)+16)
  local shift=Top(page.applicantsHeading)-70
  T.ok(shift>0);T.eq(page.manageCommentOffset,shift)
  T.eq(Top(page.appCount),73+shift);T.eq(Top(page.roleFilterSurface),114+shift)
  T.eq(Top(page.sortChoice),110+shift);T.eq(Top(page.manageNotice),162+shift)
  T.eq(Top(page.applicantTable),167+shift);T.eq(Top(page.batchScroll),194+shift)
  T.eq(Top(page.batchSlider),Top(page.batchScroll));T.eq(page.batchSlider:GetHeight(),page.batchScroll:GetHeight())
  T.near(Bottom(page.batchScroll),viewportBottom,.001);T.ok(viewportBottom<=page.manage:GetHeight()+.001)
 end
 SetComment(locale=="zhCN" and string.rep("集合后出发",16) or string.rep("Meet at the entrance before the pull. ",4))
 CheckHeader(false)
 local memberWidth=page.sName:GetWidth()
 g.manageListing,g.manageApplicants=true,true;g:Notify("permissions")
 CheckHeader(true);T.ok(page.sName:GetWidth()<memberWidth)

 local long=string.rep("集合 Ready to pull. ",36).."\nBring flasks."
 SetComment(long);CheckHeader(true)
 local tableTop,scrollTop=Top(page.applicantTable),Top(page.batchScroll)
 page:SetManageError("The group is full.")
 T.ok(page.manageNotice:IsVisible())
 T.ok(Top(page.manageNotice)>=math.max(Bottom(page.roleFilterSurface),Bottom(page.sortChoice)))
 T.ok(Top(page.applicantTable)>Bottom(page.manageNotice))
 local noticeOffset=page.manageNotice:GetHeight()+12
 T.eq(Top(page.applicantTable),tableTop+noticeOffset);T.eq(Top(page.batchScroll),scrollTop+noticeOffset)
 T.eq(Top(page.batchSlider),Top(page.batchScroll));T.near(Bottom(page.batchScroll),viewportBottom,.001)
 page.manageNotice.close:Fire("OnClick","LeftButton")
 T.eq(page.manageNotice:IsShown(),false);CheckHeader(true)

 HoverFullText();hit:Fire("OnLeave");CheckTooltipClosed()
 HoverFullText();SetComment(long.." Updated");CheckTooltipClosed()
 HoverFullText();SetComment("");CheckEmpty()
 SetComment("  \n\t ");CheckEmpty()
 SetComment(long);HoverFullText();SetComment(nil);CheckEmpty()
 SetComment("Bring flasks.");T.eq(comment:IsTruncated(),false)
 hit:Fire("OnEnter");CheckTooltipClosed()

 SetComment(string.rep("集合后出发",30))
 local windowHeight=u.windowHeight
 u:SetWindowSize(1200,windowHeight)
 local narrowWidth,narrowOffset=comment:GetWidth(),page.manageCommentOffset
 HoverFullText()
 u:SetWindowSize(1880,windowHeight)
 T.ok(comment:GetWidth()>narrowWidth);T.ok(page.manageCommentOffset<narrowOffset)
 T.eq(comment:IsTruncated(),false);CheckTooltipClosed()
 u:SetWindowSize(1200,windowHeight)
 T.eq(comment:GetWidth(),narrowWidth);T.eq(page.manageCommentOffset,narrowOffset);HoverFullText()

 page.editListing:Fire("OnClick","LeftButton")
 T.ok(page.formFrame:IsVisible());T.eq(page.sCommentSource,nil);CheckEmpty()
 page.formCancel:Fire("OnClick","LeftButton")
 SetComment(long);HoverFullText()
 page.cancelListing:Fire("OnClick","LeftButton")
 T.eq(g.listing,nil);T.ok(page.formFrame:IsVisible());CheckEmpty()
 g.listing=listing;g:Notify("listing");HoverFullText()
 a:Open("find");CheckTooltipClosed()
 T.eq(comment:IsShown(),false);T.eq(hit:IsShown(),false)
 T.eq(page.sCommentSource,nil);T.eq(page.sCommentText,nil)
 T.eq(page.sCommentTruncated,nil);T.eq(page.manageCommentOffset,nil)
 a:Open("create");HoverFullText()
 u:Hide(true)
end
