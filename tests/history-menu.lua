-- Exercise the actual submenu filtering and reuse without the WoW renderer.
local file=assert(io.open('window.lua'))
local source=file:read('*a');file:close()
local first=assert(string.find(source,'  frame.ToggleFightList = function',1,true))
local last=assert(string.find(source,'  frame.btnResize =',first,true))
local function text()
 return {SetText=function(self,value) self.value=value end,GetStringWidth=function(self) return string.len(self.value)*5 end}
end
local list={entries={},fights={},shown=false,
 IsShown=function(self) return self.shown end,
 Show=function(self) self.shown=true end,Hide=function(self) self.shown=false end,
 ClearAllPoints=function() end,SetPoint=function(self,point,anchor,_,_,y) self.point,self.anchor,self.y=point,anchor,y end,
 GetWidth=function() return 150 end,
 SetHeight=function(self,value) self.height=value end,SetWidth=function(self,value) self.width=value end,
 SetBackdrop=function() end,SetBackdropColor=function() end,SetBackdropBorderColor=function() end}
for i=1,20 do list.entries[i]={caption=text(),time=text(),Show=list.Show,Hide=list.Hide} end
local top,center=700,500
local frame={fightList=list,btnFights={offset=-31,GetWidth=function() return 50 end},btnWipes={offset=-45,GetWidth=function() return 50 end},GetID=function() return 1 end,
 GetTop=function() return top end,GetRight=function() return center+93 end,
 btnSegment={GetCenter=function() return center-34 end}}
local screen=1755
UIParent={GetWidth=function() return 1228.8 end,GetRight=function() return screen end}
local config={[1]={segment=1}}
ShaguDPS={fights={list={
 {id=3,kill=true,name='Kill',duration=60},
 {id=2,kill=false,name='Wipe',duration=30},
 {id=1,kill=true,name='Older kill',duration=90},
}}}
assert(loadstring('local TITLE_CENTER=12 return function(frame,config)\n'..string.sub(source,first,last-1)..'\nend'))()(frame,config)
frame:ToggleFightList(false)
assert(list.shown and list.anchor==frame.btnFights and list.entries[1].id==3 and list.entries[2].id==1)
assert(not list.entries[3].shown,'kill submenu excludes wipes')
local scratch=list.fights
frame:ToggleFightList(true)
assert(list.shown and list.anchor==frame.btnWipes and list.entries[1].id==2)
assert(not list.entries[2].shown and list.fights==scratch,'wipe submenu filters and reuses storage')
frame:ToggleFightList(true);assert(not list.shown,'same submenu toggles closed')
-- With 20 kills the list stays on the screen wherever the window is.
ShaguDPS.fights.list={}
for i=1,20 do ShaguDPS.fights.list[i]={id=i,kill=true,name='Boss '..i,duration=60} end
local function bottom(button) return top-12+button.offset+8+list.y-list.height end
frame:ToggleFightList(false)
assert(list.point=='TOPLEFT' and list.y==2,'plenty of room keeps the list next to its entry')
frame:ToggleFightList(false)
top=150
frame:ToggleFightList(false)
assert(list.height==292 and bottom(frame.btnFights)==4,'list is moved up to end inside the screen')
frame:ToggleFightList(false)
center=1314
frame:ToggleFightList(false)
assert(list.point=='TOPLEFT','list opens to the right with a UI scale below 1')
frame:ToggleFightList(false)
center=1662
frame:ToggleFightList(false)
assert(list.point=='TOPRIGHT','list opens to the left at the right edge')
frame:ToggleFightList(false)
ShaguDPS.fights.list={}
frame:ToggleFightList(true)
assert(list.entries[1].id==nil and string.find(list.entries[1].caption.value,'No boss wipes',1,true))
print('Separate Fights/Wipes submenu filtering and empty-state checks passed (Lua 5.0)')
