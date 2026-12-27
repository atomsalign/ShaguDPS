-- Crit rate, average and biggest hit, from the ClassicAPI events to the tooltip.
dofile('tests/classicapi-updates.lua')
local p,d,f=ShaguDPS.parser,ShaguDPS.data,ShaguDPS.fights
p.RegisterEvent=function() end
p.SetScript=function(self,key,fn) self[key]=fn end
p.sources={}
p.RegisterSource=function(self,name,source) self.sources[name]=source end
dofile('parser-native.lua')
p.sources.classicapi.enable()
d.damage[0],d.damage[1],d.heal[0],d.heal[1]={},{},{},{}
arg3,arg4,arg5,arg6,arg8,arg9,arg10=false,'0xPRIEST','Priest',1025,'0xBOSS','Boss',2048+512+64+8
local function spell(event,name,amount,crit)
 arg2,arg12,arg13,arg14,arg15,arg16,arg18,arg21=event,1,name,2,amount,0,nil,crit
 if event=='SPELL_HEAL' then arg18,arg21=crit,nil end
 p.OnEvent()
end
spell('SPELL_DAMAGE','Holy Fire',400)
spell('SPELL_DAMAGE','Holy Fire',600,1)
spell('SPELL_PERIODIC_DAMAGE','Holy Fire',50)
spell('SPELL_PERIODIC_DAMAGE','Shadow Word: Pain',90)
spell('SPELL_HEAL','Flash Heal',800,1)
arg2,arg12,arg13,arg14,arg15,arg16,arg17,arg18,arg21='SWING_DAMAGE',70,0,1,0,0,0,1,nil
p.OnEvent()
arg18=nil
p.OnEvent()
local function same(hit,a,b,c,e) return hit[1]==a and hit[2]==b and hit[3]==c and hit[4]==e end
local live=d.damage[1].Priest
assert(same(live._hits['Holy Fire'],3,2,1,600),'ticks count as hits that cannot crit')
assert(same(live._hits['Shadow Word: Pain'],1,0,0,90))
assert(same(live._hits['Auto Hit'],2,2,1,70),'melee crits use their own argument')
assert(same(d.heal[1].Priest._hits['Flash Heal'],1,1,1,800))
assert(d.damage[0].Priest._hits~=live._hits,'segments keep their own counts')
-- Sources that do not report crits store nothing.
p:AddData('Mage','Fireball','Boss',500,'Fire','damage')
assert(d.damage[1].Mage._sum==500 and not d.damage[1].Mage._hits)
-- A saved fight packs the counts into one text and reads the same numbers.
p.OnFightStart()
this,f.tick=f,0
local combat=UnitAffectingCombat
UnitAffectingCombat=function() return true end
p.fight.active=true
f.scripts.OnUpdate()
UnitAffectingCombat=combat
p.OnFightEnd(60)
local saved=f.list[1].damage.Priest
assert(type(saved._hits)=='string' and type(live._hits)=='table','only the saved copy is packed')
local hits=f.Hits(saved)
for name,hit in pairs(live._hits) do assert(same(hits[name],unpack(hit)),name) end
assert(f.Hits(f.list[1].damage.Mage)==nil and f.Hits(live)==live._hits)
-- Tooltip texts.
local file=assert(io.open('window.lua'));local source=file:read('*a');file:close()
local first=assert(string.find(source,'-- "25% crit',1,true))
local last=assert(string.find(source,'local function barTooltipShow',first,true))
ShaguDPS.window={}
assert(loadstring('local window=ShaguDPS.window\n'..string.sub(source,first,last-1)))()
local w=ShaguDPS.window
assert(w.HitText(hits['Holy Fire'],saved['Holy Fire'])=='  |cffaaaaaa50% crit, avg 350, max 600')
assert(w.HitText(hits['Shadow Word: Pain'],90)=='  |cffaaaaaaavg 90, max 90','no crit rate for periodic damage')
assert(w.HitText(nil,90)=='')
local crit,biggest,name=w.HitSummary(hits)
assert(crit==50 and biggest==600 and name=='Holy Fire')
print('Crit, average and biggest hit checks passed (Lua 5.0)')
