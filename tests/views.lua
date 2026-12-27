-- Loads the addon (without the chat log parser) on fake widgets: optional modes from the combat events
-- to the bars, menus, tooltips, saved fights and settings.
local now,fighting=100,false
local frames={}
local methods={
 Show=function(self) if not self.shown then self.shown=true;if self.scripts.OnShow then this=self;self.scripts.OnShow() end end end,
 Hide=function(self) if self.shown then self.shown=false;if self.scripts.OnHide then this=self;self.scripts.OnHide() end end end,
 IsShown=function(self) return self.shown end,IsVisible=function(self) return self.shown end,
 SetScript=function(self,key,fn) self.scripts[key]=fn end,GetScript=function(self,key) return self.scripts[key] end,
 RegisterEvent=function(self,key) self.events[key]=true end,UnregisterEvent=function(self,key) self.events[key]=nil end,
 UnregisterAllEvents=function(self) self.events={} end,
 SetText=function(self,text) self.text=text end,GetText=function(self) return self.text end,
 GetStringWidth=function(self) return string.len(self.text or '')*5 end,
 SetWidth=function(self,v) self.width=v end,GetWidth=function(self) return self.width or 200 end,
 SetHeight=function(self,v) self.height=v end,GetHeight=function(self) return self.height or 160 end,
 GetRight=function() return 600 end, GetTop=function(self) return self.top or 700 end,GetBottom=function() return 540 end,GetCenter=function() return 500,600 end,
 SetID=function(self,v) self.id=v end,GetID=function(self) return self.id end,
 GetFrameLevel=function() return 5 end,GetEffectiveScale=function() return 1 end,
 SetPoint=function(self,...) self.point=arg end,
 SetChecked=function(self,v) self.checked=v and 1 or nil end,GetChecked=function(self) return self.checked end,
 SetMinMaxValues=function(self,a,b) self.min,self.max=a,b end,
 SetValue=function(self,v) self.value=v;if self.scripts.OnValueChanged then this,arg1=self,v;self.scripts.OnValueChanged() end end,
 GetValue=function(self) return self.value end,
 GetParent=function(self) return self.parent end,
}
local function widget(kind,name,parent)
 local w={kind=kind,name=name,parent=parent,scripts={},events={},shown=true}
 setmetatable(w,{__index=function(_,key)
  if methods[key] then return methods[key] end
  if key=='CreateTexture' or key=='CreateFontString' then return function(self) return widget(key,nil,self) end end
  if type(key)=='string' and string.find(key,'^%u') then return function() end end
 end})
 table.insert(frames,w)
 return w
end
CreateFrame=widget
UIParent=widget('Frame');UIParent.width=1024
DEFAULT_CHAT_FRAME={AddMessage=function() end}
GameTooltip=widget('GameTooltip');GameTooltip.lines={}
GameTooltip.SetOwner=function(self) self.lines={} end
GameTooltip.AddLine=function(self,text) table.insert(self.lines,text) end
GameTooltip.AddDoubleLine=function(self,a,b) table.insert(self.lines,a..'='..b) end
GameTooltip_SetDefaultAnchor=function() end
local function tooltip(text)
 for _,line in ipairs(GameTooltip.lines) do
  if string.find(string.gsub(line,'|c%x%x%x%x%x%x%x%x',''),text,1,true) then return true end
 end
end
StaticPopupDialogs,SlashCmdList,UISpecialFrames,RAID_CLASS_COLORS={},{},{},{}
for _,class in ipairs({'WARRIOR','MAGE','ROGUE','DRUID','HUNTER','SHAMAN','PRIEST','WARLOCK','PALADIN'}) do
 RAID_CLASS_COLORS[class]={r=1,g=1,b=1}
