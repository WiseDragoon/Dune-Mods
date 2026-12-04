local SVC=...
local clock=0;os.clock=function()return clock end
local objs,sfo={},{hit=0,miss=0}
local function mk(p,a)local o={p=p,a=a,alive=true}
 function o:GetFullName()return 'ItemInventory '..self.p end
 function o:GetAddress()return self.a end
 function o:IsValid()return self.alive end
 objs[p]=o;return o end
local invalid={IsValid=function()return false end}
function FindAllOf(c)local t={};for _,o in pairs(objs)do if o.alive then t[#t+1]=o end end;return #t>0 and t or nil end
function StaticFindObject(p)local o=objs[p];if o and o.alive then sfo.hit=sfo.hit+1;return o end;sfo.miss=sfo.miss+1;return invalid end
function NotifyOnNewObject()end
function WPSFWCapacity()return '{"ready":true,"profile":"x","world":"W1"}'end
local cb
local host={gate=function()return {ok=true,pawn=mk('pawn',999)}end,notify=function(_,_,f)cb=f;return{cancel=function()end}end}
objs.pawn=nil
local M=dofile(SVC..'/container_source.lua')
local S=M.new(host)
local A,B,C=mk('A',1),mk('B',2),mk('C',3)
assert(S:ready()==1)
local function names(t)table.sort(t);return table.concat(t,',')end
print('batch before snapshot:',names((S:batch(64))))
S:refresh_live()
print('batch after snapshot:',names((S:batch(64))))
B.alive=false
local D=cb(mk('D',4)) ;D=objs.D;D.alive=false
print('D too new:',names((S:batch(64))))
clock=0.2;S:refresh_live();print('rate-limited, liveRevision',S.liveRevision)
clock=1;S:refresh_live()
print('after refresh:',names((S:batch(64))))
local before=sfo.miss
print('read B',select(2,S:read('B')),'read D',select(2,S:read('D')),'SFO misses during gone reads',sfo.miss-before)
print('batch after exclusion:',names((S:batch(64))),'excluded',S:stats().excluded)
print('role_current B',S:role_current('B'),'misses',sfo.miss-before)
-- recreate D at the same path with a new address: must be read normally again
local D2=mk('D',5);cb(D2)
clock=2;S:refresh_live();print('recreated D:',names((S:batch(64))),'read D reached real lookup:',not select(2,pcall(S.read,S,'D')) or sfo.hit>0)
-- address listing must not keep objects
local kept=0;for k,v in pairs(S.live)do if type(v)~='boolean'then kept=kept+1 end end;print('non-boolean live entries',kept)
