-- Group 包行为:搜索代次与结果、申请状态、招募/申请者、大秘境历史、团长收藏。
local Stubs = TestStubs
Stubs.Install({ locale = "zhCN", realm = "晨风号角" })
_G.GetInspectSpecialization = nil -- 目标客户端只依赖当前 C_SpecializationInfo 接口。
Stubs.SetUnit("player", { name = "本人", realm = "晨风号角", class = "WARRIOR", classID = 1, guid = "P-0" })

Load.addon("LycheeGroup", "Locale.lua")
Load.addon("LycheeGroup", "Theme/Defaults.lua")
Load.addon("LycheeGroup", "Core.lua")
Load.addon("LycheeGroup", "Configuration.lua")
LycheeGroup:LoadDB() -- Core ADDON_LOADED precedes every LoD package.
Load.addon("LycheeGroup", "Specializations.lua")

-- ---------------------------------------------------------------- LFG/秘境替身

local S = {
	-- 搜索
	searchCalls = {},
	failSearch = false,
	results = {},          -- resultID -> GetSearchResultInfo 表
	resultIDs = {},        -- GetFilteredSearchResults 返回
	resultReads = 0,
	players = {}, counts = {}, encounters = {}, friends = {}, playerReads = 0, memberCountReads = 0,
	-- 申请
	applications = {},     -- 原生仍存在的申请 ID
	appStatus = {},        -- id -> status
	appPending = {},       -- id -> pending status
	applyCalls = {},
	-- 招募
	activeEntry = nil,
	createDataHistory = {},
	removeCalls = 0,
	-- 申请者
	applicants = {},       -- applicantID -> GetApplicantInfo 表
	applicantMembers = {}, -- applicantID -> 成员返回值数组
	applicantPvp = {}, applicantPvpCalls = {}, -- activityID -> applicantID -> memberIndex -> native rating
	inviteCalls = {},
	-- 秘境
	activeMap = nil,
	keystoneLevel = 0,
	social = { friends = {}, bnet = {}, guild = {} },
	guidNames = {},
}

S.now=100
_G.GetTime=function() return S.now end
_G.GetTimePreciseSec=_G.GetTime
_G.InCombatLockdown=function() return false end
_G.CanInspect=function(unit) return UnitExists(unit) end
local specCallbacks={}
local specLibrary={RegisterGroup=function(owner,callback) specCallbacks[owner]=callback end,UnregisterGroup=function(owner) specCallbacks[owner]=nil end}
_G.LibStub=function(name) assert(name=="LibSpecialization");return specLibrary end
_G.SOUNDKIT={UI_GROUP_FINDER_RECEIVE_APPLICATION=47615}
_G.PlaySound=function(id,channel) S.soundAt=S.now;S.soundCalls=(S.soundCalls or 0)+1;S.soundKit=id;S.soundChannel=channel;S.soundHandle=(S.soundHandle or 0)+1;return true,S.soundHandle end
_G.PlaySoundFile=function(path,channel) S.soundAt=S.now;S.soundCalls=(S.soundCalls or 0)+1;S.soundFile=path;S.soundChannel=channel;S.soundHandle=(S.soundHandle or 0)+1;return true,S.soundHandle end
_G.StopSound=function(handle) S.soundStops=(S.soundStops or 0)+1;S.stoppedHandle=handle end
-- Native queue-eye contract from the pinned QueueStatusFrame source.
_G.QueueStatusButton={glowLocks={}}
function QueueStatusButton:SetGlowLock(key,enabled,count)
 S.glowWrites=(S.glowWrites or 0)+1
 self.glowLocks[key]=enabled and (count or -1)
end
local function PulseApplicantSound()
 local remaining=QueueStatusButton.glowLocks["lfglist-applicant"]
 if type(remaining)=="number" and remaining~=0 then
  if remaining>0 then QueueStatusButton.glowLocks["lfglist-applicant"]=remaining-1 end
  PlaySound(SOUNDKIT.UI_GROUP_FINDER_RECEIVE_APPLICATION)
 end
end
_G.LFGListFrame=nil
C_SpecializationInfo.GetSpecialization=function() return nil end
_G.GetAverageItemLevel=function() return 0,0 end
_G.C_PaperDollInfo={GetInspectItemLevel=function() return nil end}
_G.C_PlayerInfo={GetPlayerMythicPlusRatingSummary=function() return nil end}
_G.BNET_CLIENT_WOW="WoW"
_G.WOW_PROJECT_ID=1
local socialNativeCalls={character=0,bnetAccounts=0,bnetInfo=0,guild=0,clubList=0,clubMember=0}
_G.BNGetNumFriends=function() return #S.social.bnet end
_G.C_BattleNet={
 GetFriendNumGameAccounts=function(index) socialNativeCalls.bnetAccounts=socialNativeCalls.bnetAccounts+1;local friend=S.social.bnet[index];return friend and #friend.accounts or 0 end,
 GetFriendGameAccountInfo=function(index,account) socialNativeCalls.bnetInfo=socialNativeCalls.bnetInfo+1;local friend=S.social.bnet[index];return friend and friend.accounts[account] end,
}
_G.C_FriendList={
 IsLegacyFriendSystemEnabled=function() return true end,
 GetNumFriends=function() S.socialReads=(S.socialReads or 0)+1;return #S.social.friends end,
 GetFriendInfoByIndex=function(index) socialNativeCalls.character=socialNativeCalls.character+1;return S.social.friends[index] end,
 ShowFriends=function() S.friendRequests=(S.friendRequests or 0)+1 end,
}
_G.C_Club={
 GetGuildClubId=function() return S.social.guildID end,
 GetClubMembers=function() socialNativeCalls.clubList=socialNativeCalls.clubList+1;local ids={};for i=1,#S.social.guild do ids[i]=i end;return ids end,
 GetMemberInfo=function(_,index) socialNativeCalls.clubMember=socialNativeCalls.clubMember+1;return S.social.guild[index] end,
}
_G.GetNumGuildMembers=function() return #S.social.guild end
_G.GetGuildRosterInfo=function(index)
 socialNativeCalls.guild=socialNativeCalls.guild+1
 local member=S.social.guild[index];if not member then return end
 return member.name,"Member",0,90,"Mage","City","","",member.isOnline~=false,0,"MAGE",0,0,false,false,0,member.guid
end
_G.C_GuildInfo={GuildRoster=function() S.guildRequests=(S.guildRequests or 0)+1 end}
_G.IsInGuild=function() return S.social.guildID~=nil end
_G.GetPlayerInfoByGUID=function(guid)
 local info=S.guidNames[guid]
 if info then return "战士","WARRIOR","人类","Human",2,info.name,info.realm end
end
_G.Enum={LFGListFilter={CurrentSeason=64,NotCurrentSeason=128,Recommended=1,NotRecommended=2,PvE=4}}
local function Bits(a,b,union)
 local result,power=0,1
 while a>0 or b>0 do
  local x,y=a%2,b%2
  if union and (x==1 or y==1) or not union and x==1 and y==1 then result=result+power end
  a,b,power=math.floor(a/2),math.floor(b/2),power*2
 end
 return result
end
_G.bit={bor=function(a,b) return Bits(a,b,true) end,band=function(a,b) return Bits(a,b,false) end}
_G.C_EncounterJournal={GetInstanceForGameMap=function() return nil end}
_G.LE_PARTY_CATEGORY_HOME=1
_G.UnitIsGroupAssistant=function() return false end
_G.EJ_GetCurrentTier=function() return 1 end
_G.EJ_GetNumTiers=function() return 1 end
_G.EJ_GetTierInfo=function() return "Test expansion" end
_G.EJ_SelectTier=function() end
_G.EJ_GetInstanceByIndex=function() return nil end
local ACTIVITY = {
	[501] = { fullName = "黑翼之巢", shortName = "黑翼", categoryID = 3, isCurrentRaidActivity = true, maxNumPlayers = 30 },
	[502] = { mapID=111,groupFinderActivityGroupID=20, fullName = "旋云之巅", shortName = "旋云", categoryID = 2, isMythicPlusActivity = true, maxNumPlayers = 5 },
	[503] = { fullName = "通灵战潮", shortName = "通灵", categoryID = 2, isMythicPlusActivity = true, maxNumPlayers = 5 },
	[504] = { mapID=111,groupFinderActivityGroupID=20, fullName = "其他地城", shortName = "其他", categoryID = 2, isMythicPlusActivity = false, maxNumPlayers = 5 },
}

-- Native result getters return an owned snapshot, including their nested data.
-- Fixture source packets remain editable to model the next native event.
local function NativeResultCopy(value)
 if type(value)~="table" or getmetatable(value) or issecretvalue and issecretvalue(value) then return value end
 local result={};for key,item in pairs(value) do result[key]=NativeResultCopy(item) end;return result
end
_G.C_LFGList = {
 ClearSearchTextFields=function() S.nativeSearchText="" end,
	Search = function(categoryID, filter, preferred, language, crossFaction, advanced, activityFilter)
		if S.failSearch then error("protected", 0) end
		S.searchCalls[#S.searchCalls + 1] = { categoryID = categoryID, activityFilter = activityFilter, nativeSearchText=S.nativeSearchText }
		if S.syncSearch == "results" then Stubs.FireEvent("LFG_LIST_SEARCH_RESULTS_RECEIVED") end
		if S.syncSearch == "failed" then Stubs.FireEvent("LFG_LIST_SEARCH_FAILED", "throttled") end
	end,
	GetFilteredSearchResults = function()
		return #S.resultIDs, S.resultIDs
	end,
	GetSearchResultInfo = function(id) S.resultReads = S.resultReads + 1; return NativeResultCopy(S.results[id]) end,
	GetSearchResultPlayerInfo = function(id,index) S.playerReads=S.playerReads+1;return S.players[id] and S.players[id][index] end,
	GetSearchResultFriends = function(id) local f=S.friends[id] or {};return f.bnet or {},f.character or {},f.guild or {} end,
	GetSearchResultMemberCounts = function(id) S.memberCountReads=S.memberCountReads+1;return S.counts[id] end,
	GetSearchResultEncounterInfo = function(id) S.encounterReads=(S.encounterReads or 0)+1;return S.encounters[id] end,
	GetActivityInfoTable = function(id) return ACTIVITY[id] end,
	RequestAvailableActivities = function() S.availabilityRequests = (S.availabilityRequests or 0) + 1 end,
	GetAvailableCategories=function() return {2,3} end,
 GetLfgCategoryInfo=function(id) return {name=id==2 and "Dungeons" or "Raids"} end,
 GetAvailableActivityGroups=function(id) return {id==2 and 20 or 10} end,
 GetActivityGroupInfo=function(id) return "Group "..id end,
 GetAvailableActivities = function(categoryID,groupID,flags)
		local ids = {}
		for id, info in pairs(ACTIVITY) do
			if info.categoryID == categoryID  then ids[#ids + 1] = id end
		end
		table.sort(ids)
		return ids
	end,
	GetLanguageSearchFilter = function() return nil end,
	GetApplications = function() return S.applications end,
	GetRoleCheckInfo = function() return false end,
	GetApplicationInfo = function(id) return id, S.appStatus[id], S.appPending[id], 120 end,
	ApplyToGroup = function(id, tank, healer, damage)
		S.applyCalls[#S.applyCalls + 1] = { id = id, tank = tank, healer = healer, damage = damage }
		S.appStatus[id] = "applied"
		S.applications[#S.applications + 1] = id
	end,
	CancelApplication = function(id)
		for i, v in ipairs(S.applications) do
			if v == id then table.remove(S.applications, i) break end
		end
		S.appStatus[id] = "cancelled"
	end,
	AcceptInvite = function(id) S.appStatus[id] = "inviteaccepted" end,
	DeclineInvite = function(id) S.appStatus[id] = "invitedeclined" end,
	HasActiveEntryInfo = function() return S.activeEntry ~= nil end,
	GetActiveEntryInfo = function() return S.activeEntry end,
	CreateListing = function(createData)
		S.createDataHistory[#S.createDataHistory + 1] = { op = "create", data = createData }
		S.activeEntry = {
			activityIDs = createData.activityIDs,
			name = "原生标题", comment = "原生说明",
			requiredItemLevel = createData.requiredItemLevel or 0,
			requiredDungeonScore = createData.requiredDungeonScore,
			autoAccept = createData.isAutoAccept,
			privateGroup = createData.isPrivateGroup,
			isCrossFactionListing = createData.isCrossFactionListing,
			newPlayerFriendly = createData.newPlayerFriendly,
			playstyle = createData.playstyle,
			generalPlaystyle = createData.generalPlaystyle,
			requiredPvpRating = createData.requiredPvpRating,
			questID = createData.questID,
			duration = 0,
		}
		return true
	end,
	UpdateListing = function(createData)
		S.createDataHistory[#S.createDataHistory + 1] = { op = "update", data = createData }
		S.activeEntry.activityIDs = createData.activityIDs
		S.activeEntry.requiredItemLevel = createData.requiredItemLevel or 0
		S.activeEntry.isCrossFactionListing = createData.isCrossFactionListing
		return true
	end,
	RemoveListing = function()
		S.removeCalls = S.removeCalls + 1
		S.activeEntry = nil
	end,
	GetApplicants = function()
		S.applicantListReads=(S.applicantListReads or 0)+1
		local ids = {}
		for id in pairs(S.applicants) do ids[#ids + 1] = id end
		table.sort(ids)
		return ids
	end,
	GetApplicantInfo = function(id) S.applicantInfoReads=(S.applicantInfoReads or 0)+1;return S.applicants[id] end,
	DoesEntryTitleMatchPrebuiltTitle = function() error("Saved settings must not inspect protected listing titles") end,
	RefreshApplicants = function() S.applicantRefreshCalls=(S.applicantRefreshCalls or 0)+1 end,
	GetApplicantMemberInfo = function(id, index)
		local members = S.applicantMembers[id]
		local m = members and members[index] or nil
		if not m then return nil end
		return m.name, m.class, m.localizedClass, m.level, m.itemLevel, m.honorLevel,
			m.tank, m.healer, m.damage, m.assignedRole, m.relationship,
			m.dungeonScore, m.pvpItemLevel, m.factionGroup, m.raceID, m.specID, m.isLeaver
	end,
	GetApplicantPvpRatingInfoForListing = function(id,index,activityID)
		S.applicantPvpCalls[#S.applicantPvpCalls+1]={id,index,activityID}
		local activity=S.applicantPvp[activityID]
		return activity and activity[id] and activity[id][index]
	end,
	GetNumInvitedApplicantMembers = function() return 0 end,
	InviteApplicant = function(id) S.inviteCalls[#S.inviteCalls + 1] = id end,
	DeclineApplicant = function(id) S.declineCalls=(S.declineCalls or 0)+1;S.lastDeclined=id end,
}

_G.C_ChallengeMode = {
	GetActiveChallengeMapID = function() return S.activeMap end,
	IsChallengeModeActive = function()
		if S.challengeActive ~= nil then return S.challengeActive end
		return S.activeMap ~= nil
	end,
	GetMapUIInfo = function(mapID) return "测试秘境·" .. mapID, mapID, 1800, nil, nil, mapID end,
	GetActiveKeystoneInfo = function() return S.keystoneLevel, {}, false end,
}

Load.addon("LycheeGroup_Group", "Locale.lua")
Load.addon("LycheeGroup_Group", "Group.lua")
local publicBeforeResults=_G.LycheeGroup.Group.Public
T.eq(type(publicBeforeResults),"function","native value reads are available before any result service loads")
T.eq(publicBeforeResults("public"),"public")
Load.addon("LycheeGroup_Group", "RaidBuffs.lua")
Load.addon("LycheeGroup_Group", "Relations.lua")
Load.addon("LycheeGroup_Group", "Roster.lua")
Load.addon("LycheeGroup_Group", "Game.lua")
Load.addon("LycheeGroup_Group", "Catalog.lua")
Load.addon("LycheeGroup", "Presentation.lua")
Load.addon("LycheeGroup_Group", "Search.lua")
Load.addon("LycheeGroup_Group", "Results.lua")
T.eq(_G.LycheeGroup.Group.Public,publicBeforeResults,"loading Results does not replace the shared native value reader")
Load.addon("LycheeGroup_Group", "Applications.lua")
Load.addon("LycheeGroup_Group", "CreationPresets.lua")
Load.addon("LycheeGroup_Group", "Listing.lua")
Load.addon("LycheeGroup_Group", "Alerts.lua")
Load.addon("LycheeGroup_Group", "Applicants.lua")
Load.addon("LycheeGroup_Group", "History.lua")

local A = _G.LycheeGroup
local G = A.Group
local legacyFind={category="seasonDungeon",categoryPrefs={seasonDungeon={groupKeys={[20]=true},sort="rating",tankPresence="missing"}},filters={sort="rating"}}
_G.LycheeGroupGroupDB={prefs={find=legacyFind}}
G:Initialize()
T.eq(type(G.prefs), "table", "搜索页面偏好由角色存档入口初始化")
do
 local first=G.prefs
 T.eq(first,A.charPrefs);T.eq(first,_G.LycheeGroupPrefsDB)
 T.same(first.find,legacyFind,"the first character inherits the complete saved filters")
 T.ok(first.find~=legacyFind);T.ok(first.find.categoryPrefs.seasonDungeon.groupKeys~=legacyFind.categoryPrefs.seasonDungeon.groupKeys)
 first.find.categoryPrefs.seasonDungeon.groupKeys[20]=false
 first.find.categoryPrefs.seasonDungeon.sort="members"
 _G.LycheeGroupPrefsDB={};A.db=nil;G:Initialize()
 local second=G.prefs
 T.eq(second.find.categoryPrefs.seasonDungeon.groupKeys[20],true,"another character inherits the untouched account seed")
 second.find.categoryPrefs.seasonDungeon.sort="itemLevel"
 _G.LycheeGroupPrefsDB=first;A.db=nil;G:Initialize()
 T.eq(G.prefs,first);T.eq(first.find.categoryPrefs.seasonDungeon.sort,"members","returning to a character never overwrites its filters")
 T.eq(first.find.categoryPrefs.seasonDungeon.groupKeys[20],false)
 T.eq(second.find.categoryPrefs.seasonDungeon.sort,"itemLevel")
 T.eq(legacyFind.categoryPrefs.seasonDungeon.sort,"rating")
 G.prefs.find={};G.db.prefs=nil
end

-- Real startup tolerates damaged saved presets and migrates only valid favorites.
do
 local db,ensure=G.db,A.Ensure
 local merged={};local notes={Find=function(_,key) return merged[key] end,Merge=function(_,records) for _,r in ipairs(records) do merged[r.name.."-"..r.server]=r end end}
 A.Ensure=function(self,name) if name=="Notes" then return notes end;return ensure(self,name) end
 local good={activityID=502,favorite=true,requiredItemLevel=300}
 local invalid={activityID=501,favorite=true,requiredItemLevel=math.huge,usedAt=0/0}
 local invalidTime={activityID=501,favorite=true,usedAt=0/0}
 local invalidOption={activityID=501,favorite=true,questID=math.huge}
 local invalidActivity={activityID=math.huge,favorite=true}
 local old={activityID=501,favorite=false}
 local legacy={name="旧收藏",realm="晨风号角",note="保留说明",favAt=12}
 local broken={name="坏收藏",note=false}
 local saved={creationPresets={false,7,good,invalid,old,invalidTime,invalidOption,invalidActivity,invalidEntries=false},favorites={valid=legacy,broken=false,wrong=broken}}
 _G.LycheeGroupGroupDB=saved
 local ok,err=pcall(function() G:Initialize() end)
 T.ok(ok,"damaged saved entries must not abort real Group initialization: "..tostring(err))
 T.eq(G.Presets:Get(),saved.creationPresets);T.eq(#saved.creationPresets,1);T.eq(saved.creationPresets[1],good,"valid preset object retains its identity")
 local recovered=saved.creationPresets.invalidEntries
 T.eq(recovered.previous,false,"a pre-existing malformed recovery field is preserved too")
 T.eq(#recovered,6);T.eq(recovered[1].value,false);T.eq(recovered[2].value,7);T.eq(recovered[3].value,invalid);T.eq(recovered[4].value,invalidTime);T.eq(recovered[5].value,invalidOption);T.eq(recovered[6].value,invalidActivity)
 T.eq(saved.favorites.broken,false);T.eq(saved.favorites.wrong,broken);T.eq(saved.favorites.valid,nil)
 T.eq(merged["旧收藏-晨风号角"].reason,"保留说明")
 G:Initialize();T.eq(#recovered,6,"reload does not append the same damage again")
 T.eq(G.Presets:ToggleFavorite({activityID=502,requiredItemLevel=300}),nil);T.eq(#saved.creationPresets,0)
 T.ok(G.Presets:ToggleFavorite({activityID=503}));T.eq(#saved.creationPresets,1)
 for _,value in ipairs({false,7}) do
  _G.LycheeGroupGroupDB={creationPresets=value};G:Initialize()
  T.eq(G.db.creationPresets.invalidContainer,value,"a malformed container remains recoverable verbatim")
  G:Initialize();T.eq(G.db.creationPresets.invalidContainer,value)
 end
 _G.LycheeGroupGroupDB=db;A.Ensure=ensure;G:Initialize()
end

-- Reusing a callback creates a new subscription that an old disposer cannot remove.
do
 local calls=0;local callback=function() calls=calls+1 end
 local old=G:Subscribe(callback);old();local current=G:Subscribe(callback);old()
 G:Notify("roster");T.eq(calls,1)
 current();G:Notify("roster");T.eq(calls,1)
end

local searchView, listingView = {}, {}
T.eq(#Stubs.FramesWithEvent("LFG_LIST_UPDATE_SEARCH_RESULTS"), 0, "无浏览时不监听搜索更新")
G:Attach(listingView, "listing")
T.eq(#Stubs.FramesWithEvent("LFG_LIST_AVAILABILITY_UPDATE"), 1, "创建页只消费活动目录")
T.eq(#Stubs.FramesWithEvent("LFG_LIST_UPDATE_SEARCH_RESULTS"), 0, "创建页不建立搜索监听")
G:Detach(listingView)
G:Attach(searchView, "search")
T.eq(#Stubs.FramesWithEvent("LFG_LIST_UPDATE_SEARCH_RESULTS"), 1, "搜索页建立搜索监听")

local notifications = {}
local unsubscribe = G:Subscribe(function(kind)
	notifications[kind] = (notifications[kind] or 0) + 1
end)

local function Fire(event, ...)
	local delivered = Stubs.FireEvent(event, ...)
	-- 帧未注册的唤醒事件经 Core 交接路径同样要可达:测试直接走 G:OnEvent。
	if delivered == 0 then
		G:OnEvent(event, ...)
	end
end

do
	local refresh=G.Game.RefreshRelations
	local calls=0
	G.Game.RefreshRelations=function(self) calls=calls+1;return refresh(self) end
	local before=notifications.applications or 0
	G:Notify("applications")
	T.eq(notifications.applications,before+1,"Notify still delivers the requested change")
	T.eq(calls,0,"publishing a notification alone never starts or stops a business service")
	G.Game.RefreshRelations=refresh
end

-- ---------------------------------------------------------------- 搜索与结果

do
	S.results[11] = {
		searchResultID = 11, activityIDs = { 501 }, name = "黑翼速通", comment = "来敏锐",
		leaderName = "团长甲-晨风号角", numMembers = 5, age = 100,
		requiredItemLevel = 200, leaderOverallDungeonScore = 2400, autoAccept = false, isDelisted = false,
	}
	S.results[12] = {
		searchResultID = 12, activityIDs = { 502 }, name = "+10 旋云", comment = "限时",
		leaderName = "团长乙-晨风号角", numMembers = 4, age = 50,
		requiredItemLevel = 180, leaderOverallDungeonScore = 1800, autoAccept = true, isDelisted = false,
	}
	S.results[13] = {
		searchResultID = 13, activityIDs = { 502 }, name = "+7 通灵 补坦", comment = "",
		leaderName = nil, numMembers = 3, age = 20, requiredItemLevel = 0,
		leaderOverallDungeonScore = nil, autoAccept = false, isDelisted = false,
	}
	S.resultIDs = { 11, 12, 13 }

	S.nativeSearchText="毒牙祭坛（史诗钥石）"
	local ok = G.Search:Search("3", nil)
	T.ok(ok, "团本搜索提交成功")
 T.eq(S.searchCalls[#S.searchCalls].nativeSearchText,"","独立分类请求清掉其他界面遗留的注册搜索文本与活动token")
	T.eq(S.searchCalls[#S.searchCalls].categoryID, 3, "原生分类 3")
	T.eq(G.Search:GetState(), "searching")
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	T.eq(G.Search:GetState(), "done")
	T.eq(G.Results:GetCount(), 3, "完整合法结果不截断")
	T.ok(notifications.results and notifications.search, "真实搜索链通知订阅者")
	T.eq(#S.createDataHistory, 0, "业务通知不会转成发布招募")

	-- newest 排序:age 升序 → 13,12,11。
	local ids = G.Results:GetResults()
	T.eq(table.concat(ids, ","), "13,12,11", "默认最新在前")
	do
		local reads,players,searches=S.resultReads,S.playerReads,#S.searchCalls
		G.Search:SetFilters({minItemLevel=180,maxItemLevel=180,minRating=1800,maxRating=1800})
		T.same(G.Results:GetResults(),{12},"score and item-level ranges include both endpoints and combine")
		G.Search:SetFilters({maxItemLevel=179})
		T.same(G.Results:GetResults(),{13},"zero item-level requirement is a valid value below the maximum")
		G.Search:SetFilters({maxRating=1799})
		T.same(G.Results:GetResults(),{},"unknown leader ratings do not pass a numeric range")
		G.Search:SetFilters({})
		T.same(G.Results:GetResults(),{13,12,11},"clearing ranges restores all prior results")
		T.eq(S.resultReads,reads);T.eq(S.playerReads,players);T.eq(#S.searchCalls,searches,"range filters use the retained result snapshot")
	end
	do
		S.results[12].leaderOverallDungeonScore=0;G.Results:OnResultUpdated(12)
		local reads,players,counts,searches=S.resultReads,S.playerReads,S.memberCountReads,#S.searchCalls
		G.Search:SetFilters({category="seasonDungeon",hideZeroScore=true})
		T.same(G.Results:GetResults(),{},"zero and missing leader scores are excluded like MeetingStone")
		T.eq(S.resultReads,reads);T.eq(S.playerReads,players);T.eq(S.memberCountReads,counts);T.eq(#S.searchCalls,searches,"score filtering uses the existing result snapshot")
		S.results[12].leaderOverallDungeonScore=1;G.Results:OnResultUpdated(12)
		T.same(G.Results:GetResults(),{12},"the threshold includes a leader with exactly one point and responds to updates")
		G.Search:SetFilters({category="seasonDungeon",hideZeroScore=true,maxMembers=3})
		T.same(G.Results:GetResults(),{},"score filtering combines with the other conditions")
		G.Search:SetFilters({category="seasonDungeon"})
		T.same(G.Results:GetResults(),{13,12},"turning score filtering off restores unknown scores")
		S.results[12].leaderOverallDungeonScore=1800;G.Results:OnResultUpdated(12);G.Search:SetFilters({})
	end

	-- 队长姓名是可公开读取的普通字符串，可以由统一搜索文本本地匹配。
	local nativeTitle=setmetatable({}, {__index=function() error("native result text must not be parsed") end})
	S.results[12].name,S.results[12].comment=nativeTitle,nativeTitle
	G.Results:OnResultUpdated(12)
	G.Search:SetFilters({text="限时",minLevel=8,maxLevel=15})
	T.eq(table.concat(G.Results:GetResults(),","),"13,12,11","legacy local text and level filters do not hide native search results")
	T.eq(G.Results:GetResult(12).name,nativeTitle,"native display text is retained without parsing")
	T.eq(G.Results:GetResult(12).level,nil,"key level is not guessed from the title")
	T.ok(G.Results:BlockTitle(nativeTitle))
	T.eq(table.concat(G.Results:GetResults(),","),"13,11","exact native title keys are matched without inspecting or converting them")
	G.Results:ClearBlockedTitles()
	S.results[12].name,S.results[12].comment="+10 旋云","限时"
	G.Results:OnResultUpdated(12)
	G.Search:SetFilters({})
	G.Search:SetFilters({leaderText="团长甲"})
	T.eq(table.concat(G.Results:GetResults(),","),"11","leader search matches the public captain name")
	local originalLeaderName=S.results[11].leaderName
	S.results[11].leaderName="灵止光-晨风号角"
	G.Results:OnResultUpdated(11)
	G.Search:SetFilters({leaderText="灵止光"})
	T.eq(table.concat(G.Results:GetResults(),","),"11","leader search matches a captain's character name")
	S.results[11].leaderName="Captain-Home"
	G.Results:OnResultUpdated(11)
	G.Search:SetFilters({leaderText="  CAPTAIN  "})
	T.eq(table.concat(G.Results:GetResults(),","),"11","leader search trims the query and ignores English case")
	G.Search:SetFilters({leaderText=" \t "})
	T.eq(table.concat(G.Results:GetResults(),","),"13,12,11","blank leader query retains every result including an unknown leader")
	G.Search:SetFilters({leaderText=42})
	T.eq(table.concat(G.Results:GetResults(),","),"13,12,11","non-string leader query retains the established unfiltered behavior")
	S.results[11].leaderName=originalLeaderName
	G.Results:OnResultUpdated(11)
	S.results[13].comment="没有团长名时仍可按备注筛选"
	G.Results:OnResultUpdated(13)
	G.Search:SetFilters({leaderText="仍可按备注"})
	T.eq(table.concat(G.Results:GetResults(),","),"","leader mode ignores descriptions when leaderName is nil")
	G.Search:SetFilters({})

	do
		local title=S.results[12].name
		local original=S.results[11].name
		S.results[11].name=title;G.Results:OnResultUpdated(11)
		local reads,memberReads,searches=S.resultReads,S.memberCountReads,#S.searchCalls
		local notices=notifications.results
		T.ok(G.Results:BlockTitle(title))
		T.same(G.Results:GetResults(),{13},"blocking one title hides every exact match")
		T.eq(G.Results:GetCount(),3,"title blocking keeps the complete result snapshot")
		T.eq(G.Results:BlockTitle(title),false);T.eq(G.Results:BlockTitle(nil),false)
		T.eq(G.Results:GetBlockedTitleCount(),1);T.eq(notifications.results,notices+1,"one new title invalidates the view once")
		T.eq(S.resultReads,reads);T.eq(S.memberCountReads,memberReads);T.eq(#S.searchCalls,searches,"blocking only filters existing records")
		G.Search:SetFilters({leaderText="团长甲"})
		T.ok(G.Results:ClearBlockedTitles());T.same(G.Results:GetResults(),{11},"clearing title blocks preserves the other filters")
		T.eq(S.resultReads,reads);T.eq(S.memberCountReads,memberReads)
		G.Search:SetFilters({});G.Results:BlockTitle(title)
		S.results[14]={searchResultID=14,activityIDs={502},name=title,numMembers=1,age=1}
		S.resultIDs={11,12,13,14}
		G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
		T.same(G.Results:GetResults(),{13},"new searches also hide newly received groups with a blocked title")
		S.results[14].name=title.." ";G.Results:OnResultUpdated(14)
		T.same(G.Results:GetResults(),{14,13},"title blocking uses the full exact title, including spaces")
		G.Results:ClearBlockedTitles();notices=notifications.results
		T.eq(G.Results:ClearBlockedTitles(),false);T.eq(notifications.results,notices,"clearing an empty set does not refresh the view")
		T.eq(G.Results:GetBlockedTitleCount(),0)
		S.results[11].name=original;S.results[14]=nil;S.resultIDs={11,12,13}
		G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
	end

	do
		-- Live Retail refreshes replace both result IDs and |Kt...|k title tokens.
		local oldResults,oldIDs=S.results,S.resultIDs
		S.results={
			[21]={searchResultID=21,activityIDs={502},name="|Kt4774|k",partyGUID="Party-block-a",leaderName="甲-晨风号角",numMembers=1,age=1},
			[22]={searchResultID=22,activityIDs={502},name="|Kt4774|k",partyGUID="Party-block-b",leaderName="乙-晨风号角",numMembers=1,age=2},
			[23]={searchResultID=23,activityIDs={502},name="|Kt4798|k",partyGUID="Party-keep",leaderName="丙-晨风号角",numMembers=1,age=3},
		}
		S.resultIDs={21,22,23}
		G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
		local reads,searches=S.resultReads,#S.searchCalls
		G.Results:BlockTitle(S.results[21].name)
		T.same(G.Results:GetResults(),{23},"the native title blocks every current matching group")
		T.eq(G.db.blockedLeaders["甲-晨风号角"],true);T.eq(G.db.blockedLeaders["乙-晨风号角"],true)
		T.eq(S.resultReads,reads);T.eq(#S.searchCalls,searches,"saving matching leaders reuses the current result snapshot")
		local blocked=G.Results:GetBlockedLeaders()
		T.eq(#blocked,2);T.eq(G.Results:GetBlockedLeaders(),blocked,"unchanged block-list reads reuse the sorted key array")
		T.ok(G.Results:RemoveBlockedLeader("乙-晨风号角"))
		G.Results:OnResultUpdated(22)
		T.same(G.Results:GetResults(),{22,23},"removing one leader overrides the still-active title rule after native updates")
		T.eq(#G.Results:GetBlockedLeaders(),1);T.eq(G.db.blockedLeaders["甲-晨风号角"],true,"removing one leader keeps every other saved block")
		local notices=notifications.results
		T.eq(G.Results:RemoveBlockedLeader("missing-晨风号角"),false);T.eq(notifications.results,notices)
		T.ok(G.Results:BlockTitle(S.results[21].name))
		T.same(G.Results:GetResults(),{23},"explicitly blocking the title again can re-add a removed leader")
		S.results={
			[31]={searchResultID=31,activityIDs={502},name="|Kt4898|k",partyGUID="Party-block-a",leaderName="甲-晨风号角",numMembers=1,age=1},
			[32]={searchResultID=32,activityIDs={502},name="|Kt4898|k",partyGUID="Party-block-b",leaderName="乙-晨风号角",numMembers=1,age=2},
			[33]={searchResultID=33,activityIDs={502},name="|Kt4920|k",partyGUID="Party-keep",leaderName="丙-晨风号角",numMembers=1,age=3},
		}
		S.resultIDs={31,32,33}
		G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
		T.same(G.Results:GetResults(),{33},"blocked groups remain hidden when refresh replaces native result IDs and title tokens")
		S.results[31].name="Changed title";G.Results:OnResultUpdated(31)
		S.results[34]={searchResultID=34,activityIDs={502},name="A new group",partyGUID="Party-new",leaderName="甲-晨风号角",numMembers=1,age=1}
		S.results[35]={searchResultID=35,activityIDs={502},name="Changed title",partyGUID="Party-foreign",leaderName="甲-其他服务器",numMembers=1,age=4}
		S.results[36]={searchResultID=36,activityIDs={502},name="|Kt4774|k",numMembers=1,age=5}
		S.resultIDs={31,32,33,34,35,36}
		G.Results:CommitResults(G.Results.gen)
		T.same(G.Results:GetResults(),{33,35},"saved leaders stay blocked after changing titles or creating groups; another realm is distinct")
		S.results[36].leaderName="迟到-晨风号角";G.Results:OnResultUpdated(36)
		T.eq(G.db.blockedLeaders["迟到-晨风号角"],true,"a title-matched result saves its leader when the native name becomes available")
		S.results[36].name="Another title";G.Results:OnResultUpdated(36)
		T.same(G.Results:GetResults(),{33,35},"the late leader keeps the block after its title changes")
		G.Results:BlockTitle("Application outside this search","申请队长-晨风号角")
		T.eq(G.db.blockedLeaders["申请队长-晨风号角"],true,"an application's selected leader can be blocked outside the current result snapshot")
		Load.addon("LycheeGroup_Group","Results.lua")
		T.eq(G.Results:GetBlockedTitleCount(),0,"native title tokens are not retained across a module reload")
		T.eq(#G.Results:GetBlockedLeaders(),4,"the settings list reconstructs all saved leader identities after reload")
		G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
		T.same(G.Results:GetResults(),{33,35},"account leader blocks survive loading a fresh Results owner")
		G.Results:ClearBlockedTitles()
		T.eq(next(G.db.blockedLeaders),nil,"clearing after reload removes saved leaders even without session title tokens")
		T.eq(#G.Results:GetResults(),6)
		-- The native leader field omits the realm for same-realm players.
		S.results={[41]={searchResultID=41,activityIDs={502},name="|Kt-old|k",leaderName="同服队长",partyGUID="Party-block-local",numMembers=1,age=1}}
		S.resultIDs={41};G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
		T.eq(G:GetResult(41).leaderKey,"同服队长-晨风号角","same-realm native search leaders retain a complete identity")
		G.Results:BlockTitle(S.results[41].name)
		T.eq(G.db.blockedLeaders["同服队长-晨风号角"],true,"blocking records the same-realm leader")
		S.results={[42]={searchResultID=42,activityIDs={502},name="|Kt-new|k",leaderName="同服队长",partyGUID="Party-block-local",numMembers=1,age=1}}
		S.resultIDs={42};G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
		T.same(G.Results:GetResults(),{},"same-realm leader stays blocked when the native ID and title token rotate")
		S.results[42].name="Another title";S.results[42].partyGUID="Party-recreated";G.Results:OnResultUpdated(42)
		T.same(G.Results:GetResults(),{},"changing the title and recreating the party cannot bypass a saved leader block")
		Load.addon("LycheeGroup_Group","Results.lua")
		G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
		T.same(G.Results:GetResults(),{},"same-realm leader blocks survive loading a fresh result owner")
		T.eq(G:RemotePlayerKey("同服队长"),nil,"unnamed-realm remote member records still require an explicit realm")
		G.Results:ClearBlockedTitles()
		-- A blocked party can return under a new ID before its leader name arrives.
		G.Results:BlockTitle(S.results[42].name,G:GetResult(42).leaderKey)
		S.results[43]={searchResultID=43,activityIDs={502},name="|Kt-next|k",partyGUID="Party-recreated",numMembers=1,age=1}
		S.resultIDs={43};G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
		T.same(G.Results:GetResults(),{},"refresh must not reshow a blocked party while its leader is unavailable")
		S.results[43].leaderName="新队长";G.Results:OnResultUpdated(43)
		T.same(G.Results:GetResults(),{43},"a confirmed new leader supersedes the old party match")
		G.Results:ClearBlockedTitles()
		S.results,S.resultIDs=oldResults,oldIDs
		G.Results:BeginSearch(G.Results.gen);G.Results:CommitResults(G.Results.gen)
	end

	-- 关系汇总计数在所有常用排序中属于同一优先分区。
	do
		S.results[13].hasSelf=true;S.results[11].numCharFriends=1
		for id=11,13 do G.Results:OnResultUpdated(id) end
		for _,sort in ipairs({"newest","rating","itemLevel","members"}) do
			G.Search:SetFilters({sort=sort})
			T.eq(G.Results:GetResults()[1],13,"own party precedes friends even without a leader name")
		end
		S.results[13].hasSelf=false;G.Results:OnResultUpdated(13)
		T.eq(G.Results:GetResults()[1],11,"leaving removes the pin")
		S.results[13].hasSelf=nil;S.results[13].leaderName="本人";G.Results:OnResultUpdated(13)
		T.eq(G.Results:GetResults()[1],13,"the local leader identity also works without hasSelf")
		S.results[13].leaderName="本人-其他服务器";G.Results:OnResultUpdated(13)
		T.eq(G.Results:GetResults()[1],11,"matching names on other realms are not self")
		S.results[13].leaderName=nil
		S.results[11].numCharFriends=0
		S.results[11].numBNetFriends=1;S.results[12].numCharFriends=1;S.results[13].numGuildMates=1
		for id=11,13 do G.Results:OnResultUpdated(id) end
		local reads,memberReads,playerReads=S.resultReads,S.memberCountReads,S.playerReads
		for sort,expected in pairs({newest={13,12,11},rating={11,12,13},itemLevel={11,12,13},members={11,12,13}}) do
			G.Search:SetFilters({sort=sort})
			T.same(G.Results:GetResults(),expected,"Battle.net, character and guild relationships share one priority partition under the chosen sort")
		end
		T.eq(S.resultReads,reads);T.eq(S.memberCountReads,memberReads);T.eq(S.playerReads,playerReads,"friend priority uses aggregate counts without looking up leaders or members")
		S.results[11].numBNetFriends=0;S.results[12].numCharFriends=0
		G.Results:OnResultUpdated(11);G.Results:OnResultUpdated(12);G.Search:SetFilters({})
		T.same(G.Results:GetResults(),{13,12,11},"native friend-count changes preserve the remaining guild relationship priority")
		S.results[13].numGuildMates=0;G.Results:OnResultUpdated(13)
	end

	-- 规范化字段与身份。
	do
		local previousNotes=A.Notes
		local key=G.Results:GetResult(11).leaderKey
		local notes={[key]={type="caution"}}
		A.Notes={Find=function(_,identity) return notes[identity] end}
		S.results[11].numBNetFriends=1;G.Results:OnResultUpdated(11)
		local resultReads,memberReads,playerReads=S.resultReads,S.memberCountReads,S.playerReads
		for _,sort in ipairs({"newest","rating","itemLevel","members"}) do
			G.Search:SetFilters({sort=sort});local ids=G.Results:GetResults()
			T.eq(ids[#ids],11,"a caution leader stays below other results despite friend priority and high sort values")
			T.eq(#ids,3,"note caution changes priority without filtering the result")
		end
		T.eq(S.resultReads,resultReads);T.eq(S.memberCountReads,memberReads);T.eq(S.playerReads,playerReads,"caution sorting reads existing leader identities without native member scans")
		for _,kind in ipairs({"positive","neutral"}) do
			notes[key].type=kind;G.Results:InvalidateView()
			T.eq(G.Results:GetResults()[1],11,"non-caution notes retain ordinary friend priority")
		end
		notes[key]=nil;G.Results:InvalidateView();T.eq(G.Results:GetResults()[1],11,"removing the caution note restores ordinary ordering")
		A.Notes=previousNotes;S.results[11].numBNetFriends=0;G.Results:OnResultUpdated(11);G.Search:SetFilters({})
	end
	local record = G.Results:GetResult(11)
	T.eq(record.activityName, "黑翼之巢")
	T.eq(record.leaderKey, "团长甲-晨风号角")
	T.eq(G.Results:GetResult(13).leaderKey, nil, "leaderName 缺失时键为 nil")
	T.eq(record.bnetFriends, 0)
	S.players[12]={{name="治疗者-晨风号角",classFilename="PRIEST",className="牧师",assignedRole="HEALER",specName="神圣",isLeader=true}}
	S.counts[12]={TANK=0,HEALER=1,DAMAGER=3}
	S.counts[13]={TANK=1,HEALER=0,DAMAGER=2}
	S.encounters[12]={"已击败的首领"}
	local countReads,encounterReads=S.memberCountReads,S.encounterReads or 0
	local details=G:GetResultDetails(12)
	T.eq(S.memberCountReads,countReads,"individual party avatars do not fetch the unused native class/spec count maps")
	T.eq(details.members[1].nameKey,"治疗者-晨风号角","成员身份与姓名来自原生数据")
	T.eq(details.members[1].specName,"神圣")
	T.eq(details.members[1].class,"PRIEST")
	T.eq(S.encounterReads or 0,encounterReads,"party details never request unused raid encounter progress")
	T.eq(details.encounters,nil,"party details do not retain encounter progress")
	S.results[12].numCharFriends=1;S.results[12].numBNetFriends=1;S.results[12].numGuildMates=1
	S.friends[12]={character={"治疗者-晨风号角"},bnet={"战网昵称"},guild={"治疗者-晨风号角"}}
	G.Results:OnResultUpdated(12);details=G:GetResultDetails(12)
	T.eq(details.members[1].isCharFriend,nil,"寻队角色好友名单不归因给成员或队长")
	T.eq(details.members[1].isGuildMate,nil,"寻队公会名单也不归因给成员")
	T.eq(details.members[1].isBNetFriend,nil,"寻队成员不附带战网关系标记")
	T.same(details.relationships,{bnet={"战网昵称"},character={"治疗者-晨风号角"},guild={"治疗者-晨风号角"}},"三类原生关系姓名独立保留")
	T.eq(G:GetResult(12).bnetFriends,1);T.eq(G:GetResult(12).charFriends,1);T.eq(G:GetResult(12).guildMates,1)
	local relationshipReads=S.playerReads
	G.Search:SetFilters({friends=true});T.same(G:GetResults(),{12},"原生好友聚合计数保留好友筛选")
	S.results[12].numBNetFriends=0;G.Results:OnResultUpdated(12)
	T.same(G:GetResults(),{12},"只有角色好友计数时仍命中好友筛选")
	S.results[12].numCharFriends=0;S.results[12].numBNetFriends=1;G.Results:OnResultUpdated(12)
	T.same(G:GetResults(),{12},"只有战网好友计数时仍命中好友筛选")
	G.Search:SetFilters({guild=true});T.same(G:GetResults(),{12},"原生公会聚合计数保留公会筛选")
	T.eq(S.playerReads,relationshipReads,"原生关系筛选无需扫描成员名单")
	-- 原生公会名单可能包含当前角色；列表标记、筛选和详情都只计算其他成员。
	local originalFriends=S.friends[12]
	S.friends[12]={bnet={"本人"},guild={"本人"}}
	G.Results:OnResultUpdated(12)
	T.eq(G:GetResult(12).guildMates,0,"只有自己的公会结果不显示公会标记")
	T.eq(S.playerReads,relationshipReads,"排除自身只读取关系姓名，不扫描队伍成员")
	T.same(G:GetResults(),{},"只有自己时不命中同公会筛选")
	details=G:GetResultDetails(12)
	T.same(details.relationships.guild,{},"详情公会姓名排除当前角色短名")
	T.same(details.relationships.bnet,{"本人"},"战网昵称不按角色姓名排除")
	S.friends[12].guild={"本人-晨风号角"};G.Results:OnResultUpdated(12)
	T.eq(G:GetResult(12).guildMates,0,"带服务器的当前角色同样排除")
	T.same(G:GetResultDetails(12).relationships.guild,{},"详情也排除当前角色全名")
	S.results[12].numGuildMates=3
	S.friends[12].guild={"本人-晨风号角","公会队友-晨风号角","本人-其他服务器"}
	G.Results:OnResultUpdated(12)
	T.eq(G:GetResult(12).guildMates,2,"公会计数保留其他成员及异服同名角色")
	T.same(G:GetResults(),{12},"还有其他公会成员时继续命中筛选")
	T.same(G:GetResultDetails(12).relationships.guild,{"公会队友-晨风号角","本人-其他服务器"},"详情保留其他公会成员")
	S.results[12].numBNetFriends=0;S.results[12].numGuildMates=1;S.friends[12].guild={"本人"}
	G.Results:OnResultUpdated(12)
	T.eq(G:GetResultDetails(12).relationships,nil,"排除自身后没有其他关系时隐藏整块关系信息")
	S.friends[12]=originalFriends
	S.results[12].numCharFriends=0;S.results[12].numBNetFriends=0;S.results[12].numGuildMates=0
	G.Results:OnResultUpdated(12);details=G:GetResultDetails(12)
	T.eq(details.members[1].isCharFriend,nil,"名单变化不生成成员关系标记")
	T.eq(details.relationships,nil)
	local reads=S.playerReads
	T.eq(G:GetResultDetails(12),details,"行与提示共用成员快照")
	T.eq(S.playerReads,reads,"重复显示不重读成员")
	G.Search:SetFilters({neededRole="TANK"})
	T.eq(table.concat(G.Results:GetResults(),","),"12","仅五人队伍的实际空缺命中职责筛选")
	G.Search:SetFilters({neededRole="HEALER"})
	T.eq(table.concat(G.Results:GetResults(),","),"13")
	G.Search:SetFilters({tankPresence="missing",healerPresence="present"})
	T.eq(table.concat(G.Results:GetResults(),","),"12","缺坦克与已有治疗可组合")
	G.Search:SetFilters({tankPresence="missing",healerPresence="missing",roleMatchAny=true})
	T.same(G.Results:GetResults(),{13,12},"OR combines only the enabled role conditions")
	G.Search:SetFilters({tankPresence="missing",healerPresence="missing",roleMatchAny=true,maxMembers=3})
	T.same(G.Results:GetResults(),{13},"non-role conditions still apply to role OR matches")
	G.Search:SetFilters({tankPresence="missing",healerPresence="missing"})
	T.same(G.Results:GetResults(),{},"AND requires every enabled role condition")
	G.Search:SetFilters({tankPresence="present",healerPresence="missing",damagePresence="missing"})
	T.eq(table.concat(G.Results:GetResults(),","),"13","已有坦克、缺治疗、缺输出共同过滤")
	G.Search:SetFilters({healerPresence="present",damagePresence="missing"})
	T.eq(#G.Results:GetResults(),0,"已有三名输出的队伍不命中缺输出")
	G.Search:SetFilters({damagePresence="present"})
	T.same(G.Results:GetResults(),{12},"恰好三名输出命中已齐，两名输出不命中")
	S.counts[13].DAMAGER=0;G.Results:OnResultUpdated(13)
	G.Search:SetFilters({damagePresence="missing"})
	T.same(G.Results:GetResults(),{13},"零名输出仍命中缺少")
	S.counts[13].DAMAGER=4;G.Results:OnResultUpdated(13)
	G.Search:SetFilters({damagePresence="present"})
	T.same(G.Results:GetResults(),{13,12},"三名以上输出也命中已齐")
	G.Search:SetFilters({tankPresence="present",healerPresence="missing",damagePresence="present"})
	T.same(G.Results:GetResults(),{13},"已有坦克、缺治疗、输出已齐仍按 AND 合并")
	S.counts[13]={TANK=1,DAMAGER=2};G.Results:OnResultUpdated(13)
	G.Search:SetFilters({healerPresence="missing"})
	T.eq(#G.Results:GetResults(),0,"未知职责人数不当成缺少该职责")
	S.counts[13]={TANK=1,HEALER=0,DAMAGER=2};G.Results:OnResultUpdated(13)
	S.results[13].activityIDs={503};G.Results:OnResultUpdated(13)
	G.Search:SetFilters({category="seasonDungeon",groupKeys={[20]=true}})
	T.same(G.Results:GetResults(),{12},"副本集合只保留所选副本的结果")
	G.Search:SetFilters({category="seasonDungeon",groupKeys={[20]=true,[-503]=true}})
	T.same(G.Results:GetResults(),{13,12},"多个副本合并结果并保留统一排序")
	G.Search:SetFilters({category="seasonDungeon",groupKeys={[-503]=true},damagePresence="missing"})
	T.same(G.Results:GetResults(),{13},"副本多选与职责条件组合")
	S.results[13].activityIDs={502};G.Results:OnResultUpdated(13)
	local previousNotes=A.Notes
	A.Notes=nil;G.Search:SetFilters({notes="noCaution"})
	T.same(G.Results:GetResults(),{13,12,11},"排除拉黑记录在没有笔记时保留所有队伍")
	local members12,members13,count12,leader12=S.players[12],S.players[13],S.results[12].numMembers,S.results[12].leaderName
	S.players[12]={{name=leader12,classFilename="WARRIOR",isLeader=true},{name="治疗者-晨风号角",classFilename="PRIEST"}}
	S.players[13]={{name="身份未公开的队长-银松森林",classFilename="MAGE",isLeader=true}}
	S.results[12].numMembers=2;G.Results:OnResultUpdated(12);G.Results:OnResultUpdated(13)
	local noteRecords={["治疗者-晨风号角"]={type="positive"},["身份未公开的队长-银松森林"]={type="positive"}}
	local noteQueries={}
	A.Notes={Find=function(_,key) noteQueries[key]=(noteQueries[key] or 0)+1;return noteRecords[key] end}
	local noteMemberReads=S.playerReads
	G.Search:SetFilters({notes="positive"})
	T.same(G.Results:GetResults(),{},"只有非队长的推荐笔记不能命中寻队筛选，队长完整身份缺失也不借用成员身份")
	G.Search:SetFilters({notes="any"});T.same(G.Results:GetResults(),{},"任意笔记筛选也只查询完整身份的队长")
	noteRecords["治疗者-晨风号角"].type="caution"
	G.Search:SetFilters({notes="noCaution"});T.same(G.Results:GetResults(),{13,12,11},"非队长拉黑记录不在入队前排除整队")
	noteRecords["团长甲-晨风号角"]={type="caution"};G.Results:InvalidateView()
	T.same(G.Results:GetResults(),{13,12},"不含拉黑记录仍排除完整身份命中的拉黑队长")
	noteRecords[leader12]={type="positive"};G.Search:SetFilters({notes="positive"})
	T.same(G.Results:GetResults(),{12},"完整身份的推荐队长命中，同行的拉黑记录不改变队长结果")
	noteRecords[leader12].type="neutral";G.Search:SetFilters({notes="neutral"})
	T.same(G.Results:GetResults(),{12},"中性笔记使用同一队长范围")
	G.Search:SetFilters({notes="any"});T.same(G.Results:GetResults(),{12,11},"任意笔记保留不同类型的已知队长")
	S.results[12].leaderName="团长乙";G.Results:OnResultUpdated(12)
	G.Search:SetFilters({notes="neutral"});T.same(G.Results:GetResults(),{12},"原生搜索结果的同服队长按本服身份匹配笔记，不扫描成员名单")
	T.eq(S.playerReads,noteMemberReads,"笔记筛选不读取队员详情")
	T.eq(noteQueries["治疗者-晨风号角"],nil,"寻队不查询非队长的笔记")
	T.eq(noteQueries["身份未公开的队长-银松森林"],nil,"不使用成员名单推断结果未提供的队长身份")
	S.players[12],S.players[13],S.results[12].numMembers,S.results[12].leaderName=members12,members13,count12,leader12
	G.Results:OnResultUpdated(12);G.Results:OnResultUpdated(13)
	A.Notes=previousNotes
	G.Search:SetFilters({})
end

do
	-- 代次守卫:旧代次迟到结果不覆盖新查询。
	local oldGen = G.Search:GetGeneration()
	G.Search:Search("seasonDungeon", nil)
	T.eq(#S.searchCalls[#S.searchCalls].activityFilter, 3, "赛季地图搜索包含其原生全部难度")
	G.Results:CommitResults(oldGen)
	T.eq(G.Results:GetCount(), 0, "旧代次结果被拒绝")
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	T.eq(G.Results:GetCount(), 3, "新代次正常提交")

	-- 单条更新与下架移除。
	S.results[12].numMembers = 5
	Fire("LFG_LIST_SEARCH_RESULT_UPDATED", 12)
	G.Game.frame:GetScript("OnUpdate")()
	T.eq(G.Results:GetResult(12).numMembers, 5, "单条更新生效")
	S.players[12][1].specName="戒律"
	T.eq(G:GetResultDetails(12).members[1].specName,"戒律","成员快照随队伍更新失效")
	S.results[11].isDelisted = true
	Fire("LFG_LIST_SEARCH_RESULT_UPDATED", 11)
	G.Game.frame:GetScript("OnUpdate")()
	T.eq(G.Results:GetResult(11), nil, "下架结果移除")
	S.results[11].isDelisted = false
end

do
	-- 搜索失败:受保护拒绝回到 idle,发布失败状态。
	S.failSearch = true
	local ok, err = G.Search:Search("3", nil)
	T.eq(ok, false)
	T.ok(err)
	T.eq(G.Search:GetState(), "failed")
	T.eq(G.Search:GetSearchError(), err, "提交受限保留实际失败状态")
	S.failSearch = false
	-- 失败后的流式更新事件被忽略,不伪造新结果。
	local before = G.Results:GetCount()
	S.resultIDs = { 11 }
	Fire("LFG_LIST_UPDATE_SEARCH_RESULTS")
	T.eq(G.Results:GetCount(), before, "idle 状态忽略流式更新")
	S.resultIDs = { 11, 12, 13 }
end

do
	-- 同步事件发生在 Search 返回前时,仓库必须已经归属本次请求。
	S.syncSearch = "results"
	T.ok(G.Search:Search("3"))
	T.eq(G.Search:GetState(), "done", "同步完成事件不被提交后的初始化覆盖")
	T.eq(G:GetResultCount(), 3, "同步返回的完整结果不会随后被清空")
	S.syncSearch = "failed"
	G.Search:Search("3")
	T.eq(G.Search:GetState(), "waiting", "同步节流进入等待恢复状态")
	T.eq(G:GetSearchError(), G.L.searchThrottled:format(5), "节流原因本地化并说明自动恢复")
	T.eq(G:GetResultCount(), 0)
	S.syncSearch = nil
	G.Search:EndBrowse()
end

-- ---------------------------------------------------------------- 申请状态

do
	G.Search:Search("3", nil)
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")

	local published={}
	local refresh=G.Game.RefreshRelations
	G.Game.RefreshRelations=function(self) published[#published+1]="relations";return refresh(self) end
	local stopWatching=G:Subscribe(function(kind) if kind=="applications" then published[#published+1]="applications" end end)
	local ok = G.Applications:Apply(11, { tank = true, damage = true })
	stopWatching();G.Game.RefreshRelations=refresh
	T.same(published,{"applications"},"application changes notify consumers without refreshing an unrelated relationship service")
	T.ok(ok, "申请提交")
	T.eq(S.applyCalls[#S.applyCalls].tank, true)
	T.eq(S.applyCalls[#S.applyCalls].damage, true)
	T.eq(G.Applications:GetApplication(11).status, "applied", "提交后读回状态")
	T.ok(notifications.applications, "真实申请链通知订阅者")

	local dup = G.Applications:Apply(11, { tank = true })
	T.eq(dup, false, "重复申请被拒绝")

	-- 邀请到达 → 可接受。
	Fire("LFG_LIST_APPLICATION_STATUS_UPDATED", 11, "invited", "applied", "黑翼速通")
	T.eq(G.Applications:GetApplication(11).status, "invited")
	T.eq(G.Applications:GetApplication(11).name, "黑翼速通", "事件 groupName 记录名称")
	T.ok(G.Applications:AcceptInvite(11), "接受邀请")
	Fire("LFG_LIST_APPLICATION_STATUS_UPDATED", 11, "inviteaccepted", "invited", "黑翼速通")
	T.eq(G.Applications:GetApplication(11).status, "inviteaccepted")
	T.eq(G.Applications:GetActiveCount(), 0, "接受成功是申请终态")

	-- 原生已结束的申请在下一次同步时移除。
	table.remove(S.applications, 1)
	S.appStatus[11] = "timedout"
	Fire("LFG_LIST_APPLICATION_STATUS_UPDATED", 11, "timedout", "inviteaccepted", "黑翼速通")
	T.eq(G.Applications:GetApplication(11).status, "timedout")
end

-- A native failure during submission must never be replaced with a fake pending application.
do
 local apply,cancel=C_LFGList.ApplyToGroup,C_LFGList.CancelApplication
 local cancelled,updates=0,0
 local unsub=G:Subscribe(function(kind) if kind=="applications" then updates=updates+1 end end)
 C_LFGList.CancelApplication=function(id) cancelled=cancelled+1;cancel(id) end
 C_LFGList.ApplyToGroup=function(id)
  S.appStatus[id]="failed"
  G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",id,"failed","none")
 end
 T.ok(G:Apply(21,{damage=true}),"a submission request can finish without a Lua exception")
 T.eq(G.Applications:IsActive(21),false,"a synchronous terminal event with no native ID must not be resurrected as pending")
 T.eq(G:GetApplication(21),nil,"native-absent terminal entries are removed even while browsing")
 C_LFGList.ApplyToGroup=function() end
 T.ok(G:Apply(22,{damage=true}))
 T.eq(G:GetApplication(22),nil,"a void request without native data never manufactures an application")
 S.applications={22};S.appStatus[22]="none";S.appPending[22]="applied"
 G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",22,"none","none")
 T.ok(G.Applications:IsActive(22),"a later native pending event still becomes an active submission")
 T.eq(G.Applications:CanCancel(22),false,"role-check or submission pending entries cannot be cancelled")
 T.eq(G:Cancel(22),false);T.eq(cancelled,0,"a stale pending button does not call the cancellation API")
 S.appStatus[22]="applied";S.appPending[22]="cancelled"
 G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",22,"applied","none")
 T.eq(G.Applications:IsActive(22),false,"a pending cancellation stops occupying an active slot")
 T.eq(G.Applications:GetActiveCount(),0)
 S.appStatus[22]="timedout";S.appPending[22]="applied"
 G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",22,"timedout","applied")
 T.eq(G.Applications:IsActive(22),false,"a terminal event wins over a stale pending-applied field")
 S.applications={};G.Applications:SyncAll()
 T.eq(G:GetApplication(22),nil,"synchronization removes an absent ended entry while its page stays open")

 C_LFGList.ApplyToGroup=apply
 T.ok(G:Apply(23,{damage=true}));T.ok(G.Applications:CanCancel(23))
 local notified=updates
 T.ok(G:Cancel(23))
 T.eq(G:GetApplication(23),nil,"synchronous native cancellation without an event is read back")
 T.eq(G.Applications:GetActiveCount(),0)
 T.ok(updates>notified,"the page receives cancellation state even without a native event")

 T.ok(G:Apply(24,{damage=true}))
 C_LFGList.CancelApplication=function(id) cancelled=cancelled+1;S.appPending[id]="cancelled" end
 local before=cancelled
 T.ok(G:Cancel(24));T.eq(G:GetApplication(24).status,"applied","the native current status is not optimistically rewritten")
 T.eq(G:GetApplication(24).pendingStatus,"cancelled")
 T.eq(G.Applications:IsActive(24),false);T.eq(G:Cancel(24),false)
 T.eq(cancelled,before+1,"pending cancellation cannot submit a second request")
 local applied=#S.applyCalls
 local allowed,reason=G:Apply(24,{damage=true})
 T.eq(allowed,false,"reapplying while native cancellation is pending is rejected")
 T.eq(reason,A.GroupLocale.actionBusy);T.eq(#S.applyCalls,applied,"pending cancellation never reaches ApplyToGroup")
 local cancellationEvents=0
 local cancelUnsub=G:Subscribe(function(kind,id) if kind=="applicationCancelled" and id==24 then cancellationEvents=cancellationEvents+1 end end)
 S.appStatus[24],S.appPending[24]="cancelled",nil
 Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",24,"cancelled","applied")
 T.eq(cancellationEvents,1,"a confirmed cancellation requests one browse refresh")
 G.Applications:SyncAll();Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",24,"cancelled","cancelled")
 T.eq(cancellationEvents,1,"duplicate native cancellation snapshots never request another search")
 allowed,reason=G:Apply(24,{damage=true})
 T.eq(allowed,false,"a cancelled native search result cannot be reported as a new application")
 T.eq(reason,A.GroupLocale.applicationCancelled);T.eq(#S.applyCalls,applied)
 local cancelledClock=S.now;S.now=S.now+5;Stubs.AdvanceClock(5)
 T.eq(G:GetApplication(24),nil,"the finished local display record retires normally")
 T.eq(G:Apply(24,{damage=true}),false,"retiring the local record does not make the cancelled native result reusable")
 T.eq(#S.applyCalls,applied);S.now=cancelledClock;cancelUnsub()
 S.applications={};G.Applications:SyncAll()

 T.ok(G:Apply(25,{damage=true}))
 C_LFGList.CancelApplication=function() cancelled=cancelled+1 end
 T.ok(G:Cancel(25));T.ok(G.Applications:IsActive(25),"an unchanged native snapshot stays active until confirmation")
 S.applications={};S.appStatus[25]="none"
 T.eq(G:Cancel(25),false,"a native-absent stale row no longer submits a no-op cancellation");T.eq(G:GetApplication(25),nil,"the explicit action removes its native-absent stale row")

 T.ok(G:Apply(26,{damage=true}))
 C_LFGList.CancelApplication=function(id) cancelled=cancelled+1;cancel(id);G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",id,"cancelled","applied") end
 before=cancelled
 T.ok(G:Cancel(26));T.eq(cancelled,before+1);T.eq(G:GetApplication(26),nil,"synchronous events and cancellation readback converge without resurrecting a row")

 T.ok(G:Apply(27,{damage=true}))
 local clock=S.now;before=cancelled;S.now=clock+121
 T.ok(G.Applications:IsActive(27),"the local display deadline never fabricates a terminal native status")
 T.eq(cancelled,before,"elapsed display time does not automatically submit a cancellation")
 S.now=clock;C_LFGList.CancelApplication=cancel
 T.ok(G:Cancel(27));T.eq(G.Applications:GetActiveCount(),0)
 unsub()
end

-- Explicit cancellation must validate the current native snapshot instead of
-- leaving an old submission-pending record permanently uncancellable.
do
 local id,otherID=99030,99031
 local apply,cancel,info=C_LFGList.ApplyToGroup,C_LFGList.CancelApplication,C_LFGList.GetApplicationInfo
 local oldApplications,oldStatus,oldPending=S.applications,S.appStatus[id],S.appPending[id]
 local oldOtherStatus,oldOtherPending=S.appStatus[otherID],S.appPending[otherID]
 local cancellations,reads=0,0
 local startStatus,startPending="none","applied"
 S.applications={}
 C_LFGList.ApplyToGroup=function(target)
  local found=false;for _,entry in ipairs(S.applications) do if entry==target then found=true;break end end
  if not found then S.applications[#S.applications+1]=target end
  S.appStatus[target],S.appPending[target]=startStatus,startPending
 end
 C_LFGList.GetApplicationInfo=function(target) reads=reads+1;return info(target) end
 C_LFGList.CancelApplication=function(target) cancellations=cancellations+1;return cancel(target) end
 T.ok(G:Apply(id,{damage=true}))
 T.eq(G:GetApplication(id).pendingStatus,"applied")
 startStatus,startPending="applied",nil;T.ok(G:Apply(otherID,{damage=true}))
 local other=G:GetApplication(otherID);local beforeReads=reads
 T.eq(G.Applications:CanCancel(id),false);T.ok(G.Applications:CanCancel(otherID));T.eq(reads,beforeReads,"routine CanCancel checks never read native snapshots")
 local ok,reason=G:Cancel(id)
 T.eq(ok,false);T.eq(reason,A.GroupLocale.actionBusy)
 T.eq(cancellations,0,"a genuinely pending native submission still cannot be cancelled")
 -- The native current-state getter has advanced, while no new local status
 -- callback has been consumed. This tests the explicit-action boundary, not
 -- a claim that any particular native event is guaranteed to be omitted.
 S.appStatus[id],S.appPending[id]="applied",nil
 ok,reason=G:Cancel(id)
 T.ok(ok,"native pending has cleared, but cancellation still reports the previous action is awaiting confirmation: "..tostring(reason))
 T.eq(cancellations,1,"the explicit cancellation reaches native exactly once after submission confirmation")
 beforeReads=reads;T.eq(G:Cancel(id),false);T.eq(cancellations,1);T.eq(reads,beforeReads,"a retired record cannot submit another cancellation or create a ghost snapshot")
 local playerReads,memberReads=S.playerReads,S.memberCountReads
 local function Start()
  S.applications={otherID};S.appStatus[id],S.appPending[id]=nil,nil;G.Applications:SyncAll()
  T.ok(G:Apply(id,{damage=true}));T.ok(G.Applications:CanCancel(id))
 end
 local function OtherUnchanged()
  T.eq(G:GetApplication(otherID),other);T.eq(other.status,"applied");T.eq(other.pendingStatus,nil,"checking one cancellation never clears another application")
 end
 for _,pending in ipairs({"applied","cancelled"}) do
  Start();S.appPending[id]=pending
  local count=cancellations;beforeReads=reads
  ok,reason=G:Cancel(id)
  T.eq(ok,false);T.eq(reason,A.GroupLocale.actionBusy);T.eq(cancellations,count)
  T.eq(reads,beforeReads+1,"each explicit blocked cancellation checks only its one native application")
  T.eq(G:GetApplication(id).pendingStatus,pending,"a current native operation remains pending rather than being force-cleared")
  OtherUnchanged()
 end
 for _,status in ipairs({"invited","cancelled"}) do
  Start();S.appStatus[id]=status
  local count=cancellations
  ok,reason=G:Cancel(id)
  T.eq(ok,false);T.eq(reason,A.GroupLocale.invalidAction);T.eq(cancellations,count)
  T.eq(G:GetApplication(id).status,status,"a newer native state replaces the stale applied state without submitting cancellation")
  OtherUnchanged()
 end
 for _,missingID in ipairs({false,true}) do
  Start();S.applications={otherID};S.appStatus[id],S.appPending[id]="none",nil
  if missingID then C_LFGList.GetApplicationInfo=function(target) reads=reads+1;if target==id then return nil end;return info(target) end end
  local count=cancellations
  ok,reason=G:Cancel(id)
  T.eq(ok,false);T.eq(reason,A.GroupLocale.invalidAction);T.eq(cancellations,count)
  T.eq(G:GetApplication(id),nil,"native-absent records disappear instead of being recreated by an explicit action")
  OtherUnchanged()
  C_LFGList.GetApplicationInfo=function(target) reads=reads+1;return info(target) end
 end
 T.eq(S.playerReads,playerReads);T.eq(S.memberCountReads,memberReads,"cancel-state checks never retrieve member details")
 C_LFGList.ApplyToGroup,C_LFGList.CancelApplication,C_LFGList.GetApplicationInfo=apply,cancel,info
 S.applications,S.appStatus[id],S.appPending[id]=oldApplications,oldStatus,oldPending
 S.appStatus[otherID],S.appPending[otherID]=oldOtherStatus,oldOtherPending
 G.Applications:SyncAll()
end

-- ---------------------------------------------------------------- 招募/申请者

do
 local create,getNum=C_LFGList.CreateListing,C_LFGList.GetNumApplications
 local activeApplications=1
 C_LFGList.CreateListing=function() return false end
 C_LFGList.GetNumApplications=function() return 3,activeApplications end
 local ok,reason=G:Publish({activityID=501})
 T.eq(#G.Presets:Get(),0,"a refused publish does not create a favorite")
 T.eq(ok,false,"native creation refusal is not reported as a successful listing")
 T.eq(reason,"你还有有效的组队申请，处理完成后才能发布组队。","active applications receive a specific creation refusal")
 T.eq(G:GetListing(),nil,"a refused listing does not create a local snapshot")
 activeApplications=0
 ok,reason=G:Publish({activityID=501})
 T.eq(ok,false);T.eq(reason,A.GroupLocale.publishFailed,"historical applications do not explain an unrelated native creation failure")
 C_LFGList.CreateListing,C_LFGList.GetNumApplications=create,getNum
end

do
	local favorite=G.Presets:ToggleFavorite({activityID=501,requiredItemLevel=175})
	local ok, err = G.Listing:Publish({
		activityID = 501, requiredItemLevel = 200, isAutoAccept = false,
		isPrivateGroup = false, isCrossFactionListing = false,
	})
	T.ok(ok, "发布组队")
	T.ok(notifications.listing, "招募发布后通知订阅者,动作门面与通知分开")
	T.eq(#Stubs.FramesWithEvent("LFG_LIST_APPLICANT_UPDATED"), 1, "真实招募期间监听申请者")
	local listing = G.Listing:GetListing()
	T.ok(listing, "发布后存在招募快照")
	T.eq(listing.activityName, "黑翼之巢")
	T.eq(listing.name, "原生标题", "标题来自原生快照(不可编程提交)")
	T.eq(#G.Presets:Get(),1,"publishing never creates another favorite")
	T.eq(G.Presets:Get()[1],favorite);T.eq(favorite.requiredItemLevel,175,"publishing does not change saved requirements")

	-- 同阵营更新走 UpdateListing。
	S.activeEntry.generalPlaystyle = 2
 G.Listing:OnEntryUpdate()
	S.activeEntry.questID = 12345
 G.Listing:OnEntryUpdate()
	ok = G.Listing:Update({ activityID = 501, requiredItemLevel = 220, isCrossFactionListing = false })
	T.ok(ok, "同阵营更新组队")
	T.eq(S.createDataHistory[#S.createDataHistory].op, "update", "同阵营走 Update")
	T.eq(G.Listing:GetListing().requiredItemLevel, 220)
	T.eq(#G.Presets:Get(),1);T.eq(favorite.requiredItemLevel,175,"native entry events and successful updates do not alter favorites")
	local updateData = S.createDataHistory[#S.createDataHistory].data
	T.eq(updateData.generalPlaystyle, 2, "未编辑的原生玩法字段保留")
	T.eq(updateData.questID, 12345, "未编辑的原生任务字段保留")

	-- 跨阵营变更走先下架再创建。
	ok = G.Listing:Update({ activityID = 501, isCrossFactionListing = true })
	T.ok(ok, "跨阵营更新组队")
	T.eq(S.createDataHistory[#S.createDataHistory].op, "create", "跨阵营变更 Remove 后 Create")
	T.ok(S.removeCalls >= 1, "跨阵营变更触发下架")
	T.ok(S.activeEntry ~= nil, "更新后仍有招募")

	-- 申请者列表。
	S.applicants[701] = {
		applicantID = 701, applicationStatus = "applied", pendingApplicationStatus = nil,
		numMembers = 2, isNew = true, comment = "带朋友", displayOrderID = 2,
	}
	S.applicants[702] = {
		applicantID = 702, applicationStatus = "applied", pendingApplicationStatus = nil,
		numMembers = 1, isNew = false, comment = "", displayOrderID = 1,
	}
	S.applicantMembers[701] = {
		{ name = "申请甲-晨风号角", class = "DEATHKNIGHT", localizedClass = "死亡骑士", level = 80, itemLevel = 210, tank = true, damage = true, assignedRole = "DAMAGER", specID = 252 },
		{ name = "申请乙-银松森林", class = "PALADIN", localizedClass = "圣骑士", level = 80, itemLevel = 205, healer = true },
	}
	S.applicantMembers[702] = {
		{ name = "申请丙-晨风号角", class = "MAGE", localizedClass = "法师", level = 80, itemLevel = 220, damage = true, dungeonScore = 2600 },
	}
	Fire("LFG_LIST_APPLICANT_LIST_UPDATED")
	local ids = G.Applicants:GetApplicants()
	T.eq(table.concat(ids, ","), "702,701", "非新申请在前,再按 displayOrderID")
	local applicant = G.Applicants:GetApplicant(701)
	T.eq(#applicant.members, 2, "多成员申请成组")
	T.eq(applicant.members[1].nameKey, "申请甲-晨风号角")
	T.eq(applicant.members[2].nameKey, "申请乙-银松森林")
	local dk=applicant.members[1]
	T.eq(dk.requestedRoles.TANK,true,"邪恶专精申请者保留报名坦克")
	T.eq(dk.requestedRoles.DAMAGER,true,"同一申请同时保留报名输出")
	T.eq(dk.requestedRoles.HEALER,false)
	T.eq(dk.specID,252,"报名职责不改写当前邪恶专精")
	T.eq(dk.assignedRole,"DAMAGER","原生分配职责与报名职责分别保留")
	local requested=dk.requestedRoles
	S.applicantMembers[701][1].tank=false
	Fire("LFG_LIST_APPLICANT_UPDATED",701)
	T.eq(dk.requestedRoles,requested,"刷新复用报名职责集合")
	T.eq(dk.requestedRoles.TANK,false,"取消的报名职责不会残留")
	T.eq(dk.requestedRoles.DAMAGER,true)

	-- 邀请防重入。
	T.ok(G.Applicants:Invite(701), "邀请提交")
	T.eq(G.Applicants:Invite(701), false, "在途动作防重入")
	Fire("LFG_LIST_APPLICANT_UPDATED", 701)
	T.eq(G.Applicants:Invite(701), false, "重复原生事件不恢复在途动作")
 S.applicants[701].applicationStatus="invited";Fire("LFG_LIST_APPLICANT_UPDATED",701)
 T.eq(G.Applicants:GetApplicant(701).status,"invited","原生状态确认邀请")

	-- 结束招募:下架后由原生事件确认并清空申请者。
	T.ok(G.Listing:RemoveListing(), "结束招募")
	Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", nil)
	T.eq(G.Listing:GetListing(), nil)
	T.eq(G.Applicants:GetCount(), 0, "招募结束清空申请者")
	T.eq(#Stubs.FramesWithEvent("LFG_LIST_APPLICANT_UPDATED"), 0, "招募结束停止申请者监听")
	G.Presets:Remove(favorite);T.eq(#G.Presets:Get(),0)
end

-- ---------------------------------------------------------------- 大秘境历史

do
 -- Confirmed terminal rows retire while the same creation view remains open.
 local clock=S.now
 local function Advance(seconds) S.now=S.now+seconds;Stubs.AdvanceClock(seconds) end
 local getInfo=C_LFGList.GetApplicantInfo;local reads,updates,missingInfo=0,0,nil
 local availabilityRequests=S.availabilityRequests
 C_LFGList.GetApplicantInfo=function(id) reads=reads+1;if id~=missingInfo then return getInfo(id) end end
 local savedApplicants,savedMembers=S.applicants,S.applicantMembers
 S.applicants={};S.applicantMembers={};S.activeEntry={activityIDs={501},name="Retirement test"}
 Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",true)
 local view={};G:Attach(view,"create")
 for _,id in ipairs({8501,8502,8503}) do
  S.applicants[id]={applicationStatus=id==8503 and "invited" or "applied",numMembers=1,displayOrderID=id}
  S.applicantMembers[id]={{name="Retirement"..id.."-Away",class="MAGE",damage=true}}
 end
 G.Applicants:RefreshList(true)
 local unsubscribe=G:Subscribe(function(kind) if kind=="applicants" then updates=updates+1;G:GetApplicants() end end)
 for id,status in pairs({[8501]="cancelled",[8502]="declined"}) do S.applicants[id].applicationStatus=status;Fire("LFG_LIST_APPLICANT_UPDATED",id) end
 T.eq(#G:GetApplicants(),3,"confirmed applicant results remain briefly visible")
 Stubs.AdvanceClock(0) -- Flush the display task before counting expiry work.
 local expiryTimers=Stubs.PendingTimers()
 Advance(4);Fire("LFG_LIST_APPLICANT_UPDATED",8501);G.Applicants:RefreshList(true)
 Stubs.AdvanceClock(0)
 local before,readBefore=updates,reads
 Advance(1)
 T.eq(G:GetApplicant(8501),nil,"a cancelled applicant disappears after five seconds without leaving the page")
 T.eq(expiryTimers,1,"multiple finished applicant rows share one expiry timer")
 T.eq(G:GetApplicant(8502),nil,"a declined applicant expires in the same batch")
 T.eq(updates,before+1,"one expiry batch produces one applicant notification")
 T.eq(reads,readBefore,"expiry only removes local rows, without polling native applicants")
 T.same(G:GetApplicants(),{8503});T.eq(Stubs.PendingTimers(),0)
 G.Applicants:RefreshList(true);Fire("LFG_LIST_APPLICANT_UPDATED",8501)
 T.eq(G:GetApplicant(8501),nil,"a repeated terminal native snapshot does not resurrect an expired row")
 missingInfo=8502;Fire("LFG_LIST_APPLICANT_UPDATED",8502);missingInfo=nil;G.Applicants:RefreshList(true)
 T.eq(G:GetApplicant(8502),nil,"temporarily unavailable details do not end an ID still present in the native applicant list")
 S.applicants[8501].applicationStatus="applied";Fire("LFG_LIST_APPLICANT_UPDATED",8501);G.Alerts:Stop()
 T.eq(G:GetApplicant(8501).status,"applied","a new applied round can reuse a retired applicant ID")
 S.applicants[8501].pendingApplicationStatus="cancelled";Fire("LFG_LIST_APPLICANT_UPDATED",8501)
 Advance(6)
 T.ok(G:GetApplicant(8501),"pending cancellation is not a confirmed terminal state")
 T.eq(G:GetApplicant(8503).status,"invited","an invitation is never retired by the five-second display deadline")
 S.applicants[8501].applicationStatus="cancelled";S.applicants[8501].pendingApplicationStatus=nil;Fire("LFG_LIST_APPLICANT_UPDATED",8501)
 Advance(2);S.applicants[8502].applicationStatus="applied";Fire("LFG_LIST_APPLICANT_UPDATED",8502);G.Alerts:Stop()
 S.applicants[8502].applicationStatus="declined";Fire("LFG_LIST_APPLICANT_UPDATED",8502)
 Advance(3)
 T.eq(G:GetApplicant(8501),nil);T.ok(G:GetApplicant(8502),"the next deadline keeps its own remaining retention time")
 T.eq(Stubs.PendingTimers(),1,"only the next applicant expiry remains scheduled")
 S.applicants[8502]=nil;G.Applicants:RefreshList(true)
 Stubs.AdvanceClock(0)
 T.eq(G:GetApplicant(8502),nil,"native absence removes an ended applicant before five seconds")
 T.eq(Stubs.PendingTimers(),0,"removing the last finished native ID cancels expiry")
 S.applicants[8504]={applicationStatus="failed",numMembers=1,displayOrderID=8504};S.applicantMembers[8504]={{name="Failed-Away",class="MAGE"}}
 Fire("LFG_LIST_APPLICANT_UPDATED",8504);Stubs.AdvanceClock(0);T.eq(Stubs.PendingTimers(),1)
 S.activeEntry=nil;Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 T.eq(Stubs.PendingTimers(),0,"ending the listing cancels applicant retirement")
 Advance(5);T.eq(#G:GetApplicants(),0)
 unsubscribe();G:Detach(view);C_LFGList.GetApplicantInfo=getInfo
 S.applicants,S.applicantMembers=savedApplicants,savedMembers;S.now=clock;S.availabilityRequests=availabilityRequests
end

do
 -- My applications still release active slots immediately; only retained records expire.
 local clock=S.now;local function Advance(seconds) S.now=S.now+seconds;Stubs.AdvanceClock(seconds) end
 local getInfo=C_LFGList.GetApplicationInfo;local reads,updates=0,0
 C_LFGList.GetApplicationInfo=function(id) reads=reads+1;return getInfo(id) end
 S.applications={8601,8602,8603,8604}
 for _,id in ipairs(S.applications) do S.appStatus[id]="applied";S.appPending[id]=nil end
 S.appStatus[8603]="invited";S.appPending[8604]="cancelled"
 G.Applications:SyncAll()
 local unsubscribe=G:Subscribe(function(kind) if kind=="applications" then updates=updates+1;G:GetApplications() end end)
 for id,status in pairs({[8601]="cancelled",[8602]="declined"}) do S.appStatus[id]=status;Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",id,status,"applied") end
 T.eq(G.Applications:GetActiveCount(),1,"confirmed terminals immediately stop occupying application slots")
 T.eq(Stubs.PendingTimers(),1,"finished applications share one expiry timer")
 Advance(4);Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",8601,"cancelled","cancelled");G.Applications:SyncAll()
 local before,readBefore=updates,reads
 Advance(1)
 T.eq(G:GetApplication(8601),nil,"finished applications are released while the browse view remains open")
 T.eq(G:GetApplication(8602),nil);T.eq(updates,before+1,"application expiry emits one batched notification")
 T.eq(reads,readBefore,"retiring applications never polls native state")
 T.eq(Stubs.PendingTimers(),0)
 G.Applications:SyncAll();Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",8601,"cancelled","cancelled")
 T.eq(G:GetApplication(8601),nil,"a repeated terminal application snapshot cannot resurrect a retired record")
 S.appPending[8602]="applied";G.Applications:SyncAll()
 T.eq(G:GetApplication(8602),nil,"stale pending-applied data cannot revive a confirmed terminal")
 S.appStatus[8601]="applied";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",8601,"applied","cancelled")
 T.ok(G.Applications:IsActive(8601),"a new applied round reuses the original application ID")
 Advance(6)
 T.eq(G:GetApplication(8603).status,"invited","invited applications do not expire on a local retirement deadline")
 T.ok(G:GetApplication(8604),"pending cancellation remains until a native confirmation or native removal")
 T.ok(G.Applications:IsActive(8601))
 S.appStatus[8601]="failed";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",8601,"failed","applied")
 T.eq(Stubs.PendingTimers(),1)
 S.applications={};G.Applications:SyncAll()
 T.eq(Stubs.PendingTimers(),0,"native absence cancels the final application expiry")
 T.eq(#G:GetApplications(),0)
 unsubscribe();C_LFGList.GetApplicationInfo=getInfo;S.now=clock
end

do
	-- 进行中的秘境:开始 → 采集 → 完成 → 写入。
	local oldSelected, oldInfo = C_SpecializationInfo.GetSpecialization, C_SpecializationInfo.GetSpecializationInfo
	C_SpecializationInfo.GetSpecialization = function() return 1 end
	C_SpecializationInfo.GetSpecializationInfo = function(index)
		if index == 1 then return 73, "武器" end
	end
	Stubs.SetUnit("party1", { name = "队友甲", realm = "晨风号角", class = "PALADIN", classID = 2, guid = "P-1" })
	Stubs.SetUnit("party2", { name = "队友乙", realm = "银松森林", class = "MAGE", classID = 1, guid = "P-2" })
	Stubs.SetInspectSpec("party1", 66)
	Stubs.SetInspectSpec("party2", 0)
	S.activeMap = 502
	S.keystoneLevel = 10

	Fire("CHALLENGE_MODE_START", 502)
	local active = G.History:GetActiveRun()
	T.ok(active, "run 开始")
	T.eq(active.mapName, "测试秘境·502")
	T.eq(active.level, 10, "层数来自钥石信息")
	T.eq(#active.members, 3, "含自己在内 3 名成员")
	local activeSelf
	for _, member in ipairs(active.members) do if member.isSelf then activeSelf = member end end
	T.eq(activeSelf and activeSelf.specID, 73, "历史记录使用自身本地专精 API，不读 inspect")
	T.eq(G.charDB.activeRun.id, active.id, "进行中基线直接持久到角色存档")
	Stubs.SetTime(active.startedAt + 60)
	Fire("CHALLENGE_MODE_START", 502)
	T.eq(G.History:GetActiveRun().id, active.id, "同一次 START 交接不重建run")
	T.eq(G.History:GetActiveRun().startedAt, active.startedAt, "重复开始保留原开始时间")
	local selfMember
	for _, m in ipairs(active.members) do
		if m.isSelf then selfMember = m end
	end
	T.eq(selfMember and selfMember.name, "本人", "成员含自己并标注")

	-- 中途加入的成员在队伍事件中补录。
	Stubs.SetUnit("party3", { name = "队友丙", realm = "晨风号角", class = "WARRIOR", classID = 1, guid = "P-3" })
	Fire("GROUP_ROSTER_UPDATE")
	T.eq(#G.History:GetActiveRun().members, 4, "中途加入成员补录")
	-- 重复队伍事件不重复记录。
	Fire("GROUP_ROSTER_UPDATE")
	T.eq(#G.History:GetActiveRun().members, 4, "按 key 去重")
	local rosterReads, inspectRequests = 0, #Stubs.InspectRequests()
	local getRoster = G.Roster.Get
	G.Roster.Get = function(self, ...) rosterReads = rosterReads + 1; return getRoster(self, ...) end
	for _, callback in pairs(specCallbacks) do callback(65, "HEALER", "MELEE", "队友乙-银松森林", "") end
	G.Roster.Get = getRoster
	local updatedAway
	for _, member in ipairs(G.History:GetActiveRun().members) do if member.name == "队友乙" then updatedAway = member end end
	T.eq(updatedAway and updatedAway.specID, 65, "LibSpecialization 广播补齐活动历史中的空专精")
	G.History:OnSpecUpdate("队友甲-晨风号角", 70)
	local retainedSpec
	for _, member in ipairs(G.History:GetActiveRun().members) do if member.name == "队友甲" then retainedSpec = member.specID end end
	T.eq(retainedSpec, 66, "晚到更新不覆盖记录时已取得的专精")
	T.eq(rosterReads, 0, "历史专精更新不读取整张 roster")
	T.eq(#Stubs.InspectRequests(), inspectRequests, "历史专精更新不发起新检视")
	Stubs.SetUnit("party2", nil)
	Fire("GROUP_ROSTER_UPDATE")

	-- 只重载 History 文件模拟 /reload 后的局部内存丢失,角色存档保持。
	local beforeReload = G.History:GetActiveRun()
	Stubs.SetUnit("party3", nil)
	Load.addon("LycheeGroup_Group", "History.lua")
	G.History:Restore()
	local afterReload = G.History:GetActiveRun()
	T.eq(afterReload.id, beforeReload.id, "恢复复用同一个run身份")
	T.eq(afterReload.startedAt, beforeReload.startedAt, "恢复保留原开始时间")
	T.eq(#afterReload.members, 4, "重载后仍保留此前离队成员")
	T.eq(afterReload.members[4].name, "队友丙")
	G.History:Restore()
	T.eq(G.History:GetActiveRun().id, beforeReload.id, "重复恢复不生成新run")

	Fire("CHALLENGE_MODE_COMPLETED")
	T.eq(G.History:GetActiveRun(), nil, "完成后无进行中 run")
	T.eq(G.charDB.activeRun, nil, "完成后清理持久待定基线")
	T.eq(#G.charDB.runs, 1, "完成 run 写入历史")
	local run = G.History:GetHistory()[1]
	T.eq(run.completedAt >= run.startedAt, true)
	local memberA, memberSelf
	for _, m in ipairs(run.members) do
		if m.name == "队友甲" then memberA = m end
		if m.isSelf then memberSelf = m end
	end
	T.eq(memberA and memberA.specID, 66, "已有专精数据的成员记录专精")
	T.eq(memberSelf and memberSelf.specID, 73, "完成记录保留自身本地专精")
	G.History:OnSpecUpdate("队友乙-银松森林", 70)
	local completedAway
	for _, member in ipairs(run.members) do if member.name == "队友乙" then completedAway = member end end
	T.eq(completedAway and completedAway.specID, 65, "完成 run 不被之后的广播追溯改写")
	T.eq(#Stubs.FramesWithEvent("CHALLENGE_MODE_COMPLETED"), 0, "run 结束退订监听")
	T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"), 1, "run结束后可见页面仍持有队伍监听")
	Stubs.SetUnit("party2", { name = "队友乙", realm = "银松森林", class = "MAGE", classID = 1, guid = "P-2" })
	S.challengeActive = false -- 地图信息仍可用,但挑战已经结束。
	G.History:Restore()
	Fire("CHALLENGE_MODE_COMPLETED")
	T.eq(#G.charDB.runs, 1, "完成后重开与重复完成不写入第二条run")
	S.challengeActive = nil

	-- 未完成即离开:丢弃,不写入。
	S.activeMap = 503
	Fire("CHALLENGE_MODE_START", 503)
	T.ok(G.History:GetActiveRun(), "第二个 run 开始")
	S.activeMap = nil
	Fire("GROUP_ROSTER_UPDATE")
	Fire("PLAYER_ENTERING_WORLD")
	T.eq(G.History:GetActiveRun(), nil, "离开秘境丢弃待定 run")
	T.eq(#G.charDB.runs, 1, "未完成 run 不写入历史")

	-- 活动中重登:Restore 恢复基线(party3 已离场)。
	S.activeMap = 502
	Stubs.SetUnit("party3", nil)
	G.History:Restore()
	local restored = G.History:GetActiveRun()
	T.ok(restored, "重登恢复进行中 run")
	T.eq(#restored.members, 3, "恢复时采集当前在场成员")
	S.activeMap = nil
	Fire("CHALLENGE_MODE_COMPLETED")
	T.eq(#G.charDB.runs, 2, "恢复后的完成同样写入")
	T.eq(G.charDB.activeRun, nil)

	-- 重置后的相同地图/层数是新run,不能沿用上一次基线。
	S.activeMap = 502
	Fire("CHALLENGE_MODE_START", 502)
	local resetID = G.History:GetActiveRun().id
	Fire("CHALLENGE_MODE_RESET", 502)
	T.eq(G.charDB.activeRun, nil, "RESET 清理未完成基线")
	Fire("CHALLENGE_MODE_START", 502)
	T.ok(G.History:GetActiveRun().id ~= resetID, "同地图重新开钥匙建立新run")
	S.activeMap = nil
	Fire("PLAYER_ENTERING_WORLD")
	S.activeMap, S.challengeActive = 504, false
	Fire("CHALLENGE_MODE_START", 504)
	T.eq(G.History:GetActiveRun(), nil, "非进行中挑战不采集无关场景")
	S.activeMap, S.challengeActive = nil, nil

	local history = G.History:GetHistory()
	T.eq(history[1].id ~= history[2].id, true, "run id 唯一")
	T.eq(history[1].completedAt >= history[2].completedAt, true, "完成时间倒序")

	Stubs.SetUnit("party1", nil)
	Stubs.SetUnit("party2", nil)
	Stubs.SetUnit("party3", nil)
	Stubs.SetTime(nil)
	C_SpecializationInfo.GetSpecialization, C_SpecializationInfo.GetSpecializationInfo = oldSelected, oldInfo
end

-- ---------------------------------------------------------------- 公开门面

do
	local completed=#G:GetHistory()
	S.activeMap=502
	A:SetSetting("history",false)
	A:SetSetting("history",true)
	T.ok(G:GetActiveRun(),"enabling history restores an ongoing native run through the loaded Group")
	A:SetSetting("history",false)
	T.eq(G:GetActiveRun(),nil,"disabling history discards the pending run immediately")
	T.eq(G.charDB.activeRun,nil,"disabling history also clears the saved pending baseline")
	T.eq(#Stubs.FramesWithEvent("CHALLENGE_MODE_COMPLETED"),0,"disabling history releases the run events")
	T.eq(#G:GetHistory(),completed,"changing history preferences never writes an unfinished run")
	S.activeMap=nil
	A:SetSetting("history",true)
end

do
	-- UI 平铺合同:GetActivities 目录与各所有者方法的委托。
	local raids = G:GetActivities("3")
	T.eq(#raids, 1, "团本目录含分类 3 活动")
	T.eq(raids[1].name, "黑翼之巢", "活动显示副本完整名称，不只显示难度")
	local mplus = G:GetActivities("seasonDungeon")
	T.eq(#mplus, 3, "赛季地图目录包含原生全部难度")
	T.eq(#G:GetActivities("nope"), 0, "未知分类返回空表")

	for _, name in ipairs({ "SetFilters", "GetResults", "GetResult", "GetApplications",
		"Apply", "Cancel", "AcceptInvite", "DeclineInvite", "GetListing", "Publish", "Update",
		"RemoveListing", "GetApplicants", "GetApplicant", "Invite", "Decline", "GetHistory",
		"GetActiveRun", "Subscribe" }) do
		T.eq(type(G[name]), "function", "门面方法 " .. name)
	end
	T.eq(type(G.Search), "table", "搜索服务保持表(门面无同名方法)")
	T.eq(type(G.Search.Search), "function", "搜索经服务调用")

	-- 门面委托链路:搜索 → 事件 → 结果。
	S.nativeSearchText="毒牙祭坛（史诗钥石）"
	local ok = G.Search:Search("3", nil)
	T.ok(ok)
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	T.ok(#G:GetResults() >= 1, "门面搜索→结果链路通")

	-- 流式更新:搜索会话建立后,引擎持续增删结果,按代次全量重读。
	S.results[14] = {
		searchResultID = 14, activityIDs = { 501 }, name = "新出现的队伍", comment = "",
		leaderName = "新团长-晨风号角", numMembers = 2, age = 5,
		requiredItemLevel = 0, autoAccept = false, isDelisted = false,
	}
	S.resultIDs[#S.resultIDs + 1] = 14
	Fire("LFG_LIST_UPDATE_SEARCH_RESULTS")
	S.now=S.now+.2
	G.Game.frame:GetScript("OnUpdate")()
	T.eq(G.Results:GetCount(), 4, "流式更新提交新增结果")
	T.ok(G.Results:GetResult(14) ~= nil, "新队伍可见")
end

-- ---------------------------------------------------------------- 可用性刷新

do
	-- 同次会话的视图共享目录请求，读目录与处理可用性事件都不重复请求。
	T.eq(S.availabilityRequests, 1, "all views share one activity request per session")
	T.eq(#G:GetActivities("3"), 1, "缓存命中不重复请求")
	T.eq(S.availabilityRequests, 1, "缓存命中不再请求")

	-- 可用性事件清缓存，后续读取按最新原生数据重建目录。
	ACTIVITY[105] = { orderIndex=20, fullName = "旧团本（普通）", shortName = "普通", categoryID = 3, isCurrentRaidActivity = false, maxNumPlayers = 30 }
	Fire("LFG_LIST_AVAILABILITY_UPDATE")
	T.eq(#G:GetActivities("3"), 2, "刷新后目录重建")
	T.eq(G:GetActivities("3")[1].id, 501, "当前团本排在较小 ID 的旧团本之前")
	T.eq(G:GetActivities("3")[2].name, "旧团本（普通）")
	T.eq(S.availabilityRequests, 1, "可用性事件重建不产生请求循环")
	ACTIVITY[105] = nil
	Fire("LFG_LIST_AVAILABILITY_UPDATE")
end

-- ---------------------------------------------------------------- 浏览与后台业务生命周期

do
	local ok = G:Apply(11, { tank = true })
	T.ok(ok, "关闭前存在真实活动申请")
	local app = G:GetApplication(11)
	T.eq(app.name, "黑翼速通", "申请独立保存必要队伍摘要")
	local secondView = {}
	G:Attach(secondView, "search")
	G:Detach(searchView)
	T.ok(G:GetResultCount() > 0, "另一个浏览消费者仍在时保留完整结果")
	G:Detach(secondView)
	local requested=S.availabilityRequests
	local cached=G.Catalog:GetActivities("3")
	T.eq(Stubs.FireEvent("LFG_LIST_AVAILABILITY_UPDATE"),1,"native activity changes remain observed while the window is closed")
	T.ok(G.Catalog:GetActivities("3")~=cached,"a hidden native update invalidates the existing catalog")
	T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),0,"无页面且无进行中run时释放队伍监听")
	T.eq(G:GetResultCount(), 0, "最后一个浏览消费者离开后释放全部搜索结果")
	T.eq(G.Search:GetState(), "idle", "关闭结束搜索会话")
	T.eq(G:GetApplication(11), app, "清搜索结果不取消或复制申请")
	T.eq(app.comment, nil, "申请不保留整条搜索说明")
	T.eq(#Stubs.FramesWithEvent("LFG_LIST_UPDATE_SEARCH_RESULTS"), 0, "隐藏后停止搜索流式监听")
	T.eq(#Stubs.FramesWithEvent("LFG_LIST_SEARCH_RESULT_UPDATED"), 1, "隐藏后只为活动申请保留单条结果监听")
	local reads = S.resultReads
	T.eq(Stubs.FireEvent("LFG_LIST_UPDATE_SEARCH_RESULTS"), 0, "原生更新不再触达搜索处理器")
	G:OnEvent("LFG_LIST_UPDATE_SEARCH_RESULTS")
	T.eq(S.resultReads, reads, "直接迟到事件也不读取隐藏结果")
	T.eq(#Stubs.FramesWithEvent("LFG_LIST_APPLICATION_STATUS_UPDATED"), 1, "活动申请仍由最小业务入口推进")
	Fire("LFG_LIST_APPLICATION_STATUS_UPDATED", 11, "invited", "applied", "黑翼速通")
	T.eq(G:GetApplication(11).status, "invited", "隐藏后继续收到邀请")
	T.ok(G:AcceptInvite(11), "独立申请不依赖结果仓库即可接受邀请")
	Fire("LFG_LIST_APPLICATION_STATUS_UPDATED", 11, "inviteaccepted", "invited", "黑翼速通")
	T.eq(G:GetApplication(11), nil, "隐藏时终态申请释放摘要")
	T.eq(#Stubs.FramesWithEvent("LFG_LIST_SEARCH_RESULT_UPDATED"), 0, "最后一条活动申请结束后释放单条结果监听")
	S.applications = {}

	-- 本窗口关闭后在原生界面重新发布,最小入口仍能接管申请者。
	S.activeEntry = { activityIDs = { 501 }, name = "原生新队伍" }
	Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", true)
	T.eq(#Stubs.FramesWithEvent("LFG_LIST_APPLICANT_UPDATED"), 1, "原生招募唤醒申请者业务")
	S.activeEntry = nil
	Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE", false)
	T.eq(#Stubs.FramesWithEvent("LFG_LIST_APPLICANT_UPDATED"), 0, "原生招募结束后重新退订")
	T.eq(G.Applicants:GetCount(), 0)

	G:Attach(searchView, "search")
	T.eq(S.availabilityRequests,requested,"reopening uses the native activity cache without another global refresh request")
	T.ok(G.Search:Search("3"), "重开可发起下一轮真实搜索")
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	T.ok(G:GetResultCount() > 0, "重新建立事件和完整结果")
	G:Detach(searchView)
	T.eq(G:GetResultCount(), 0)
end

-- Current-group display reads the full roster without recording or inspecting it.
Stubs.SetUnit("party1",{name="当前治疗",realm="晨风号角",class="PRIEST",role="HEALER",leader=true})
local roster=G:GetRoster()
T.eq(#roster,2)
T.eq(roster[2].nameKey,"当前治疗-晨风号角")
T.eq(roster[2].assignedRole,"HEALER")
T.eq(roster[2].isLeader,true)
Stubs.SetUnit("party1",nil)
do
 -- Native raid aliases still identify the local player; inspect data is not self data.
 local player={name="本人",realm="晨风号角",class="PALADIN",classID=2,guid="P-0",role="NONE",subgroup=5}
 local selected,reads,inspectReads=1,0,{}
 local getSpec,getInfo,getInspect=C_SpecializationInfo.GetSpecialization,C_SpecializationInfo.GetSpecializationInfo,C_SpecializationInfo.GetInspectSpecialization
 local groupCount,averageLevel=GetNumGroupMembers,GetAverageItemLevel
 Stubs.SetUnit("player",player);Stubs.SetUnit("raid2",player)
 Stubs.SetUnit("raid1",{name="未检视队友",realm="晨风号角",class="PRIEST",classID=5,guid="P-1"})
 GetNumGroupMembers=function() return 2 end
 GetAverageItemLevel=function() return 250,248 end
 C_SpecializationInfo.GetSpecialization=function() reads=reads+1;return selected end
 C_SpecializationInfo.GetSpecializationInfo=function(index)
  if index==1 then return 65,"神圣",nil,135920,"HEALER" end
  if index==2 then return 66,"防护",nil,236264,"TANK" end
 end
 C_SpecializationInfo.GetInspectSpecialization=function(unit) inspectReads[#inspectReads+1]=unit;return 0 end
 local view={};G:Attach(view,"create")
 local members=G:GetRoster()
 T.eq(#members,2);T.eq(members[2].unit,"raid2")
 T.eq(members[2].specID,65,"the player raid alias uses the actual selected player specialization")
 T.eq(members[2].assignedRole,"HEALER","an unassigned player uses the current specialization role")
 T.eq(members[2].subgroup,5,"roster subgroup comes from the native raid slot, not the member index")
 T.eq(members[2].itemLevel,248,"the player raid alias also uses equipped player item level")
 T.eq(members[1].specID,nil,"another member without inspect data remains unknown")
 T.same(inspectReads,{"raid1"},"the local raid alias never goes through inspect")
 T.eq(G:GetRoster(),members);T.eq(reads,1,"unchanged roster reuses its specialization snapshot")
 local refreshed
 local unsubscribe=G:Subscribe(function(kind) if kind=="roster" then refreshed=G:GetRoster() end end)
 selected=2;Fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED");Stubs.AdvanceClock(0)
 T.eq(refreshed and refreshed[2].specID,66,"the native active-player specialization event refreshes visible roster consumers")
 T.eq(refreshed[2].assignedRole,"TANK","an unassigned role follows specialization changes")
 T.eq(refreshed[1].specID,nil,"self specialization never fills another member's missing data")
 selected=1;player.role="DAMAGER";Fire("PLAYER_SPECIALIZATION_CHANGED","player");Stubs.AdvanceClock(0)
 T.eq(refreshed[2].specID,65,"the unit specialization event also refreshes the raid-alias player")
 T.eq(refreshed[2].assignedRole,"DAMAGER","an explicitly assigned role remains authoritative")
 T.eq(#Stubs.FramesWithEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED"),1)
 unsubscribe();G:Detach(view)
 T.eq(#Stubs.FramesWithEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED"),0,"self specialization tracking stops when the create view leaves")
 C_SpecializationInfo.GetSpecialization,C_SpecializationInfo.GetSpecializationInfo,C_SpecializationInfo.GetInspectSpecialization=getSpec,getInfo,getInspect
 GetNumGroupMembers,GetAverageItemLevel=groupCount,averageLevel
 Stubs.SetUnit("raid1",nil);Stubs.SetUnit("raid2",nil)
 Stubs.SetUnit("player",{name="本人",realm="晨风号角",class="WARRIOR",classID=1,guid="P-0"})
 G:InvalidateRoster()
end

-- Assigned roles change independently of specialization and roster membership.
do
 local view={};local player={name="本人",realm="晨风号角",class="WARRIOR",classID=1,guid="P-0",role="TANK"}
 Stubs.SetUnit("player",player);G:Attach(view,"create")
 T.eq(G:GetRoster()[1].assignedRole,"TANK")
 local updates,role=0
 local stop=G:Subscribe(function(kind) if kind=="roster" then updates=updates+1;role=G:GetRoster()[1].assignedRole end end)
 T.eq(#Stubs.FramesWithEvent("PLAYER_ROLES_ASSIGNED"),1,"only the create view consumes assigned role events")
 player.role="HEALER";Stubs.FireEvent("PLAYER_ROLES_ASSIGNED");Stubs.AdvanceClock(0)
 T.eq(updates,1);T.eq(role,"HEALER","the real cached roster refreshes after role assignment")
 stop();G:Detach(view)
 T.eq(#Stubs.FramesWithEvent("PLAYER_ROLES_ASSIGNED"),0,"leaving the create view releases the role event")
 Stubs.SetUnit("player",{name="本人",realm="晨风号角",class="WARRIOR",classID=1,guid="P-0"});G:InvalidateRoster()
end

-- A fresh teammate has no inspect cache: prefer LibSpecialization, then inspect.
do
 local view={}
 local function sync(spec,name) for _,callback in pairs(specCallbacks) do callback(spec,"HEALER","MELEE",name,"unused talents") end end
 local function advance(seconds) S.now=S.now+seconds;Stubs.AdvanceClock(seconds) end
 Stubs.SetUnit("party1",{name="同步队友",realm="晨风号角",class="PALADIN",classID=2,guid="LIB-1"})
 Stubs.SetUnit("party2",{name="检视队友",realm="晨风号角",class="PALADIN",classID=2,guid="NATIVE-2"})
 Stubs.SetInspectSpec("party1",0);Stubs.SetInspectSpec("party2",0)
 local start=#Stubs.InspectRequests()
 G:Attach(view,"create")
 G:GetRoster()
 sync(65,"同步队友")
 local members=G:GetRoster()
 T.eq(members[2].specID,65,"LibSpecialization fills a teammate with no native inspect cache")
 advance(1)
 T.eq(#Stubs.InspectRequests(),start+1,"only the teammate missing library data receives an inspect request")
 T.eq(Stubs.InspectRequests()[start+1],"party2")
 Stubs.SetInspectSpec("party2",66);Fire("INSPECT_READY","NATIVE-2")
 members=G:GetRoster()
 T.eq(members[3].specID,66,"matching INSPECT_READY fills the missing specialization")
 Stubs.SetInspectSpec("party1",70);G:InvalidateRoster()
 T.eq(G:GetRoster()[2].specID,65,"library data has priority over native inspect data")
 sync(70,"同步队友")
 T.eq(G:GetRoster()[2].specID,70,"a library specialization event refreshes existing rows")
 sync(257,"不在队里的名字")
 T.eq(#G:GetRoster(),3,"messages from outside the current roster are ignored")
 Stubs.SetInspectSpec("party2",0)
 Fire("PLAYER_SPECIALIZATION_CHANGED","party2")
 T.eq(G:GetRoster()[3].specID,nil,"a specialization change invalidates the old native value")
 advance(2)
 T.eq(#Stubs.InspectRequests(),start+2,"the changed teammate is queried once")
 local pending,rosterUpdates=G.Roster.pending,0
 local unsubscribe=G:Subscribe(function(kind) if kind=="roster" then rosterUpdates=rosterUpdates+1;G:GetRoster() end end)
 Fire("INSPECT_READY","OLD-GUID")
 T.eq(rosterUpdates,0,"an unrelated inspect response does not notify or rebuild the current roster")
 T.eq(G.Roster.pending,pending,"an unrelated response does not release the current inspect request")
 T.eq(G:GetRoster()[3].specID,nil,"an unrelated inspect response cannot complete this teammate")
 Fire("INSPECT_READY","LIB-1")
 Stubs.AdvanceClock(0)
 T.eq(rosterUpdates,1,"a current teammate inspected by another consumer still updates the roster")
 T.eq(G.Roster.pending,pending,"another teammate's response keeps the current request intact")
 Stubs.SetUnit("party2",nil);Fire("INSPECT_READY","NATIVE-2")
 T.eq(G.Roster.pending,nil,"the owned response still releases its request after the member has left")
 T.eq(#G:GetRoster(),2)
 unsubscribe()
 G:Detach(view)
 local afterClose=#Stubs.InspectRequests()
 advance(10)
 T.eq(#Stubs.InspectRequests(),afterClose,"closing the view cancels pending inspect work")
 T.eq(#Stubs.FramesWithEvent("INSPECT_READY"),0)
 Stubs.SetUnit("party1",nil);Stubs.SetUnit("party2",nil)
 G:InvalidateRoster()
end

-- Joined-roster item levels use existing native values and current-GUID
-- snapshots. Missing item levels never create additional inspect requests.
do
 local average,inspectLevel,inspectSpec,secretCheck=GetAverageItemLevel,C_PaperDollInfo.GetInspectItemLevel,C_SpecializationInfo.GetInspectSpecialization,issecretvalue
 local secret=setmetatable({},{__lt=function() error("secret comparison") end,__le=function() error("secret comparison") end})
 issecretvalue=function(value) return rawequal(value,secret) or secretCheck and secretCheck(value) end
 local equipped=631.5;local levels={party1=625.75,party2=0};local averageReads,levelReads=0,0
 GetAverageItemLevel=function() averageReads=averageReads+1;return 999,equipped,1000 end
 C_PaperDollInfo.GetInspectItemLevel=function(unit) levelReads=levelReads+1;return levels[unit] end
 C_SpecializationInfo.GetInspectSpecialization=function() return 0 end
 Stubs.SetUnit("party1",{name="装等队友",realm="晨风号角",class="PALADIN",classID=2,guid="ILVL-A"})
 Stubs.SetUnit("party2",{name="未知队友",realm="晨风号角",class="DRUID",classID=11,guid="ILVL-B"})
 local start=#Stubs.InspectRequests()
 G:InvalidateRoster();local members=G:GetRoster()
 T.eq(members[1].itemLevel,631.5,"self uses equipped item level, not overall or PvP item level")
 T.eq(members[2].itemLevel,625.75,"existing native teammate item levels retain their decimal precision")
 T.eq(members[3].itemLevel,nil,"a zero native item level remains unknown")
 local selfReads,remoteReads=averageReads,levelReads
 T.eq(G:GetRoster(),members);G:GetRoster()
 T.eq(averageReads,selfReads);T.eq(levelReads,remoteReads,"unchanged consumers reuse the existing roster snapshot")
 -- The existing INSPECT_READY route must retain item-level data even when
 -- this response has not supplied a valid specialization.
 G.Roster:OnInspectReady("ILVL-A")
 levels.party1=0;G:InvalidateRoster()
 T.eq(G:GetRoster()[2].itemLevel,625.75,"an item-level-only inspect response survives a later native cache miss")
 T.eq(G:GetRoster()[2].specID,nil,"item-level reception does not invent a specialization")
 levels.party2=617.5;G.Roster:OnInspectReady("ILVL-B")
 levels.party2=0;G:InvalidateRoster()
 T.eq(G:GetRoster()[3].itemLevel,617.5,"INSPECT_READY independently retains a newly supplied item level without a specialization")
 Stubs.SetUnit("party2",{name="未知队友",realm="晨风号角",class="DRUID",classID=11,guid="ILVL-UNKNOWN"})
 G:InvalidateRoster();T.eq(G:GetRoster()[3].itemLevel,nil,"a new teammate starts with unknown item level")
 T.eq(G.Roster.inspected["ILVL-B"],nil,"the prior teammate's retained item level is released on departure")
 levels.party1=640.25;G:InvalidateRoster();T.eq(G:GetRoster()[2].itemLevel,640.25)
 levels.party1=nil;G:InvalidateRoster()
 T.eq(G:GetRoster()[2].itemLevel,640.25,"a later native value updates the current GUID's retained item level")
 for _,case in ipairs({{value=0},{value=-1},{value=math.huge},{value=0/0},{value="640"},{value=true},{value=secret},{}}) do
  equipped,levels.party2=case.value,case.value
  G:InvalidateRoster();members=G:GetRoster()
  T.eq(members[1].itemLevel,nil,"invalid or secret self item level is unknown")
  T.eq(members[3].itemLevel,nil,"invalid or secret teammate item level is unknown")
  T.eq(members[2].itemLevel,640.25,"another GUID's unknown value cannot replace this teammate's known level")
 end
 G.Roster:OnInspectReady("NOT-CURRENT-GUID")
 T.eq(G.Roster.inspected["NOT-CURRENT-GUID"],nil,"unrelated inspection responses do not create retained records")
 Stubs.SetUnit("party1",{name="换位队友",realm="晨风号角",class="PALADIN",classID=2,guid="ILVL-REPLACEMENT"})
 levels.party1=0
 G.Roster:OnInspectReady("ILVL-A")
 G:InvalidateRoster();members=G:GetRoster()
 T.eq(members[2].guid,"ILVL-REPLACEMENT");T.eq(members[2].itemLevel,nil,"a reused unit slot never inherits the departed GUID's item level")
 T.eq(G.Roster.inspected["ILVL-A"],nil,"departed item-level snapshots are pruned by the existing roster lifecycle")
 T.eq(#Stubs.InspectRequests(),start,"item-level consumers never add automatic inspection requests")
 Stubs.SetUnit("party1",nil);Stubs.SetUnit("party2",nil)
 GetAverageItemLevel,C_PaperDollInfo.GetInspectItemLevel,C_SpecializationInfo.GetInspectSpecialization,issecretvalue=average,inspectLevel,inspectSpec,secretCheck
 G:InvalidateRoster()
end

-- A hidden roster must release a departed member before Notes can reuse its
-- cached specialization for the same player as an ordinary target.
do
 local notes=A.Notes;A.Notes={};Load.addon("LycheeGroup_Notes","PlayerInfo.lua")
 local playerInfo=A.Notes.PlayerInfo
 local view={};local guid="HIDDEN-FORMER-MEMBER"
 local member={name="旧队友",realm="晨风号角",class="WARRIOR",classID=1,guid=guid}
 local function sync(spec) for _,callback in pairs(specCallbacks) do callback(spec,"DAMAGER","MELEE","旧队友-晨风号角") end end
 Stubs.SetUnit("party1",member);Stubs.SetInspectSpec("party1",71)
 G:Attach(view,"create");G:GetRoster();Fire("INSPECT_READY",guid);sync(71);Stubs.AdvanceClock(0)
 T.eq(G.Roster:GetCachedSpec(guid),71)
 G:Detach(view);T.eq(G.Roster.active,false)
 T.eq(G.Roster:GetCachedSpec(guid),71,"closing retains a still-current teammate's valid cache")
 T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),1,"the current remote cache keeps only its membership lifecycle subscribed")
 T.eq(G.Roster.timer,nil);T.eq(G.Roster.refreshTimer,nil)
 local inspectRequests=#Stubs.InspectRequests()
 Stubs.SetUnit("party1",nil);Stubs.SetUnit("target",member);Stubs.SetInspectSpec("target",72)
 local getRoster,rosterReads=G.Roster.Get,0
 G.Roster.Get=function(self) rosterReads=rosterReads+1;return getRoster(self) end
 Stubs.FireEvent("GROUP_ROSTER_UPDATE")
 G.Roster.Get=getRoster
 T.eq(rosterReads,0,"hidden membership cleanup does not rebuild member presentation or start inspections")
 local _,snapshot=playerInfo.Snapshot("target")
 T.eq(snapshot.specID,72,"Notes uses the target's current native spec after the hidden member has left")
 T.eq(G.Roster:GetCachedSpec(guid),nil);T.eq(G.Roster.librarySpecs[guid],nil);T.eq(G.Roster.inspected[guid],nil)
 for _,cached in ipairs(G.Roster.members) do T.ok(cached.guid~=guid,"hidden member bindings no longer retain the former teammate") end
 T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),0,"the final remote cache releases its roster event when solo")
 sync(71);Fire("INSPECT_READY",guid)
 T.eq(G.Roster:GetCachedSpec(guid),nil,"late library/inspect callbacks cannot recreate an unowned former-member cache")
 T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),0)
 G:Attach(view,"create");T.eq(#G:GetRoster(),1,"reopening after departure reads the actual solo roster")
 Stubs.SetUnit("party1",member);Stubs.SetInspectSpec("party1",72);Stubs.FireEvent("GROUP_ROSTER_UPDATE")
 T.eq(G:GetRoster()[2].specID,72,"rejoining the same GUID does not reuse the previous group's library spec")
 sync(72);T.eq(G.Roster:GetCachedSpec(guid),72,"new current-member broadcasts remain available")
 local previousMap=S.activeMap;S.activeMap=502;Fire("CHALLENGE_MODE_START")
 local historyMember
 for _,record in ipairs(G:GetActiveRun().members) do if record.key=="旧队友-晨风号角" then historyMember=record end end
 T.eq(historyMember.specID,72)
 G:Detach(view);Stubs.SetUnit("party1",nil);Stubs.FireEvent("GROUP_ROSTER_UPDATE")
 T.eq(G.Roster:GetCachedSpec(guid),nil)
 T.eq(historyMember.specID,72,"retiring the current-member cache leaves the active run's historical member unchanged")
 T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),1,"a real active run retains its independent roster event ownership")
 S.activeMap=previousMap;Fire("CHALLENGE_MODE_COMPLETED")
 local completed=G:GetHistory()[1]
 local savedHistoryMember
 for _,record in ipairs(completed.members) do if record.key==historyMember.key then savedHistoryMember=record end end
 T.eq(savedHistoryMember,historyMember);T.eq(savedHistoryMember.specID,72)
 T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),0,"completing the run releases the final independent owner")
 table.remove(G.charDB.runs)
 T.eq(#Stubs.InspectRequests(),inspectRequests,"cache retirement and Notes snapshots add no inspection requests")
 Stubs.SetUnit("target",nil);A.Notes=notes
end

-- A raid's same-frame library messages publish one fresh, complete roster.
do
 local view={}
 local groupCount,ratingSummary=GetNumGroupMembers,C_PlayerInfo.GetPlayerMythicPlusRatingSummary
 local reads,updates=0,0
 GetNumGroupMembers=function() return 40 end
 C_PlayerInfo.GetPlayerMythicPlusRatingSummary=function() reads=reads+1;return {currentSeasonScore=3000} end
 Stubs.SetUnit("raid1",{name="本人",realm="晨风号角",class="WARRIOR",guid="P-0"})
 for i=2,40 do Stubs.SetUnit("raid"..i,{name="广播队友"..i,realm="晨风号角",class="PALADIN",guid="BURST-"..i}) end
 G:Attach(view,"create");G:GetRoster();reads=0
 local unsubscribe=G:Subscribe(function(kind) if kind=="roster" then updates=updates+1;G:GetRoster() end end)
 local function sync(index,spec) for _,callback in pairs(specCallbacks) do callback(spec,"HEALER","MELEE","广播队友"..index) end end
 for i=2,40 do sync(i,65) end
 T.eq(G.Roster:GetCachedSpec("BURST-40"),65,"library GUID data is immediately available to non-visual consumers")
 T.eq(updates,0);T.eq(reads,0,"a burst does not rebuild the roster for each message")
 Stubs.AdvanceClock(0)
 T.eq(updates,1);T.eq(reads,40,"39 messages share one complete forty-member refresh")
 T.eq(G:GetRoster()[40].specID,65)
 sync(40,70)
 T.eq(G:GetRoster()[40].specID,70,"an explicit read sees new data before the queued notification")
 local afterRead=reads;Stubs.AdvanceClock(0)
 T.eq(reads,afterRead,"publishing an already-read snapshot does not rebuild it again")
 sync(40,66);local afterUpdate=updates
 G:Detach(view)
 T.eq(G.Roster.refreshTimer,nil,"leaving the create view cancels the queued broadcast refresh")
 Stubs.AdvanceClock(0);T.eq(updates,afterUpdate,"a cancelled refresh cannot notify the hidden view")
 T.eq(G.Roster:GetCachedSpec("BURST-40"),66,"closing preserves the latest teammate specialization")
 unsubscribe()
 for i=1,40 do Stubs.SetUnit("raid"..i,nil) end
 GetNumGroupMembers,C_PlayerInfo.GetPlayerMythicPlusRatingSummary=groupCount,ratingSummary
 G:InvalidateRoster()
end

-- Visiting many rows retains a bounded detail cache while preserving every result.
S.results={};S.resultIDs={}
for id=101,357 do S.results[id]={activityIDs={502},name="Group "..id,numMembers=1};S.resultIDs[#S.resultIDs+1]=id end
G.Results:BeginSearch(900);G.Results:CommitResults(900)
S.players[357]={{name="Cached-Away",classFilename="PRIEST",className="牧师",assignedRole="HEALER",specName="神圣",isLeader=true}}
S.counts[357]={TANK=0,HEALER=1,DAMAGER=0};S.encounters[357]={"Boss A"}
S.results[357].activityIDs={501};G.Results:OnResultUpdated(357)
do
 local record=G:GetResult(357);local players,encounters=S.playerReads,S.encounterReads or 0
 T.eq(G.Results:GetProgressCount(record),1,"raid header sorting can read the numeric encounter count alone")
 T.eq(G.Results:GetProgressCount(record),1)
 T.eq(S.encounterReads,encounters+1,"reversing a progress sort reuses the same result snapshot")
 T.eq(S.playerReads,players,"progress sorting does not expand member details")
 T.eq(record.details,nil,"the count cache does not retain a roster")
end
for id=101,357 do G:GetResultDetails(id) end
T.eq(G:GetResultCount(),257)
T.eq(G:GetResult(101).details,nil,"old member snapshots leave the cache without dropping groups")
T.ok(G:GetResult(357).details,"recently displayed detail remains reusable")
local recentlyRead=G:GetResultDetails(102)
G:GetResultDetails(101)
T.eq(G:GetResult(102).details,recentlyRead,"a clean detail cache hit refreshes its LRU position")
T.eq(G:GetResult(103).details,nil,"the least recently read snapshot is evicted instead of the recent cache hit")
do
 G.Results:OnResultUpdated(357)
 local native=S.counts[357]
 native.classesByRole={HEALER={PRIEST=1}};native.NOROLE=0
 local weak=setmetatable({native},{__mode="v"})
 local reads=S.memberCountReads
 local counts=G.Results:GetMemberCounts(G:GetResult(357))
 T.same(counts,{TANK=0,HEALER=1,DAMAGER=0},"role views retain only their three consumed counts")
 T.eq(G.Results:GetMemberCounts(G:GetResult(357)),counts)
 T.eq(S.memberCountReads,reads+1,"the reduced role snapshot still reuses its first native read")
 T.eq(native.classesByRole.HEALER.PRIEST,1,"normalization leaves the native response untouched")
 S.counts[357]=nil;native=nil;collectgarbage("collect")
 T.eq(weak[1],nil,"the original native table and its nested class statistics can be collected")
 S.counts[357]={TANK=0,HEALER=1,DAMAGER=0}
end
do
	local details=G:GetResultDetails(357);local counts=G:GetResult(357).memberCounts;local reads=S.playerReads
	local infoReads=S.resultReads
	G.Results:CommitResults(900)
	T.eq(S.resultReads,infoReads,"bulk notifications in the same frame reuse normalized records")
	T.eq(G:GetResultDetails(357),details,"an unchanged bulk snapshot retains member and encounter details")
	T.eq(G:GetResult(357).memberCounts,counts);T.eq(S.playerReads,reads,"bulk refresh does not reread unchanged cached members")
	local resultEvents=notifications.result or 0;local resultsEvents=notifications.results or 0
	S.players[357][1].specName="戒律";S.encounters[357]={"Boss A","Boss B"}
	G.Results:OnResultUpdated(357)
	T.eq(G.Results:GetProgressCount(G:GetResult(357)),2,"a native result event invalidates the progress sort value")
	local changed=G:GetResultDetails(357)
	T.eq(changed,details,"specific updates refill the cached detail container")
	T.eq(changed.members[1].specName,"戒律","a specific update refreshes members even when their count is unchanged")
	T.eq(#changed.encounters,2,"a specific update refreshes native encounter progress")
	T.eq(notifications.result,resultEvents+1);T.eq(notifications.results or 0,resultsEvents,"one result update publishes only one refresh notification")
	S.encounters[357]=nil;G.Results:OnResultUpdated(357)
	T.eq(G:GetResultDetails(357).encounters,nil,"unavailable native progress stays unknown after a previously known snapshot")
	T.eq(G.Results:GetProgressCount(G:GetResult(357)),nil,"missing progress stays unknown for numeric sorting")
	S.encounters[357]={};G.Results:OnResultUpdated(357)
	T.same(G:GetResultDetails(357).encounters,{},"an explicit empty progress array remains a known zero-boss result")
	T.eq(G.Results:GetProgressCount(G:GetResult(357)),0,"zero completed bosses remains a real sort value")
	S.encounters[357]={"Boss A","Boss B"};G.Results:OnResultUpdated(357)
	T.same(G:GetResultDetails(357).encounters,{"Boss A","Boss B"},"progress recovers through the same cached detail container")
	S.results[356].numMembers=2;S.now=S.now+.02;G.Results:CommitResults(900)
	T.eq(G:GetResult(356).detailsDirty,true,"bulk membership changes mark the existing detail container for refill")
	T.eq(G:GetResultDetails(357),changed,"other results retain their cached details")
	G:GetResultDetails(103)
	T.eq(G:GetResult(104).details,nil,"the same 256-entry LRU survives bulk refreshes")
	local retained=0;for id=101,357 do if G:GetResult(id).details then retained=retained+1 end end
	T.ok(retained<=256,"preserving snapshots never increases the detail cache bound")
	T.eq(G:GetResultCount(),257,"cache reuse preserves the complete native result set")
end
G.Results:BeginSearch(901)
do
 S.results[165].name="Before burst";S.resultIDs={165}
 G.Results:CommitResults(901)
 local before=S.resultReads
 for i=1,8 do S.results[165].name="Latest "..i;G:OnEvent("LFG_LIST_SEARCH_RESULT_UPDATED",165);G.Results:QueueUpdate() end
 T.eq(S.resultReads,before,"native event bursts queue work without repeated info allocations")
 local flush=G.Game.frame:GetScript("OnUpdate");T.ok(flush)
 S.now=S.now+.2;flush()
 T.eq(S.resultReads,before+1,"bulk and per-result notifications share one final native read")
 T.eq(G:GetResult(165).name,"Latest 8","the merged update reads the final native metadata")
 T.eq(G.Game.frame:GetScript("OnUpdate"),nil,"the event frame has no idle refresh callback")
 G.Results:QueueUpdate(165);G.Results:BeginSearch(902)
 T.eq(G.Game.frame:GetScript("OnUpdate"),nil,"a new search or browse close cancels queued result work")
 T.eq(G.Results.updatePending,nil)
end
do
 -- Completion consumes only already queued changes; later updates stay live.
 local savedResults,savedIDs=S.results,S.resultIDs
 local view={};G:Attach(view,"search");G.Search:EndBrowse()
 local function Player(spec)
  return {name="Boundary-Away",classFilename="PRIEST",className="牧师",assignedRole="HEALER",specName=spec,isLeader=true}
 end
 S.results={};S.resultIDs={93001,93002,93003}
 for _,id in ipairs(S.resultIDs) do
  S.results[id]={activityIDs={501},name="Before "..id,leaderName="Boundary-Away",numMembers=1}
  S.players[id]={Player("神圣")}
 end
 S.encounters[93001]={"Boss A"}
 T.ok(G.Search:Search("seasonRaid",501))
 G:OnEvent("LFG_LIST_UPDATE_SEARCH_RESULTS");G.Game.frame:GetScript("OnUpdate")()
 local details=G:GetResultDetails(93001)
 S.now=S.now+.02;S.players[93001]={Player("戒律")};S.encounters[93001]={"Boss A","Boss B"}
 G:OnEvent("LFG_LIST_UPDATE_SEARCH_RESULTS");G:OnEvent("LFG_LIST_SEARCH_RESULT_UPDATED",93001)
 local nativeList=C_LFGList.GetFilteredSearchResults;local lists=0
 C_LFGList.GetFilteredSearchResults=function() lists=lists+1;return nativeList() end
 local reads=S.resultReads
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
 T.eq(S.resultReads,reads+3,"completion reads the full native result set once")
 T.eq(G:GetResultDetails(93001),details)
 T.eq(details.members[1].specName,"戒律","completion preserves a queued same-count member invalidation")
 T.eq(#details.encounters,2,"completion preserves queued raid progress invalidation")
 T.eq(G.Results.updatePending,nil,"completion consumes its preexisting update queue")
 T.eq(G.Game.frame:GetScript("OnUpdate"),nil,"completion leaves no duplicate deferred full read")
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
 T.eq(S.resultReads,reads+3,"a duplicate completion event does not reread a finished search")
 T.eq(lists,2,"completion shares its queued bulk read; a duplicate only checks current native IDs")

 S.results[93001].name="After completion";G:OnEvent("LFG_LIST_SEARCH_RESULT_UPDATED",93001)
 G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads,reads+4,"a genuine later update in the same frame still reads native data")
 T.eq(G:GetResult(93001).name,"After completion")

 local nativeInfo=C_LFGList.GetSearchResultInfo;local reentered=false
 C_LFGList.GetSearchResultInfo=function(id)
  local info=nativeInfo(id)
  if id==93003 and not reentered then
   reentered=true;S.results[93001].name="During commit";S.players[93001]={Player("暗影")};S.encounters[93001]={"Boss C"}
   G:OnEvent("LFG_LIST_SEARCH_RESULT_UPDATED",93001);G:OnEvent("LFG_LIST_UPDATE_SEARCH_RESULTS")
  end
  return info
 end
 S.now=S.now+.02;G:OnEvent("LFG_LIST_SEARCH_RESULT_UPDATED",93002);reads=S.resultReads
 G.Results:CommitResults(G.Results.gen)
 C_LFGList.GetSearchResultInfo=nativeInfo
 T.eq(S.resultReads,reads+3);T.ok(G.Results.updatePending,"events arriving during a commit remain queued")
 S.now=S.now+.2
 G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads,reads+4,"a reentrant bulk reconciles membership and rereads only dirty IDs")
 T.eq(G:GetResult(93001).name,"During commit")
 T.eq(G:GetResultDetails(93001).members[1].specName,"暗影")
 T.eq(G:GetResultDetails(93001).encounters[1],"Boss C")
 T.eq(G.Results.updatePending,nil)

 local changed=false;local unsubscribe=G:Subscribe(function(kind)
  if kind=="results" and not changed then changed=true;S.results[93002].name="During notification";G.Results:QueueUpdate(93002) end
 end)
 S.now=S.now+.02;G.Results:CommitResults(G.Results.gen);unsubscribe();reads=S.resultReads
 T.ok(G.Results.updatePending,"a subscriber's new result event is not consumed by the completed commit")
 G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads,reads+1);T.eq(G:GetResult(93002).name,"During notification")

 local closed=false
 C_LFGList.GetSearchResultInfo=function(id)
  local info=nativeInfo(id)
  if id==93002 and not closed then closed=true;G.Search:EndBrowse() end
  return info
 end
 S.now=S.now+.02;G.Results:QueueUpdate(93001);G.Results:CommitResults(G.Results.gen)
 C_LFGList.GetSearchResultInfo=nativeInfo
 T.eq(G:GetResultCount(),0,"closing during a native read prevents stale results from repopulating the cleared generation")
 T.eq(G.Results.updatePending,nil);T.eq(G.Game.frame:GetScript("OnUpdate"),nil)
 S.resultIDs={93003};T.ok(G.Search:Search("seasonRaid",501))
 local initialUpdate=false
 C_LFGList.GetSearchResultInfo=function(id)
  local info=nativeInfo(id);local snapshot={};for key,value in pairs(info) do snapshot[key]=value end
  if not initialUpdate then
   initialUpdate=true;S.results[id].name="During first read";G:OnEvent("LFG_LIST_SEARCH_RESULT_UPDATED",id)
  end
  return snapshot
 end
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");C_LFGList.GetSearchResultInfo=nativeInfo
 T.eq(G:GetResultCount(),1);T.eq(G:GetResult(93001),nil,"the next generation contains only its own native IDs")
 T.ok(G.Results.updatePending,"an update during a new result's first read survives before that record is installed")
 G.Game.frame:GetScript("OnUpdate")()
 T.eq(G:GetResult(93003).name,"During first read","first-read updates are not hidden by the same-frame sample time")
 C_LFGList.GetFilteredSearchResults=nativeList
 G:Detach(view)
 for id=93001,93003 do S.players[id],S.encounters[id]=nil,nil end
 S.results,S.resultIDs=savedResults,savedIDs
end
S.now=100
do
 -- Bulk notifications share a fixed 200ms window; new events do not move its
 -- deadline, while individual changes stay prompt inside the window. At the
 -- deadline, bulk reconciliation reads only added and dirty IDs and advances
 -- existing records' age locally without rereading unchanged native entries.
 local savedResults,savedIDs=S.results,S.resultIDs
 S.resultIDs={93901,93902}
 S.results={
  [93901]={activityIDs={502},name="Before A",numMembers=1,age=10},
  [93902]={activityIDs={502},name="Before B",numMembers=2,age=25},
  [93903]={activityIDs={502},name="Added C",numMembers=3,age=1},
 }
 G.Results:BeginSearch(939);G.Results:CommitResults(939)
 local reads=S.resultReads
 for step=1,9 do
  S.now=100+step*.02
  if step==1 then S.resultIDs={93901,93902,93903} end
  S.results[93903].name="Added bulk "..step;G.Results:QueueUpdate()
  if step==3 then
   S.results[93901].name="Urgent single"
   for _=1,8 do G.Results:QueueUpdate(93901) end
  end
  G.Game.frame:GetScript("OnUpdate")()
  T.eq(S.resultReads-reads,step>=3 and 1 or 0,"waiting bulk events never reread the whole list")
  T.eq(G:GetResult(93903),nil,"new bulk-only IDs wait for the fixed window")
  T.ok(G.Results.updatePending,"processing single IDs preserves the pending bulk snapshot")
 end
 T.eq(G:GetResult(93901).name,"Urgent single","single-ID events do not wait for the bulk window")
 S.now=100.2;G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads-reads,2,"the deadline reads only the newly added ID without rereading unchanged records")
 T.eq(G:GetResult(93903).name,"Added bulk 9","the deadline includes the latest added ID without postponing")
 T.eq(G.Results.updatePending,nil);T.eq(G.Game.frame:GetScript("OnUpdate"),nil)
 -- Local age advances without native GetSearchResultInfo calls; unknown nil age stays nil.
 S.results[93904]={activityIDs={502},name="Unknown age",numMembers=1}
 S.resultIDs={93901,93902,93903,93904}
 S.now=105.2;G.Results:QueueUpdate();reads=S.resultReads;G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads-reads,1,"incremental bulk reads only the newly added unknown-age ID")
 T.eq(G:GetResult(93902).age,30,"unchanged records advance age locally from elapsed time")
 T.eq(G:GetResult(93904).age,nil,"missing native age remains unknown")
 S.now=108.2;G.Results:QueueUpdate();reads=S.resultReads;G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads-reads,0,"a bulk event with no membership or dirty changes makes zero native info reads")
 T.eq(G:GetResult(93902).age,33)
 T.eq(G:GetResult(93904).age,nil)
 S.resultIDs={93901,93902}
 G.Results:QueueUpdate();G.Results:BeginSearch(9391)
 reads=S.resultReads;G.Results:QueueUpdate();G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads-reads,2,"a new search starts immediately without the old throttle deadline")
 T.eq(G.Results.updatePending,nil)
 S.results,S.resultIDs=savedResults,savedIDs;S.now=100
end
do
 -- Incremental bulk reconciliation merges added, removed, and specifically dirty
 -- IDs into one atomic view update without rereading unchanged existing records.
 local savedResults,savedIDs=S.results,S.resultIDs
 S.results={};S.resultIDs={}
 for id=94001,94100 do
  S.resultIDs[#S.resultIDs+1]=id
  S.results[id]={activityIDs={502},name="Before "..id,numMembers=1,age=id-94000}
 end
 G.Results:BeginSearch(940);G.Results:CommitResults(940)
 S.results[94099].name="Urgent";S.results[94099].numMembers=4
 table.remove(S.resultIDs,50)
 S.resultIDs[#S.resultIDs+1]=94101
 S.results[94101]={activityIDs={502},name="Added",numMembers=2,age=1}
 local publications,partial=0,false
 local unsubscribe=G:Subscribe(function(kind)
  if kind~="results" and kind~="result" then return end
  publications=publications+1
  if G:GetResultCount()~=#S.resultIDs or G:GetResult(94050) then partial=true end
  for _,id in ipairs(S.resultIDs) do
   local record=G:GetResult(id)
   if not record or record.name~=S.results[id].name then partial=true end
  end
 end)
 local reads=S.resultReads
 for _=1,8 do G.Results:QueueUpdate();G.Results:QueueUpdate(94099) end
 T.eq(S.resultReads,reads,"dirty marking alone does not read native records")
 S.now=S.now+.2;G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads-reads,2,"one incremental bulk flush reads only the dirty ID and newly added ID")
 T.eq(G.Results.updatePending,nil,"one complete flush consumes the batch without a delayed continuation")
 T.eq(publications,1,"bulk and single-ID events publish one completed view update")
 T.eq(partial,false,"subscribers cannot observe a half-refreshed batch")
 T.eq(G:GetResultCount(),#S.resultIDs)
 T.eq(G:GetResult(94050),nil,"the final native snapshot removes missing IDs")
 for _,id in ipairs(S.resultIDs) do
  local result,native=G:GetResult(id),S.results[id]
  T.ok(result,"all native results remain available")
  T.eq(result.name,native.name);T.eq(result.age,native.age);T.eq(result.numMembers,native.numMembers)
 end
 -- An explicit full commit still reads all current results, even on the same frame.
 S.results[94001].name="Later full commit";S.results[94001].age=900;reads=S.resultReads
 G.Results:QueueUpdate();G.Results:CommitResults(G.Results.gen)
 T.eq(S.resultReads-reads,100,"an explicit full commit still refreshes every native record")
 T.eq(G:GetResult(94001).name,"Later full commit")
 T.eq(G.Results.updatePending,nil,"an explicit complete commit consumes the pending window immediately")

 S.results[94001].name="Single A";S.results[94099].name="Single B"
 publications,partial,reads=0,false,S.resultReads
 for _=1,8 do G.Results:QueueUpdate(94001);G.Results:QueueUpdate(94099) end
 G.Game.frame:GetScript("OnUpdate")()
 T.eq(S.resultReads-reads,2,"a specific dirty batch reads only its two distinct IDs")
 T.eq(publications,1,"specific dirty IDs also publish only after the complete batch")
 T.eq(partial,false,"every subscriber sees both updated records together")
 unsubscribe()

 reads=S.resultReads
 G.Search:SetFilters({maxMembers=3,sort="newest"})
 local expected={}
 for _,id in ipairs(S.resultIDs) do if S.results[id].numMembers<=3 then expected[#expected+1]=id end end
 table.sort(expected,function(a,b) if S.results[a].age~=S.results[b].age then return S.results[a].age<S.results[b].age end;return a<b end)
 T.same(G:GetResults(),expected,"dirty refresh preserves the independently computed filtered order")
 T.eq(S.resultReads,reads,"local filtering and sorting do not reread native base metadata")
 G.Results:QueueUpdate();G.Results:QueueUpdate(94001)
 G.Results:BeginSearch(941)
 T.eq(G:GetResultCount(),0);T.eq(G.Game.frame:GetScript("OnUpdate"),nil,"a new search cancels the complete pending dirty batch")
 S.results,S.resultIDs=savedResults,savedIDs
 S.now=100
end
unsubscribe()
T.eq(Stubs.PendingTimers(), 0, "Group 包不产生任何常驻计时器")

-- The global five-application limit counts all categories and native deadlines.
S.applications={11,12,13,14,15};S.appStatus={}
for _,id in ipairs(S.applications) do S.appStatus[id]="applied" end
G.Applications:Restore()
T.eq(G.Applications:GetActiveCount(),5)
T.eq(G:Apply(16,{damage=true}),false,"a sixth application cannot be submitted")
T.eq(G:GetApplication(11).expiresAt,220,"deadline uses native remaining seconds")
S.appStatus[11]="cancelled";G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",11,"cancelled")
T.eq(G.Applications:GetActiveCount(),4,"native cancellation frees a global slot")
T.ok(G:Apply(16,{damage=true}));T.eq(G.Applications:GetActiveCount(),5)
A:SetSetting("autoJoin",false)
S.appStatus[12]="invited";S.appStatus[13]="invited";G.Applications:SyncAll()
local accepts=0;C_LFGList.AcceptInvite=function() accepts=accepts+1 end
A:SetSetting("autoJoin",true);T.eq(accepts,1,"enable accepts only one pending invitation")
G.Applications:TryAutoJoin();G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",12,"invited")
T.eq(accepts,1,"duplicate events cannot accept another invitation while one is inflight")
S.appStatus[15]="none";S.appPending[15]="applied";G.Applications:SyncAll()
S.appStatus[12]="inviteaccepted";G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",12,"inviteaccepted")
T.eq(accepts,1,"successful acceptance stops automatic acceptance of other groups")
G.Applications:SyncAll();G.Applications:TryAutoJoin()
T.eq(accepts,1,"passive refreshes of old applied and pending-applied entries preserve the completed-round lock")
G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",14,"applied","applied")
G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",15,"none","none")
T.eq(accepts,1,"duplicate application events do not accept a second old invitation after joining")
S.applications={};S.appStatus={};S.appPending={};G.Applications:SyncAll();G.Applications:ReleaseFinished()
C_LFGList.ApplyToGroup(18,false,true,false)
G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",18,"applied","none")
S.appStatus[18]="invited";G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",18,"invited","applied")
T.eq(accepts,2,"an application submitted through the native entry starts a new auto-join round")
S.appStatus[18]="inviteaccepted";G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",18,"inviteaccepted","invited")
S.applications={};S.appStatus={};G.Applications:SyncAll();G.Applications:ReleaseFinished()
C_LFGList.ApplyToGroup(19,false,false,true)
S.appStatus[19]="none";S.appPending[19]="applied"
G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",19,"none","none")
S.appStatus[19]="invited";S.appPending[19]=nil;G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",19,"invited","none")
T.eq(accepts,3,"a new pending-applied event also starts a native application round")
S.appStatus[19]="inviteaccepted";G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",19,"inviteaccepted","invited")
S.applications={};S.appStatus={};G.Applications:SyncAll();G.Applications:ReleaseFinished()
T.ok(G:Apply(17,{healer=true}),"a later application round uses the same business entry")
S.appStatus[17]="invited";G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",17,"invited","applied")
T.eq(accepts,4,"the new application round can auto-accept after the previous round joined")
S.appStatus[17]="inviteaccepted";G:OnEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",17,"inviteaccepted","invited")
A:SetSetting("autoJoin",false)
-- Leading-edge applicant audio: only a new arrival can play, never elapsed time.
do
 local eye=QueueStatusButton
 local function Advance(seconds) S.now=S.now+seconds;Stubs.AdvanceClock(seconds) end
 local function Update(id) G:OnEvent("LFG_LIST_APPLICANT_UPDATED",id);Advance(0) end
 local function List() G:OnEvent("LFG_LIST_APPLICANT_LIST_UPDATED");Advance(0) end
 local function Add(id,size,status)
  S.applicants[id]={applicationStatus=status or "applied",numMembers=size or 1,displayOrderID=id}
  local members={};S.applicantMembers[id]=members
  for index=1,size or 1 do members[index]={name="Sound"..id.."-"..index,class="MAGE",itemLevel=250,dungeonScore=2400} end
 end
 local function Reset()
  G.Alerts:StopPreview();G.Applicants:Clear();S.applicants={};S.applicantMembers={}
  S.activeEntry={activityIDs={501},name="Applicant reminders"};G.Listing:OnEntryUpdate()
  A:SetSetting("applicantAlertSound","voice");G.Alerts:OnSettingChanged()
  S.now=math.max(S.now,S.soundAt or S.now);Advance(3)
  S.soundCalls,S.soundStops=0,0;S.soundKit,S.soundFile=nil,nil
 end
 Reset();Add(801,3);List()
 T.eq(S.soundCalls,1,"a multi-member application produces one immediate sound")
 T.eq(S.soundFile,"Interface\\AddOns\\LycheeGroup_Group\\Media\\new-applicant-zhCN-v2.ogg")
 T.eq(S.soundChannel,"Dialog");T.eq(G.Alerts:GetState(),"cooldown")
 T.eq(eye.glowLocks["lfglist-applicant"],0);T.eq(Stubs.PendingTimers(),0)
 for _=1,25 do Update(801);List();G.Alerts:Sync();PulseApplicantSound() end
 T.eq(S.soundCalls,1,"duplicate updates and native pulses do not replay")
 local writes=S.glowWrites
 for _=1,25 do G.Alerts:Sync() end
 T.eq(S.glowWrites,writes,"stable native glow is not rewritten")
 eye:SetGlowLock("lfglist-applicant",true,6);PulseApplicantSound();T.eq(S.soundCalls,1)
 eye:SetGlowLock("unrelated-queue",true,6);T.eq(eye.glowLocks["unrelated-queue"],6)
 T.eq(#Stubs.FramesWithEvent("SOUNDKIT_FINISHED"),0)
 Advance(1);Add(802);Update(802);Advance(1);Add(803);Update(803)
 T.eq(S.soundCalls,1);T.eq(Stubs.PendingTimers(),0,"cooldown arrivals are dropped without a sound timer")
 Advance(1);T.eq(S.soundCalls,1,"the third-second boundary never plays by itself")
 Update(802);List();Advance(20);T.eq(S.soundCalls,1,"skipped arrivals never catch up later")
 Add(804);Update(804);T.eq(S.soundCalls,2,"a later genuinely new arrival plays immediately")
 T.eq(Stubs.PendingTimers(),0)

 -- Viewing changes only the native highlight.
 local main,popup={},{}
 G:SetApplicantView(main,true);T.eq(eye.glowLocks["lfglist-applicant"],false)
 Advance(3);Add(805);Update(805);T.eq(S.soundCalls,3)
 G:SetApplicantView(popup,true);G:SetApplicantView(main,false)
 Advance(3);Add(806);Update(806);T.eq(S.soundCalls,4)
 eye:SetGlowLock("lfglist-applicant",true);G.Alerts:Sync();T.eq(eye.glowLocks["lfglist-applicant"],false)
 G:SetApplicantView(popup,false);List();T.eq(S.soundCalls,4)
 _G.LFGListFrame={IsVisible=function() return true end}
 Advance(3);Add(807);List();T.eq(S.soundCalls,5);T.eq(eye.glowLocks["lfglist-applicant"],false)
 _G.LFGListFrame=nil

 -- Complete data, not a repeated status or list, establishes the first arrival.
 Reset();Add(820,1,"none");S.applicants[820].pendingApplicationStatus="applied";Update(820)
 T.eq(S.soundCalls,0)
 S.applicants[820].applicationStatus="applied";S.applicants[820].pendingApplicationStatus=nil;Update(820)
 T.eq(S.soundCalls,1)
 S.applicants[820].applicationStatus="invited";Update(820);Advance(3)
 S.applicants[820].applicationStatus="applied";Update(820);T.eq(S.soundCalls,1)
 Reset();Add(821);Update(821)
 local getApplicants=C_LFGList.GetApplicants
 C_LFGList.GetApplicants=function() return {} end;List();C_LFGList.GetApplicants=getApplicants
 Advance(.3);List();Update(821);Advance(3);Update(821)
 T.eq(S.soundCalls,1,"an initial incomplete list cannot forget the first arrival")
 T.ok(G:GetApplicant(821));S.applicants[821]=nil;List();T.eq(G:GetApplicant(821),nil)

 -- Cancellation/processing cannot manufacture or release a deferred alert.
 Reset();Add(830);Add(831);List();Advance(1);Add(832);Update(832)
 S.applicants[830].applicationStatus="cancelled";Update(830);List()
 Advance(3);T.eq(S.soundCalls,1,"cancelling an old applicant cannot release a skipped new arrival")
 S.applicants[830]=nil;S.applicants[832]=nil;List();Advance(5)
 T.eq(S.soundCalls,1);T.eq(Stubs.PendingTimers(),0)
 S.applicants[831].applicationStatus="invited";Update(831);List();Advance(5)
 T.eq(S.soundCalls,1,"invitation and list updates are silent")

 -- A failed action restores actionability, without turning it into a new arrival.
 Reset();Add(837);Update(837);Advance(1);Add(838);Update(838)
 local decline=C_LFGList.DeclineApplicant
 C_LFGList.DeclineApplicant=function(id) G:OnEvent("LFG_LIST_APPLICANT_UPDATED",id);error("synchronous decline failure") end
 T.eq(G.Applicants:Decline(838),false);C_LFGList.DeclineApplicant=decline;Advance(0)
 T.ok(G.Applicants:HasWaitingApplicants());T.eq(G:GetApplicant(838).acting,nil)
 Advance(3);T.eq(S.soundCalls,1);T.eq(Stubs.PendingTimers(),0)

 -- Restore, manual refresh, disabled sound and permission recovery never catch up.
 Reset();Add(840);G.Applicants:Restore();Advance(0);Update(840);List();T.eq(S.soundCalls,0)
 Add(841);G.Applicants:RequestRefresh();Advance(0);Update(841);T.eq(S.soundCalls,0)
 Add(842);Update(842);T.eq(S.soundCalls,1)
 local manager=G.CanManageApplicants
 G.CanManageApplicants=function() return false end;G.Alerts:Sync();Add(843);Update(843)
 T.eq(G.Alerts:GetState(),"disabled");Advance(3)
 G.CanManageApplicants=manager;G.Alerts:Sync();List();T.eq(S.soundCalls,1)
 Add(844);Update(844);T.eq(S.soundCalls,2)
 A:SetSetting("applicantAlertSound","off");Add(845);Update(845);Advance(3)
 eye:SetGlowLock("lfglist-applicant",true);PulseApplicantSound();T.eq(S.soundCalls,2)
 A:SetSetting("applicantAlertSound","native");List();T.eq(S.soundCalls,2)
 Add(846);Update(846);T.eq(S.soundCalls,3);T.eq(S.soundKit,47615)
 A:SetSetting("applicantAlertSound","voice");Add(847);Update(847);Advance(3)
 T.eq(S.soundCalls,3,"tone changes cannot resurrect a suppressed arrival")
 Add(848);Update(848);T.eq(S.soundCalls,4)
 S.activeEntry=nil;G:OnEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE",false);Advance(5)
 T.eq(S.soundCalls,4);T.eq(eye.glowLocks["lfglist-applicant"],false)
 T.eq(eye.glowLocks["unrelated-queue"],6);eye.glowLocks["unrelated-queue"]=nil

 -- Lifecycle changes preserve the last real playback's cooldown.
 Reset();Add(870);Update(870);Advance(1)
 A:SetSetting("applicantAlertSound","native");Add(871);Update(871);T.eq(S.soundCalls,1)
 G.Applicants:Clear();S.applicants={};Add(872);Update(872);T.eq(S.soundCalls,1)
 G.CanManageApplicants=function() return false end;G.Alerts:Sync()
 G.CanManageApplicants=manager;G.Alerts:Sync();Add(873);Update(873);T.eq(S.soundCalls,1)
 Advance(2);List();T.eq(S.soundCalls,1);Add(874);Update(874);T.eq(S.soundCalls,2)

 -- Preview replaces owned sound and does not move or queue business cooldown.
 Reset();Add(860);Update(860);Advance(1);Add(861);Update(861)
 local handle=S.soundHandle
 G.Alerts:Preview();T.eq(S.soundCalls,2);T.eq(S.stoppedHandle,handle)
 handle=S.soundHandle;G.Alerts:Preview();T.eq(S.soundCalls,3);T.eq(S.stoppedHandle,handle)
 G.Alerts:StopPreview();Advance(2);T.eq(S.soundCalls,3,"preview does not cause catch-up playback")
 Add(862);Update(862);T.eq(S.soundCalls,4,"preview does not extend real cooldown")
 local stops=S.soundStops;G.Alerts:StopPreview();T.eq(S.soundStops,stops)
 Advance(30);T.eq(S.soundCalls,4);T.eq(Stubs.PendingTimers(),0)
 Reset();S.activeEntry=nil;G.Applicants:Clear();G.Alerts:Preview();T.eq(S.soundCalls,1)
 G.Alerts:StopPreview();A:SetSetting("applicantAlertSound","off");G.Alerts:Preview();T.eq(S.soundCalls,1)
 A:SetSetting("applicantAlertSound","native");G.Alerts:Preview()
 T.eq(S.soundCalls,2);T.eq(S.soundKit,47615);T.eq(S.soundChannel,"Dialog")
 handle=S.soundHandle;stops=S.soundStops;G.Alerts:StopPreview();T.eq(S.stoppedHandle,handle)
 T.eq(S.soundStops,stops+1);G.Alerts:StopPreview();T.eq(S.soundStops,stops+1)
 A:SetSetting("applicantAlertSound","off");local plays=S.soundCalls
 G.Alerts:Preview("voice");T.eq(S.soundCalls,plays+1)
 T.eq(A:GetSetting("applicantAlertSound"),"off","per-option preview does not enable saved sound alerts")
 T.eq(S.soundFile,"Interface\\AddOns\\LycheeGroup_Group\\Media\\new-applicant-zhCN-v2.ogg")
 G.Alerts:StopPreview();A:SetSetting("applicantAlertSound","voice")
 G.Alerts:Preview("native");T.eq(S.soundCalls,plays+2);T.eq(S.soundKit,47615)
 T.eq(A:GetSetting("applicantAlertSound"),"voice","previewing the other option does not select it")
 G.Alerts:StopPreview()
 for _,channel in ipairs({"Master","SFX","Music","Ambience","Dialog"}) do
  local before=S.soundCalls
  A:SetSetting("soundChannel",channel)
  T.eq(S.soundCalls,before,"choosing a channel does not auto-play")
  G.Alerts:Preview("voice");T.eq(S.soundChannel,channel)
  G.Alerts:Preview("native");T.eq(S.soundChannel,channel)
  G.Alerts:StopPreview()
 end
 Reset();A:SetSetting("soundChannel","Music");Add(872);Update(872)
 T.eq(S.soundChannel,"Music","real new-applicant alerts use the saved channel")
 A:SetSetting("soundChannel","Dialog")
 A:SetSetting("applicantAlertSound","voice");G.Applicants:Clear();Advance(0)
 T.eq(Stubs.PendingTimers(),0)
end
-- Lightweight specialization resolution stays within the member's native class.
do
 local shared,getClass=A.Specializations,GetClassInfo
 local reads,ready=0,false
 GetClassInfo=function(index)
  reads=reads+1
  if index==2 and not ready then return end
  return getClass(index)
 end
 Load.addon("LycheeGroup", "Specializations.lua")
 local metadata=A.Specializations
 T.eq(reads,0,"defining shared specialization queries does not read the class directory")
 T.eq(metadata:Class("UNKNOWN"),nil);T.eq(reads,2)
 ready=true
 T.eq(metadata:Class("PALADIN"),2,"a previously incomplete class directory is retried and recovers")
 T.eq(reads,4)
 for _=1,30 do metadata:Class("UNKNOWN");metadata:Class("WARRIOR");metadata:Class("PALADIN") end
 T.eq(reads,4,"known and unknown tokens reuse a complete class directory without rescanning")
 A.Specializations,GetClassInfo=shared,getClass
end
local resolvedID,resolvedName=G:ResolveMemberSpec({class="WARRIOR",specName="武器"})
T.eq(resolvedID,71);T.eq(resolvedName,"武器")
T.eq(G:ResolveMemberSpec({class="PALADIN",specName="武器"}),nil,"the same spec label is not guessed across classes")
do
 local getID,getClass=GetSpecializationInfoByID,GetSpecializationInfoForClassID
 local idReads,nameReads,idReady,nameReady=0,0,false,false
 GetSpecializationInfoByID=function(id)
  idReads=idReads+1
  return id,"Shared ID",nil,(id~=910102 or idReady) and 1910101 or nil
 end
 GetSpecializationInfoForClassID=function(classID,index)
  nameReads=nameReads+1
  if index==1 then return 920000+classID,"Shared name",nil,1920000+classID end
  return 930000+classID,"Late name",nil,nameReady and 1930000+classID or nil
 end
 for _=1,30 do G:ResolveMemberSpec({class="WARRIOR",specID=910101}) end
 T.eq(idReads,1,"lightweight consumers share complete ID metadata across members")
 local id,name,icon,class=G:ResolveMemberSpec({class="WARRIOR",specID=910102,specName="Shared name",localizedClass="Provided class"})
 T.eq(id,910102);T.eq(name,"Shared ID");T.eq(icon,nil);T.eq(class,"Provided class")
 T.eq(nameReads,0,"an explicit ID never changes to a name-inferred specialization when metadata is incomplete")
 G:ResolveMemberSpec({class="WARRIOR",specID=910102});T.eq(idReads,3,"incomplete ID metadata remains retryable")
 idReady=true;G:ResolveMemberSpec({class="WARRIOR",specID=910102});G:ResolveMemberSpec({class="WARRIOR",specID=910102})
 T.eq(idReads,4,"recovered ID metadata is retained")
 T.eq(G:ResolveMemberSpec({class="WARRIOR",specName="Shared name"}),920001)
 T.eq(G:ResolveMemberSpec({class="PALADIN",specName="Shared name"}),920002,"identical labels resolve within each member's own class")
 for _=1,30 do G:ResolveMemberSpec({class="WARRIOR",specName="Shared name"}) end
 T.eq(nameReads,2,"successful class-name matches reuse the shared directory")
 T.eq(A.Specializations:Get(920001),"Shared name");T.eq(idReads,4,"name discovery also supplies subsequent ID consumers")
 local _,_,missing=G:ResolveMemberSpec({class="WARRIOR",specName="Late name"});T.eq(missing,nil)
 local before=nameReads;nameReady=true
 local _,_,recovered=G:ResolveMemberSpec({class="WARRIOR",specName="Late name"});T.eq(recovered,1930001)
 T.ok(nameReads>before,"incomplete name metadata is retried on the next consumer")
 before=nameReads;G:ResolveMemberSpec({class="WARRIOR",specName="Late name"});T.eq(nameReads,before)
 GetSpecializationInfoByID,GetSpecializationInfoForClassID=getID,getClass
end

-- The last journal tier is the observed season subset, not another expansion.
local raidIDs={105,106,501,505,506,507,508,509,510,511,512,513}
local selectedTier=2
local raidJournals={{8101},{8102,8111,8112,8113,8199},{8199,8111,8112,8113}}
local journalByMap={[4101]=8101,[4102]=8102,[4111]=8111,[4112]=8112,[4113]=8113,[0]=1206}
local journalMapCalls={}
EJ_GetCurrentTier=function() return selectedTier end
EJ_GetNumTiers=function() return #raidJournals end
EJ_GetTierInfo=function(id) return ({"The War Within","Midnight","Test season"})[id] end
EJ_SelectTier=function(id) selectedTier=id end
EJ_GetInstanceByIndex=function(index,isRaid) return isRaid and raidJournals[selectedTier][index] or nil end
EJ_GetInstanceInfo=function() return nil end
C_EncounterJournal.GetInstanceForGameMap=function(mapID) journalMapCalls[mapID]=(journalMapCalls[mapID] or 0)+1;return journalByMap[mapID] end
C_LFGList.GetAvailableActivities=function(category,group,flags)
 if category==3 then
  if flags==68 then return {} end -- Real client behavior: raids do not use the dungeon season bit.
  if flags==4 then return raidIDs end
  if flags==5 then local ids={};for _,id in ipairs(raidIDs) do if id~=105 then ids[#ids+1]=id end end;return ids end
  if flags==6 then return {105} end
 end
 if category==2 then if flags==68 then return {502,504} elseif flags==4 then return {502,504} else return {504} end end
 if category==121 then return {601,602,603} end
 return {}
end
ACTIVITY[105]={fullName="Previous expansion raid",shortName="Previous",categoryID=3,mapID=4101,groupFinderActivityGroupID=105,maxNumPlayers=30}
ACTIVITY[106]={fullName="Earlier current expansion raid",shortName="Earlier",categoryID=3,mapID=4102,groupFinderActivityGroupID=106,maxNumPlayers=30,isCurrentRaidActivity=true}
for groupIndex,ids in ipairs({{501,505,506},{507,508,509},{510,511,512}}) do
 for difficultyIndex,id in ipairs(ids) do
  ACTIVITY[id]={fullName="Season raid "..groupIndex,shortName="Season "..groupIndex,categoryID=3,mapID=4110+groupIndex,
   groupFinderActivityGroupID=110+groupIndex,difficultyID=({14,15,16})[difficultyIndex],maxNumPlayers=30,isCurrentRaidActivity=true}
 end
end
ACTIVITY[513]={fullName="World boss",shortName="World",categoryID=3,mapID=0,groupFinderActivityGroupID=513,maxNumPlayers=40,isCurrentRaidActivity=true}
ACTIVITY[514]={fullName="25-player Mythic raid",categoryID=3,mapID=4111,difficultyID=233,maxNumPlayers=25}
ACTIVITY[601]={fullName="First delve",shortName="First",categoryID=121,mapID=2664,groupFinderActivityGroupID=601}
ACTIVITY[602]={fullName="Second delve",shortName="Second",categoryID=121,mapID=2933,groupFinderActivityGroupID=602}
ACTIVITY[603]={fullName="New unknown delve",shortName="Unknown",categoryID=121,mapID=99999,groupFinderActivityGroupID=603}
C_LFGList.GetAvailableCategories=function() return {2,3,121} end
EXPANSION_NAME10="The War Within";EXPANSION_NAME11="Midnight"
G.Catalog:Invalidate()
local seasonRaids=G.Catalog:GetGroups("seasonRaid")
T.eq(#seasonRaids,3,"season raids follow the last journal tier, excluding older current-expansion raids and world bosses")
T.eq(#G:GetActivities("seasonRaid"),9,"season raids retain every native difficulty variant")
for _,group in ipairs(seasonRaids) do
 T.eq(#group.variants,3);T.eq(group.tier,2,"season membership does not overwrite the original expansion")
end
T.eq(selectedTier,2,"catalog enumeration restores the selected adventure-journal tier")
local tiers=G.Catalog:GetTiers()
T.eq(#tiers,2,"the season pseudo-tier is omitted from the expansion menu")
T.eq(tiers[1].id,1);T.eq(tiers[2].id,2)
T.eq(G.Catalog:GetTierName(2),"Midnight","labels use catalog tier identities")
T.eq(G.Catalog:GetTierName(3),nil,"the season pseudo-tier is not an expansion label")
T.eq(#G:GetActivities("3"),#raidIDs,"ordinary raid browsing includes the complete native PvE catalog")
T.eq(G.Catalog:GetGroup("3",106).tier,2,"earlier raids remain selectable in the current expansion")
T.eq(G.Catalog:GetGroup("3",111).tier,2,"current season raids also remain in their original expansion")
T.eq(G.Catalog:GetGroup("3",105).tier,1)
T.eq(G.Catalog:GetSearchFilter("seasonRaid"),4,"season raid search uses PvE plus explicit native activity IDs")
T.ok(G.Catalog:Matches(G.Catalog:GetActivity(505),"seasonRaid",111,15),"season heroic selection retains its native activity")
T.eq(G.Catalog:Matches(G.Catalog:GetActivity(106),"seasonRaid"),false,"isCurrentRaidActivity does not admit earlier raids")
T.eq(G.Catalog:Matches(G.Catalog:GetActivity(513),"seasonRaid"),false,"map-zero world bosses are not season raid instances")
T.eq(G.Catalog:GetActivity(513).journalID,nil,"map-zero world boss cannot acquire a fake Encounter Journal instance")
T.eq(journalMapCalls[0],nil,"map-zero activity never reaches GetInstanceForGameMap")
T.eq(G.Catalog:GetActivity(501).journalID,8111,"positive raid maps still resolve their real Encounter Journal instance")
-- Raid recruitment checks class coverage within the selected raid size.
do
 local buffs=A.RaidBuffs
 local members={{class="MAGE",subgroup=1},{class="ROGUE",subgroup=4},{class="ROGUE",subgroup=5},{class="WARRIOR",subgroup=6},{class="MONK",subgroup=7},{subgroup=2}}
 local report=buffs.Get(G.Catalog,506,members)
 T.eq(report.maxGroup,4);T.eq(report.memberCount,3);T.eq(report.unknown,1)
 T.eq(report.counts.ROGUE,1);T.eq(report.counts.MONK,nil,"bench groups never cover a missing raid buff")
 local function Missing(key) for _,entry in ipairs(report.missing) do if entry.key==key then return true end end;return false end
 T.ok(Missing("poisons"),"one rogue retains the second-poison reminder");T.eq(Missing("intellect"),false)
 local same=buffs.Get(G.Catalog,505,members,report)
 T.eq(same,report,"roster refreshes reuse the report");T.eq(report.maxGroup,6);T.eq(report.memberCount,5)
 T.eq(report.counts.ROGUE,2);T.eq(Missing("poisons"),false);T.eq(Missing("attackPower"),false)
 T.ok(Missing("physical"),"group seven is excluded from flexible raids too")
 T.eq(buffs.Get(G.Catalog,514,members).maxGroup,5,"25-player Mythic raids cover five subgroups")
 T.eq(buffs.Get(G.Catalog,106,members,report),report,"earlier raids in this expansion have coverage")
 T.eq(buffs.Get(G.Catalog,105,members,report),report,"previous expansion raids have coverage")
 local legacy={categoryID=3,mapID=4101}
 local legacyCatalog={GetActivity=function() return legacy end}
 for _,size in ipairs({10,20,25,40}) do
  legacy.maxNumPlayers=size
  buffs.Get(legacyCatalog,1,members,report)
  T.eq(report.maxGroup,math.ceil(size/5),"legacy raid capacity controls eligible subgroups")
  T.eq(report.counts.MONK,size==40 and 1 or nil,"forty-player raids include group seven")
 end
 T.eq(buffs.Get(G.Catalog,513,members,report),nil,"world bosses have no coverage panel")
 T.eq(buffs.Get(G.Catalog,502,members,report),nil,"seasonal dungeons have no coverage panel")
 T.eq(buffs.Get(G.Catalog,nil,members,report),nil)
 local complete={}
 for _,class in ipairs({"WARRIOR","PALADIN","HUNTER","ROGUE","ROGUE","PRIEST","DEATHKNIGHT","SHAMAN","MAGE","WARLOCK","MONK","DRUID","DEMONHUNTER","EVOKER"}) do complete[#complete+1]={class=class} end
 buffs.Get(G.Catalog,501,complete,report);T.eq(#report.missing,0);T.eq(report.unknown,0)
 buffs.Get(G.Catalog,501,{},report);T.eq(#report.missing,13);T.eq(next(report.counts),nil,"departed classes do not survive in a reused report")
 T.eq(report.combatRes,nil);T.eq(report.bloodlust,nil,"coverage has no resurrection or bloodlust counters")
 local getRoster=G.Roster.Get
 G.Roster.Get=function() return complete end
 T.eq(#G:GetRaidBuffs(506).missing,0,"the public service uses the same coverage model")
 G.Roster.Get=getRoster
end
do
 local activities=G.Catalog:GetActivities("seasonRaid")
 local originals,reads={},0
 for index,activity in ipairs(activities) do
  originals[index]=activity
  activities[index]=setmetatable({},{__index=function(_,key) if key=="id" then reads=reads+1 end;return activity[key] end})
 end
 for index=1,4 do T.ok(G.Catalog:Matches(G.Catalog:GetActivity(505),"seasonRaid",111,15)) end
 for index,activity in ipairs(originals) do activities[index]=activity end
 T.eq(reads,0,"repeated result matching does not rescan the cached activity array")
end
raidJournals[3][4]=8102
G.Catalog:Invalidate()
T.ok(G.Catalog:GetGroup("seasonRaid",106),"activity invalidation refreshes the journal season subset")
T.eq(G.Catalog:GetGroup("seasonRaid",113),nil,"old season membership is released on invalidation")
T.ok(G.Catalog:Matches(G.Catalog:GetActivity(106),"seasonRaid"),"new season membership is admitted after invalidation")
T.eq(G.Catalog:Matches(G.Catalog:GetActivity(510),"seasonRaid"),false,"removed season membership cannot survive invalidation")
T.eq(G.Catalog:GetActivityTier(G.Catalog:GetActivity(106)),2,"refreshed season duplicates still preserve expansion ownership")
raidJournals[3][4]=8113
G.Catalog:Invalidate()
local seasonal=G:GetActivities("seasonDungeon")
T.eq(#seasonal,2,"season maps restore all native available difficulty variants")
T.eq(G.Catalog:GetGroups("seasonDungeon")[1].key,20,"season group keeps the native current-season context")
T.eq(#G.Catalog:GetGroups("seasonDungeon")[1].variants,2,"all native available difficulties remain in the season context")
T.eq(G.Catalog:GetGroupKey("2",G.Catalog:GetActivity(504)),20,"the original expansion keeps the same native group under its separate category context")
T.eq(G.Catalog:GetSearchFilter("seasonDungeon"),4,"season search does not filter normal activities out with the season bit")
T.ok(G.Catalog:Matches(G.Catalog:GetActivity(502),"seasonDungeon"))
T.eq(G.Catalog:Matches(G.Catalog:GetActivity(502),"2"),false,"membership is scoped to the category, including overlapping seasonal activities")
T.ok(G.Catalog:Matches(G.Catalog:GetActivity(504),"2"))
T.ok(G.Catalog:Matches(G.Catalog:GetActivity(504),"seasonDungeon"),"the same native group retains all variants in each eligible context")
do
 local group=G.Catalog:GetGroup("seasonDungeon",20)
 local map,locale=group.activity.mapID,A.locale
 group.activity.mapID=2993;A.locale="zhCN"
 T.eq(G.Catalog:GetGroupShortName("seasonDungeon",20),"毒牙","Chinese multi-dungeon labels use the requested short names")
 A.locale="enUS"
 T.eq(G.Catalog:GetGroupShortName("seasonDungeon",20),"AoF","English addon language uses an English abbreviation independently of the client")
 group.activity.mapID=2521
 T.eq(G.Catalog:GetGroupShortName("seasonDungeon",20),"RLP")
 group.activity.mapID=map;A.locale=locale
 T.eq(G.Catalog:GetGroupShortName("seasonDungeon",20),group.name,"unmapped future dungeons retain their actual catalog name")
end

do
 -- Collections compare by contents, and queued selections keep their own snapshot.
 local view={};G:Attach(view,"search");G.Search:EndBrowse()
 local calls=#S.searchCalls
 T.ok(G.Search:Search("seasonDungeon",{502}))
 G.Search:Search("seasonDungeon",{503});T.ok(G.Search.pending)
 G.Search:Search("seasonDungeon",{502});T.eq(G.Search.pending,nil,"reselecting the in-flight activities cancels a superseded queue")
 local selection={502,503};G.Search:Search("seasonDungeon",selection);selection[2]=504
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");Stubs.AdvanceClock(0)
 T.eq(#S.searchCalls,calls+2)
 T.same(S.searchCalls[#S.searchCalls].activityFilter,{502,503},"a later picker edit cannot change an already queued collection")
 G.Search:Search("seasonDungeon",{502,503});T.eq(G.Search.pending,nil,"equivalent new arrays do not queue another request")
 Fire("LFG_LIST_SEARCH_FAILED","throttled");local timer=G.Search.timer
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
 T.eq(G.Search:GetState(),"waiting","another browser's completion cannot consume a throttled selection")
 T.eq(G.Search.timer,timer);T.same(G.Search.pending.activityIDs,{502,503})
 G:Detach(view);T.eq(timer.cancelled,true)
end

do
	-- Native input changes distinguish requests without inspecting restricted text.
	local view={};G:Attach(view,"search");G.Search:EndBrowse()
	local lease={revision=1};G.Search:BindInput(lease)
	local calls=#S.searchCalls
	G.Search:Search("seasonRaid",501)
	lease.revision=2;G.Search:Search("seasonRaid",501)
	T.eq(#S.searchCalls,calls+1,"changed native input waits for the current request")
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");Stubs.AdvanceClock(0)
	T.eq(#S.searchCalls,calls+2,"the same activity with newer native input is searched again")
	T.eq(S.searchCalls[#S.searchCalls].activityFilter[1],501)
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");G.Search:ReleaseInput(lease);G:Detach(view)
end

do
	-- Queued input must still belong to the current native lease at submission.
	local view={};G:Attach(view,"search");G.Search:EndBrowse()
	local first={revision=1};G.Search:BindInput(first)
	local calls=#S.searchCalls
	T.ok(G.Search:Search("seasonRaid",501,"group"))
	T.ok(G.Search:Search("seasonRaid",nil,"group"))
	G.Search:ReleaseInput(first)
	local second={revision=1};G.Search:BindInput(second)
	G.Search:ReleaseInput(first)
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");Stubs.AdvanceClock(0)
	T.eq(#S.searchCalls,calls+1,"reacquiring the same revision never authorizes the previous lease's queued request")
	T.eq(G.Search:GetState(),"failed")
	T.ok(G.Search:Search("seasonRaid",501,"group"),"a late old-lease release keeps the replacement input usable")
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
	G.Search:EndBrowse()
	T.ok(G.Search:Search("seasonRaid",501,"group"),"ending a browse keeps a still-owned input available for the next category")
	T.eq(#S.searchCalls,calls+3)
	T.ok(G.Search:Search("seasonRaid",nil,"group"))
	second.revision=2
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");Stubs.AdvanceClock(0)
	T.eq(#S.searchCalls,calls+3,"editing without resubmitting invalidates the old queued input revision")
	T.eq(G.Search:GetState(),"failed")
	T.ok(G.Search:Search("seasonRaid",501,"group"))
	T.ok(G.Search:Search("seasonRaid",nil,"group"))
	G.Search:ReleaseInput(second)
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");Stubs.AdvanceClock(0)
	T.eq(#S.searchCalls,calls+4,"releasing the current lease prevents its queued request from reaching the native search")
	T.eq(G.Search:GetState(),"failed")
	G:Detach(view)
end

do
	-- Leader searches clear native title tokens before asking for a broad result set.
	local view={};G:Attach(view,"search");G.Search:EndBrowse()
	S.nativeSearchText="title-only token"
	local calls=#S.searchCalls
	T.ok(G.Search:Search("seasonRaid",501,"leader","灵止光"))
	T.eq(S.nativeSearchText,"","leader search clears native text before filtering public leader names")
	T.eq(#S.searchCalls,calls+1)
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");G:Detach(view)
end

do
	-- Rapid category changes keep one latest request; confirmed throttling backs off.
	local view={};G:Attach(view,"search");G.Search:EndBrowse()
	local oldTime=GetTime;local now=1000;GetTime=function() return now end
	local function Advance(seconds) now=now+seconds;Stubs.AdvanceClock(seconds) end
	local calls=#S.searchCalls;local applications=#G:GetApplications()
	local lease={};G.Search:BindInput(lease);S.nativeSearchText="12-15"
	T.ok(G.Search:Search("seasonRaid"))
	T.eq(S.searchCalls[#S.searchCalls].nativeSearchText,"12-15","an active native search lease preserves registered search text")
	G.Search:ReleaseInput(lease)
	T.ok(G.Search:Search("seasonDungeon"),"a selection made during search is accepted for later")
	T.ok(G.Search:Search("3",105),"only the latest selection remains queued")
	T.eq(#S.searchCalls,calls+1,"inflight searches never overlap")
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");Advance(0)
	T.eq(#S.searchCalls,calls+2)
	T.eq(S.searchCalls[#S.searchCalls].activityFilter[1],105,"completion submits the latest native activity")
	Fire("LFG_LIST_SEARCH_FAILED","throttled")
	T.eq(G.Search:GetState(),"waiting")
	T.ok(G:GetSearchError():find("自动",1,true),"waiting explains automatic recovery in Chinese")
	T.ok(G.Search:Search("seasonRaid",501),"a newer selection replaces the throttled request")
	Advance(4);T.eq(#S.searchCalls,calls+2,"throttling waits instead of immediately retrying")
	Advance(1);T.eq(#S.searchCalls,calls+3);T.eq(S.searchCalls[#S.searchCalls].activityFilter[1],501)
	Fire("LFG_LIST_SEARCH_FAILED","throttled")
	Advance(9);T.eq(#S.searchCalls,calls+3,"repeated throttling extends the wait")
	Advance(1);T.eq(#S.searchCalls,calls+4)
	Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");T.eq(G.Search:GetState(),"done")
	G.Search:Search("seasonRaid");Fire("LFG_LIST_SEARCH_FAILED","timeout")
	T.eq(G.Search:GetState(),"failed","other failures do not enter an automatic retry loop")
	Advance(60);T.eq(#S.searchCalls,calls+5)
	G.Search:Search("seasonRaid");Fire("LFG_LIST_SEARCH_FAILED","throttled")
	local timer=G.Search.timer;T.ok(timer,"a throttled request owns one cancelable timer")
	G:Detach(view);T.eq(timer.cancelled,true,"closing cancels the queued search")
	Advance(60);T.eq(#S.searchCalls,calls+6,"a closed page never restarts its queued search")
	T.eq(#G:GetApplications(),applications,"search scheduling does not change applications")
	GetTime=oldTime
end
T.eq(G:GetActivities("2")[1].id,504,"original difficulty context uses non-season flags")
local delves=G.Catalog:GetGroups("121")
T.eq(#delves,3,"new unmapped delves remain visible")
T.eq(delves[1].tier,1,"TWW tier comes from verified map expansion metadata")
T.eq(delves[2].tier,2,"Midnight tier comes from verified map expansion metadata")
T.eq(delves[3].tier,nil,"unknown map expansion is not inferred")
do
 local tierInfo=EJ_GetTierInfo
 EJ_GetTierInfo=function(id) return id==2 and "Different journal label" or tierInfo(id) end
 G.Catalog:Invalidate()
 T.eq(G.Catalog:GetActivityTier(G.Catalog:GetActivity(602)),"exp11","verified delve expansion remains usable without a matching journal label")
 T.eq(G.Catalog:GetTierName("exp11"),"Midnight","synthetic expansion IDs resolve through the catalog, not EJ_GetTierInfo")
 EJ_GetTierInfo=tierInfo;G.Catalog:Invalidate()
end

do
 ACTIVITY[999]={fullName="评级战场",shortName="评级",categoryID=9,isPvpActivity=true,isRatedPvpActivity=true,maxNumPlayers=0}
 S.results[999]={activityIDs={999},name="Rated",numMembers=8,age=0,leaderOverallDungeonScore=3123,requiredDungeonScore=2500,requiredPvpRating=1800,leaderPvpRatingInfo={{bracket=4,rating=1620,activityName="评级战场",tier=3},{bracket=1,rating=2400,activityName="2v2",tier=4}}}
 local r=G.Results:Capture(999)
 T.eq(r.maxNumPlayers,10,"rated battlegrounds recover the native ten-player team size when the activity reports zero")
 T.eq(r.leaderRating,1620,"评级PvP跟随原生首项赛制评分，不取最高竞技分或大秘境分")
 T.eq(r.requiredRating,1800,"PvP要求独立于大秘境要求")
 T.eq(r.pvpRatingActivity,"评级战场")
 T.eq(#r.pvpRatings,2,"队长所有原生赛制评分保留给详情")
 S.results[999].leaderPvpRatingInfo[3]={bracket=3,rating=1550,activityName="5v5",tier=2}
 r=G.Results:Capture(999);T.eq(r.pvpRatings[3].activityName,"5v5","尊重API真返回的旧赛制，不制造新活动")
 S.results[999].leaderPvpRatingInfo[1].rating=0;r=G.Results:Capture(999);T.eq(r.leaderRating,0,"零分仍是有效评级")
 S.results[999].leaderPvpRatingInfo={};r=G.Results:Capture(999);T.eq(r.leaderRating,nil,"缺少PvP评分不回退大秘境分")
 ACTIVITY[999].isRatedPvpActivity=false;S.results[999].leaderPvpRatingInfo={{rating=1620}};r=G.Results:Capture(999);T.eq(r.leaderRating,nil,"非评级PvP不展示无关评分")
 T.eq(r.pvpRatings,nil,"非评级结果不保留无关赛制列表")
end

do
 ACTIVITY[997]={fullName="2v2",shortName="2v2",categoryID=4,isRatedPvpActivity=true,maxNumPlayers=2}
 ACTIVITY[998]={fullName="3v3",shortName="3v3",categoryID=4,isPvpActivity=true,isRatedPvpActivity=true,maxNumPlayers=3}
 S.results[997]={activityIDs={997},name="2v2 team",numMembers=1,age=1,leaderOverallDungeonScore=3900,leaderPvpRatingInfo={{bracket=1,rating=1450,activityName="2v2"},{bracket=2,rating=2400,activityName="3v3"}}}
 S.results[998]={activityIDs={998},name="3v3 team",numMembers=1,age=2,leaderOverallDungeonScore=2100,leaderPvpRatingInfo={{bracket=2,rating=1900,activityName="3v3"},{bracket=1,rating=1200,activityName="2v2"}}}
 S.players[997]={{name="ArenaLeader-Away",isLeader=true,classFilename="MAGE",dungeonScore=3900}}
 S.resultIDs={997,998};G.Results:BeginSearch(990);G.Results:CommitResults(990);G.Search:SetFilters({sort="rating"})
 T.same(G.Results:GetResults(),{998,997},"竞技场排序使用每条原生首列评级，不取最高赛制或M+评分")
 local r=G.Results:GetResult(997);T.eq(r.ratingKind,"pvp");T.eq(r.leaderRating,1450);T.eq(r.pvpRatingActivity,"2v2")
 local member=G.Results:GetDetails(r).members[1]
 T.eq(member.rating,1450,"已知队长身份的成员详情使用同一原生PvP首列评分");T.eq(member.ratingKind,"pvp")
 S.results[997].leaderPvpRatingInfo[1].rating=0;S.results[997].age=5
 S.results[998].leaderPvpRatingInfo={};S.results[998].age=1
 G.Results:OnResultUpdated(997);G.Results:OnResultUpdated(998)
 T.same(G.Results:GetResults(),{997,998},"有效PvP零分排在缺失评分之前")

 S.activeEntry={activityIDs={997},name="Arena listing"}
 S.applicants={[950]={applicationStatus="applied",numMembers=2,displayOrderID=1}}
 S.applicantMembers={[950]={{name="ArenaOne-Away",class="MAGE",itemLevel=250,pvpItemLevel=288,dungeonScore=3900},{name="ArenaTwo-Away",class="PRIEST",itemLevel=260,pvpItemLevel=285,dungeonScore=4100}}}
 S.applicantPvp[997]={[950]={{bracket=1,rating=1500,activityName="2v2",tier=2}}}
 S.applicantPvp[998]={[950]={{bracket=2,rating=1820,activityName="3v3",tier=3},{bracket=2,rating=1740,activityName="3v3",tier=2}}}
 Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 local app=G.Applicants:GetApplicant(950);local first=app.members[1]
 T.same(S.applicantPvpCalls[#S.applicantPvpCalls],{950,2,997},"申请者API使用招募activityIDs[1]与真实成员索引")
 T.eq(first.rating,1500);T.eq(first.ratingKind,"pvp");T.eq(first.itemLevel,288,"PvP申请者使用PvP装等")
 T.eq(app.members[2].rating,nil,"缺少当前竞技场赛制评分不回退M+分")
 S.applicantPvp[997][950][1].rating=0;Fire("LFG_LIST_APPLICANT_UPDATED",950);T.eq(first.rating,0,"申请者零分保留")
 S.activeEntry.activityIDs={998};Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 T.eq(app.members[1],first,"活动切换原地更新申请者");T.eq(first.rating,1820,"非新建的招募活动变更也重取新赛制")
 T.eq(first.pvpRatingInfo.activityName,"3v3");T.eq(app.members[2].rating,1740)
 local calls=#S.applicantPvpCalls
 S.activeEntry.activityIDs={501};Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 T.eq(first.ratingKind,"dungeon");T.eq(first.rating,3900);T.eq(first.itemLevel,250)
 T.eq(first.pvpRatingInfo,nil,"切回PvE不残留旧竞技场赛制");T.eq(#S.applicantPvpCalls,calls,"PvE不请求PvP申请者评分")
 S.activeEntry=nil;Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
end

-- Recruitment data stays readable; only the native action owners enforce roles.
do
 local inGroup,isLeader,isAssistant=IsInGroup,UnitIsGroupLeader,UnitIsGroupAssistant
 local role,grouped="member",true
 IsInGroup=function(category) return grouped end
 UnitIsGroupLeader=function(unit,category) return category~=LE_PARTY_CATEGORY_HOME or role=="leader" end
 UnitIsGroupAssistant=function(unit,category) return category==LE_PARTY_CATEGORY_HOME and role=="assistant" end
 local permissionChanges=0
 local unsubscribe=G:Subscribe(function(kind) if kind=="permissions" then permissionChanges=permissionChanges+1 end end)
 S.activeEntry={activityIDs={501},name="Shared listing",isCrossFactionListing=false}
 S.applicants={
  [981]={applicationStatus="applied",numMembers=2,displayOrderID=1,comment="One shared comment"},
  [982]={applicationStatus="applied",numMembers=1,displayOrderID=2}}
 S.applicantMembers={
  [981]={{name="First-Away",class="MAGE"},{name="Second-Away",class="PRIEST"}},
  [982]={{name="Third-Away",class="WARRIOR"}}}
 Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",true);Fire("GROUP_ROSTER_UPDATE")
 T.eq(G:HasViews(),false,"permission events remain active after every page closes")
 T.eq(#Stubs.FramesWithEvent("PARTY_LEADER_CHANGED"),1,"an active listing observes leadership changes without a page")
 T.eq(G:CanManageApplicants(),false,"instance leadership does not grant home-group applicant management")
 T.eq(G:CanManageListing(),false,"ordinary home-group members cannot change the listing")
 local refreshes,reads,infoReads=S.applicantRefreshCalls or 0,S.applicantListReads,S.applicantInfoReads
 T.ok(G:RefreshApplicants(),"ordinary members may request the native applicant refresh")
 T.eq(S.applicantRefreshCalls,refreshes+1)
 T.eq(S.applicantListReads,reads+1,"read-only viewers still read the native full ID list")
 T.eq(S.applicantInfoReads,infoReads+2,"every returned applicant is read regardless of the viewer role")
 T.same(G:GetApplicants(),{981,982});T.eq(#G:GetApplicant(981).members,2)
 T.eq(G:GetApplicant(981).comment,"One shared comment")
 local invites,declines,changes,removes=#S.inviteCalls,S.declineCalls or 0,#S.createDataHistory,S.removeCalls
 T.eq(G:Invite(981),false);T.eq(G:Decline(982),false)
 T.eq(#S.inviteCalls,invites);T.eq(S.declineCalls or 0,declines)
 T.eq(G:GetApplicant(981).acting,nil,"a rejected read-only action does not enter a pending state")
 T.eq(G:Publish({activityID=501}),false);T.eq(G:Update({activityID=501,isCrossFactionListing=true}),false);T.eq(G:RemoveListing(),false)
 T.eq(#S.createDataHistory,changes);T.eq(S.removeCalls,removes,"read-only and stale delist calls never reach native APIs")
 local before=permissionChanges
 Fire("GROUP_ROSTER_UPDATE");T.eq(permissionChanges,before,"unchanged permissions do not rebuild applicant controls")
 role="assistant";Fire("GROUP_ROSTER_UPDATE")
 T.eq(permissionChanges,before+1,"promotion updates permission consumers")
 T.ok(G:CanManageApplicants());T.eq(G:CanManageListing(),false,"assistants manage applicants but cannot edit the listing")
 T.ok(G:Invite(981));T.ok(G:Decline(982));T.eq(#S.inviteCalls,invites+1);T.eq(S.declineCalls,declines+1)
 T.eq(G:Update({activityID=501}),false);T.eq(G:RemoveListing(),false);T.eq(S.removeCalls,removes)
 local staleInvite,staleDecline=G.Invite,G.Decline
 role="member";Fire("GROUP_ROSTER_UPDATE")
 local ok,reason=staleInvite(G,981)
 T.eq(ok,false);T.eq(reason,G.L.applicantPermission,"lost permissions win over an older button's pending record")
 T.eq(staleDecline(G,982),false);T.eq(#S.inviteCalls,invites+1);T.eq(S.declineCalls,declines+1)
 T.same(G:GetApplicants(),{981,982},"losing management rights preserves all returned applicant records")
 role="leader";Fire("PARTY_LEADER_CHANGED")
 T.ok(G:CanManageApplicants());T.ok(G:CanManageListing())
 T.ok(G:RemoveListing());Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 T.ok(G:Publish({activityID=501,isCrossFactionListing=false}),"the home-group leader can publish")
 T.ok(G:Update({activityID=501,requiredItemLevel=222,isCrossFactionListing=false}))
 T.eq(S.createDataHistory[#S.createDataHistory].op,"update")
 T.eq(G:GetListing().requiredItemLevel,222)
 T.ok(G:RemoveListing());Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 T.eq(#Stubs.FramesWithEvent("PARTY_LEADER_CHANGED"),0,"finished recruitment releases its leadership listener")
 grouped=false;role="member"
 T.ok(G:CanManageApplicants(),"solo publishers retain applicant ownership before anyone joins")
 T.ok(G:CanManageListing());T.ok(G:Publish({activityID=501}),"solo publishing remains available")
 T.ok(G:RemoveListing());Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 local requested=S.applicantRefreshCalls
 T.eq(G:RefreshApplicants(),false);T.eq(S.applicantRefreshCalls,requested,"no listing means no native applicant refresh request")
 unsubscribe();IsInGroup,UnitIsGroupLeader,UnitIsGroupAssistant=inGroup,isLeader,isAssistant
 G:RefreshPermissions();S.applicants={};S.applicantMembers={}
end

-- Native applicant bursts update business state now and publish one display refresh.
do
 local inRaid=IsInRaid;IsInRaid=function() return true end
 local applicants,members=S.applicants,S.applicantMembers
 S.activeEntry={activityIDs={501},name="Burst listing"};S.applicants={};S.applicantMembers={}
 Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",true)
 for id=1,50 do
  S.applicants[id]={applicationStatus="applied",numMembers=5,displayOrderID=id}
  S.applicantMembers[id]={}
  for index=1,5 do S.applicantMembers[id][index]={name="Burst"..id.."_"..index.."-Away",class="WARRIOR",dungeonScore=2000} end
 end
 G:RefreshApplicants();G:GetApplicants()
 local updates,sorts=0,0
 local sort=table.sort
 table.sort=function(...)
  if debug.getinfo(2,"S").short_src:find("LycheeGroup_Group/Applicants.lua",1,true) then sorts=sorts+1 end
  return sort(...)
 end
 local unsubscribe=G:Subscribe(function(kind) if kind=="applicants" then updates=updates+1;G:GetApplicants() end end)
 for id=1,50 do
  S.applicants[id].displayOrderID=51-id
  if id==1 then S.applicants[id].pendingApplicationStatus="invited" end
  if id==2 then S.applicantMembers[id][1].specID=71 end
  Fire("LFG_LIST_APPLICANT_UPDATED",id)
 end
 Fire("LFG_LIST_APPLICANT_LIST_UPDATED")
 T.eq(G:GetApplicant(1).pendingStatus,"invited","pending state is readable before the display task runs")
 T.eq(G:GetApplicant(2).members[1].specID,71,"member metadata is immediately current")
 T.eq(G:Invite(1),false,"a queued repaint never permits another action during native pending state")
 T.eq(updates,0,"a same-frame event burst defers display notifications")
 T.eq(Stubs.PendingTimers(),1,"the entire burst owns one pending display task")
 Stubs.AdvanceClock(0)
 T.eq(updates,1);T.eq(sorts,1,"the consumer sorts the full applicant list once for the burst")
 local expected={};for id=50,1,-1 do expected[#expected+1]=id end
 T.eq(table.concat(G:GetApplicants(),","),table.concat(expected,","),"all fifty batches retain the native display order")
 T.eq(#G:GetApplicant(50).members,5,"all members of the final batch remain present")
 local invite=C_LFGList.InviteApplicant
 C_LFGList.InviteApplicant=function(id)
  invite(id);S.applicants[id].pendingApplicationStatus="invited";Fire("LFG_LIST_APPLICANT_UPDATED",id)
 end
 Fire("LFG_LIST_APPLICANT_UPDATED",2);local before=updates
 T.ok(G:Invite(2));T.eq(updates,before+1,"inviting publishes the resulting state synchronously")
 T.eq(G:GetApplicant(2).pendingStatus,"invited","a synchronous native response is retained")
 T.eq(Stubs.PendingTimers(),0,"the action consumes any pending display task")
 Stubs.AdvanceClock(0);T.eq(updates,before+1,"no stale repaint follows the synchronous action")
 C_LFGList.InviteApplicant=invite
 Fire("LFG_LIST_APPLICANT_UPDATED",3);before=updates
 T.ok(G:Decline(3));T.eq(updates,before+1,"declining also publishes synchronously")
 T.eq(Stubs.PendingTimers(),0)
 Fire("LFG_LIST_APPLICANT_UPDATED",4);before=updates
 G.Applicants:Clear();T.eq(updates,before+1,"clear publishes the empty state synchronously")
 T.eq(Stubs.PendingTimers(),0,"clear cancels the pending display task")
 Stubs.AdvanceClock(0);T.eq(updates,before+1);T.eq(#G:GetApplicants(),0)
 unsubscribe();table.sort=sort
 S.activeEntry=nil;Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 IsInRaid=inRaid
 S.applicants,S.applicantMembers=applicants,members
end

-- Hidden applications reuse their containers while every native refresh stays fresh.
do
 A:SetSetting("autoJoin",false)
 ACTIVITY[9002]={fullName="Private application",shortName="",categoryID=2,mapID=0,maxNumPlayers=5,groupFinderActivityGroupID=9002,difficultyID=0}
 S.results[9003]={activityIDs={9002},name="Before refresh",leaderName="PrivateLeader-Away",numMembers=2}
 S.players[9003]={
  {name="PrivateLeader-Away",classFilename="WARRIOR",specName="Arms",isLeader=true},
  {name="PrivateMember-Away",classFilename="PALADIN",specName="Retribution"}}
 S.applications={9003};S.appStatus={[9003]="applied"};S.appPending={}
 G.Results:BeginSearch(20000);G.Applications:SyncAll()
 local app=G:GetApplication(9003);local result=app.result
 T.eq(result.details,nil,"a hidden application starts with a strict leader summary, not a full roster")
 local details=G.Results:GetDetails(result)
 local members,reads=details.members,S.playerReads
 T.eq(G:GetResult(9003),nil,"the application owns its snapshot after the browse store is cleared")
 S.results[9003].name="After refresh"
 S.players[9003][1]={name="PrivateLeader-Away",classFilename="PALADIN",specName="Holy",isLeader=true}
 S.players[9003][2]={name="Replacement-Away",classFilename="WARRIOR",specName="Fury"}
 G.Applications:SyncAll()
 T.eq(app.result,result,"an application without a search-store record reuses its result container")
 T.eq(app.result.details,details,"private refreshes reuse the detail container")
 T.eq(app.result.details.members,members,"private refreshes reuse the members array")
 T.eq(S.playerReads,reads+1,"hidden refreshes read only through the first flagged leader, even in the same frame")
 T.eq(result.detailsDirty,true,"the previous full snapshot waits for an actual detail consumer")
 T.eq(G.Results:GetDetails(result),details,"an explicit consumer refreshes the existing full container")
 T.eq(S.playerReads,reads+3,"explicit full refresh still reads every current native member")
 T.eq(app.name,"After refresh");T.eq(app.leaderClass,"PALADIN")
 T.eq(members[1].specName,"Holy");T.eq(members[2].name,"Replacement-Away")
 local nativeApplicationInfo=C_LFGList.GetApplicationInfo
 local applicationReads,updates=0,0
 C_LFGList.GetApplicationInfo=function(...) applicationReads=applicationReads+1;return nativeApplicationInfo(...) end
 local stop=G:Subscribe(function(kind) if kind=="applications" then updates=updates+1 end end)
 S.results[9003].name="Updated by result event";S.results[9003].leaderName="ReplacementLeader-Away"
 S.players[9003][1]={name="ReplacementLeader-Away",classFilename="MAGE",specName="Fire",isLeader=true}
 local resultReads=S.resultReads
 T.eq(Stubs.FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED",9003),1,"hidden active applications still receive their native result updates")
 G.Results:BeginSearch(20001)
 T.ok(G.Results.updatePending,"ending a browse preserves queued updates owned by an active application")
 G.Game.frame:GetScript("OnUpdate")()
 T.eq(app.name,"Updated by result event");T.eq(app.leaderName,"ReplacementLeader-Away");T.eq(app.leaderClass,"MAGE")
 T.eq(app.result,result);T.eq(app.status,"applied","metadata refresh does not alter application state")
 T.eq(G:GetResultCount(),0,"a private update never adds a result to the closed browser")
 T.eq(S.resultReads,resultReads+1);T.eq(applicationReads,0,"metadata updates do not reread all native application statuses")
 T.eq(updates,1,"the floating window receives one application notification")
 local oldIDs=S.resultIDs;S.resultIDs={}
 S.results[9003].name="Other-category update"
 Stubs.FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED",9003);G.Results:QueueUpdate()
 G.Game.frame:GetScript("OnUpdate")()
 T.eq(app.name,"Other-category update","a bulk snapshot cannot consume another category's application update without reading it")
 T.eq(updates,2);T.eq(G:GetResultCount(),0)
 S.resultIDs={9003}
 G.Results:CommitResults(20001)
 T.eq(app.result,G:GetResult(9003),"a new browse adopts its current result object for the existing application")
 T.ok(app.result~=result);T.eq(updates,3,"a result batch publishes application metadata once")
 result=app.result;details=G.Results:GetDetails(result);members=details.members
 S.results[9003].name="Visible result update"
 Stubs.FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED",9003);G.Game.frame:GetScript("OnUpdate")()
 T.eq(app.name,"Visible result update");T.eq(updates,4);T.eq(applicationReads,0)
 stop();C_LFGList.GetApplicationInfo=nativeApplicationInfo;S.resultIDs=oldIDs
 G.Results:BeginSearch(20002)
 reads=S.playerReads;S.players[9003][2].specName="Arms"
 Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",9003,"applied","applied")
 T.eq(S.playerReads,reads+1,"application status events refresh their strict summary without reading other members")
 T.eq(G.Results:GetDetails(result),details,"the consumer retains the original detail container across status updates")
 T.eq(S.playerReads,reads+3,"an explicit detail read still refreshes same-count member changes")
 T.eq(members[2].specName,"Arms")
 S.players[9003][1].isLeader=false
 G.Applications:SyncAll()
 T.eq(app.leaderClass,nil,"an unavailable leader class cannot retain the previous snapshot's color")
 S.applications={};G.Applications:SyncAll();G.Applications:ReleaseFinished()
 G.Results:BeginSearch(20002)
 G.Results:QueueUpdate(9003)
 T.eq(G.Results.updatePending,nil,"a finished private application cannot be revived by a late result update")
 S.results[9003],S.players[9003],ACTIVITY[9002]=nil,nil,nil
end

-- A burst of application metadata changes publishes one complete snapshot.
do
 local applicationIDs={9011,9012,9013,9014,9015}
 S.applications=applicationIDs;S.appStatus={};S.appPending={}
 for _,id in ipairs(applicationIDs) do S.appStatus[id]="applied";S.results[id]={activityIDs={502},name="Before burst",leaderName="Leader-Away",numMembers=1} end
 G.Results:BeginSearch(20100);G.Applications:SyncAll()
 local updates=0;local stop=G:Subscribe(function(kind) if kind=="applications" then updates=updates+1 end end)
 local reads=S.resultReads
 for _=1,6 do for _,id in ipairs(applicationIDs) do S.results[id].name="After burst "..id;Stubs.FireEvent("LFG_LIST_SEARCH_RESULT_UPDATED",id) end end
 T.eq(updates,0);T.eq(S.resultReads,reads,"the native burst remains queued")
 G.Game.frame:GetScript("OnUpdate")()
 T.eq(updates,1,"all application result IDs in one frame publish one complete application snapshot")
 T.eq(S.resultReads,reads+5,"every changed application is still refreshed once")
 for _,id in ipairs(applicationIDs) do T.eq(G:GetApplication(id).name,"After burst "..id);T.eq(G:GetApplication(id).status,"applied") end
 T.eq(G.Game.frame:GetScript("OnUpdate"),nil);T.eq(G:GetResultCount(),0)
 stop();S.applications={};G.Applications:SyncAll();G.Applications:ReleaseFinished()
 for _,id in ipairs(applicationIDs) do S.results[id]=nil end
end

-- Confirmed terminal events still advance status without rebuilding discarded data.
do
 ACTIVITY[9901]={categoryID=3,fullName="Terminal audit",maxNumPlayers=30,mapID=0}
 S.results[9901]={activityIDs={9901},name="Terminal",leaderName="Leader-Away",numMembers=30}
 S.players[9901]={}
 for i=1,30 do S.players[9901][i]={name=(i==1 and "Leader" or "Member"..i).."-Away",classFilename="WARRIOR",assignedRole="DAMAGER",isLeader=i==1} end
 G.Results:BeginSearch(22001);S.applications={9901};S.appStatus[9901]="applied"
 G.Applications:SyncAll();local record=G:GetApplication(9901)
 local results,members,counts=S.resultReads,S.playerReads,S.memberCountReads
 local cancelled=0;local unsub=G:Subscribe(function(kind,id) if kind=="applicationCancelled" and id==9901 then cancelled=cancelled+1 end end)
 S.appStatus[9901]="cancelled";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",9901,"cancelled","applied")
 T.eq(S.resultReads,results,"a confirmed terminal never rereads discarded result metadata")
 T.eq(S.playerReads,members,"a confirmed terminal never rereads the discarded full roster")
 T.eq(S.memberCountReads,counts)
 T.eq(record.status,"cancelled");T.eq(cancelled,1)
 T.eq(G:GetApplication(9901),nil);T.eq(G.Applications:GetActiveCount(),0)
 G.Applications:SyncAll();Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",9901,"cancelled","cancelled")
 T.eq(cancelled,1,"hidden terminal cleanup retains cancellation deduplication across native snapshots and events")
 T.eq(G:GetApplication(9901),nil,"duplicate terminal data does not recreate a hidden application")
 S.appStatus[9901]="applied";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",9901,"applied","cancelled")
 T.ok(G.Applications:IsActive(9901),"a new native application clears the retired marker")
 S.appStatus[9901]="cancelled";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",9901,"cancelled","applied")
 T.eq(cancelled,2,"a new application round still publishes its cancellation")
 unsub();S.applications={};G.Applications:SyncAll()
 S.results[9901],S.players[9901],S.appStatus[9901],ACTIVITY[9901]=nil,nil,nil,nil
end

-- External/native submissions also reconcile the bounded terminal deduplication set.
do
 local retired
 for index=1,20 do
  local name,value=debug.getupvalue(G.Applications.SyncAll,index)
  if name=="retired" then retired=value;break end
 end
 T.ok(retired,"the bounded terminal deduplication state is inspectable")
 S.applications={};G.Applications:SyncAll()
 local getInfo=C_LFGList.GetApplicationInfo
 C_LFGList.GetApplicationInfo=function(id) if S.appStatus[id]~=nil then return getInfo(id) end end
 local cancelled=0;local stop=G:Subscribe(function(kind) if kind=="applicationCancelled" then cancelled=cancelled+1 end end)
 for index=1,120 do
  local id=110000+index
  S.applications={id};S.appStatus[id]="applied"
  G.Applications:OnStatusUpdated(id,"applied","none")
  S.appStatus[id]="cancelled";G.Applications:OnStatusUpdated(id,"cancelled","applied")
  local count=0;for _ in pairs(retired) do count=count+1 end
  T.eq(count,1,"native events prune retired IDs that are no longer in the native list")
  T.eq(G.Applications:GetActiveCount(),0);T.eq(#G:GetApplications(),0)
  S.applications={};S.appStatus[id]=nil
 end
 T.eq(cancelled,120)
 G.Applications:OnStatusUpdated(110120,"none","cancelled")
 T.eq(next(retired),nil,"the final native absence releases its deduplication marker")
 G.Applications:OnStatusUpdated(110120,"cancelled","cancelled")
 T.eq(cancelled,120,"a late event for a removed native application does not repeat cancellation")
 T.eq(#G:GetApplications(),0)
 stop();C_LFGList.GetApplicationInfo=getInfo
end

-- Reuse only a known identity at the same position; tooltip-held identities stay stable.
do
 ACTIVITY[9004]={fullName="Identity arena",shortName="",categoryID=7,mapID=0,maxNumPlayers=5,isPvpActivity=true,isRatedPvpActivity=true}
 ACTIVITY[9005]={fullName="Identity dungeon",shortName="",categoryID=2,mapID=0,maxNumPlayers=5}
 S.results[9004]={activityIDs={9004},name="Identity snapshot",leaderName="Stable-Away",numMembers=2,numCharFriends=1,leaderPvpRatingInfo={{bracket=2,rating=1400,activityName="3v3"}}}
 S.players[9004]={
  {name="Stable-Away",classFilename="WARRIOR",className="Warrior",specName="Arms",assignedRole="DAMAGER",isLeader=true,areaName="Before",lfgRoles=4,isLeaver=true},
  {name="Second-Away",classFilename="PRIEST",className="Priest",specName="Holy",assignedRole="HEALER"}}
 S.friends[9004]={character={"Stable-Away"}}
 G.Results:BeginSearch(20001);S.resultIDs={9004};G.Results:CommitResults(20001)
 local details=G:GetResultDetails(9004);local held,second=details.members[1],details.members[2]
 T.eq(held.rating,1400);T.eq(held.isCharFriend,nil,"a full leader identity retains rating data without search relationship attribution")
 S.results[9004].activityIDs={9005};S.results[9004].numCharFriends=0
 S.players[9004]={
  {name="Stable-Away",classFilename="WARRIOR",className="Warrior",specName="Fury",assignedRole="DAMAGER",isLeader=true,lfgRoles=4},
  {name="Second-Away",classFilename="PRIEST",className="Priest",specName="Discipline",assignedRole="HEALER"}}
 G.Results:OnResultUpdated(9004);G:GetResultDetails(9004)
 T.ok(details.members[1]==held,"fresh native tables reuse the same explicit identity at the same position")
 T.eq(held.specName,"Fury");T.eq(held.lfgRoles,4,"all native fields survive the copy")
 T.eq(held.areaName,nil,"native fields that disappear do not survive in the reused member")
 T.eq(held.isLeaver,nil);T.eq(held.isCharFriend,nil);T.eq(held.ratingKind,"dungeon")
 T.eq(held.rating,nil);T.eq(held.pvpRatingInfo,nil,"old PvP metadata is cleared when the activity changes")
 S.players[9004][1]=held -- Existing fixtures may return the already normalized object.
 G.Results:OnResultUpdated(9004);G:GetResultDetails(9004)
 T.eq(held.name,"Stable-Away");T.eq(held.classFilename,"WARRIOR","a native object aliased to the cached member is never wiped before copying itself")
 S.players[9004]={
  {name="Second-Away",classFilename="PRIEST",specName="Discipline"},
  {name="Stable-Away",classFilename="WARRIOR",specName="Protection"}}
 G.Results:OnResultUpdated(9004);G:GetResultDetails(9004)
 T.ok(details.members[1]~=held and details.members[2]~=second,"reordering replaces slots instead of changing their previous identities")
 T.eq(held.name,"Stable-Away");T.eq(held.specName,"Fury","a tooltip-held member is not rewritten as a different slot's player")
 S.players[9004]={{name="Unknown",classFilename="MAGE",specName="Frost"}}
 S.results[9004].numMembers=1;G.Results:OnResultUpdated(9004);G:GetResultDetails(9004)
 local unknown=details.members[1];T.eq(#details.members,1,"a smaller native roster truncates the reused array")
 S.players[9004]={{name="Unknown",classFilename="MAGE",specName="Fire"}}
 G.Results:OnResultUpdated(9004);G:GetResultDetails(9004)
 T.ok(details.members[1]~=unknown,"an incomplete player identity cannot authorize object reuse")
 T.eq(unknown.specName,"Frost");T.eq(details.members[1].specName,"Fire")
 G.Results:BeginSearch(20002)
 S.results[9004],S.players[9004],S.friends[9004],ACTIVITY[9004],ACTIVITY[9005]=nil,nil,nil,nil,nil
end

-- Creation settings are saved only by an explicit favorite action.
do
 local store,changes={},0
 local presets=A.CreationPresets.New(store,function() changes=changes+1 end)
 local data={activityID=502,name="+18 friends",comment="Keep full text",requiredItemLevel=320,requiredDungeonScore=3500,privateGroup=true,isCrossFactionListing=true,autoAccept=false,questID=900,playstyle=2,generalPlaystyle=3,newPlayerFriendly=true}
 T.eq(presets:Get(),store,"the saved favorites array is the only list")
 local first=presets:ToggleFavorite(data)
 T.ok(first);T.eq(changes,1)
 T.eq(first.favorite,true);T.eq(first.name,nil);T.eq(first.comment,nil);T.eq(first.autoTitle,nil)
 T.eq(first.privateGroup,true);T.eq(first.questID,900);T.eq(first.generalPlaystyle,3)
 local form={activityID=502,requiredItemLevel=320,requiredDungeonScore=3500,requiredPvpRating=0,isPrivateGroup=true,isAutoAccept=false,isCrossFactionListing=true,questID=900,playstyle=2,generalPlaystyle=3,newPlayerFriendly=true}
 T.eq(presets:Find(form),first,"form flags match the normalized listing flags")
 T.eq(changes,1,"matching does not write or notify")
 local second=presets:ToggleFavorite({activityID=503})
 T.eq(presets:Get()[1],second,"a new user favorite is inserted first")
 data.name="|Ku1|k";data.comment="A different description"
 T.eq(presets:Find(data),first,"protected or custom text is irrelevant to favorite identity")
 T.eq(presets:Get()[1],second);T.eq(changes,2,"matching never reorders favorites")
 T.eq(presets:ToggleFavorite(form),nil,"the same settings cancel the existing favorite")
 T.eq(#store,1);T.eq(first.favorite,nil)
 form.requiredItemLevel=325
 local changed=presets:ToggleFavorite(form)
 T.eq(presets:Get()[1],changed);T.eq(presets:Find(data),nil,"changed requirements are a different favorite")
 local basic=presets:ToggleFavorite({activityID=501})
 local explicitDefaults={activityID=501,requiredItemLevel=0,requiredDungeonScore=0,requiredPvpRating=0,isAutoAccept=false,isPrivateGroup=false,isCrossFactionListing=false,newPlayerFriendly=false,playstyle=0,generalPlaystyle=0,questID=0}
 T.eq(presets:Find(explicitDefaults),basic,"missing requirements and flags match form defaults")
 T.eq(presets:ToggleFavorite(explicitDefaults),nil);T.eq(presets:Find({activityID=501}),nil)
 local restored=A.CreationPresets.New(store,function() end)
 T.eq(restored:Get()[1],changed);T.eq(restored:Get()[1].requiredItemLevel,325,"favorite order and settings survive a reload")
 presets:Remove(second);T.eq(#store,1);T.eq(second.favorite,nil)
 local notified=changes;presets:Remove(second);T.eq(changes,notified,"removing an absent favorite does not notify")
 T.eq(presets.Record,nil,"there is no automatic recording API")
 T.eq(presets:ToggleFavorite({activityID=0}),nil)
 T.eq(presets:ToggleFavorite({activityID=99999999}),nil,"unknown activities cannot be saved")
 T.eq(changes,notified);T.eq(#store,1)
 local oldest={activityID=502,name="Old name",comment="Old description",requiredItemLevel=320,favorite=true,inHistory=true,usedAt=1,autoTitle=true}
 local newest={activityID=502,name="|Ku1|k",comment="|Ku1|k",requiredItemLevel=320,requiredDungeonScore=0,isAutoAccept=false,isPrivateGroup=false,favorite=true,usedAt=7}
 local other={activityID=503,name="Other activity",favorite=true,inHistory=true,usedAt=6}
 local legacy={
  {activityID=501,name="History only",inHistory=true,usedAt=9},oldest,other,newest,
  {activityID=504,inHistory=true,favorite=false,usedAt=8},
 }
 local migrated=A.CreationPresets.New(legacy,function() error("construction must not notify before service registration") end)
 T.eq(#legacy,2);T.eq(migrated:Get()[1],newest,"migration keeps the newest equivalent favorite")
 T.eq(migrated:Get()[2],other,"history-only entries are discarded")
 for _,entry in ipairs(legacy) do
  T.eq(entry.favorite,true);T.eq(entry.name,nil);T.eq(entry.comment,nil);T.eq(entry.autoTitle,nil);T.eq(entry.inHistory,nil);T.eq(entry.usedAt,nil)
 end
 A.CreationPresets.New(legacy,function() end);T.eq(legacy[1],newest);T.eq(legacy[2],other,"migration is stable after timestamps are removed")
 local secret,wasSecret={},issecretvalue
 _G.issecretvalue=function(value) return value==secret end
 T.eq(presets:ToggleFavorite({activityID=secret}),nil,"a secret activity is not saved")
 local public=presets:ToggleFavorite({activityID=504,requiredItemLevel=secret,name=secret,comment=secret})
 T.ok(public);T.eq(public.requiredItemLevel,0);T.eq(public.name,nil);T.eq(public.comment,nil)
 _G.issecretvalue=wasSecret
end
-- Remote search members do not inherit their leader's faction.
do
 S.results[8011]={activityIDs={502},name="Faction party",leaderName="Leader-Away",leaderFactionGroup=0,numMembers=2}
 S.players[8011]={{name="Leader-Away",classFilename="MAGE",isLeader=true},{name="Guest-Away",classFilename="WARRIOR"}}
 local record=G.Results:Capture(8011)
 local details=G.Results:GetDetails(record)
 T.eq(details.members[1].factionGroup,0);T.eq(details.members[2].factionGroup,nil,"a cross-faction party's other member is not assumed to match its leader")
 S.results[8011].leaderFactionGroup=1;S.now=S.now+1;G.Results:Capture(8011,record)
 T.eq(G.Results:GetDetails(record).members[1].factionGroup,1,"a changed native leader faction invalidates cached member details")
 S.results[8011],S.players[8011]=nil,nil
end
-- Repeated applicant snapshots reuse static race metadata, while member faction
-- and temporarily missing native data continue to follow current native values.
do
 local entry,applicants,members=S.activeEntry,S.applicants,S.applicantMembers
 local raceInfo,factionInfo=C_CreatureInfo.GetRaceInfo,C_CreatureInfo.GetFactionInfo
 local raceReads,factionReads,available=0,0,false
 C_CreatureInfo.GetRaceInfo=function(id)
  raceReads=raceReads+1
  if id==9001 then return {raceID=id,raceName="Neutral test race"} end
  if id==9002 and available then return {raceID=id,raceName="Recovered test race"} end
 end
 C_CreatureInfo.GetFactionInfo=function(id)
  factionReads=factionReads+1
  if id==9001 then return {groupTag="Neutral"} end
  if id==9002 and available then return {groupTag="Alliance"} end
 end
 S.activeEntry={activityIDs={502},name="Static race metadata"};S.applicants={};S.applicantMembers={}
 for id=8101,8150 do
  S.applicants[id]={applicationStatus="applied",numMembers=5,displayOrderID=id}
  S.applicantMembers[id]={}
  for i=1,5 do S.applicantMembers[id][i]={name="Static"..id.."_"..i.."-Away",class="MAGE",raceID=9001,factionGroup=1} end
 end
 G.Listing:OnEntryUpdate();G.Applicants:RefreshList(true,true)
 T.eq(raceReads,1);T.eq(factionReads,1,"250 members of one race share successful static metadata")
 G.Applicants:RefreshList(true,true)
 T.eq(raceReads,1);T.eq(factionReads,1,"an unchanged native applicant list does not allocate race metadata again")
 local member=G:GetApplicant(8101).members[1]
 S.applicantMembers[8101][1].factionGroup=0;G.Applicants:OnApplicantUpdated(8101)
 T.eq(member.raceName,"Neutral test race");T.eq(member.factionGroup,0,"cached neutral metadata uses the member's current faction")
 T.eq(raceReads,1);T.eq(factionReads,1)
 S.applicantMembers[8101][1].raceID=9002;G.Applicants:OnApplicantUpdated(8101)
 T.eq(member.raceName,nil);T.eq(member.factionGroup,0,"missing static data clears the old race and retains native faction")
 T.eq(raceReads,2);T.eq(factionReads,2)
 available=true;G.Applicants:OnApplicantUpdated(8101)
 T.eq(member.raceName,"Recovered test race");T.eq(member.factionGroup,1,"a later native snapshot recovers missing race metadata")
 T.eq(raceReads,3);T.eq(factionReads,3)
 G.Applicants:OnApplicantUpdated(8101)
 T.eq(raceReads,3);T.eq(factionReads,3,"recovered successful metadata is reused")
 S.applicantMembers[8101][1].raceID=nil;S.applicantMembers[8101][1].factionGroup=nil;G.Applicants:OnApplicantUpdated(8101)
 T.eq(member.raceName,nil);T.eq(member.factionGroup,nil,"missing race and faction clear the reused member")
 C_CreatureInfo.GetRaceInfo,C_CreatureInfo.GetFactionInfo=raceInfo,factionInfo
 S.activeEntry,S.applicants,S.applicantMembers=entry,applicants,members
 G.Listing:OnEntryUpdate();G.Applicants:Clear();G.Applicants:Restore()
end

-- Native Mythic+ summaries are lazy, event-invalidated and tied to the exact applicant member.
do
 local entry,applicants,members=S.activeEntry,S.applicants,S.applicantMembers
 local best,current=C_LFGList.GetApplicantBestDungeonScore,C_LFGList.GetApplicantDungeonScoreForListing
 local maps,mapInfo=C_ChallengeMode.GetMapTable,C_ChallengeMode.GetMapUIInfo
 local duration,success=1600000,true
 local bestName="Best dungeon"
 local mapReads=0
 C_ChallengeMode.GetMapTable=function() return {900,901} end
 C_ChallengeMode.GetMapUIInfo=function(challengeID)
  mapReads=mapReads+1
  T.ok(challengeID~=111,"the activity's game MapID is never passed as a challenge ID")
  return challengeID==901 and "Current dungeon" or "Best dungeon",challengeID,challengeID==901 and 1800 or 1980,nil,nil,challengeID==901 and 111 or 222
 end
 local reads=0
 C_LFGList.GetApplicantBestDungeonScore=function(id,index) reads=reads+1;T.eq(id,8001);T.eq(index,1);return {mapName=bestName,bestRunLevel=19,finishedSuccess=false,bestRunDurationMs=1952000} end
 C_LFGList.GetApplicantDungeonScoreForListing=function(id,index,activity) reads=reads+1;T.eq(id,8001);T.eq(index,1);T.eq(activity,502);return {mapScore=315.7,mapName="Current dungeon",bestRunLevel=18,finishedSuccess=success,bestRunDurationMs=duration} end
 S.activeEntry={activityIDs={502},name="Mythic listing"};S.applicants={[8001]={applicationStatus="applied",numMembers=2}};S.applicantMembers={[8001]={{name="Alliance-Away",class="MAGE",factionGroup=0,raceID=1},{name="Horde-Away",class="WARRIOR",factionGroup=0,raceID=2}}}
 G.Listing:OnEntryUpdate();G:RefreshApplicants()
 local member=G:GetApplicant(8001).members[1]
 T.eq(member.factionGroup,1);T.eq(G:GetApplicant(8001).members[2].factionGroup,0)
 T.eq(member.raceID,1);T.eq(member.raceName,"人类","applicants keep localized native race data")
 T.eq(G:GetApplicant(8001).members[2].raceName,"兽人")
 T.eq(reads,0,"list refresh does not query dungeon detail APIs")
 T.eq(G:GetApplicantMapScore(member),315.7);T.eq(reads,1,"a visible map score reads only the listed dungeon")
 T.eq(G:GetApplicantMapScore(member),315.7);T.eq(reads,1,"row repaint reuses the current-dungeon snapshot")
 local margin,status,run=G:GetApplicantTimeMargin(member)
 T.eq(margin,200);T.eq(status,"known");T.eq(run.durationMs,1600000);T.eq(run.timeLimitSeconds,1800)
 T.eq(mapReads,2,"challenge map IDs are matched by GetMapUIInfo's sixth return")
 T.eq(reads,1,"showing real time reuses the current score and never reads the best-run API")
 T.eq(G:GetApplicantTimeMargin(member),200);T.eq(mapReads,2,"unchanged time display reuses the listing-map limit")
 local scores=G:GetApplicantDungeonScores(member)
 T.eq(reads,2,"opening details only adds the best-run query");T.eq(scores.current.level,18);T.eq(scores.current.timed,true);T.eq(scores.best.level,19);T.eq(scores.best.timed,false)
 T.eq(scores.best.durationMs,1952000);T.eq(scores.best.timeLimitSeconds,1980,"best run uses its own native dungeon name, not the listing map's limit")
 T.eq(mapReads,4,"details resolve both exact-name matches before retaining the best-run limit")
 T.eq(G:GetApplicantDungeonScores(member),scores);T.eq(reads,2,"reopening unchanged details reuses the snapshot")
 T.eq(mapReads,4,"repainting details reuses both successful run limits")
 S.applicantMembers[8001][1].raceID=24;S.applicantMembers[8001][1].factionGroup=1;G.Applicants:OnApplicantUpdated(8001)
 T.eq(member.raceName,"熊猫人");T.eq(member.factionGroup,1,"a neutral race uses the applicant's own faction")
 S.applicantMembers[8001][1].factionGroup=nil;S.applicantMembers[8001][1].raceID=nil;G.Applicants:OnApplicantUpdated(8001)
 T.eq(member.factionGroup,nil,"missing native faction clears the previous marker")
 T.eq(member.raceName,nil,"missing native race clears the reused member's previous race")
 T.ok(G:GetApplicantDungeonScores(member)~=scores);T.eq(reads,4)
 duration=1830000;G.Applicants:OnApplicantUpdated(8001)
 T.eq(G:GetApplicantTimeMargin(member),-30,"actual duration beyond the limit retains the negative margin")
 success=false;G.Applicants:OnApplicantUpdated(8001)
 local unavailable,reason=G:GetApplicantTimeMargin(member);T.eq(unavailable,nil);T.eq(reason,"unavailable","false success alone is not called overtime")
 success=true
 local secret,wasSecret={},issecretvalue;_G.issecretvalue=function(value) return value==secret end
 for _,invalid in ipairs({0,-1,math.huge,0/0,"1600000",secret}) do
  duration=invalid;G.Applicants:OnApplicantUpdated(8001)
  local value,kind=G:GetApplicantTimeMargin(member);T.eq(value,nil);T.eq(kind,"unavailable","invalid or secret duration is never formatted or calculated")
  T.eq(member.dungeonScores.current.durationMs,nil)
 end
 _G.issecretvalue=wasSecret
 duration=1600000
 local activity=G.Catalog:GetActivity(502);local mapID=activity.mapID;activity.mapID=333
 G.Applicants:OnApplicantUpdated(8001)
 local missingLimit,missingKind=G:GetApplicantTimeMargin(member);T.eq(missingLimit,nil);T.eq(missingKind,"unknown")
 C_ChallengeMode.GetMapUIInfo=function(challengeID) return "Current dungeon",challengeID,1800,nil,nil,333 end
 T.eq(G:GetApplicantTimeMargin(member),200,"temporarily missing map limits retry on the next explicit request")
 activity.mapID=mapID
 T.eq(G:GetApplicantTimeMargin({applicantID=8001,applicantIndex=1}),nil,"time summaries only belong to the current authoritative member object")
 bestName="Late dungeon";G.Applicants:OnApplicantUpdated(8001)
 scores=G:GetApplicantDungeonScores(member)
 T.eq(scores.best.timeLimitSeconds,nil,"a different best dungeon cannot reuse the previous name's limit")
 C_ChallengeMode.GetMapUIInfo=function(challengeID) return "Late dungeon",challengeID,2100,nil,nil,111 end
 T.eq(G:GetApplicantDungeonScores(member).best.timeLimitSeconds,2100,"missing best-run limits retry when details are explicitly requested again")
 bestName="Ambiguous dungeon";G.Applicants:OnApplicantUpdated(8001)
 C_ChallengeMode.GetMapUIInfo=function(challengeID) return bestName,challengeID,challengeID==900 and 1800 or 1980,nil,nil,111 end
 T.eq(G:GetApplicantDungeonScores(member).best.timeLimitSeconds,nil,"conflicting native limits with the same name remain unknown")
 C_LFGList.GetApplicantBestDungeonScore=function() return nil end
 C_LFGList.GetApplicantDungeonScoreForListing=function() return {mapScore=0,bestRunLevel=0,mapName="Current dungeon"} end
 G.Applicants:OnApplicantUpdated(8001);scores=G:GetApplicantDungeonScores(member)
 T.eq(scores.best,nil);T.eq(scores.current,nil,"empty native results remain unavailable, not fabricated level zero")
 T.eq(G:GetApplicantMapScore(member),0,"a real zero map score is kept even without a completed run")
 local noRun,kind=G:GetApplicantTimeMargin(member);T.eq(noRun,nil);T.eq(kind,"none")
 C_LFGList.GetApplicantDungeonScoreForListing=function() reads=reads+1;return nil end
 G.Applicants:OnApplicantUpdated(8001);T.eq(G:GetApplicantMapScore(member),nil);local missingReads=reads
 T.eq(G:GetApplicantMapScore(member),nil);T.eq(reads,missingReads,"unavailable map scores are cached until the next applicant event")
 S.activeEntry.activityIDs={501};G.Listing:OnEntryUpdate();G:RefreshApplicants();T.eq(G:GetApplicantDungeonScores(member),nil,"non-key activities do not show Mythic+ summaries")
 T.eq(G:GetApplicantMapScore(member),nil)
 G.Applicants:Clear();T.eq(G:GetApplicantDungeonScores(member),nil,"a retired member cannot query another applicant")
 T.eq(G:GetApplicantMapScore(member),nil)
 T.eq(G:GetApplicantTimeMargin(member),nil,"retired members cannot reuse time data from a new record")
 C_LFGList.GetApplicantBestDungeonScore,C_LFGList.GetApplicantDungeonScoreForListing=best,current
 C_ChallengeMode.GetMapTable,C_ChallengeMode.GetMapUIInfo=maps,mapInfo
 S.activeEntry,S.applicants,S.applicantMembers=entry,applicants,members;G.Listing:OnEntryUpdate()
end

-- Search relationships stay group-level even when local character identities
-- are complete. Name-only members still do not acquire guessed player keys.
do
 local view={};G:Attach(view,"search")
 S.social.bnet={{accountName="晴昼秋岚",accounts={
  {clientProgram="WoW",wowProjectID=1,isOnline=true,isInCurrentRegion=true,characterName="浅墨影",realmName="白银之手",playerGuid="Player-Shallow"},
 }}}
 S.results[8720]={activityIDs={501},name="H56",leaderName="Lauren-凤凰之神",numMembers=2,numBNetFriends=1,numCharFriends=0,numGuildMates=0}
 S.players[8720]={{name="Lauren",classFilename="DRUID",specName="恢复",isLeader=true},{name="浅墨影-白银之手",classFilename="ROGUE",specName="敏锐"}}
 S.friends[8720]={bnet={"晴昼秋岚"}}
 Fire("BN_FRIEND_INFO_CHANGED",1)
 G.Results:BeginSearch(23000);S.resultIDs={8720};G.Results:CommitResults(23000)
 local record=G:GetResult(8720);local details=G:GetResultDetails(8720)
 T.eq(record.bnetFriends,1,"the result summary knows that this group contains a Battle.net friend")
 T.eq(details.members[1].nameKey,"Lauren-凤凰之神","the native leader flag uses the full leader identity already supplied by the search result")
 T.eq(details.members[2].name,"浅墨影-白银之手","the full native name is preserved for the search tooltip")
 T.eq(details.members[2].nameKey,"浅墨影-白银之手");T.eq(details.members[2].isBNetFriend,nil,"even a known full character identity is not attributed a search relationship")
 T.same(details.relationships,{bnet={"晴昼秋岚"},character={},guild={}},"the native Battle.net name stays separate from the character roster")
 S.players[8720][2].name="浅墨影";G.Results:OnResultUpdated(8720);details=G:GetResultDetails(8720)
 T.eq(details.members[2].nameKey,nil,"name-only data does not acquire a guessed canonical identity")
 T.eq(details.members[2].isBNetFriend,nil,"name-only search data also has no member relationship attribution")
 T.eq(details.members[1].isBNetFriend,nil,"the leader has no search relationship attribution either")
 S.social.bnet[1].accounts[2]={clientProgram="WoW",wowProjectID=1,isOnline=true,isInCurrentRegion=true,characterName="浅墨影",realmName="燃烧之刃"}
 Fire("BN_FRIEND_INFO_CHANGED",1)
 T.eq(G:GetResultDetails(8720).members[2].isBNetFriend,nil,"local same-name relationships do not change search member data")
 S.social.bnet[1].accounts[2]=nil;Fire("BN_FRIEND_INFO_CHANGED",1)
 S.players[8720][2].name="浅墨影-无关服务器";G.Results:OnResultUpdated(8720)
 T.eq(G:GetResultDetails(8720).members[2].isBNetFriend,nil,"a different realm also leaves the search member unclassified")
 S.players[8720][2].name="浅墨影";S.players[8720][3]={name="浅墨影-白银之手",classFilename="ROGUE"};S.results[8720].numMembers=3
 G.Results:OnResultUpdated(8720);details=G:GetResultDetails(8720)
 T.eq(details.members[2].isBNetFriend,nil,"duplicate short names do not cause search member attribution")
 T.eq(details.members[3].isBNetFriend,nil,"a second fully named search member stays unclassified")
 S.players[8720][3]=nil;S.results[8720].numMembers=2;G.Results:OnResultUpdated(8720)
 T.eq(G:GetResultDetails(8720).members[2].isBNetFriend,nil,"a new member batch retains no relationship markers")
 local reads=S.playerReads;S.social.bnet={};Fire("BN_FRIEND_INFO_CHANGED",1)
 T.eq(G:GetResultDetails(8720).members[2].isBNetFriend,nil,"observer changes do not attribute cached search members")
 T.eq(S.playerReads,reads,"a relationship update reuses the existing native member snapshot")
 T.eq(G:GetResult(8720).bnetFriends,1,"native aggregate evidence is preserved independently of local indexes")
 T.eq(G:GetResultDetails(8720).relationships.bnet[1],"晴昼秋岚","the native name list remains available until the search result changes")
 S.social.bnet={};S.results[8720],S.players[8720],S.friends[8720]=nil,nil,nil;Fire("BN_FRIEND_INFO_CHANGED",1);G:Detach(view)
end

-- Relationships belong to the observer, including non-manager applicants.
do
 local entry,applicants,applicantMembers=S.activeEntry,S.applicants,S.applicantMembers
 S.activeEntry=nil;G.Listing:OnEntryUpdate()
 local friendRequests,guildRequests=S.friendRequests or 0,S.guildRequests or 0
 local view={};G:Attach(view,"search")
 T.eq(#Stubs.FramesWithEvent("BN_FRIEND_INFO_CHANGED"),0,"searching uses native relationship aggregates without local social listeners")
 local applications,status,pending=S.applications,S.appStatus,S.appPending
 S.applications={8703};S.appStatus={[8703]="applied"};S.appPending={}
 G.Applications:Restore();T.ok(G.Applications:IsActive(8703))
 G:Detach(view)
 T.eq(#Stubs.FramesWithEvent("BN_FRIEND_INFO_CHANGED"),0,"a background application does not own a local relationship subscription")
 T.eq(Stubs.FireEvent("FRIENDLIST_UPDATE"),0,"unused social changes cannot schedule background relationship work")
 T.eq(G.Relations.timer,nil)
 G:Attach(view,"search")
 T.eq(S.friendRequests or 0,friendRequests,"search and application transitions never request a character friend refresh")
 T.eq(S.guildRequests or 0,guildRequests,"search and application transitions never request a guild refresh")
 S.applications,S.appStatus,S.appPending=applications,status,pending;G.Applications:Restore()
 S.social.bnet={{displayName="浅墨影",accounts={
  {clientProgram="WoW",wowProjectID=1,isOnline=true,isInCurrentRegion=true,characterName="Other",realmName="Away"},
  {clientProgram="WoW",wowProjectID=1,isOnline=true,isInCurrentRegion=true,characterName="晴昼秋岚",realmName="燃烧之刃",playerGuid="Player-Bnet"},
  {clientProgram="WoW",wowProjectID=2,isOnline=true,isInCurrentRegion=true,characterName="Classic",realmName="Away"},
 }}}
 S.social.friends={{name="RoleFriend-Away",guid="Player-Friend"}}
 S.social.guildID=7;S.social.guild={{name="晴昼秋岚-燃烧之刃",guid="Player-Bnet"}}
 S.results[8701]={activityIDs={502},name="Observer friends",leaderName="Leader-Away",numMembers=3,numBNetFriends=0,numCharFriends=0,numGuildMates=0}
 S.players[8701]={
  {name="Leader-Away",classFilename="WARRIOR",isLeader=true},
  {name="晴昼秋岚-燃烧之刃",classFilename="PRIEST"},
  {name="浅墨影-Away",classFilename="MAGE"},
 }
 G.Results:BeginSearch(23001);S.resultIDs={8701};G.Results:CommitResults(23001)
 G.Search:SetFilters({friends=true})
 T.eq(table.concat(G:GetResults(),","),"","search relationship filters use native aggregate evidence without attributing local members")
 local record=G:GetResult(8701);local details=G:GetResultDetails(8701)
 T.eq(record.bnetFriends,0,"observer evidence does not rewrite native aggregate counts")
 T.eq(details.members[2].isBNetFriend,nil,"local Battle.net identities are not attached to search members")
 T.eq(details.members[2].isGuildMate,nil,"local guild identities are not attached to search members")
 T.eq(details.members[3].isBNetFriend,nil,"Battle.net nicknames never identify a search roster member")
 local reads=S.playerReads;G.Search:SetFilters({guild=true});T.eq(table.concat(G:GetResults(),","),"")
 T.eq(S.playerReads,reads,"relationship filters do not read native members")
 local createView={};G:Attach(createView,"create")
 T.eq(#Stubs.FramesWithEvent("BN_FRIEND_INFO_CHANGED"),1,"the current-roster view owns live observer relationships")
 T.eq(S.friendRequests,friendRequests+1);T.eq(S.guildRequests,guildRequests+1)
 local observed={nameKey="晴昼秋岚-燃烧之刃",guid="Player-Bnet"}
 G.Relations:Apply(observed)
 T.ok(observed.isBNetFriend and observed.isGuildMate,"the display consumes a baseline before testing a real relationship-change burst")
 local notifications=0;local unsub=G:Subscribe(function(kind) if kind=="relations" then notifications=notifications+1 end end)
 local sort,sorts=table.sort,0
 table.sort=function(values,compare) sorts=sorts+1;return sort(values,compare) end
 S.social.bnet[1].accounts={};S.social.guild={};Fire("BN_FRIEND_INFO_CHANGED",1);Fire("GUILD_ROSTER_UPDATE",true)
 T.eq(table.concat(G:GetResults(),","),"","local observer changes preserve native relationship filter results")
 T.eq(G:GetResultDetails(8701).members[2].isBNetFriend,nil);T.eq(details.members[2].isGuildMate,nil)
 T.eq(S.playerReads,reads,"observer changes do not reread unchanged native search members")
 T.eq(notifications,0);Stubs.AdvanceClock(0)
 T.eq(notifications,1,"a burst of relationship events produces one display notification")
 T.eq(sorts,0,"local relationship changes never invalidate the native search order")
 table.sort=sort
 S.social.bnet[1].accounts={{clientProgram="WoW",wowProjectID=1,isOnline=true,isInCurrentRegion=true,characterName="晴昼秋岚",realmName="燃烧之刃"}}
 Fire("BN_FRIEND_INFO_CHANGED",1)
 local leader,assistant,inGroup=_G.UnitIsGroupLeader,_G.UnitIsGroupAssistant,_G.IsInGroup
 _G.UnitIsGroupLeader=function() return false end;_G.UnitIsGroupAssistant=function() return false end
 _G.IsInGroup=function() return true end
 S.activeEntry={activityIDs={502}};G.Listing:OnEntryUpdate()
 G:Detach(createView)
 T.eq(#Stubs.FramesWithEvent("BN_FRIEND_INFO_CHANGED"),1,"an active listing retains observer relationships after the roster view closes")
 S.applicants={[8702]={applicationStatus="applied",numMembers=3,displayOrderID=1}}
 S.applicantMembers={[8702]={
  {name="晴昼秋岚",class="PRIEST"},
  {name="RoleFriend-Away",class="MAGE"},
  {name="Unknown-Away",class="WARRIOR",relationship="friend"},
 }}
 G:RefreshApplicants();local app=G:GetApplicant(8702)
 T.eq(app.members[1].isBNetFriend,true,"ordinary members get relationships relative to their own Battle.net friends")
 T.eq(app.members[2].isCharFriend,true)
 T.eq(app.members[3].isFriend,true,"native generic friendship remains usable without claiming Battle.net attribution")
 T.eq(app.members[3].isBNetFriend,false);T.eq(app.members[3].isCharFriend,false)
 local inviteCalls=#S.inviteCalls;T.eq(G:Invite(8702),false);T.eq(#S.inviteCalls,inviteCalls,"relationship display does not grant management permission")
 local applicantReads=S.applicantInfoReads
 S.social.bnet[1].accounts={};Fire("BN_FRIEND_INFO_CHANGED",1)
 T.eq(G:GetApplicant(8702).members[1].isBNetFriend,false,"cached name-only applicants lose a removed Battle.net relationship")
 S.social.friends={};Fire("FRIENDLIST_UPDATE")
 T.eq(G:GetApplicant(8702).members[2].isCharFriend,false,"cached applicants lose a removed local relationship")
 T.eq(S.applicantInfoReads,applicantReads,"relationship changes do not refetch applicant data")
 local bare={name="RoleFriend",guid="Player-Friend"};S.guidNames["Player-Friend"]={name="RoleFriend",realm="Away"}
 S.social.friends={{name="RoleFriend",guid="Player-Friend"}};Fire("FRIENDLIST_UPDATE")
 G.Relations:Apply(bare);T.eq(bare.isCharFriend,true,"a GUID resolves a native bare friend name to its complete realm identity")
 local sameName={nameKey="RoleFriend-Elsewhere"};G.Relations:Apply(sameName);T.eq(sameName.isCharFriend,false,"a matching bare name on another realm is unrelated")
 local indexed=S.socialReads;local clock,clockReads=GetTime,0
 GetTime=function() clockReads=clockReads+1;return clock() end
 for i=1,20 do G.Relations:Apply(bare) end
 GetTime=clock
 T.eq(S.socialReads,indexed,"a stable observer index is shared by every member binding")
 T.eq(clockReads,0,"an active unchanged relationship index needs no frame clock reads")
 local fallback={nameKey="Unlisted-Away",relationship="guild"};G.Relations:Apply(fallback);T.eq(fallback.isGuildMate,true,"native guild evidence remains a fallback")
 S.social.friends[#S.social.friends+1]={name="Unqualified-晨风号角"};Fire("FRIENDLIST_UPDATE")
 local incomplete={name="Unqualified",realm=""};G.Relations:Apply(incomplete)
 T.eq(incomplete.isCharFriend,false,"an empty remote realm does not guess a local character identity")
 G.Search:SetFilters({friends=true});T.eq(#G:GetResults(),0)
 S.results[8701].numBNetFriends=1;S.friends[8701]={bnet={"浅墨影"}}
 G.Results:OnResultUpdated(8701)
 T.eq(table.concat(G:GetResults(),","),"8701","unattributable native aggregate evidence remains valid for filtering")
 details=G:GetResultDetails(8701)
 T.eq(details.members[3].isBNetFriend,nil,"a native Battle.net display name cannot attribute a same-named unrelated character")
 local inRaid,partyCount=_G.IsInRaid,_G.GetNumSubgroupMembers
 _G.IsInRaid=function() return false end;_G.GetNumSubgroupMembers=function() return 1 end
 Stubs.SetUnit("party1",{name="RoleFriend",realm="Away",class="MAGE",guid="Player-Friend"})
 G:InvalidateRoster("group")
 local rosterFriend;for _,member in ipairs(G:GetRoster()) do if member.guid=="Player-Friend" then rosterFriend=member end end
 T.ok(rosterFriend and rosterFriend.isCharFriend,"the current roster consumes the same observer relationship index")
 S.social.guild[#S.social.guild+1]={name="本人-晨风号角",guid="P-0"};Fire("GUILD_ROSTER_UPDATE",true)
 local ownMember;for _,member in ipairs(G:GetRoster()) do if member.isSelf then ownMember=member;break end end
 T.ok(ownMember and ownMember.isSelf)
 T.eq(ownMember.isGuildMate,false,"the observer is not shown as their own guildmate")
 T.eq(ownMember.isBNetFriend,false);T.eq(ownMember.isCharFriend,false);T.eq(ownMember.isFriend,false)
 Stubs.SetUnit("party1",nil);_G.IsInRaid,_G.GetNumSubgroupMembers=inRaid,partyCount
 local social=S.social;S.social={friends={},bnet={},guild={}}
 Fire("FRIENDLIST_UPDATE");S.results[8701].numBNetFriends=0
 G.Results:BeginSearch(23002);G.Results:CommitResults(23002)
 local emptyReads=S.playerReads
 G.Search:SetFilters({friends=true});T.eq(#G:GetResults(),0)
 T.eq(S.playerReads,emptyReads,"zero native aggregate counts never fetch members to infer a relationship")
 S.social=social
 unsub();_G.UnitIsGroupLeader,_G.UnitIsGroupAssistant,_G.IsInGroup=leader,assistant,inGroup
 S.activeEntry=nil;G.Listing:OnEntryUpdate();G.Applicants:Clear();G:Detach(view)
 T.eq(#Stubs.FramesWithEvent("BN_FRIEND_INFO_CHANGED"),0,"the final consumer releases relationship events")
 T.eq(next(G.Relations.names),nil);T.eq(next(G.Relations.guids),nil);T.eq(next(G.Relations.shortNames),nil,"inactive indexes do not retain former friend records or short names")
 T.eq(G.Relations.timer,nil,"the final consumer cancels a queued relationship repaint")
 G.Relations:Apply({guid="Player-Friend"});T.ok(next(G.Relations.guids),"a one-off hidden reader can obtain current relationships")
 Stubs.AdvanceClock(0);T.eq(next(G.Relations.guids),nil);T.eq(G.Relations.timer,nil,"a one-off hidden read releases its index after that frame")
 S.social={friends={},bnet={},guild={}};S.guidNames={};S.results[8701],S.players[8701],S.friends[8701]=nil,nil,nil
 S.activeEntry,S.applicants,S.applicantMembers=entry,applicants,applicantMembers;G.Listing:OnEntryUpdate()
end

-- The search-only note policy does not narrow joined-roster reminders. Use the
-- production reminder owner and native roster events with a local note lookup.
do
 local previousNotes,previousLocale,reminders=A.Notes,A.NotesLocale,A.db.reminders
 Load.addon("LycheeGroup_Notes","Locale.lua")
 local noteRecords={
  ["团长乙-晨风号角"]={name="团长乙",server="晨风号角",reason="队长记录",type="positive"},
  ["治疗者-银松森林"]={name="治疗者",server="银松森林",reason="同行记录",type="caution"},
 }
 A.Notes={L=A.NotesLocale,Records={Find=function(key) return noteRecords[key] end}}
 Load.addon("LycheeGroup_Notes","RosterReminder.lua")
 local reminder=A.Notes.RosterReminder
 local chatBefore=#Stubs.ChatMessages()
 A:SetSetting("reminders","all");reminder.Start()
 Stubs.SetUnit("party1",{name="团长乙",realm="晨风号角",class="WARRIOR",classID=1,guid="Reminder-Leader"})
 Stubs.SetUnit("party2",{name="治疗者",realm="银松森林",class="PRIEST",classID=5,guid="Reminder-Member"})
 Stubs.FireEvent("GROUP_JOINED")
 T.eq(#Stubs.ChatMessages()-chatBefore,2,"入队后核对全队记录，普通队员不受寻队队长范围限制")
 local messages=table.concat(Stubs.ChatMessages(),"\n")
 T.ok(messages:find("团长乙-晨风号角",1,true));T.ok(messages:find("治疗者-银松森林",1,true))
 T.ok(messages:find("同行记录",1,true),"非队长的提醒仍包含其真实记录理由")
 G:InvalidateRoster("group")
 local joinedMember
 for _,member in ipairs(G:GetRoster()) do if member.nameKey=="治疗者-银松森林" then joinedMember=member end end
 T.ok(joinedMember,"已入队名单保留非队长完整身份供笔记和详情读取")
 Stubs.FireEvent("GROUP_ROSTER_UPDATE")
 T.eq(#Stubs.ChatMessages()-chatBefore,2,"重复队伍事件不重复播报")
 reminder.Stop();A:SetSetting("reminders","positive");reminder.Start()
 T.eq(#Stubs.ChatMessages()-chatBefore,3,"入队后的全队核对仍遵循原有提醒类型设置")
 T.ok(Stubs.ChatMessages()[#Stubs.ChatMessages()]:find("团长乙-晨风号角",1,true))
 reminder.Stop();Stubs.SetUnit("party1",nil);Stubs.SetUnit("party2",nil);G:InvalidateRoster("group")
 A.Notes,A.NotesLocale=previousNotes,previousLocale;A:SetSetting("reminders",reminders)
end

-- A cancelled application can request a refresh inside a notification. If a
-- native preparation step fails there, the callback boundary catches the error;
-- browsing must still be recoverable without reloading the addon.
do
 local view={};G:Attach(view,"search");G.Search:EndBrowse();G.Search:OnResultsReceived()
 local applications,statuses,pending=S.applications,S.appStatus,S.appPending
 local results,resultIDs=S.results,S.resultIDs
 local filters={};for key,value in pairs(G.Search:GetFilters()) do filters[key]=value end
 local language,clearText=C_LFGList.GetLanguageSearchFilter,C_LFGList.ClearSearchTextFields
 S.results={[11]={searchResultID=11,activityIDs={502},name="Recoverable search",leaderName="Leader-Home",numMembers=2,age=1}}
 S.resultIDs={11};G.Search:SetFilters({})
 S.applications={11,12,13,14,15};S.appStatus={};S.appPending={}
 for _,id in ipairs(S.applications) do S.appStatus[id]="applied" end
 G.Applications:SyncAll();T.eq(G.Applications:GetActiveCount(),5)
 G.Search:Search("seasonDungeon",502);Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
 local calls=#S.searchCalls
 local stop=G:Subscribe(function(kind,id)
  if kind=="applicationCancelled" and id==11 then G.Search:Search("seasonDungeon",502) end
 end)
 C_LFGList.GetLanguageSearchFilter=function() error("native search preparation unavailable",0) end
 S.appStatus[11]="cancelled";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",11,"cancelled","applied")
 T.eq(G.Applications:GetActiveCount(),4,"cancellation frees one of five slots even when the automatic refresh fails")
 T.eq(#S.searchCalls,calls,"preparation failed before a native search was submitted")
 T.eq(G.Search:GetState(),"failed","a failed cancellation refresh must not leave a phantom in-flight search")
 C_LFGList.GetLanguageSearchFilter=language
 T.ok(G.Search:Search("seasonDungeon",502))
 T.eq(#S.searchCalls,calls+1,"manual refresh submits a new search after the preparation failure")
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
 T.eq(G.Search:GetState(),"done")
 T.ok(#G:GetResults()>0,"results return without a reload")
 C_LFGList.ClearSearchTextFields=function() error("native text reset unavailable",0) end
 T.eq(G.Search:Search("seasonDungeon",502,"leader",""),false)
 T.eq(G.Search:GetState(),"failed","a native text reset error also releases the busy state")
 C_LFGList.ClearSearchTextFields=clearText
 T.ok(G.Search:Search("seasonDungeon",502,"leader",""))
 T.eq(#S.searchCalls,calls+2,"leader search can be retried after its text reset recovers")
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED");T.eq(G.Search:GetState(),"done")
 stop();S.applications,S.appStatus,S.appPending=applications,statuses,pending
 S.results,S.resultIDs=results,resultIDs;G.Search:SetFilters(filters)
 G.Applications:SyncAll();G:Detach(view)
end

-- Failure belongs to the request that was in flight, not the newer queued choice.
do
 local view={};G:Attach(view,"search")
 G.Search:EndBrowse();G.Search:OnResultsReceived()
 for _,reason in ipairs({"timeout","failed"}) do
  local calls=#S.searchCalls
  T.ok(G.Search:Search("3",501))
  T.ok(G.Search:Search("seasonDungeon",502))
  G.Search:OnSearchFailed(reason)
  T.eq(G.Search:GetState(),"waiting","a failed old search preserves the newer queued request")
  Stubs.AdvanceClock(0)
  T.eq(#S.searchCalls,calls+2,"the latest queued choice is submitted once after the old failure")
  T.eq(S.searchCalls[#S.searchCalls].categoryID,2)
  G.Search:OnResultsReceived()
 end
 G:Detach(view)
end

-- Secret entry fields must be filtered before comparison or UI consumption.
do
 local active,autoInvite,wasSecret,permission=S.activeEntry,G.prefs.listingAutoInvite,issecretvalue,G.CanManageListing
 local secret={};_G.issecretvalue=function(value) return rawequal(value,secret) end
 local keys={"autoAccept","name","comment","requiredItemLevel","requiredDungeonScore","requiredPvpRating","privateGroup","questID","playstyle","generalPlaystyle","isCrossFactionListing","newPlayerFriendly"}
 S.activeEntry=nil;G.Listing:OnEntryUpdate()
 S.activeEntry={activityIDs={502}}
 for _,key in ipairs(keys) do S.activeEntry[key]=secret end
 -- Lua 5.1 cannot create the engine's secret scalar; the sentinel verifies
 -- the real event path keeps every restricted value out of its decision snapshot.
 G.Listing:OnEntryUpdate()
 local listing=G:GetListing()
 T.eq(listing.activityID,502,"a restricted active entry still retains its public activity")
 for _,key in ipairs(keys) do T.eq(listing[key],nil,"restricted listing field is unavailable: "..key) end
 T.eq(listing.autoInvite,nil,"an unreadable native flag does not imply an opt-in or opt-out")
 T.eq(G.prefs.listingAutoInvite,nil,"observing a restricted entry does not write the local option")
 local permissionReads=0
 G.CanManageListing=function() permissionReads=permissionReads+1;return false end
 for _,enabled in ipairs({false,true}) do
  G.prefs.listingAutoInvite=enabled;G.Listing:OnEntryUpdate()
  T.eq(G:GetListing().autoInvite,enabled,"explicit auto invitation survives a restricted native flag")
  G.Applicants:TryAutoInvite()
 end
 T.eq(permissionReads,0,"unknown native auto-accept state never starts plugin auto-invitation")
 S.activeEntry={activityIDs={502},name="公开标题",comment="公开说明",requiredItemLevel=328,autoAccept=false,privateGroup=false,isCrossFactionListing=true,newPlayerFriendly=false,generalPlaystyle=4}
 G.prefs.listingAutoInvite=nil;G.Listing:OnEntryUpdate();listing=G:GetListing()
 T.eq(listing.autoAccept,false);T.eq(listing.autoInvite,false);T.eq(listing.privateGroup,false)
 T.eq(listing.isCrossFactionListing,true);T.eq(listing.requiredItemLevel,328);T.eq(listing.generalPlaystyle,4)
 T.eq(listing.name,"公开标题");T.eq(listing.comment,"公开说明")
 G.prefs.listingAutoInvite=true;G.Listing:OnEntryUpdate();G.Applicants:TryAutoInvite()
 T.eq(permissionReads,1,"known native false allows the existing plugin auto-invitation path")
 S.activeEntry.autoAccept=true;G.prefs.listingAutoInvite=nil;G.Listing:OnEntryUpdate();G.Applicants:TryAutoInvite()
 T.eq(G:GetListing().autoInvite,true,"public native true remains the default when no local option is set")
 T.eq(permissionReads,1,"native auto-accept continues to own invitation when enabled")
 local confirmed=G:GetListing();S.activeEntry=secret;G.Listing:OnEntryUpdate()
 T.eq(G:GetListing(),confirmed,"a wholly restricted details table retains the confirmed active entry")
 S.activeEntry=nil;G.Listing:OnEntryUpdate()
 T.eq(G:GetListing(),nil,"native inactive state still retires the listing")
 T.eq(G.prefs.listingAutoInvite,nil)
 S.activeEntry,G.prefs.listingAutoInvite=active,autoInvite
 _G.issecretvalue,G.CanManageListing=wasSecret,permission
 G.Listing:Restore()
end

-- Manual invitations validate whole-party capacity and confirm party conversion.
do
 local active,applicants,members=S.activeEntry,S.applicants,S.applicantMembers
 local groupCount,inRaid,invitedCount=GetNumGroupMembers,IsInRaid,C_LFGList.GetNumInvitedApplicantMembers
 local convert,show,hide,dialogs=C_PartyInfo.ConfirmConvertToRaid,StaticPopup_Show,StaticPopup_Hide,StaticPopupDialogs
 local warning,inviteLabel,cancelLabel=LFG_LIST_CONVERT_TO_RAID_WARNING,INVITE,CANCEL
 LFG_LIST_CONVERT_TO_RAID_WARNING="Convert the party before inviting?";INVITE="Invite";CANCEL="Cancel"
 local count,invited,raid,conversions=4,0,false,0
 GetNumGroupMembers=function() return count end;IsInRaid=function() return raid end
 C_LFGList.GetNumInvitedApplicantMembers=function() return invited end
 C_PartyInfo.ConfirmConvertToRaid=function() conversions=conversions+1;raid=true end
 StaticPopupDialogs={};local popup
 StaticPopup_Show=function(which,_,__,data) popup={which=which,data=data};return popup end
 StaticPopup_Hide=function(which) if popup and popup.which==which then local old=popup;popup=nil;StaticPopupDialogs[which].OnHide(old) end end
 S.activeEntry=nil;S.applicants={};S.applicantMembers={};G.Listing:Restore();G.Applicants:Clear()
 T.ok(G:Publish({activityID=501,isAutoAccept=false}))
 local function Add(id,size)
  S.applicants[id]={applicationStatus="applied",numMembers=size,displayOrderID=id};G.Applicants:OnApplicantUpdated(id)
 end
 Add(6501,2);Add(6502,1)
 local before=#S.inviteCalls
 local ok,err=G:Invite(6501)
 T.eq(ok,nil,"manual conversion awaits explicit confirmation");T.eq(err,nil)
 T.eq(#S.inviteCalls,before);T.eq(conversions,0,"opening confirmation cannot convert the party")
 T.ok(popup);T.eq(StaticPopupDialogs[popup.which].text,LFG_LIST_CONVERT_TO_RAID_WARNING);T.eq(StaticPopupDialogs[popup.which].button1,INVITE)
 T.eq(G:Invite(6501),false,"the same pending confirmation cannot be opened twice")
 local pending=popup;StaticPopupDialogs[pending.which].OnCancel(pending,pending.data)
 T.eq(G:GetApplicant(6501).acting,nil);T.eq(#S.inviteCalls,before)
 G:Invite(6501);pending=popup;StaticPopup_Hide(pending.which)
 T.eq(#S.inviteCalls,before,"hiding the popup cancels its request")
 G:Invite(6501);pending=popup;S.applicants[6501].pendingApplicationStatus="invited"
 StaticPopupDialogs[pending.which].OnAccept(pending,pending.data)
 T.eq(conversions,0,"confirmation checks the newest native pending status even without an event")
 S.applicants[6501].pendingApplicationStatus=nil
 G:Invite(6501);pending=popup
 Add(6503,2);G:Invite(6503);local replacement=popup
 StaticPopupDialogs[pending.which].OnAccept(pending,pending.data)
 T.eq(conversions,0,"replaced dialogs cannot submit their previous request")
 StaticPopup_Hide(replacement.which)
 G:Invite(6501);pending=popup;StaticPopupDialogs[pending.which].OnAccept(pending,pending.data)
 T.eq(conversions,1);T.eq(S.inviteCalls[#S.inviteCalls],6501);T.eq(G:GetApplicant(6501).acting,"invite")
 count=29;T.eq(G:Invite(6502),false,"local unconfirmed invites reserve capacity")
 count=28;G:GetApplicant(6501).acting=nil;invited=2
 T.eq(G:Invite(6502),false,"native pending invitations reserve capacity")
 invited=0;count=40;T.eq(G:Invite(6502),false,"the home group cannot exceed forty members")
 count=4;raid=false;G:Invite(6502);T.eq(S.inviteCalls[#S.inviteCalls],6502,"a fifth member does not require conversion")
 G:GetApplicant(6502).acting=nil
 G:Invite(6501);pending=popup;count=30
 StaticPopupDialogs[pending.which].OnAccept(pending,pending.data)
 T.eq(conversions,1,"confirmation rechecks capacity before converting")
 count=4;G:Invite(6501);pending=popup
 local permission=G.CanManageApplicants;G.CanManageApplicants=function() return false,G.L.applicantPermission end
 StaticPopupDialogs[pending.which].OnAccept(pending,pending.data)
 T.eq(conversions,1,"confirmation rechecks management rights")
 G.CanManageApplicants=permission
 G:Invite(6501);pending=popup;S.activeEntry.activityIDs={502}
 StaticPopupDialogs[pending.which].OnAccept(pending,pending.data)
 T.eq(conversions,1,"the newest native activity must match the listing snapshot")
 S.activeEntry.activityIDs={501}
 G:Invite(6501);pending=popup;G.Applicants:Clear();Add(6501,2)
 StaticPopupDialogs[pending.which].OnAccept(pending,pending.data)
 T.eq(conversions,1,"an old dialog cannot invite a reused applicant ID")
 T.eq(popup,nil,"clear hides the owned confirmation")
 G:RemoveListing();G.Listing:OnEntryUpdate();G.Applicants:Clear()
 T.eq(G:Invite(6501),false,"manual invitation requires a live listing")
 T.ok(G:Publish({activityID=502,isAutoAccept=false}));Add(6501,2)
 T.eq(G:Invite(6501),false,"a five-player activity never converts to accommodate extra members")
 T.eq(conversions,1)
 S.activeEntry.activityIDs={999998};G.Listing:OnEntryUpdate()
 T.eq(G:Invite(6501),false,"invalid native activity data cannot submit an invitation")
 S.activeEntry.activityIDs={501};G.Listing:OnEntryUpdate();count=39;raid=true
 local originalMaximum=G.Catalog:GetActivity(501).maxNumPlayers
 G.Catalog:GetActivity(501).maxNumPlayers=50
 T.eq(G:Invite(6501),false,"the absolute forty-player limit applies even when an activity reports a larger size")
 G.Catalog:GetActivity(501).maxNumPlayers=originalMaximum
 G:RemoveListing();G.Listing:OnEntryUpdate();G.Applicants:Clear()
 S.activeEntry,S.applicants,S.applicantMembers=active,applicants,members
 GetNumGroupMembers,IsInRaid,C_LFGList.GetNumInvitedApplicantMembers=groupCount,inRaid,invitedCount
 C_PartyInfo.ConfirmConvertToRaid,StaticPopup_Show,StaticPopup_Hide,StaticPopupDialogs=convert,show,hide,dialogs
 LFG_LIST_CONVERT_TO_RAID_WARNING,INVITE,CANCEL=warning,inviteLabel,cancelLabel
 G.Listing:Restore();G.Applicants:Restore()
end

-- Auto invitation is a listing-owned option even when ordinary raids reject
-- Blizzard's native autoAccept flag. Exercise update -> native events -> actions.
do
 local active,applicants,members=S.activeEntry,S.applicants,S.applicantMembers
 local groupCount,inRaid=GetNumGroupMembers,IsInRaid
 local getCVar,console,partyMax,raidMax=GetCVarBool,ConsoleExec,MAX_PARTY_MEMBERS,MAX_RAID_MEMBERS
 local invitedCount,convert=C_LFGList.GetNumInvitedApplicantMembers,C_PartyInfo.ConfirmConvertToRaid
 local count,invited,raid,filter,conversions=27,0,true,false,0
 _G.GetNumGroupMembers=function() return count end;_G.IsInRaid=function() return raid end
 _G.MAX_PARTY_MEMBERS=4;_G.MAX_RAID_MEMBERS=40
 _G.GetCVarBool=function(key) T.eq(key,"profanityFilter");return filter end
 _G.ConsoleExec=function(command) T.eq(command,"profanityFilter 1");filter=true end
 C_LFGList.GetNumInvitedApplicantMembers=function() return invited end
 C_PartyInfo.ConfirmConvertToRaid=function() conversions=conversions+1;raid=true end
 S.activeEntry=nil;S.applicants={};S.applicantMembers={};G.Listing:Restore();G.Applicants:Clear()
 T.ok(G:Publish({activityID=501,isAutoAccept=false}))
 local function Add(id,size,pending)
  S.applicants[id]={applicationStatus="applied",pendingApplicationStatus=pending,numMembers=size,displayOrderID=id}
 end
 Add(6101,2);Add(6102,2);Add(6103,1);Add(6104,1,"invited")
 Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",true)
 local before=#S.inviteCalls
 T.eq(filter,false,"disabled auto invitation does not change language filtering")
 local updates=0
 local unsubscribe=G:Subscribe(function(kind) if kind=="applicants" then updates=updates+1 end end)
 T.ok(G:Update({activityID=501,isAutoAccept=true}))
 T.eq(G:GetListing().autoAccept,false,"the raid's native flag remains disabled")
 T.eq(G:GetListing().autoInvite,true,"the plugin retains the enabled option")
 T.eq(#S.inviteCalls,before+2);T.eq(S.inviteCalls[before+1],6101);T.eq(S.inviteCalls[before+2],6103)
 T.eq(updates,0,"automatic invitations submit immediately without repainting for each batch")
 Stubs.AdvanceClock(0);T.eq(updates,1,"all automatic invitation actions share one display update")
 unsubscribe()
 T.eq(filter,true,"automatic invitations enable the required language filter")
 Fire("LFG_LIST_APPLICANT_LIST_UPDATED");Fire("GROUP_ROSTER_UPDATE")
 T.eq(#S.inviteCalls,before+2,"unconfirmed invites reserve capacity and are not repeated")
 invited=3;S.applicants[6101].applicationStatus="invited";S.applicants[6103].applicationStatus="invited"
 Fire("LFG_LIST_APPLICANT_UPDATED",6101);Fire("LFG_LIST_APPLICANT_UPDATED",6103)
 T.eq(#S.inviteCalls,before+2,"native pending invitations still occupy slots")
 local update=C_LFGList.UpdateListing
 C_LFGList.UpdateListing=function() return false end
 T.eq(G:Update({activityID=501,isAutoAccept=false}),false)
 T.eq(G:GetListing().autoInvite,true,"a failed update preserves the active option")
 C_LFGList.UpdateListing=update
 T.ok(G:Update({activityID=501,isAutoAccept=false}));count=20
 Fire("GROUP_ROSTER_UPDATE");T.eq(#S.inviteCalls,before+2,"turning off stops queued automatic invitations")
 T.ok(G:Update({activityID=501,isAutoAccept=true}))
 T.eq(#S.inviteCalls,before+3);T.eq(S.inviteCalls[#S.inviteCalls],6102,"enabling processes existing applicants")
 Load.addon("LycheeGroup_Group","Listing.lua");G.Listing:Restore()
 T.eq(G:GetListing().autoInvite,true,"the active listing keeps its option across addon reload")
 G.Presets:ToggleFavorite(G:GetListing())
 local saved=G.Presets:Find(G:GetListing());T.eq(saved.autoAccept,true,"favorites save the actual auto invite option")
 G.Presets:Remove(saved)
 Add(6105,1);Fire("LFG_LIST_APPLICANT_UPDATED",6105)
 T.eq(S.inviteCalls[#S.inviteCalls],6105,"new applicants are handled with the main window closed")
 local permission=G.CanManageListing;G.CanManageListing=function() return false end
 Add(6106,1);Fire("LFG_LIST_APPLICANT_UPDATED",6106)
 T.eq(S.inviteCalls[#S.inviteCalls],6105,"a non-leader does not automatically invite")
 G.CanManageListing=permission;Fire("PARTY_LEADER_CHANGED")
 T.eq(S.inviteCalls[#S.inviteCalls],6106)
 -- A solo publisher occupies one place; whole applicant parties must fit.
 G:RemoveListing();Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 T.eq(G.prefs.listingAutoInvite,nil,"ending recruitment releases its option")
 S.applicants={};count=0;invited=0;raid=false
 T.ok(G:Publish({activityID=502,isAutoAccept=false}))
 Add(6201,5);Add(6202,4);Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",true)
 before=#S.inviteCalls;T.ok(G:Update({activityID=502,isAutoAccept=true}))
 T.eq(#S.inviteCalls,before+1);T.eq(S.inviteCalls[#S.inviteCalls],6202)
 T.eq(conversions,0,"five-player activities stay a party")
 G:RemoveListing();Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 S.applicants={};count=4
 T.ok(G:Publish({activityID=501,isAutoAccept=false}));Add(6301,2);Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",true)
 T.ok(G:Update({activityID=501,isAutoAccept=true}));T.eq(conversions,1,"a raid activity can invite past the party size")
 G:RemoveListing();Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 -- Rated battlegrounds report zero capacity but still have ten-player teams.
 S.applicants={};count=9;invited=0;raid=true
 T.ok(G:Publish({activityID=999,isAutoAccept=false}))
 Add(6401,2);Add(6402,1);Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",true)
 before=#S.inviteCalls;T.ok(G:Update({activityID=999,isAutoAccept=true}))
 T.eq(#S.inviteCalls,before+1,"a rated battleground never auto-invites a party beyond its tenth slot")
 T.eq(S.inviteCalls[#S.inviteCalls],6402,"the final single applicant still fits")
 G:RemoveListing();Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 -- A full listing with a hundred applicants reads capacity once and never
 -- queries or submits every applicant simply because the option is enabled.
 S.applicants={};count=30;invited=0;raid=true
 T.ok(G:Publish({activityID=501,isAutoAccept=false}))
 for id=6601,6700 do Add(id,1) end
 Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",true)
 G.prefs.listingAutoInvite=true;G.Listing:Restore()
 local nativeEntry,nativeInvited,nativeInvite=C_LFGList.GetActiveEntryInfo,C_LFGList.GetNumInvitedApplicantMembers,C_LFGList.InviteApplicant
 local entryReads,invitedReads=0,0
 C_LFGList.GetActiveEntryInfo=function() entryReads=entryReads+1;return nativeEntry() end
 C_LFGList.GetNumInvitedApplicantMembers=function() invitedReads=invitedReads+1;return nativeInvited() end
 local infoReads=S.applicantInfoReads;before=#S.inviteCalls
 G.Applicants:TryAutoInvite()
 T.eq(#S.inviteCalls,before);T.eq(S.applicantInfoReads,infoReads,"a full group does not re-read a hundred applicant packets")
 T.eq(entryReads,1);T.eq(invitedReads,1,"one native capacity read suffices for the whole full batch")
 count=27;S.applicants[6601].numMembers=2 -- latest native size differs from the cached row
 entryReads,invitedReads=0,0;G.Applicants:TryAutoInvite()
 T.eq(#S.inviteCalls,before+2);T.eq(S.inviteCalls[before+1],6601);T.eq(S.inviteCalls[before+2],6602)
 T.eq(S.applicantInfoReads,infoReads+2,"only the two parties fitting the remaining three slots need action reads")
 T.eq(entryReads,1);T.eq(invitedReads,1,"successful actions update the same batch capacity without repeated native scans")
 -- Reentrant native events can revoke permission between two submissions.
 for _,record in pairs(S.applicants) do record.applicationStatus="applied" end
 G.Applicants:Clear();G.prefs.listingAutoInvite=false;G.Listing:Restore();G.Applicants:RefreshList()
 local permission=G.CanManageListing;local canManage=true
 G.CanManageListing=function(self) if not canManage then return false end;return permission(self) end
 C_LFGList.InviteApplicant=function(id) nativeInvite(id);canManage=false;Fire("GROUP_ROSTER_UPDATE") end
 count=20;G.prefs.listingAutoInvite=true;G.Listing:Restore();before=#S.inviteCalls
 G.Applicants:TryAutoInvite();T.eq(#S.inviteCalls,before+1,"a synchronous permission change stops the remaining batch")
 G.CanManageListing=permission;C_LFGList.InviteApplicant=nativeInvite
 -- A synchronous native pending count replaces local reservations through the
 -- existing applicant event before the next candidate is considered.
 G.Applicants:Clear();G.prefs.listingAutoInvite=false;G.Listing:Restore();G.Applicants:RefreshList()
 count=27;invited=0
 C_LFGList.InviteApplicant=function(id)
  nativeInvite(id);S.applicants[id].applicationStatus="invited";invited=invited+S.applicants[id].numMembers;Fire("LFG_LIST_APPLICANT_UPDATED",id)
 end
 G.prefs.listingAutoInvite=true;G.Listing:Restore();before=#S.inviteCalls
 G.Applicants:TryAutoInvite();T.eq(#S.inviteCalls,before+2,"synchronous applicant acknowledgements rebuild capacity without double-counting the invite")
 T.eq(invited,3)
 for _,record in pairs(S.applicants) do record.applicationStatus="applied" end
 G.Applicants:Clear();G.prefs.listingAutoInvite=false;G.Listing:Restore();G.Applicants:RefreshList()
 count=20;invited=0
 C_LFGList.InviteApplicant=function(id)
  nativeInvite(id);S.activeEntry.activityIDs={502};Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 end
 G.prefs.listingAutoInvite=true;G.Listing:Restore();before=#S.inviteCalls
 G.Applicants:TryAutoInvite();T.eq(#S.inviteCalls,before+1,"a synchronous activity change discards the former raid capacity")
 C_LFGList.GetActiveEntryInfo,C_LFGList.GetNumInvitedApplicantMembers,C_LFGList.InviteApplicant=nativeEntry,nativeInvited,nativeInvite
 G:RemoveListing();Fire("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 S.activeEntry,S.applicants,S.applicantMembers=active,applicants,members
 _G.GetNumGroupMembers,_G.IsInRaid=groupCount,inRaid
 _G.GetCVarBool,_G.ConsoleExec,_G.MAX_PARTY_MEMBERS,_G.MAX_RAID_MEMBERS=getCVar,console,partyMax,raidMax
 C_LFGList.GetNumInvitedApplicantMembers,C_PartyInfo.ConfirmConvertToRaid=invitedCount,convert
 G.Listing:Restore();G.Applicants:Restore()
end

-- Leadership changes reconcile the listing and applicants even when no separate
-- applicant notification follows; the former leader keeps the read-only list.
do
 local active,applicants,members=S.activeEntry,S.applicants,S.applicantMembers
 local inGroup,isLeader,isAssistant=IsInGroup,UnitIsGroupLeader,UnitIsGroupAssistant
 local autoInvite=G.prefs.listingAutoInvite
 local leader=true
 IsInGroup=function() return true end
 UnitIsGroupLeader=function() return leader end
 UnitIsGroupAssistant=function() return false end
 G.prefs.listingAutoInvite=false
 S.activeEntry={activityIDs={502},name="Before handoff",autoAccept=false}
 S.applicants={};S.applicantMembers={}
 G.Listing:Restore();G.Applicants:Clear();G:RefreshPermissions()
 local view={};G:Attach(view,"create")
 local visible
 local unsubscribe=G:Subscribe(function(kind)
  if kind=="applicants" then visible=table.concat(G:GetApplicants(),",") end
 end)
 local function Add(id,name)
  S.applicants[id]={applicationStatus="applied",numMembers=1,displayOrderID=id}
  S.applicantMembers[id]={{name=name,class="WARRIOR",damage=true,assignedRole="DAMAGER",itemLevel=270}}
 end
 Add(6501,"B-Away");leader=false
 S.activeEntry={activityIDs={502},name="After handoff",autoAccept=false}
 T.ok(Stubs.FireEvent("PARTY_LEADER_CHANGED")>0)
 T.ok(G:GetApplicant(6501),"the former leader reads B on the leadership event without waiting for an applicant event")
 T.eq(G:GetListing().name,"After handoff","leadership changes refresh the current listing too")
 T.eq(G:CanManageApplicants(),false,"the former leader can read B without retaining invitation permission")
 Stubs.AdvanceClock(0);T.eq(visible,"6501","the open applicant view receives the reconciled list")
 S.applicants[6501]=nil;S.applicantMembers[6501]=nil;Add(6502,"Next-Away");leader=true
 Stubs.FireEvent("PARTY_LEADER_CHANGED")
 T.eq(G:GetApplicant(6501),nil,"a new leader drops applicants no longer in the native list")
 T.ok(G:GetApplicant(6502),"a new leader also sees newly available applicants")
 T.eq(G:CanManageApplicants(),true)
 -- A visible recruitment page still receives leadership changes while its old
 -- listing is inactive; the new listing must restore applicant subscriptions.
 S.activeEntry=nil;Stubs.FireEvent("LFG_LIST_ACTIVE_ENTRY_UPDATE",false)
 T.eq(G.Game.frame.events.LFG_LIST_APPLICANT_LIST_UPDATED,nil)
 S.activeEntry={activityIDs={502},name="Transferred listing",autoAccept=false};leader=false
 Stubs.FireEvent("PARTY_LEADER_CHANGED")
 T.ok(G:GetApplicant(6502),"handoff recovers applicants after the old listing became inactive")
 T.eq(G.Game.frame.events.LFG_LIST_APPLICANT_LIST_UPDATED,true,"handoff restores applicant-list notifications")
 T.eq(G.Game.frame.events.LFG_LIST_APPLICANT_UPDATED,true,"handoff restores individual applicant notifications")
 Add(6503,"Later-Away");Stubs.FireEvent("LFG_LIST_APPLICANT_LIST_UPDATED")
 T.ok(G:GetApplicant(6503),"later applications continue reaching the former leader")
 Stubs.AdvanceClock(0);T.eq(visible,"6502,6503")
 unsubscribe();G:Detach(view)
 IsInGroup,UnitIsGroupLeader,UnitIsGroupAssistant=inGroup,isLeader,isAssistant
 S.activeEntry,S.applicants,S.applicantMembers=active,applicants,members
 G.prefs.listingAutoInvite=autoInvite
 G.Listing:Restore();G.Applicants:Clear();G.Applicants:Restore();G:RefreshPermissions()
end

-- Auto-join follows home-party authority and resumes after authority changes.
do
 local inGroup,isLeader,acceptInvite=IsInGroup,UnitIsGroupLeader,C_LFGList.AcceptInvite
 local homeGrouped,homeLeader,accepts=false,false,0
 IsInGroup=function(category) if category==LE_PARTY_CATEGORY_HOME then return homeGrouped end;return true end
 UnitIsGroupLeader=function(_,category) return category==LE_PARTY_CATEGORY_HOME and homeLeader end
 C_LFGList.AcceptInvite=function(id) T.eq(id,9001);accepts=accepts+1 end
 S.activeEntry=nil;S.applications={9001};S.appStatus={[9001]="invited"};S.appPending={}
 A:SetSetting("autoJoin",true)
 Load.addon("LycheeGroup_Group","Applications.lua");G.Applications:Restore()
 T.eq(accepts,1,"an instance-party member with no home party can accept an LFG invitation")
 homeGrouped=true
 Load.addon("LycheeGroup_Group","Applications.lua");G.Applications:Restore()
 T.eq(accepts,1,"a home-party member waits for authority")
 T.eq(G:HasViews(),false,"authority recovery is exercised with every page closed")
 T.eq(#Stubs.FramesWithEvent("PARTY_LEADER_CHANGED"),1,"a background auto-join owns its authority listener")
 T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),1,"a background auto-join observes leaving its home party")
 A:SetSetting("autoJoin",false)
 T.eq(#Stubs.FramesWithEvent("PARTY_LEADER_CHANGED"),0,"disabling auto-join releases its authority listener")
 T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),0)
 A:SetSetting("autoJoin",true)
 T.eq(accepts,1);homeLeader=true
 Stubs.FireEvent("PARTY_LEADER_CHANGED")
 T.eq(accepts,2,"promotion accepts the invitation that previously lacked authority")
 Stubs.FireEvent("PARTY_LEADER_CHANGED");Stubs.FireEvent("GROUP_ROSTER_UPDATE")
 T.eq(accepts,2,"authority notifications do not repeat an in-flight acceptance")
 S.appStatus[9001]="inviteaccepted";Stubs.FireEvent("LFG_LIST_APPLICATION_STATUS_UPDATED",9001,"inviteaccepted","invited")
 T.eq(#Stubs.FramesWithEvent("PARTY_LEADER_CHANGED"),0,"the final application releases its authority listener")
 T.eq(#Stubs.FramesWithEvent("GROUP_ROSTER_UPDATE"),0)
 homeLeader=false;S.appStatus[9001]="invited"
 Load.addon("LycheeGroup_Group","Applications.lua");G.Applications:Restore()
 T.eq(accepts,2);homeGrouped=false;Stubs.FireEvent("GROUP_ROSTER_UPDATE")
 T.eq(accepts,3,"leaving the home party also resumes the pending automatic response")
 A:SetSetting("autoJoin",false);S.applications={};G.Applications:SyncAll();G.Applications:ReleaseFinished()
 IsInGroup,UnitIsGroupLeader,C_LFGList.AcceptInvite=inGroup,isLeader,acceptInvite
end

-- Same-specialization exclusion reads only eligible native rosters and retains
-- a lightweight answer independently of the bounded display-detail cache.
do
 local shared=A.Specializations
 local getNum,getClass,getClassSpec=GetNumClasses,GetClassInfo,GetSpecializationInfoForClassID
 local getSelected,getInfo=C_SpecializationInfo.GetSpecialization,C_SpecializationInfo.GetSpecializationInfo
 local getClassCount=C_SpecializationInfo.GetNumSpecializationsForClassID
 local selected,playerReads=1,0
 GetNumClasses=function() return 2 end
 GetClassInfo=function(index) if index==1 then return "死亡骑士","DEATHKNIGHT",6 end;return "法师","MAGE",8 end
 GetSpecializationInfoForClassID=function(classID,index)
  if classID==6 then if index==1 then return 252,"邪恶",nil,135775 end;return 251,"冰霜",nil,135846 end
  if index==1 then return 64,"冰霜",nil,135846 end
 end
 C_SpecializationInfo.GetNumSpecializationsForClassID=function(classID) return classID==6 and 2 or 1 end
 C_SpecializationInfo.GetSpecialization=function() playerReads=playerReads+1;return selected end
 C_SpecializationInfo.GetSpecializationInfo=function(index)
  if index==1 then return 252,"邪恶",nil,135775 end
  if index==2 then return 251,"冰霜",nil,135846 end
 end
 Load.addon("LycheeGroup","Specializations.lua")
 local specID,specName,icon=A.Specializations:Player()
 T.eq(specID,252);T.eq(specName,"邪恶");T.eq(icon,135775)
 S.resultIDs={94001,94002,94003,94004}
 for index,id in ipairs(S.resultIDs) do
  S.results[id]={activityIDs={502},name="Spec group "..index,numMembers=1,age=index}
 end
 S.players[94001]={{classFilename="DEATHKNIGHT",specName="邪恶"}}
 S.players[94002]={{classFilename="DEATHKNIGHT",specName="冰霜"}}
 S.players[94003]={{classFilename="MAGE",specName="冰霜"}}
 S.players[94004]={{classFilename="DEATHKNIGHT"}}
 G.Results:BeginSearch(940);G.Results:CommitResults(940)
 G.Search:SetFilters({hideSameSpec=true,minMembers=2})
 local nativeReads=S.playerReads
 T.same(G:GetResults(),{});T.eq(S.playerReads,nativeReads,"cheap member filters run before specialization roster reads")
 G:GetResultDetails(94003)
 nativeReads=S.playerReads
 local before=playerReads
 G.Search:SetFilters({hideSameSpec=true})
 T.same(G:GetResults(),{94002,94003,94004},"Unholy excludes Unholy DK while other specializations and unknown members remain")
 T.eq(playerReads,before+1,"a dirty result rebuild reads the selected player specialization once")
 T.eq(S.playerReads,nativeReads+3,"clean display details supply the member specialization without another native roster read")
 T.eq(G:GetResult(94001).details,nil,"whole-result specialization filtering does not populate the display-detail cache")
 nativeReads=S.playerReads
 G.Search:SetFilters({hideSameSpec=true,sort="members"});G:GetResults()
 T.eq(S.playerReads,nativeReads,"a warm filter and sort rebuild reuses both positive and negative specialization answers")
 local notes=A.Notes;A.Notes=nil
 G.Search:SetFilters({hideSameSpec=true,notes="noCaution"})
 T.same(G:GetResults(),{94002,94003,94004},"missing player notes do not bypass the same-specialization exclusion")
 A.Notes=notes
 S.players[94001][1].specName="冰霜"
 G.Results:OnResultUpdated(94001)
 T.same(G:GetResults(),{94001,94002,94003,94004},"a member update invalidates the specialization answer even at the same member count")
 T.eq(S.playerReads,nativeReads+1,"only the changed result's specialization answer is read again")
 T.eq(G.Game.frame.events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED,nil,"closed search and create views own no player specialization listener")
 local view={};G:Attach(view,"search")
 T.eq(G.Game.frame.events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED,true,"visible search observes local specialization changes")
 local events=0
 local stop=G:Subscribe(function(kind) if kind=="results" then events=events+1 end end)
 selected=2;Stubs.FireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
 T.eq(events,1,"changing player specialization refreshes the active search filter")
 T.same(G:GetResults(),{94003,94004},"Frost DK exclusion preserves Frost Mage and members with unknown specialization")
 selected=nil;Stubs.FireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
 T.same(G:GetResults(),{94001,94002,94003,94004},"unknown local specialization leaves every group available")
 G.Search:SetFilters({});events=0;Stubs.FireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
 T.eq(events,0,"an inactive same-specialization filter does not refresh search results")
 stop();G:Detach(view)
 T.eq(G.Game.frame.events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED,nil,"leaving search releases local specialization tracking")
 G:Attach(view,"create");T.eq(G.Game.frame.events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED,true)
 G:Detach(view);T.eq(G.Game.frame.events.ACTIVE_PLAYER_SPECIALIZATION_CHANGED,nil,"create retains its existing specialization listener lifecycle")
 A.Specializations=shared
 GetNumClasses,GetClassInfo,GetSpecializationInfoForClassID=getNum,getClass,getClassSpec
 C_SpecializationInfo.GetSpecialization,C_SpecializationInfo.GetSpecializationInfo=getSelected,getInfo
 C_SpecializationInfo.GetNumSpecializationsForClassID=getClassCount
end

-- Same-class exclusion includes every role and reuses answers until a roster changes.
do
 local unitClass,oldIDs=UnitClass,S.resultIDs
 UnitClass=function() return "Death Knight","DEATHKNIGHT",6 end
 S.resultIDs={94101,94102,94103,94104}
 for index,id in ipairs(S.resultIDs) do
  S.results[id]={activityIDs={502},name="Class group "..index,numMembers=index==1 and 2 or 1,age=index}
 end
 S.players[94101]={{classFilename="MAGE",assignedRole="DAMAGER"},{classFilename="DEATHKNIGHT",assignedRole="TANK"}}
 S.players[94102]={{classFilename="DEATHKNIGHT",assignedRole="DAMAGER"}}
 S.players[94103]={{classFilename="MAGE",assignedRole="HEALER"}}
 S.players[94104]={{assignedRole="DAMAGER"}}
 G.Results:BeginSearch(941);G.Results:CommitResults(941)
 local reads,searches=S.playerReads,#S.searchCalls
 G.Search:SetFilters({hideSameClass=true,minMembers=3})
 T.same(G:GetResults(),{});T.eq(S.playerReads,reads,"cheap conditions reject records before native class reads")
 G:GetResultDetails(94103);reads=S.playerReads
 G.Search:SetFilters({hideSameClass=true})
 T.same(G:GetResults(),{94103,94104},"any matching member class excludes a group; an unknown class stays available")
 T.eq(S.playerReads,reads+4,"clean display details avoid another native roster read")
 T.eq(G:GetResult(94101).details,nil,"class filtering does not populate full display details")
 reads=S.playerReads
 G.Search:SetFilters({hideSameClass=true,sort="members"});G:GetResults()
 T.eq(S.playerReads,reads,"warm sorting reuses positive and negative class answers")
 S.players[94101][2].classFilename="PRIEST";G.Results:OnResultUpdated(94101)
 T.same(G:GetResults(),{94101,94103,94104},"a same-count roster update invalidates the cached class answer")
 T.eq(S.playerReads,reads+2,"only the updated roster is reread")
 G.Search:SetFilters({});T.same(G:GetResults(),{94101,94102,94103,94104})
 T.eq(#S.searchCalls,searches,"class filtering does not submit another server search")
 UnitClass,S.resultIDs=unitClass,oldIDs
end

-- Optional season-dungeon roster checks share reads, retain sorting and fail open
-- when remote class/role information is unavailable.
do
 local oldIDs,unitClass,getSelected,getInfo=S.resultIDs,UnitClass,C_SpecializationInfo.GetSpecialization,C_SpecializationInfo.GetSpecializationInfo
 local wasSecret,wasAccessible=issecretvalue,canaccesstable
 local class,role,selected="WARRIOR","DAMAGER",1
 local secret,restricted={},setmetatable({},{__index=function() error("restricted member accessed") end})
 _G.issecretvalue=function(value) return value==secret end
 _G.canaccesstable=function(value) return value~=restricted end
 UnitClass=function() return class,class end
 C_SpecializationInfo.GetSpecialization=function() return selected end
 C_SpecializationInfo.GetSpecializationInfo=function() return 72,"Fury",nil,1,role end
 local nextGen=94200
 local function Member(token,assigned,spec) return {classFilename=token,assignedRole=assigned,specName=spec} end
 local function Party(n,source)
  local members={};for i=1,n do members[i]=Member(i==n and source or "ROGUE","DAMAGER") end
  return members
 end
 local function Rows(rows)
  S.resultIDs={}
  for index,members in ipairs(rows) do
   local id=94200+index;S.resultIDs[index]=id
   S.results[id]={activityIDs={502},name="Roster filters "..index,numMembers=members.n or #members,age=index,requiredItemLevel=600,leaderOverallDungeonScore=1500}
   S.players[id]=members
  end
  nextGen=nextGen+1;G.Search:SetFilters({category="seasonDungeon"});G.Results:BeginSearch(nextGen);G.Results:CommitResults(nextGen)
 end
 local function Filters(values)
  values.category=values.category or "seasonDungeon";G.Search:SetFilters(values)
  return G:GetResults()
 end
 Rows({{Member("WARRIOR","DAMAGER","Arms")},{Member("WARRIOR","DAMAGER","Fury")},{Member("WARRIOR","TANK","Protection")},{Member("ROGUE","DAMAGER")}})
 local reads=S.playerReads
 T.same(G:GetResults(),{94201,94202,94203,94204});T.eq(S.playerReads,reads,"disabled optional filters read no members")
 T.same(Filters({hideSameClassRole=true}),{94203,94204},"Fury excludes both warrior damage specs and keeps tanks and other classes")
 reads=S.playerReads;Filters({hideSameClassRole=true,sort="members"});T.eq(S.playerReads,reads,"sort changes reuse class-role answers")
 role="TANK";G.Results:InvalidateView();T.same(G:GetResults(),{94201,94202,94204},"Protection only excludes warrior tanks")
 class,role="PALADIN","HEALER"
 Rows({{Member("PALADIN","HEALER")},{Member("PALADIN","TANK")},{Member("PALADIN","DAMAGER")}})
 T.same(Filters({hideSameClassRole=true}),{94202,94203},"Holy paladin keeps protection and retribution")
 class,role="WARRIOR","DAMAGER"
 Rows({{Member("WARRIOR","TANK")},{Member("WARRIOR","DAMAGER")}})
 local view={};G:Attach(view,"search");Filters({hideSameClassRole=true});role="TANK";Stubs.FireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED")
 T.same(G:GetResults(),{94202},"native specialization events refresh same-class-role filtering")
 selected=nil;Stubs.FireEvent("ACTIVE_PLAYER_SPECIALIZATION_CHANGED");T.same(G:GetResults(),{94201,94202},"unknown local role does not exclude teams")
 G:Detach(view);selected,role=1,"DAMAGER"
 Rows({{secret,n=4},{restricted,n=4},{Member("WARRIOR",nil),n=4},{Member(nil,"DAMAGER"),n=4}})
 T.same(Filters({hideSameClassRole=true,requireBloodlust=true}),{94201,94202,94203,94204},"unknown and restricted remote information cannot prove either exclusion")
 Rows({Party(0),Party(1),Party(3),Party(4),Party(5)})
 reads=S.playerReads
 T.same(Filters({requireBloodlust=true}),{94201,94202,94203},"only source-free teams of at least four are excluded")
 T.eq(S.playerReads-reads,9,"undersized teams need no Bloodlust roster reads")
 Rows({Party(4,"SHAMAN"),Party(4,"MAGE"),Party(4,"HUNTER"),Party(4,"EVOKER"),Party(4)})
 T.same(Filters({requireBloodlust=true}),{94201,94202,94203,94204},"all four source classes satisfy coverage")
 for _,token in ipairs({"SHAMAN","MAGE","HUNTER","EVOKER"}) do
  class=token;Rows({Party(4)});reads=S.playerReads
  T.same(Filters({requireBloodlust=true}),{94201});T.eq(S.playerReads,reads,"the local source class needs no remote member reads")
 end
 class="WARRIOR"
 Rows({{Member("MAGE","DAMAGER"),Member("WARRIOR","DAMAGER"),Member("ROGUE","DAMAGER"),Member("DRUID","HEALER")},
  {Member("SHAMAN","HEALER"),Member("WARRIOR","TANK"),Member("ROGUE","DAMAGER"),Member("ROGUE","DAMAGER")},Party(4)})
 T.same(Filters({hideSameClassRole=true,requireBloodlust=true}),{94202},"both new conditions intersect")
 T.same(Filters({hideSameClass=true,hideSameClassRole=true,requireBloodlust=true}),{},"existing class exclusion still applies")
 T.same(Filters({minRating=2000,hideSameClassRole=true,requireBloodlust=true}),{},"numeric filters remain AND-combined")
 reads=S.playerReads;T.same(Filters({minMembers=5,hideSameClassRole=true,requireBloodlust=true}),{});T.eq(S.playerReads,reads,"cheap filters precede optional roster work")
 Rows({{Member("MAGE","DAMAGER"),Member("DRUID","TANK"),Member("PRIEST","HEALER"),Member("ROGUE","DAMAGER")},Party(4,"MAGE"),
  {Member("SHAMAN","HEALER"),Member("DRUID","TANK"),Member("PRIEST","HEALER"),Member("ROGUE","DAMAGER")}})
 S.counts[94201]={TANK=1,HEALER=1,DAMAGER=2};S.counts[94202]={TANK=0,HEALER=0,DAMAGER=4};S.counts[94203]={TANK=1,HEALER=2,DAMAGER=1}
 S.results[94203].leaderOverallDungeonScore=500;G.Results:OnResultUpdated(94203)
 T.same(Filters({hideSameClassRole=true,requireBloodlust=true,minRating=1000,minItemLevel=600,roleMatchAny=true,tankPresence="present",healerPresence="present"}),{94201},"role-any remains AND-combined with numeric and optional roster conditions")
 Rows({Party(4,"MAGE"),Party(4,"SHAMAN")})
 S.results[94202].age=0;G.Results:OnResultUpdated(94202)
 G:GetResultDetails(94201);reads=S.playerReads
 T.same(Filters({hideSameClassRole=true,requireBloodlust=true}),{94202,94201},"native ordering is preserved")
 T.eq(S.playerReads-reads,4,"clean details provide both answers without native member rereads")
 T.eq(G:GetResult(94202).details,nil,"whole-result filtering keeps no display roster snapshot")
 reads=S.playerReads
 for _=1,10 do G.Results:InvalidateView();G:GetResults() end
 T.eq(S.playerReads,reads,"repeated consumers and rebuilds reuse both answers")
 S.players[94201][4]=Member("ROGUE","DAMAGER");G.Results:OnResultUpdated(94201)
 T.same(G:GetResults(),{94202},"same-frame same-size updates invalidate clean details and Bloodlust answers")
 T.eq(S.playerReads-reads,4,"only the changed roster is reread")
 S.players[94201][4]=nil;S.results[94201].numMembers=3;G.Results:OnResultUpdated(94201);reads=S.playerReads
 T.same(G:GetResults(),{94202,94201});T.eq(S.playerReads-reads,3,"class-role remains active below the Bloodlust threshold")
 Filters({requireBloodlust=true});S.results[94202].numMembers=3;G.Results:OnResultUpdated(94202);reads=S.playerReads
 T.same(G:GetResults(),{94202,94201});T.eq(S.playerReads,reads,"four-to-three changes restore teams without Bloodlust reads")
 Rows({{Member("WARRIOR","DAMAGER")}});reads=S.playerReads
 S.results[94201].activityIDs={504};G.Results:OnResultUpdated(94201)
 T.same(Filters({category="2",hideSameClassRole=true,requireBloodlust=true}),{94201});T.eq(S.playerReads,reads,"non-season categories bypass both options")
 local large={};for i=1,1000 do large[i]=Party(5,"MAGE") end
 Rows(large);reads=S.playerReads;T.eq(#G:GetResults(),1000);T.eq(S.playerReads,reads,"1000 disabled teams cause zero extra roster reads")
 T.eq(#Filters({hideSameClassRole=true,requireBloodlust=true}),1000)
 T.eq(S.playerReads-reads,5000,"both new checks use one pass per candidate")
 reads=S.playerReads;Filters({hideSameClassRole=true,requireBloodlust=true,sort="members"});T.eq(S.playerReads,reads,"warm full-result rebuilds reuse all 1000 answers")
 -- Fresh searches and a leave/reopen own new records, even when IDs repeat.
 Rows({Party(4,"MAGE")});Filters({requireBloodlust=true});local previous=G:GetResult(94201)
 Rows({Party(4)});T.ok(G:GetResult(94201)~=previous)
 T.same(Filters({requireBloodlust=true}),{},"new searches discard old Bloodlust answers")
 G.Search:EndBrowse();T.eq(G.Results:GetCount(),0,"leaving browse releases result filter caches with their records")
 UnitClass,C_SpecializationInfo.GetSpecialization,C_SpecializationInfo.GetSpecializationInfo=unitClass,getSelected,getInfo
 _G.issecretvalue,_G.canaccesstable=wasSecret,wasAccessible
 S.resultIDs=oldIDs;G.Search:SetFilters({})
end

-- Declines follow a native party across search IDs, title tickets and roster changes.
do
 local savedResults,savedIDs,savedApps,savedStatus,savedPending,savedNow=S.results,S.resultIDs,S.applications,S.appStatus,S.appPending,S.now
 local function Result(guid,name,age,friend)
  return {activityIDs={502},partyGUID=guid,name=name,leaderName="DeclineLeader-Away",numMembers=3,age=age,numCharFriends=friend and 1 or 0,leaderOverallDungeonScore=3000-age,requiredItemLevel=300-age}
 end
 S.results={[95001]=Result("Party-declined","|Kt100|k",1,true),[95002]=Result("Party-friend","Other",10,true),[95003]=Result("Party-normal","|Kt100|k",20)}
 S.resultIDs={95001,95002,95003};S.applications={95001};S.appStatus={[95001]="applied"};S.appPending={};S.now=1000
 local view={};G:Attach(view,"search");G.Search:SetFilters({sort="newest"})
 G.Results:BeginSearch(95001);G.Results:CommitResults(95001);G.Applications:SyncAll()
 T.eq(G:GetResult(95001).partyGUID,"Party-declined","result snapshots retain the native party identity")
 T.eq(G:GetApplication(95001).partyGUID,"Party-declined","active applications retain the identity before a terminal event")
 G:Detach(view);S.results[95001]=nil
 local reads,players=S.resultReads,S.playerReads
 S.appStatus[95001]="declined";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",95001,"declined","applied")
 T.eq(G.Applications:GetDeclinedAt("Party-declined"),1000,"a decline uses the cached identity after search and native metadata disappear")
 T.eq(S.resultReads,reads);T.eq(S.playerReads,players,"a cached rejection needs no metadata or member reread")
 T.eq(G:GetApplication(95001),nil,"hidden terminal application data still retires immediately")
 S.now=1060;G.Applications:SyncAll();Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",95001,"declined","declined")
 T.eq(G.Applications:GetDeclinedAt("Party-declined"),1000,"duplicate snapshots and events do not restart the rejection clock")

 S.results[95011]=Result("Party-declined","|Kt999|k",0,true);S.results[95011].numMembers=5
 S.results[95012]=Result("Party-rebuilt","|Kt100|k",2)
 S.resultIDs={95011,95012,95002,95003};S.applications={};G.Applications:SyncAll()
 G:Attach(view,"search");G.Results:BeginSearch(95002);G.Results:CommitResults(95002)
 for _,sort in ipairs({"newest","rating","itemLevel","members"}) do
  G.Search:SetFilters({sort=sort})
  T.same(G:GetResults(),{95002,95012,95003,95011},"a rejected friend stays behind every un-rejected party under each sort")
 end
 T.eq(G.Applications:GetDeclinedAt(G:GetResult(95011).partyGUID),1000,"a new result ID, title and member count preserve the same party's decline")
 T.eq(G.Applications:GetDeclinedAt(G:GetResult(95012).partyGUID),nil,"a new party with the same title and leader does not inherit the decline")

 S.applications={95011};S.appStatus[95011]="applied";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",95011,"applied","none")
 S.now=1120;S.appStatus[95011]="declined";Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",95011,"declined","applied")
 T.eq(G.Applications:GetDeclinedAt("Party-declined"),1120,"a second application rejected by the same party records the newer refusal")
 S.now=1126;Stubs.AdvanceClock(6)
 T.eq(G:GetApplication(95011),nil)
 T.eq(G.Applications:GetDeclinedAt("Party-declined"),1120,"the rejection survives the five-second application retirement")

 for index,status in ipairs({"cancelled","timedout","expired","declined_full","declined_delisted","invitedeclined"}) do
  local id=95100+index;local guid="Party-other-terminal-"..index
  S.results[id]=Result(guid,"Other terminal",index);S.applications={id};S.appStatus[id]="applied";G.Applications:SyncAll()
  S.appStatus[id]=status;Fire("LFG_LIST_APPLICATION_STATUS_UPDATED",id,status,"applied")
  T.eq(G.Applications:GetDeclinedAt(guid),nil,"only an explicit rejection is marked, not "..status)
 end
 S.applications={};G.Applications:SyncAll()
 S.results[95201]=Result("Party-first-event","First event",1)
 reads,players=S.resultReads,S.playerReads
 G.Applications:OnStatusUpdated(95201,"declined","applied")
 T.eq(G.Applications:GetDeclinedAt("Party-first-event"),1126,"an externally submitted application can recover identity when the decline is its first observed event")
 T.eq(S.resultReads,reads+1);T.eq(S.playerReads,players,"identity recovery reads only the result metadata")
 G.Applications:OnStatusUpdated(95202,"declined","applied")
 T.eq(G.Applications:GetDeclinedAt(nil),nil,"unavailable identity never falls back to title, leader or result ID")
 G:Detach(view);S.applications={};G.Applications:SyncAll()
 S.results,S.resultIDs,S.applications,S.appStatus,S.appPending,S.now=savedResults,savedIDs,savedApps,savedStatus,savedPending,savedNow
end

-- Another native browser completes a search while our visible browser is idle.
do
 local savedResults,savedIDs,savedApps=S.results,S.resultIDs,S.applications
 S.applications={};G.Applications:SyncAll()
 S.results={
  [96001]={activityIDs={502},name="Previous global search",numMembers=2,age=1},
  [96002]={activityIDs={502},name="Current global search A",numMembers=2,age=1},
  [96003]={activityIDs={502},name="Current global search B",numMembers=3,age=2},
 }
 S.resultIDs={96001}
 local view={};G:Attach(view,"search")
 G.Search.state="idle";G.Search.pending=nil;G.Search:SetFilters({category="seasonDungeon"})
 T.ok(G.Search:Search("seasonDungeon",nil,"native"))
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
 T.same(G:GetResults(),{96001});T.eq(G.Search:GetState(),"done")
 S.resultIDs={96002,96003}
 Fire("LFG_LIST_SEARCH_RESULTS_RECEIVED")
 T.same(G:GetResults(),{96002,96003},"a visible browser must replace old tickets when another native search completes")
 T.eq(G:GetResult(96001),nil,"the obsolete native ticket must not remain available to row tooltips")
 G:Detach(view);S.results,S.resultIDs,S.applications=savedResults,savedIDs,savedApps
end

-- Social churn must not allocate native Club member tables or reread unrelated
-- sources. The scale matches the large-guild/continuous-update failure without
-- relying on the host Lua allocator or a fragile absolute heap threshold.
do
 local social,entry=S.social,S.activeEntry
 S.activeEntry=nil;G.Listing:OnEntryUpdate()
 S.social={friends={{name="Shared-Away",guid="Social-Shared"},{name="CharOnly-Away",guid="Social-Char"}},bnet={},guild={},guildID=88}
 local function Account(name,realm,guid)
  return {clientProgram="WoW",wowProjectID=1,isOnline=true,isInCurrentRegion=true,characterName=name,realmName=realm,playerGuid=guid}
 end
 for index=1,1000 do S.social.guild[index]={name="Guild"..index.."-Away",guid="Social-Guild-"..index,isOnline=index%2==0} end
 for index=1,500 do S.social.bnet[index]={accounts={Account("Bnet"..index,"Away","Social-Bnet-"..index)}} end
 S.social.guild[1]={name="Shared-Away",guid="Social-Shared",isOnline=false}
 S.social.guild[2]={name="Twin-Away",guid="Social-Twin-Away",isOnline=false}
 S.social.bnet[1].accounts={Account("Shared","Away","Social-Shared")}
 S.social.bnet[2].accounts={Account("Twin","Elsewhere","Social-Twin-Elsewhere")}
 S.social.bnet[3].accounts={Account("Shared","Away","Social-Shared")}
 local function ResetReads() for key in pairs(socialNativeCalls) do socialNativeCalls[key]=0 end end
 local function Flags(name,guid)
  local member={name=name:match("^[^-]+"),nameKey=name,guid=guid};G.Relations:Apply(member);return member
 end
 local function NoReads(character,bnet,guild,label)
  T.eq(socialNativeCalls.character,character,label..": character reads")
  T.eq(socialNativeCalls.bnetInfo,bnet,label..": Battle.net game-account reads")
  T.eq(socialNativeCalls.guild,guild,label..": scalar guild reads")
  T.eq(socialNativeCalls.clubList,0,label..": no Club member-ID array")
  T.eq(socialNativeCalls.clubMember,0,label..": no complete Club member tables")
 end
 G.Relations:SetActive(false)
 local view={};G:Attach(view,"create");ResetReads();G.Relations:GetVersion()
 NoReads(2,500,1000,"initial complete social snapshot")
 local shared=Flags("Shared-Away","Social-Shared")
 T.ok(shared.isBNetFriend and shared.isCharFriend and shared.isGuildMate,"all three sources coexist on one name/GUID")
 T.eq(Flags("Guild999-Away","Social-Guild-999").isGuildMate,true,"offline guild members remain in the complete identity index")
 local twin={name="Twin"};G.Relations:Apply(twin,true)
 T.eq(twin.isBNetFriend,false);T.eq(twin.isGuildMate,false,"same short name on two realms remains ambiguous across sources")
 Stubs.AdvanceClock(0)

 local relationNotifications=0
 local unwatchRelations=G:Subscribe(function(kind) if kind=="relations" then relationNotifications=relationNotifications+1 end end)
 local unchangedVersion=G.Relations:GetVersion()
 Fire("GUILD_ROSTER_UPDATE",true)
 T.eq(G.Relations:GetVersion(),unchangedVersion,"unchanged guild names and GUIDs must not advance the relationship version")
 Stubs.AdvanceClock(0)
 T.eq(relationNotifications,0,"an unchanged guild event must not repaint relationship consumers")
 local function NoChange(event,index,synchronous)
  local version,notifications=G.Relations:GetVersion(),relationNotifications
  Fire(event,index)
  if synchronous then T.eq(G.Relations:GetVersion(),version,event..": synchronous unchanged read preserves the version") end
  Stubs.AdvanceClock(0)
  T.eq(relationNotifications,notifications,event..": unchanged identities do not notify")
  T.eq(G.Relations:GetVersion(),version,event..": unchanged identities preserve the version")
 end
 local function Changed(event,index)
  local version,notifications=G.Relations:GetVersion(),relationNotifications
  Fire(event,index)
  T.ok(G.Relations:GetVersion()>version,event..": changed relationship identities advance the version")
  T.eq(relationNotifications,notifications,event..": synchronous consumption does not send an early display notification")
  Stubs.AdvanceClock(0)
  T.eq(relationNotifications,notifications+1,event..": a synchronous read cannot swallow the pending real-change notification")
 end

 ResetReads()
 for index=1,8 do NoChange("GUILD_ROSTER_UPDATE",true,index%2==0) end
 NoReads(0,0,8000,"eight continuous large-guild updates")
 ResetReads();NoChange("FRIENDLIST_UPDATE",nil,true)
 NoReads(2,0,0,"character-only invalidation")
 ResetReads();NoChange("BN_FRIEND_INFO_CHANGED",1,true)
 NoReads(0,1,0,"unchanged indexed Battle.net identity")
 ResetReads();NoChange("BN_FRIEND_INFO_CHANGED")
 NoReads(0,500,0,"unchanged complete Battle.net identities")

 -- Membership and source flags matter; rank, presence, record order and the
 -- number of accounts owning an identical identity do not change those flags.
 S.social.guild[1].isOnline=true;NoChange("GUILD_ROSTER_UPDATE",true,true)
 S.social.friends[1].notes="different note";NoChange("FRIENDLIST_UPDATE")
 S.social.bnet[1].accounts[1].richPresence="Different location";NoChange("BN_FRIEND_INFO_CHANGED",1)
 S.social.guild[1],S.social.guild[1000]=S.social.guild[1000],S.social.guild[1]
 NoChange("GUILD_ROSTER_UPDATE",true,true)
 S.social.guild[1],S.social.guild[1000]=S.social.guild[1000],S.social.guild[1]
 NoChange("GUILD_ROSTER_UPDATE",true)
 S.social.friends[1],S.social.friends[2]=S.social.friends[2],S.social.friends[1]
 NoChange("FRIENDLIST_UPDATE",nil,true)
 S.social.friends[1],S.social.friends[2]=S.social.friends[2],S.social.friends[1]
 NoChange("FRIENDLIST_UPDATE")
 S.social.bnet[1].accounts={Account("Shared","Away","Social-Shared"),Account("Shared","Away","Social-Shared")}
 NoChange("BN_FRIEND_INFO_CHANGED",1,true)
 S.social.bnet[1].accounts={};NoChange("BN_FRIEND_INFO_CHANGED",1)
 T.eq(Flags("Shared-Away","Social-Shared").isBNetFriend,true,"another friend's ownership keeps the same identity present")
 S.social.bnet[1].accounts={Account("Shared","Away","Social-Shared")};NoChange("BN_FRIEND_INFO_CHANGED",1,true)
 S.social.bnet[4],S.social.bnet[5]=S.social.bnet[5],S.social.bnet[4]
 NoChange("BN_FRIEND_LIST_SIZE_CHANGED",nil,true)
 S.social.bnet[4],S.social.bnet[5]=S.social.bnet[5],S.social.bnet[4]
 NoChange("BN_FRIEND_LIST_SIZE_CHANGED")
 S.social.bnet[4].accounts[2]=Account("SecondAccount","Away","Social-SecondAccount")
 Changed("BN_FRIEND_INFO_CHANGED",4)
 S.social.bnet[4].accounts[1],S.social.bnet[4].accounts[2]=S.social.bnet[4].accounts[2],S.social.bnet[4].accounts[1]
 NoChange("BN_FRIEND_INFO_CHANGED",4,true)
 S.social.bnet[4].accounts={Account("Bnet4","Away","Social-Bnet-4")}
 Changed("BN_FRIEND_INFO_CHANGED",4)

 S.social.friends[3]={name="AddedCharacter-Away",guid="Social-AddedCharacter"};Changed("FRIENDLIST_UPDATE")
 T.eq(Flags("AddedCharacter-Away","Social-AddedCharacter").isCharFriend,true,"new source membership is visible")
 S.social.friends[3]=nil;Changed("FRIENDLIST_UPDATE")
 T.eq(Flags("AddedCharacter-Away","Social-AddedCharacter").isCharFriend,false,"removed membership clears its old identity")

 S.social.guild[1].name="Renamed-Away";Changed("GUILD_ROSTER_UPDATE",true)
 T.eq(Flags("Renamed-Away","Social-Shared").isGuildMate,true,"a name-only guild change is visible")
 S.social.guild[1].name="Shared-Away";Changed("GUILD_ROSTER_UPDATE",true)
 S.social.guild[1].guid="Social-NewGuildGuid";Changed("GUILD_ROSTER_UPDATE",true)
 T.eq(Flags("Missing-Away","Social-NewGuildGuid").isGuildMate,true,"a GUID-only guild change is visible without a name match")
 T.eq(Flags("Missing-Away","Social-Shared").isGuildMate,false,"the previous GUID loses only its guild source")
 S.social.guild[1].guid="Social-Shared";Changed("GUILD_ROSTER_UPDATE",true)

 -- Updating one friend's current game identity must not scan all 500 friends.
 local oldAccount=setmetatable({S.social.bnet[1].accounts[1]},{__mode="v"})
 S.social.bnet[1].accounts={Account("Changed","Away","Social-Changed")}
 ResetReads();Changed("BN_FRIEND_INFO_CHANGED",1)
 NoReads(0,1,0,"one indexed Battle.net friend")
 T.eq(socialNativeCalls.bnetAccounts,1,"one indexed event reads only that friend's game-account count")
 collectgarbage("collect");T.eq(oldAccount[1],nil,"the per-friend cache retains identities rather than native account-info tables")
 T.eq(Flags("Changed-Away","Social-Changed").isBNetFriend,true,"the friend's replacement identity is immediately queryable")
 shared=Flags("Shared-Away","Social-Shared")
 T.ok(shared.isBNetFriend and shared.isCharFriend and shared.isGuildMate,"removing one duplicate Battle.net owner preserves the other owner and other sources")
 S.social.bnet[3].accounts={};ResetReads();Changed("BN_FRIEND_INFO_CHANGED",3)
 NoReads(0,0,0,"indexed friend with no remaining game account")
 shared=Flags("Shared-Away","Social-Shared")
 T.eq(shared.isBNetFriend,false);T.ok(shared.isCharFriend and shared.isGuildMate,"removing the final Battle.net owner preserves character/guild flags")
 S.social.friends={{name="CharOnly-Away",guid="Social-Char"}};ResetReads();Changed("FRIENDLIST_UPDATE")
 NoReads(1,0,0,"removing one character relationship")
 shared=Flags("Shared-Away","Social-Shared");T.eq(shared.isCharFriend,false);T.eq(shared.isGuildMate,true)
 table.remove(S.social.guild,1);ResetReads();Changed("GUILD_ROSTER_UPDATE",true)
 NoReads(0,0,999,"removing the final guild relationship")
 shared=Flags("Shared-Away","Social-Shared");T.eq(shared.isGuildMate,false);T.eq(shared.isBNetFriend,false);T.eq(shared.isCharFriend,false)

 S.social.bnet[2].accounts={};ResetReads();Changed("BN_FRIEND_INFO_CHANGED",2)
 NoReads(0,0,0,"removing the cross-realm short-name collision")
 twin={name="Twin"};G.Relations:Apply(twin,true)
 T.eq(twin.isGuildMate,true,"a formerly ambiguous short name becomes unique after the other realm leaves")
 T.eq(twin.isBNetFriend,false);T.eq(Flags("Twin-Elsewhere","Social-Twin-Elsewhere").isGuildMate,false,"exact identity on another realm never inherits the guild bit")

 -- Size changes invalidate index ownership; later indexed events use the new order.
 S.social.bnet[1],S.social.bnet[500]=S.social.bnet[500],S.social.bnet[1]
 table.remove(S.social.bnet,499)
 ResetReads();Changed("BN_FRIEND_LIST_SIZE_CHANGED")
 NoReads(0,497,0,"Battle.net list-size/order refresh")
 S.social.bnet[1].accounts={Account("Reordered","Away","Social-Reordered")}
 ResetReads();Changed("BN_FRIEND_INFO_CHANGED",1)
 NoReads(0,1,0,"indexed update after friend reordering")
 T.eq(Flags("Bnet500-Away","Social-Bnet-500").isBNetFriend,false,"the reordered friend's former identity is removed")
 T.eq(Flags("Reordered-Away","Social-Reordered").isBNetFriend,true)

 ResetReads();NoChange("BN_FRIEND_INFO_CHANGED",nil,true)
 NoReads(0,497,0,"Battle.net event without an index refreshes the complete source")
 for _,event in ipairs({"BN_FRIEND_ACCOUNT_ONLINE","BN_FRIEND_ACCOUNT_OFFLINE","BN_DISCONNECTED"}) do
  ResetReads();NoChange(event,nil,true)
  NoReads(0,497,0,event.." refreshes the complete Battle.net source only")
 end
 ResetReads();G.Relations:OnChanged();G.Relations:GetVersion();Stubs.AdvanceClock(0)
 NoReads(1,497,999,"the public unqualified invalidation still refreshes all sources")
 local pendingVersion,pendingNotifications=G.Relations:GetVersion(),relationNotifications
 S.social.guild[#S.social.guild+1]={name="Pending-Away",guid="Social-Pending"}
 Fire("GUILD_ROSTER_UPDATE",true)
 T.ok(G.Relations:GetVersion()>pendingVersion,"a final pending change is available synchronously")
 G:Detach(view);Stubs.AdvanceClock(0)
 T.eq(relationNotifications,pendingNotifications,"the last consumer leaving cancels its pending real-change notification")
 T.eq(next(G.Relations.names),nil);T.eq(next(G.Relations.guids),nil);T.eq(next(G.Relations.shortNames),nil)
 T.eq(G.Relations.timer,nil,"stopping the last consumer releases pending social notifications")
 S.social={friends={},bnet={{accounts={Account("Fresh","Away","Social-Fresh")}}},guild={}}
 G:Attach(view,"create");ResetReads();G.Relations:GetVersion()
 NoReads(0,1,0,"restarting after the old friend-index cache was released")
 T.eq(Flags("Changed-Away","Social-Changed").isBNetFriend,false,"stopped caches cannot restore an old indexed friend")
 T.eq(Flags("Fresh-Away","Social-Fresh").isBNetFriend,true)
 unwatchRelations();G:Detach(view);S.social,S.activeEntry=social,entry;G.Listing:OnEntryUpdate()
end

-- Applicant records can outlive the synchronous listing snapshot while the
-- native removal event is still pending. Clearing social caches must invalidate
-- their previously applied relationship version, including a later empty index.
do
 local social,entry,applicants,members=S.social,S.activeEntry,S.applicants,S.applicantMembers
 local id=98901
 S.social={friends={{name="Departed-Away",guid="Departed-Guid"}},guild={},bnet={{accounts={{clientProgram="WoW",wowProjectID=1,isOnline=true,isInCurrentRegion=true,characterName="Departed",realmName="Away",playerGuid="Departed-Guid"}}}}}
 S.activeEntry={activityIDs={502}}
 S.applicants={[id]={applicationStatus="applied",numMembers=1,displayOrderID=1}}
 S.applicantMembers={[id]={{name="Departed-Away",class="MAGE"}}}
 G.Listing:OnEntryUpdate()
 local view={};G:Attach(view,"create");G.Applicants:RefreshList(true,true)
 local cached=G:GetApplicant(id);local member=cached.members[1]
 T.ok(member.isBNetFriend and member.isCharFriend,"cached applicant consumes the original social identity")
 local version=cached.relationsVersion
 -- Listing state changes first; its separate applicant-removal event has not
 -- arrived, so the existing applicant record remains a valid service consumer.
 S.activeEntry=nil;G.Listing:OnEntryUpdate();G:Detach(view)
 T.eq(G.Relations.active,false);T.eq(next(G.Relations.names),nil);T.eq(next(G.Relations.guids),nil)
 S.social={friends={},bnet={},guild={}}
 G:Attach(view,"create")
 T.eq(G:GetApplicant(id),cached,"reactivation refreshes the retained record instead of requiring replacement")
 T.eq(member.isBNetFriend,false,"a cached applicant loses old Battle.net flags after stop and an empty restart")
 T.eq(member.isCharFriend,false,"a cached applicant loses old character-friend flags after an empty restart")
 T.ok(cached.relationsVersion~=version,"cache invalidation remains observable when the restarted identity set is empty")
 G:Detach(view);G.Applicants:Clear()
 S.social,S.activeEntry,S.applicants,S.applicantMembers=social,entry,applicants,members
 G.Listing:OnEntryUpdate()
end

-- Opening Create while solo must not materialize the observer's entire social
-- index. Native getters allocate new records, unlike the ordinary fixture data.
do
 local friends,guildInfo=C_FriendList.GetFriendInfoByIndex,GetGuildRosterInfo
 local social=S.social;local n=os.getenv("LYCHEE_MEASURE_SOLO_RELATIONS") and 500 or 3
 S.social={friends={},bnet={},guild={},guildID=77}
 for index=1,n do S.social.friends[index]={};S.social.guild[index]={} end
 local friendReads,guildReads=0,0
 C_FriendList.GetFriendInfoByIndex=function(index)
  friendReads=friendReads+1
  return {name="SocialFriend"..index.."-Away",guid="Social-Friend-"..index,connected=true,className="Mage",level=90,area="City",notes="",mobile=false,rafLinkType=0,dnd=false}
 end
 GetGuildRosterInfo=function(index)
  guildReads=guildReads+1
  return "SocialGuild"..index.."-Away","Member",0,90,"Mage","City","","",true,0,"MAGE",0,0,false,false,0,"Social-Guild-"..index
 end
 Stubs.ClearUnits();Stubs.SetUnit("player",{name="Solo",realm="Home",class="WARRIOR",guid="Solo-Self"})
 local view={}
 collectgarbage("collect");collectgarbage("stop")
 local before=collectgarbage("count")
 for index=1,8 do
  G:Attach(view,"create");G:GetRoster();G:GetRoster()
  G:OnEvent("GUILD_ROSTER_UPDATE");G:GetRoster()
  G:Detach(view)
 end
 local allocated=collectgarbage("count")-before
 collectgarbage("restart")
 if os.getenv("LYCHEE_MEASURE_SOLO_RELATIONS") then
  print(string.format("solo-create-social rounds=8 nativeRecords=%d allocatedKiB=%.3f friendReads=%d guildReads=%d",n,allocated,friendReads,guildReads))
 end
 T.eq(friendReads,0,"solo Create and relationship events need no fresh friend records")
 T.eq(guildReads,0,"solo Create and relationship events need no fresh guild records")
 G:Attach(view,"create")
 T.ok(G.Game.frame.events.FRIENDLIST_UPDATE,"social event ownership remains active for future applicants or teammates")
 Stubs.SetUnit("party1",{name="SocialFriend1",realm="Away",class="MAGE",guid="Social-Friend-1"})
 G:InvalidateRoster("group")
 local roster=G:GetRoster()
 T.eq(#roster,2);T.eq(roster[2].isCharFriend,true,"joining a teammate builds the required relationship index")
 T.eq(roster[1].isCharFriend,false,"the observer retains no self relationship badge")
 T.eq(friendReads,n);T.eq(guildReads,n)
 S.social.friends={};G:OnEvent("FRIENDLIST_UPDATE")
 T.eq(G:GetRoster()[2].isCharFriend,false,"relationship changes still refresh a cached non-solo roster")
 Stubs.SetUnit("party1",nil);G:InvalidateRoster("group")
 local reads=guildReads;G:OnEvent("GUILD_ROSTER_UPDATE");G:GetRoster()
 T.eq(guildReads,reads,"returning to solo stops unused index reads")
 Stubs.SetUnit("player",nil);G:InvalidateRoster("group")
 T.eq(#G:GetRoster(),0)
 G:OnEvent("GUILD_ROSTER_UPDATE");G:GetRoster()
 T.eq(guildReads,reads,"an empty roster also has no relationship consumer")
 G:Detach(view)
 T.eq(G.Game.frame.events.FRIENDLIST_UPDATE,nil,"the final consumer still releases social events")
 C_FriendList.GetFriendInfoByIndex,GetGuildRosterInfo=friends,guildInfo
 S.social=social
end

-- The dedicated native leader endpoint avoids roster scans when it proves a
-- public leader class; unavailable or incomplete answers retain the old scan.
do
 local id=98019;local ids=S.resultIDs;local getter=C_LFGList.GetSearchResultLeaderInfo
 local secret,wasSecret={},issecretvalue;_G.issecretvalue=function(value)return value==secret end
 S.results[id]={activityIDs={501},name="Direct leader summary",leaderName="Captain-Away",numMembers=2}
 S.players[id]={{name="Other-Away",classFilename="WARRIOR"},{name="Captain-Away",classFilename="MAGE",isLeader=true}}
 local direct,directReads={name="Captain",isLeader=true,classFilename="MAGE"},0
 C_LFGList.GetSearchResultLeaderInfo=function(resultID)T.eq(resultID,id);directReads=directReads+1;return direct end
 S.resultIDs={id};G.Results:BeginSearch(98019);G.Results:CommitResults(98019)
 local record=G:GetResult(id);local reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),"MAGE");T.eq(directReads,1);T.eq(S.playerReads,reads,"a proven direct leader class reads no roster members")
 T.eq(record.details,nil);T.eq(G.Results:GetLeaderClass(record),"MAGE");T.eq(directReads,1)
 direct={isLeader=true,classFilename="PRIEST"};S.players[id][2].classFilename="PRIEST"
 G.Results:OnResultUpdated(id)
 T.eq(G.Results:GetLeaderClass(record),"PRIEST");T.eq(directReads,2);T.eq(S.playerReads,reads,"native result events invalidate the direct summary too")

 local function Fallback(value,message)
  direct=value;G.Results:Capture(id,record,true);local before=S.playerReads;local calls=directReads
  T.eq(G.Results:GetLeaderClass(record),"PRIEST",message)
  T.eq(S.playerReads-before,2);T.eq(directReads,calls+1)
 end
 Fallback(nil,"nil direct answers retain the existing ordered member scan")
 Fallback(secret,"a secret direct table is not inspected")
 Fallback({isLeader=secret,classFilename="MAGE"},"a secret leader flag cannot prove identity")
 Fallback({isLeader=false,classFilename="MAGE"},"a nonleader result cannot provide the leader's color")
 Fallback({classFilename="MAGE"},"a missing leader flag cannot prove identity")
 Fallback({isLeader=true,classFilename=secret},"secret classes fall back")
 Fallback({isLeader=true},"missing classes fall back")
 Fallback({isLeader=true,classFilename=""},"empty classes fall back")
 Fallback({isLeader=true,classFilename=42},"nonstring classes fall back")
 C_LFGList.GetSearchResultLeaderInfo=nil;G.Results:Capture(id,record,true);reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),"PRIEST");T.eq(S.playerReads-reads,2,"clients without the endpoint keep the old path")

 C_LFGList.GetSearchResultLeaderInfo=function()error("clean full details must take priority over the direct endpoint")end
 local details=G.Results:GetDetails(record);record.leaderClassKnown,record.leaderClass=nil,nil;reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),"PRIEST");T.eq(S.playerReads,reads);T.eq(#details.members,2)
 C_LFGList.GetSearchResultLeaderInfo=function()error("an empty or unavailable member count must keep the old nil summary")end
 S.results[id].numMembers=secret;G.Results:OnResultUpdated(id);reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),nil);T.eq(S.playerReads,reads)
 C_LFGList.GetSearchResultLeaderInfo=getter;_G.issecretvalue=wasSecret
 S.resultIDs=ids;S.results[id],S.players[id]=nil,nil
end

-- First captures own the native table; later events preserve published identity.
do
 local id=98020;local ids=S.resultIDs;local getter=C_LFGList.GetSearchResultInfo
 S.results[id]={activityIDs={501},searchResultID=id,name="Owned snapshot",leaderName="Captain-Away",numMembers=1,
  numBNetFriends=2,numCharFriends=3,numGuildMates=0,requiredItemLevel=600,
  leaderDungeonScoreInfo={{mapName="Unused summary",bestRunLevel=15}},leaderPvpRatingInfo={},
  unusedNativeTree={large={1,2,3}},voiceChat="Unused native field",autoAccept=true}
 S.players[id]={{name="Captain-Away",classFilename="MAGE",isLeader=true}}
 local returned,unused
 C_LFGList.GetSearchResultInfo=function(resultID)
  local info=getter(resultID)
  if resultID==id then returned=info;unused=setmetatable({info.leaderDungeonScoreInfo,info.unusedNativeTree},{__mode="v"}) end
  return info
 end
 local record=G.Results:Capture(id)
 T.eq(record,returned,"the first normalization reuses the independently owned native return")
 T.eq(record.id,id);T.eq(record.activityID,501);T.eq(record.requiredItemLevel,600)
 T.eq(record.bnetFriends,2);T.eq(record.charFriends,3)
 for _,key in ipairs({"activityIDs","searchResultID","leaderDungeonScoreInfo","leaderPvpRatingInfo","numBNetFriends","numCharFriends","numGuildMates","unusedNativeTree","voiceChat","autoAccept"}) do T.eq(record[key],nil,"only normalized fields survive: "..key) end
 T.eq(S.results[id].activityIDs[1],501);T.eq(S.results[id].unusedNativeTree.large[1],1,"the reusable fixture source packet is independent of each native snapshot")
 collectgarbage("collect");T.eq(unused[1],nil);T.eq(unused[2],nil,"unused native subtrees have no result owner")
 local first=record;S.results[id].name="Changed snapshot";S.results[id].numCharFriends=4;S.now=S.now+1
 T.eq(G.Results:Capture(id,record,true),first);T.ok(returned~=record)
 T.eq(record.name,"Changed snapshot");T.eq(record.charFriends,4)
 T.eq(returned.activityIDs[1],501,"updates only read the new native input while keeping the published record")

 -- A stale scan exits before claiming or pruning its native input.
 local abandoned;C_LFGList.GetSearchResultInfo=function(resultID)
  local info=getter(resultID)
  if resultID==id then abandoned=info;G.Results:BeginSearch(980201) end
  return info
 end
 S.resultIDs={id};G.Results:BeginSearch(980200);G.Results:CommitResults(980200)
 T.eq(G:GetResultCount(),0);T.eq(G:GetResult(id),nil)
 T.eq(abandoned.activityIDs[1],501);T.eq(abandoned.unusedNativeTree.large[1],1,"a superseded read is not normalized after BeginSearch reentry")
 C_LFGList.GetSearchResultInfo=getter;S.resultIDs=ids
 S.results[id],S.players[id]=nil,nil
end

-- Raid-list summaries stop at the same first leader as the full member view.
do
 local id=98021;local ids=S.resultIDs
 S.results[id]={activityIDs={501},name="Raid leader summary",leaderName="Captain-Away",numMembers=30}
 S.players[id]={};S.counts[id]={TANK=2,HEALER=6,DAMAGER=22}
 for index=1,30 do S.players[id][index]={name="Member"..index.."-Away",classFilename="MAGE"} end
 S.players[id][26]={name="Captain-Away",classFilename="PALADIN"}
 S.resultIDs={id};G.Results:BeginSearch(98021);G.Results:CommitResults(98021)
 local record=G:GetResult(id);local reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),"PALADIN");T.eq(S.playerReads-reads,26,"a leader is not assumed to occupy the first native slot")
 T.eq(record.details,nil,"the summary does not masquerade as complete member details")
 T.eq(G.Results:GetLeaderClass(record),"PALADIN");T.eq(S.playerReads-reads,26,"repeated rows reuse the summary")
 local details=G:GetResultDetails(id)
 T.eq(#details.members,30);T.eq(S.playerReads-reads,56,"a full tooltip still reads the complete native roster")
 T.eq(G.Results:GetLeaderClass(record),"PALADIN");T.eq(S.playerReads-reads,56)

 -- The specific result event invalidates same-count member replacement too.
 S.players[id][26]={name="Captain-Away",classFilename="PRIEST"}
 G.Results:OnResultUpdated(id);reads=S.playerReads
 T.eq(record.detailsDirty,true);T.eq(G.Results:GetLeaderClass(record),"PRIEST");T.eq(S.playerReads-reads,26)
 T.eq(record.details,details,"a partial read leaves dirty full details for their real consumer")
 T.eq(record.detailsDirty,true)

 -- A full refresh fills the summary without a second leader scan.
 G:GetResultDetails(id);reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),"PRIEST");T.eq(S.playerReads,reads)
 S.results[id].leaderName="Member4-Away";S.now=S.now+1
 G.Results:Capture(id,record);reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),"MAGE");T.eq(S.playerReads-reads,4,"changed leader metadata invalidates the summary")
 S.results[id].numMembers=3;S.now=S.now+1;G.Results:Capture(id,record);reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),nil);T.eq(S.playerReads-reads,3)
 T.eq(G.Results:GetLeaderClass(record),nil);T.eq(S.playerReads-reads,3,"missing leaders are cached too")

 -- Empty and secret fields cannot provide identity or color. The first
 -- matching leader still wins if its class is unavailable.
 local secret,wasSecret={},issecretvalue
 _G.issecretvalue=function(value)return value==secret end
 S.results[id].leaderName="Captain-Away";S.results[id].numMembers=4
 S.players[id]={secret,{name=secret,isLeader=secret,classFilename="WARRIOR"},
  {name="Captain-Away",classFilename=secret},{isLeader=true,classFilename="DRUID"}}
 G.Results:OnResultUpdated(id);reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),nil);T.eq(S.playerReads-reads,3)
 T.eq(G.Results:GetLeaderClass(record),nil);T.eq(S.playerReads-reads,3)
 S.players[id]={{name="",classFilename="MAGE"},{name=secret,isLeader=true,classFilename="MONK"}}
 S.results[id].numMembers=2;G.Results:OnResultUpdated(id);reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(record),"MONK");T.eq(S.playerReads-reads,2,"an explicit public leader flag works without a public name")
 _G.issecretvalue=wasSecret

 S.players[id]={{name="Captain-Away",classFilename="WARRIOR",isLeader=true}}
 S.results[id].numMembers=1;G.Results:BeginSearch(98022);G.Results:CommitResults(98022)
 local fresh=G:GetResult(id);T.ok(fresh~=record);reads=S.playerReads
 local complete=G:GetResultDetails(id);T.eq(#complete.members,1)
 T.eq(G.Results:GetLeaderClass(fresh),"WARRIOR");T.eq(S.playerReads-reads,1,"complete details populate the summary on a fresh search")
 -- A complete snapshot supplied before the first summary read is reused.
 fresh.leaderClassKnown,fresh.leaderClass=nil,nil;reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(fresh),"WARRIOR");T.eq(S.playerReads,reads)
 S.results[id].numMembers=0;G.Results:OnResultUpdated(id);reads=S.playerReads
 T.eq(G.Results:GetLeaderClass(fresh),nil);T.eq(G.Results:GetLeaderClass(fresh),nil);T.eq(S.playerReads,reads)
 S.results[id],S.players[id],S.counts[id]=nil,nil,nil;S.resultIDs=ids
end

-- Default service sorting uses only native relationship totals, including
-- guildmates; member details do not invent a relationship priority.
do
 local oldResults,oldIDs,oldPlayers=S.results,S.resultIDs,S.players
 local function Result(id,age,value,kind)
  return {searchResultID=id,activityIDs={502},name="Relation order "..id,partyGUID="Relation-order-"..id,
   leaderName="RelationLeader"..id.."-Away",numMembers=value,age=age,requiredItemLevel=value*100,leaderOverallDungeonScore=value*1000,
   numBNetFriends=kind=="bnet" and 1 or 0,numCharFriends=kind=="character" and 1 or 0,numGuildMates=kind=="guild" and 1 or 0}
 end
 S.results={
  [99001]=Result(99001,100,1,"guild"),[99002]=Result(99002,0,5),[99003]=Result(99003,50,3,"bnet"),
  [99004]=Result(99004,20,4,"character"),[99005]=Result(99005,10,5,"guild"),[99006]=Result(99006,1,4),
 }
 S.resultIDs={99001,99002,99003,99004,99005,99006};S.players={
  [99006]={{name="ReportedMember-Away",classFilename="WARRIOR",isGuildMate=true}},
 }
 G.Search:SetFilters({});G.Results:BeginSearch(99001);G.Results:CommitResults(99001)
 local playerReads,memberReads=S.playerReads,S.memberCountReads
 for _,sort in ipairs({"newest","rating","itemLevel","members"}) do
  G.Search:SetFilters({sort=sort})
  T.same(G:GetResults(),{99005,99004,99003,99001,99002,99006},"guild-only results outrank a better ordinary result while all relationship types retain the selected ordering")
 end
 T.eq(G:GetResult(99006).guildMates,0,"member metadata alone does not change the native aggregate guild count")
 T.eq(S.playerReads,playerReads);T.eq(S.memberCountReads,memberReads,"relation priority does not require roster inspection")
 S.results[99001].numGuildMates=0;S.results[99006].numGuildMates=1
 G.Results:OnResultUpdated(99001);G.Results:OnResultUpdated(99006);G.Search:SetFilters({sort="newest"})
 T.same(G:GetResults(),{99006,99005,99004,99003,99002,99001},"new native guild counts move results between the relationship and ordinary partitions")
 G.Search:SetFilters({guild=true,sort="newest"})
 T.same(G:GetResults(),{99006,99005},"the explicit guild filter still uses guild totals rather than the broader relation priority")
 S.results,S.resultIDs,S.players=oldResults,oldIDs,oldPlayers
end

-- The real floating cancel-all button can reach the action-time refresh even
-- when cached pending entries cannot expose the ordinary row cancel button.
do
 local f=dofile("tests/ui_fixture.lua")("zhCN",nil,{reduceMotion=true})
 local a,u,g=f.A,f.U,f.G
 local pending={[42]="applied",[43]="applied"};local ids={42,43};local cancelled,checks,messages={},{},{}
 g.Game={RefreshApplicationSubscriptions=function() end}
 function g:HasViews() return true end
 function a:Print(message) messages[#messages+1]=message end
 C_LFGList.GetApplications=function() return ids end
 C_LFGList.GetApplicationInfo=function(id) checks[#checks+1]=id;return id,"applied",pending[id],120 end
 C_LFGList.CancelApplication=function(id)
  cancelled[#cancelled+1]=id
  for i=#ids,1,-1 do if ids[i]==id then table.remove(ids,i) end end
 end
 local activity=g.Catalog:GetActivity(2)
 for _,id in ipairs(ids) do
  g.records[id]={id=id,name="Offline application "..id,activityID=2,activity=activity,activityName=activity.name,categoryID=2,maxNumPlayers=5,numMembers=1,
   leaderName="Leader-Home",leaderKey="Leader-Home",details={members={},counts={TANK=1,HEALER=0,DAMAGER=0}}}
 end
 -- Connect the shared UI fixture provider to the real application service.
 g.Results.GetResult=function(_,id) return g.records[id] end
 dofile("addon/LycheeGroup_Group/Applications.lua")
 function g:GetApplications() return self.Applications:GetApplications() end
 function g:GetApplication(id) return self.Applications:GetApplication(id) end
 function g:Cancel(id) return self.Applications:Cancel(id) end
 g.Applications:SyncAll()
 dofile("addon/LycheeGroup/Floating.lua");dofile("addon/LycheeGroup/API.lua")
 local floating=a.Floating;floating:Bind(g);floating:UpdateSettings();floating:ShowPanel()
 T.ok(floating.cancel:IsShown() and floating.cancel:IsEnabled(),"the real floating cancel-all entry is available for native pending applications")
 local details,detailReads=g.Results.GetDetails,0
 g.Results.GetDetails=function(...) detailReads=detailReads+1;return details(...) end
 wipe(checks);floating.cancel:Fire("OnClick","LeftButton")
 T.same(checks,{42,43},"the bulk UI action rechecks each pending application independently")
 T.eq(detailReads,0,"blocked action-time checks do not retrieve any member details")
 T.eq(#cancelled,0);T.eq(#messages,2);T.eq(messages[1],a.GroupLocale.actionBusy)
 T.eq(g:GetApplication(42).pendingStatus,"applied");T.eq(g:GetApplication(43).pendingStatus,"applied")
 pending[42]=nil -- authoritative getter advances; the local UI is still pending
 floating.cancel:Fire("OnClick","LeftButton")
 T.same(cancelled,{42},"the real cancel-all click cancels only the application whose native pending flag has cleared")
 T.eq(g:GetApplication(42),nil);T.eq(g:GetApplication(43).pendingStatus,"applied")
 T.eq(g.Applications:GetActiveCount(),1,"the other genuinely pending application remains present")
 T.eq(messages[#messages],a.GroupLocale.actionBusy,"genuine pending feedback remains distinct from the recovered application")
 floating.cancel:Fire("OnClick","LeftButton");T.same(cancelled,{42},"repeating cancel-all does not resubmit the completed cancellation")
 floating:Dismiss();a:SetSetting("floating",false)
end

_G.LycheeGroupDB = nil
_G.LycheeGroupGroupDB = nil
_G.LycheeGroupCharacterDB = nil
_G.LycheeGroup = nil
_G.C_LFGList = nil
_G.C_ChallengeMode = nil
_G.QueueStatusButton = nil