end
YES,NO,UNKNOWN,UNKNOWNOBJECT,STANDARD_TEXT_FONT='Yes','No','Unknown','Unknown','font'
gsub,strsub,strlower,floor,mod,ceil,tinsert=string.gsub,string.sub,string.lower,math.floor,math.mod,math.ceil,table.insert
setglobal=function(key,value) _G=_G or getfenv(0);getfenv(0)[key]=value end
getglobal=function(key) return getfenv(0)[key] end
date=os.date
SecondsToTime=function(s) return s..' s' end
GetBuildInfo=function() return '1.18.1','7272','',11200 end
GetTime=function() return now end
MouseIsOver,IsShiftKeyDown=function() end,function() end
GetNumRaidMembers,GetNumPartyMembers=function() return 3 end,function() return 0 end
local units={player='Tank',raid1='Tank',raid2='Mage',raid3='Lock',target='Ragnaros',['0xLOCK']='Lock'}
local classes={Tank='WARRIOR',Mage='MAGE',Lock='WARLOCK'}
UnitName=function(unit) return units[unit] end
UnitExists=function(unit) return units[unit]~=nil end
UnitIsPlayer=function(unit) return classes[units[unit]]~=nil end
UnitClass=function(unit) return nil,classes[units[unit]] end
UnitGUID=function(unit) return unit=='target' and '0xRAG' or nil end
UnitOwnerGUID=function(guid) return guid=='0xFEL' and '0xLOCK' or nil end
UnitIsFriend=function(_,unit) return UnitIsPlayer(unit) end
UnitIsDead,UnitIsDeadOrGhost,UnitIsCharmed=function() end,function() end,function() end
UnitAffectingCombat=function(unit) return fighting and units[unit]~=nil end
UnitClassification,UnitLevel=function() return 'worldboss' end,function() return -1 end
UnitHealth,UnitHealthMax=function() return 100 end,function() return 1000 end
CombatLogGetCurrentEventInfo=function() end
SendAddonMessage=function() end
for _,file in ipairs({'core','skin','parser','parser-native','threat','fights','window','settings'}) do
 dofile(file..'.lua')
end
local config,data,parser,window,settings,fights=ShaguDPS.config,ShaguDPS.data,ShaguDPS.parser,ShaguDPS.window,ShaguDPS.settings,ShaguDPS.fights
local frame=window[1]
local function run(object,script,ev) this,event=object,ev;object.scripts[script]() end
run(settings,'OnEvent','PLAYER_ENTERING_WORLD')
assert(parser.active_source=='classicapi')

local MEMBER,ENEMY=1024+256+16+4,2048+512+64+8
local sources={Tank='0xTANK',Mage='0xMAGE',Lock='0xLOCK',Ragnaros='0xRAG',Felhunter='0xFEL'}
local function log(subevent,source,target,a,b,c,d,e)
 arg2,arg3=subevent,source==nil
 arg4,arg5,arg6=source and sources[source],source,source and (classes[source] and MEMBER or source=='Felhunter' and 4096+256+16+4 or ENEMY)
 arg8,arg9,arg10=sources[target],target,classes[target] and MEMBER or ENEMY
 arg12,arg13,arg14,arg15,arg16,arg18,arg21=a,b,c,d,e,nil,nil
 for _,f in ipairs(frames) do
  if f.events.COMBAT_LOG_EVENT_UNFILTERED then run(f,'OnEvent','COMBAT_LOG_EVENT_UNFILTERED') end
 end
end
local function click(button) this,arg1=button,'LeftButton';button.scripts.OnClick() end
local function menu()
 if frame.btnDamage:IsShown() then click(frame.btnMode) end
 click(frame.btnMode)
 local open=''
 for _,name in ipairs({'Damage','Heal','Threat','Dispels','Done','Received','Taken','Targets','Interrupts'}) do
  if frame['btn'..name]:IsShown() then open=open..name..' ' end
 end
 return open
end
local function pick(name) menu();click(frame['btn'..name]) end
local function toggle(entry,on)
 local check=settings.checks[entry]
 check:SetChecked(on)
 click(check)
