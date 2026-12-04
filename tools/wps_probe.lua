-- Temporary local timing probe (not part of WPS). Loaded from api.lua; remove by restoring api.lua.orig.
-- Times every game-thread entry point WPS uses, plus FindAllOf, and logs the top costs every 10 s per Lua state.
local P={}
local function who()
    local level,src=2,'?'
    while true do local i=debug.getinfo(level,'S');if not i then break end;src=i.short_src;level=level+1 end
    return src:match('Mods[/\\]([^/\\]+)')or src
end
local mod=who()
local stats,window={},os.clock()
local function flush(now)
    if now-window<10 then return end
    local rows={};local total=0
    for k,s in pairs(stats)do rows[#rows+1]={k,s};if k:sub(1,2)~='  'then total=total+s.t end end
    table.sort(rows,function(a,b)return a[2].t>b[2].t end)
    if total>=0.002 then
        local parts={}
        for i=1,math.min(12,#rows)do local k,s=rows[i][1],rows[i][2];parts[#parts+1]=string.format('%s n=%d %.0fms max=%.1fms',k,s.n,s.t*1000,s.m*1000)end
        print(string.format('[WPSProbe %s] %.0fs: %.0f ms total, Lua heap %.1f MB | %s\n',mod,now-window,total*1000,collectgarbage('count')/1024,table.concat(parts,' | ')))
    end
    stats,window={},now
    if P.wrap_globals then P.wrap_globals()end
end
local function rec(key,dt)
    local s=stats[key];if not s then s={n=0,t=0,m=0};stats[key]=s end
    s.n=s.n+1;s.t=s.t+dt;if dt>s.m then s.m=dt end
end
local depth=0 -- only outermost timings count toward totals, nested ones are labelled
local function timed(key,fn,...)
    depth=depth+1;local t=os.clock()
    local r=table.pack(pcall(fn,...))
    local dt=os.clock()-t;depth=depth-1
    rec(depth>0 and ('  in:'..key)or key,dt)
    if depth==0 then flush(os.clock())end
    if not r[1]then error(r[2],0)end
    return table.unpack(r,2,r.n)
end
P.timed=timed
local function where(fn)local i=debug.getinfo(fn,'S');return (i.short_src:match('([^/\\]+)$')or '?')..':'..i.linedefined end
if type(ExecuteInGameThreadWithDelay)=='function'then
    local orig=ExecuteInGameThreadWithDelay
    ExecuteInGameThreadWithDelay=function(ms,cb)local key='tick '..where(cb);return orig(ms,function(...)return timed(key,cb,...)end)end
end
if type(NotifyOnNewObject)=='function'then
    local orig=NotifyOnNewObject
    NotifyOnNewObject=function(class,cb)local key='new '..(class:match('[^%.]+$')or class);return orig(class,function(...)return timed(key,cb,...)end)end
end
if type(FindAllOf)=='function'then
    local orig=FindAllOf
    FindAllOf=function(class)return timed('FindAllOf '..tostring(class),orig,class)end
end
if type(RegisterHook)=='function'then
    local orig=RegisterHook
    RegisterHook=function(path,a,b)
        local key='hook '..tostring(path):match('[^%.:]+$')
        local wa=type(a)=='function'and function(...)return timed(key,a,...)end or a
        local wb=type(b)=='function'and function(...)return timed(key..' post',b,...)end or b
        if b~=nil then return orig(path,wa,wb)end;return orig(path,wa)
    end
end
-- Engine lookups and the Framework's native bridge functions (registered by its DLL, possibly after load).
local wrapped={}
local function wrap_globals()
    for name,f in pairs(_G)do
        if type(f)=='function'and not wrapped[name]and(name=='StaticFindObject'or name:match('^WPSFW'))then
            wrapped[name]=true
            if name=='StaticFindObject'then
                -- Split lookups by caller line and by whether the object still exists.
                _G[name]=function(...)
                    local c=debug.getinfo(2,'Sl');local site=c and((c.short_src:match('([^/\\]+)$')or '?')..':'..tostring(c.currentline))or '?'
                    local t=os.clock();local o=f(...);local dt=os.clock()-t
                    local hit=o~=nil and o.IsValid~=nil and o:IsValid()
                    rec((depth>0 and '  in:'or '')..'SFO '..(hit and 'hit'or 'miss')..' @'..site,dt)
                    return o
                end
            else _G[name]=function(...)return timed(name,f,...)end end
        end
    end
end
wrap_globals()
P.wrap_globals=wrap_globals
function P.app(App)
    wrap_globals()
    -- Split job time into coroutine work (plain Lua between yields) and engine closures, per job name.
    local names=setmetatable({},{__mode='k'})
    local job=App.job
    if job then App.job=function(self,spec)local token=job(self,spec);if type(token)=='table'and token.thread then names[token.thread]=(type(spec)=='table'and spec.name)or 'job'end;return token end end
    local resume=coroutine.resume
    coroutine.resume=function(co,...)
        local name=names[co];if not name then return resume(co,...)end
        local r=table.pack(timed('resume '..name,resume,co,...))
        if r[1]and type(r[2])=='function'then
            local site='?'
            for level=1,12 do
                local i=debug.getinfo(co,level,'Sl');if not i then break end
                if not i.short_src:find('jobs.lua',1,true)and i.what~='C'then site=(i.short_src:match('([^/\\]+)$')or '?')..':'..tostring(i.currentline);break end
            end
            local f=r[2];r[2]=function()return timed('engine '..name..' @'..site,f)end
        end
        return table.unpack(r,1,r.n)
    end
    local defer=App.defer
    App.defer=function(self,ms,cb)return defer(self,ms,function(...)return timed('defer '..where(cb),cb,...)end)end
    for _,name in ipairs({'session','gate'})do
        local f=App[name];if f then App[name]=function(...)return timed('App:'..name,f,...)end end
    end
end
print('[WPSProbe '..mod..'] timing probe active\n')
return P