end
local function attempt()
 fighting=true
 log('SPELL_DAMAGE','Ragnaros','Tank',1,'Wrath of Ragnaros',4,300)
 log('SPELL_DAMAGE','Mage','Ragnaros',2,'Frostbolt',16,900)
 parser.combat:UpdateState()
 run(fights,'OnUpdate')
 now=now+10
 log('SWING_DAMAGE','Ragnaros','Tank',200)
 log('SPELL_DAMAGE','Ragnaros','Mage',1,'Lava Burst',4,100)
 log('SPELL_DAMAGE','Felhunter','Ragnaros',3,'Shadow Bite',32,50)
 log('SPELL_DAMAGE','Lock','Son of Flame',4,'Shadow Bolt',32,70)
 log('SPELL_INTERRUPT','Mage','Son of Flame',5,'Counterspell',64,6,'Fireball')
 log('SPELL_INTERRUPT','Felhunter','Son of Flame',7,'Spell Lock',32,6,'Fireball')
 log('SPELL_INTERRUPT','Ragnaros','Mage',7,'Silence',32,6,'Frostbolt')
 log('SPELL_DISPEL','Mage','Tank',8,'Remove Lesser Curse',64,9,'Curse')
 now=now+2
 log('SPELL_DAMAGE','Mage','Ragnaros',2,'Frostbolt',16,100)
 fighting=false
 parser.combat:UpdateState()
end

-- Off by default: nothing is recorded, saved or offered.
assert(menu()=='Damage Heal ','the menu lists only the modes that are on')
assert(not ShaguDPS.dispels.events.COMBAT_LOG_EVENT_UNFILTERED,'no listener while its views are off')
attempt()
for _,key in ipairs({'taken','targets','interrupts','dispels_done','dispels_received'}) do
 assert(not next(data[key][0]) and not next(data[key][1]),key..' stays empty while off')
 assert(fights.list[1][key]==nil,key..' is not saved while off')
end
assert(data.damage[1].Mage._sum==1000,'damage is unaffected')

-- Each view has its own checkbox.
settings:Hide();settings:Show()
for _,entry in ipairs({'view_taken','view_targets','view_interrupts','view_dispels'}) do
 assert(not settings.checks[entry]:GetChecked())
 toggle(entry,true)
end
assert(menu()=='Damage Heal Dispels Taken Targets Interrupts ')
toggle('view_threat',true)
assert(menu()=='Damage Heal Threat Dispels Taken Targets Interrupts ')
now=now+20
attempt()
local taken,targets,interrupts=data.taken[1],data.targets[1],data.interrupts[1]
assert(taken.Tank._sum==500 and taken.Tank['Ragnaros: Wrath of Ragnaros']==300,'the opening blow before the first hit is kept')
assert(taken.Tank['Ragnaros: Auto Hit']==200 and taken.Mage['Ragnaros: Lava Burst']==100 and not taken.Ragnaros)
assert(targets.Ragnaros._sum==1050 and targets.Ragnaros.Mage==1000 and targets.Ragnaros.Lock==50,'pet damage goes to its owner')
assert(targets['Son of Flame'].Lock==70 and not targets.Tank)
assert(interrupts.Mage._sum==1 and interrupts.Mage._auras.Fireball==1 and interrupts.Mage._players['Son of Flame']==1)
assert(interrupts.Lock._sum==1 and interrupts.Lock._abilities['Pet: Felhunter - Spell Lock']==1 and not interrupts.Ragnaros)
assert(data.dispels_done[1].Mage._sum==1)
assert(taken.Tank._ctime>=6 and taken.Tank._ctime<=12)

-- Falling after the fight does not replace the finished segment.
log('ENVIRONMENTAL_DAMAGE',nil,'Mage','Falling',40)
assert(data.taken[1]==taken and not taken.Mage.Falling and data.taken[0].Mage.Falling==40)

-- Bars, tooltips and captions.
local function bars(name)
 pick(name)
 frame:Refresh(true)
 assert(frame.btnMode.caption.text==name)
 return frame.bars[1]
end
local bar=bars('Taken')
assert(bar.textLeft.text=='1. Tank' and bar.textRight.text=='500' and string.find(bar.textRate.text,'DTPS',1,true))
run(bar,'OnEnter');assert(tooltip('Damage Taken=500') and tooltip('Ragnaros: Wrath of Ragnaros= 300 (60.0%)'))
bar=bars('Targets')
assert(bar.textLeft.text=='1. Ragnaros' and frame.bars[2].label=='2. Son of Flame')
run(bar,'OnEnter');assert(tooltip('Mage= 1000 (95.2%)'))
config.merge_pets=0;frame:Refresh(true)
assert(frame.bars[1].textLeft.text=='1. Ragnaros','an enemy is not taken for a pet')
config.merge_pets=1
bar=bars('Interrupts')
assert(bar.textRate.text=='' and bar.textRight.text=='1')
run(bar,'OnEnter');assert(tooltip('1 interrupts') and tooltip('Interrupted spells') and tooltip('Fireball=1'))
bar=bars('Dispels')
assert(menu()=='Damage Heal Threat Dispels Done Received Taken Targets Interrupts ')
bar=bars('Damage')
run(bar,'OnEnter');assert(tooltip('Critical Hits=0.0%') and tooltip('Frostbolt  0% crit, avg 500, max 900= 1000 (100.0%)'))

-- Saved fights keep the modes that were on, and say when one was not.
local saved=fights.list[1]
assert(saved.taken.Tank._sum==500 and saved.targets.Ragnaros._sum==1050 and saved.interrupts.Mage._sum==1 and saved.dispels_done.Mage._sum==1)
assert(saved.taken~=taken and saved.classes.Tank=='WARRIOR','classes of players who only took damage are saved')
config[1].segment,config[1].fight=2,saved.id
assert(bars('Taken').textLeft.text=='1. Tank')
config[1].segment,config[1].fight=2,fights.list[2].id
for name,text in pairs({Taken='Damage Taken',Targets='Damage by Target',Interrupts='Interrupts'}) do
 bars(name)
 assert(frame.hint.text==text..' was not recorded for this fight.' and not frame.bars[1]:IsShown())
end
bars('Dispels');assert(frame.hint.text=='Dispel data was not recorded for this fight.')

-- The other data sources can't feed these two views.
config[1].segment=1
parser.active_source='combatlog'
data.taken[1]={}
bars('Taken');assert(frame.hint.text=="Damage Taken needs ClassicAPI's combat log.")
parser.active_source='classicapi'

-- Turning a view off frees its data and sends its windows back to Damage.
toggle('view_taken',nil)
assert(config[1].view==1 and frame.btnMode.caption.text=='Damage')
assert(not next(data.taken[0]) and next(data.targets[0]) and saved.taken.Tank,'saved fights keep their data')
assert(menu()=='Damage Heal Threat Dispels Targets Interrupts ')
toggle('view_taken',true)
assert(config[1].view==7 and not config[1].resume,'the window returns when its mode is turned on again')
toggle('view_taken',nil);pick('Heal');toggle('view_taken',true)
assert(config[1].view==3,'unless another mode was picked in between')
toggle('view_taken',nil)
toggle('view_dispels',nil);toggle('view_interrupts',nil)
assert(not ShaguDPS.dispels.events.COMBAT_LOG_EVENT_UNFILTERED)
SlashCmdList.SHAGUMETER('interrupts 1')
assert(config.view_interrupts==1 and ShaguDPS.dispels.events.COMBAT_LOG_EVENT_UNFILTERED)
SlashCmdList.SHAGUMETER('')

-- Sample rows exist for every mode.
SlashCmdList.SHAGUMETER('test')
for _,entry in ipairs({'view_taken','view_dispels'}) do toggle(entry,true) end
for _,name in ipairs({'Damage','Heal','Threat','Dispels','Taken','Targets','Interrupts'}) do
 run(bars(name),'OnEnter')
 assert(frame.bars[1]:IsShown())
end
SlashCmdList.SHAGUMETER('test')

-- A menu opens upward when the screen ends below the window.
frame.top=100
menu();assert(frame.btnDamage.offset>frame.btnInterrupts.offset and frame.btnInterrupts.offset==17)
frame.top=700
menu();assert(frame.btnDamage.offset==-17)

-- Hovering a mode, its name or its checkbox, describes it.
for title,entry in pairs({Threat='view_threat',Dispels='view_dispels',['Damage Taken']='view_taken',['Damage by Target']='view_targets',Interrupts='view_interrupts'}) do
 local check=settings.checks[entry]
 for _,area in ipairs({check.label,check}) do
  GameTooltip.lines={};run(area,'OnEnter')
  assert(GameTooltip.lines[1]==title and string.len(GameTooltip.lines[2])>30)
 end
end

-- The history sliders apply when the mouse is released.
fights:Reset()
for id=20,1,-1 do table.insert(fights.list,{id=id,kill=id>5,name='Boss '..id,duration=60,classes={},damage={},heal={}}) end
local slider=settings.sliders.saved_fights
assert(slider.max==20 and settings.sliders.saved_wipes.max==20 and slider.caption.text==12 and settings.sliders.saved_wipes.caption.text==4)
slider:SetValue(2);slider:SetValue(6)
assert(table.getn(fights.list)==20 and slider.caption.text==6,'dragging changes nothing yet')
run(slider,'OnMouseUp')
assert(config.saved_fights==6 and table.getn(fights.list)==10 and fights:Get(15) and not fights:Get(14))
settings.sliders.saved_wipes:SetValue(20);run(settings.sliders.saved_wipes,'OnMouseUp')
assert(config.saved_wipes==20 and table.getn(fights.list)==10)
local function segments()
 if frame.btnCurrent:IsShown() then click(frame.btnSegment) end
 click(frame.btnSegment)
 local open=''
 for _,name in ipairs({'Current','Fights','Wipes','Overall'}) do
  if frame['btn'..name]:IsShown() then open=open..name..' ' end
 end
 return open
end
pick('Damage')
assert(segments()=='Current Fights Wipes Overall ')
SlashCmdList.SHAGUMETER('wipes 0')
assert(segments()=='Current Fights Overall ' and frame.btnOverall.offset==-45,'a limit of 0 leaves no gap in the menu')
table.insert(fights.list,1,{id=30,kill=false,name='Boss',duration=60,classes={},damage={},heal={}})
fights:Trim();assert(not fights:Get(30))
for id=5,1,-1 do table.insert(fights.list,{id=id,kill=false,name='Boss '..id,duration=60,classes={},damage={},heal={}}) end
SlashCmdList.SHAGUMETER('wipes 1')
assert(table.getn(fights.list)==7 and fights:Get(5) and not fights:Get(4))
settings:Hide();assert(config.saved_wipes==1,'closing the window keeps the value of the slash command')

-- The warning alerts play once when they are turned on, and the preview shows the threat left.
local alert
ShaguDPS.threat.Alert=function(_,sound,flash) alert={sound,flash} end
toggle('threat_sound',true);assert(alert[1]==1 and not alert[2])
toggle('threat_flash',true);assert(alert[2]==1 and not alert[1])
toggle('view_threat',true);pick('Threat')
-- wide enough for all three numbers next to the names
config[1].width=260;ShaguDPS.testMode=true;ShaguDPS.window.Refresh(true)
local left
for _,bar in ipairs(frame.bars) do
 if bar.unit=='Pull Aggro' then
  left=bar.textRate:GetText();this=bar;bar.scripts.OnEnter()
 end
end
assert(left=='(+6650)' and tooltip('Threat left before you pull=+6650'))
ShaguDPS.testMode=nil;ShaguDPS.window.Refresh(true)

-- The settings window has room for its rows on the smallest screen.
assert(settings.height<=768-2*32,'settings height '..settings.height)

-- Reset clears everything.
IsShiftKeyDown=function() return true end
click(frame.btnReset)
for _,key in ipairs({'damage','heal','taken','targets','interrupts','dispels_done'}) do
 assert(not next(data[key][0]) and not next(data[key][1]))
end
assert(table.getn(fights.list)==0)
print('Optional modes: recording, menus, bars, history and settings checks passed (Lua 5.0)')
