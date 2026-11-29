-- BusQuest — client for the BusQuest helper (v1.6.0)
-- The helper (helper/busquest_helper.py) is a BeamNG.Earth companion program on this computer: game Lua may only
-- connect to local addresses, so the helper does the internet work (town search, real bus lines, towns, sights).
-- This side asks it over plain HTTP with non-blocking sockets (LuaSocket): one request at a time, a few socket steps
-- per frame, never waiting. Slow answers come back as {"state": "loading"}; they are asked again until ready.
-- Without the helper everything here simply reports 'off' and BusQuest uses the game's own data instead.
-- Loaded as extension 'busQuest_helper'.

local M = {}

M.ADDON_ID = 'busquest-helper'
M.HOST, M.DEFAULT_PORT = '127.0.0.1', 47830
M.RETRY_S = 30        -- helper not answering: look again after this long
M.POLL_S = 1.5        -- a 'loading' answer: ask again after this long
M.GIVE_UP_S = 150     -- a job still loading after this long: report it as failed
M.TIMEOUT_S = 30      -- one HTTP request (counted in capped frame time: a long loading frame does not use it up)
M.MAX_DT = 0.1        -- the clock moves at most this much per frame (BeamNG.Earth can freeze a frame for seconds while loading)
M.RETRIES = 3         -- a request that failed on the connection (not the helper's answer) is tried again this often
M.STEPS = 6           -- socket steps per frame
M.MAX_BYTES = 6 * 1024 * 1024

local socket
local st = { state = 'unknown', msg = nil, version = nil, features = {} }
local req            -- running request: { sock, phase, out, sent, buf, t0, job }
local queue = {}     -- jobs waiting: { key, path, cb, t0, nextAt }
local byKey = {}
local clock = 0
local nextPing = 0

-- ---------------------------------------------------------------- JSON (the game's jsonDecode, else a small decoder)
local function decodeJson(s)
  local jd = rawget(_G, 'jsonDecode')
  if jd then local ok, v = pcall(jd, s) if ok then return v end return nil end
  local pos = 1
  local function ws() pos = s:find('[^ \t\r\n]', pos) or #s + 1 end
  local val
  local function str()
    local out, i = {}, pos + 1
    while true do
      local c = s:sub(i, i)
      if c == '"' then pos = i + 1 return table.concat(out) end
      if c == '' then error('json') end
      if c == '\\' then
        local e = s:sub(i + 1, i + 1)
        local map = { b = '\b', f = '\f', n = '\n', r = '\r', t = '\t', ['"'] = '"', ['\\'] = '\\', ['/'] = '/' }
        if e == 'u' then
          local cp = tonumber(s:sub(i + 2, i + 5), 16) i = i + 6
          if cp >= 0xD800 and cp <= 0xDBFF and s:sub(i, i + 1) == '\\u' then
            local lo = tonumber(s:sub(i + 2, i + 5), 16) cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00) i = i + 6
          end
          if cp < 0x80 then out[#out + 1] = string.char(cp)
          elseif cp < 0x800 then out[#out + 1] = string.char(0xC0 + math.floor(cp / 64), 0x80 + cp % 64)
          elseif cp < 0x10000 then out[#out + 1] = string.char(0xE0 + math.floor(cp / 4096), 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64)
          else out[#out + 1] = string.char(0xF0 + math.floor(cp / 262144), 0x80 + math.floor(cp / 4096) % 64, 0x80 + math.floor(cp / 64) % 64, 0x80 + cp % 64) end
        else out[#out + 1] = map[e] or e i = i + 2 end
      else out[#out + 1] = c i = i + 1 end
    end
  end
  val = function()
    ws()
    local c = s:sub(pos, pos)
    if c == '{' then
      local t = {} pos = pos + 1 ws()
      if s:sub(pos, pos) == '}' then pos = pos + 1 return t end
      while true do
        ws() local k = str() ws() pos = pos + 1 t[k] = val() ws()
        local d = s:sub(pos, pos) pos = pos + 1
        if d == '}' then return t end
      end
    elseif c == '[' then
      local t = {} pos = pos + 1 ws()
      if s:sub(pos, pos) == ']' then pos = pos + 1 return t end
      while true do
        t[#t + 1] = val() ws()
        local d = s:sub(pos, pos) pos = pos + 1
        if d == ']' then return t end
      end
    elseif c == '"' then return str()
    elseif s:sub(pos, pos + 3) == 'true' then pos = pos + 4 return true
    elseif s:sub(pos, pos + 4) == 'false' then pos = pos + 5 return false
    elseif s:sub(pos, pos + 3) == 'null' then pos = pos + 4 return nil
    else
      local num = s:match('^-?%d+%.?%d*[eE]?[-+]?%d*', pos)
      if not num or num == '' then error('json') end
      pos = pos + #num
      return tonumber(num)
    end
  end
  local ok, v = pcall(val)
  return ok and v or nil
end
M._decode = decodeJson

-- ---------------------------------------------------------------- port (BeamNG.Earth's add-on options, else default)
function M.port()
  local a = rawget(_G, 'beamngEarth_api')
  if a and type(a.has) == 'function' and type(a.addonOptions) == 'function' then
    local okH, has = pcall(a.has, 'options')
    if okH and has then
      local okO, opts = pcall(a.addonOptions, M.ADDON_ID)
      local p = okO and type(opts) == 'table' and tonumber(opts.port)
      if p and p >= 1024 and p <= 65535 then return math.floor(p) end
    end
  end
  return M.DEFAULT_PORT
end

function M.status() return st end
function M.available() return st.state == 'ready' end

-- ---------------------------------------------------------------- the socket work
local function closeReq()
  if req and req.sock then pcall(function() req.sock:close() end) end
  req = nil
end

local function finishJob(job, data, err)
  byKey[job.key] = nil
  if job.cb then pcall(job.cb, data, err) end
end

local function startReq(job)
  socket = socket or rawget(_G, 'socket')
  if not socket then
    local ok, s = pcall(require, 'socket')
    if not ok then st.state, st.msg = 'off', 'LuaSocket unavailable' return false end
    socket = s
  end
  local s = socket.tcp()
  if not s then return false end
  s:settimeout(0)
  local ok, err = s:connect(M.HOST, M.port())
  if not ok and err ~= 'timeout' and err ~= 'Operation already in progress' then
    pcall(function() s:close() end)
    return false, err
  end
  job.reqPath = job.path
  req = { sock = s, phase = ok and 'send' or 'connect', out = 'GET ' .. job.path .. ' HTTP/1.0\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n',
    sent = 0, buf = {}, size = 0, t0 = clock, job = job }
  return true
end

local function parseHttp(raw)
  local head, body = raw:match('^(.-)\r\n\r\n(.*)$')
  if not head then return nil, 'bad answer' end
  local code = tonumber(head:match('^HTTP/%d%.%d (%d+)'))
  local data = decodeJson(body)
  if not data then return nil, 'bad JSON' end
  if code ~= 200 then return nil, data.error or ('HTTP ' .. tostring(code)) end
  return data
end

-- one socket step of the running request; returns true when it ended
local function stepReq()
  local r = req
  if clock - r.t0 > M.TIMEOUT_S then closeReq() return true, nil, 'timeout' end
  if r.phase == 'connect' then
    local _, w = socket.select(nil, { r.sock }, 0)
    if w and #w > 0 then
      local okC, errC = r.sock:connect(M.HOST, M.port()) -- "already connected" = done; else the reason it failed
      if okC or errC == 'already connected' then r.phase = 'send' else closeReq() return true, nil, errC or 'connect failed' end
    end
    return false
  elseif r.phase == 'send' then
    local last, err, partial = r.sock:send(r.out, r.sent + 1)
    if err == 'Socket is not connected' then return false end -- still connecting (Windows): try again next step
    local n = last or partial or r.sent
    if err and err ~= 'timeout' then closeReq() return true, nil, err end
    r.sent = n
    if r.sent >= #r.out then r.phase = 'recv' end
    return false
  else -- recv
    local data, err, partial = r.sock:receive(65536)
    local chunk = data or partial
    if chunk and #chunk > 0 then
      r.buf[#r.buf + 1] = chunk
      r.size = r.size + #chunk
      if r.size > M.MAX_BYTES then closeReq() return true, nil, 'answer too big' end
    end
    if err == 'closed' then
      local raw = table.concat(r.buf)
      closeReq()
      local obj, perr = parseHttp(raw)
      return true, obj, perr
    elseif err and err ~= 'timeout' then
      closeReq() return true, nil, err
    end
    return false
  end
end

-- ---------------------------------------------------------------- jobs
-- get(key, path, cb): cb(data, err) once — data is the helper's JSON; a 'loading' answer is asked again by itself.
-- A second get with the same key replaces the callback (only the newest asker hears the answer).
function M.get(key, path, cb)
  local old = byKey[key]
  if old then
    if old.path ~= path then old.t0 = clock end
    old.cb, old.path = cb, path
    return
  end
  local job = { key = key, path = path, cb = cb, t0 = clock, nextAt = clock }
  byKey[key] = job
  table.insert(queue, job)
end

function M.cancel(key)
  local job = byKey[key]
  if job then job.cb = nil end
end

local function ping()
  M.get('__info', '/v1/info', function(data, err)
    if data and data.app == 'busquest-helper' then
      st.state, st.msg, st.version, st.features = 'ready', nil, data.version, data.features or {}
    else
      st.state, st.msg = 'off', err or 'not running'
    end
    nextPing = clock + (st.state == 'ready' and 60 or M.RETRY_S)
  end)
end

function M.update(dt)
  clock = clock + math.min(M.MAX_DT, math.max(0, dt or 0))
  if clock >= nextPing and not byKey.__info then nextPing = clock + 5 ping() end
  for _ = 1, M.STEPS do
    if req then
      local j = req.job -- captured first: the request is closed when it ends
      local done, data, err = stepReq()
      if done then
        if j.path ~= j.reqPath and j.cb then -- asked again with a new path while this one ran: ask the new one
          j.nextAt, j.t0 = clock, clock
          table.insert(queue, j)
        elseif data and data.state == 'loading' and clock - j.t0 < M.GIVE_UP_S then
          j.nextAt = clock + M.POLL_S
          table.insert(queue, j)
        elseif data and data.state == 'loading' then
          finishJob(j, nil, 'still loading after ' .. M.GIVE_UP_S .. ' s')
        elseif not data and j.key ~= '__info' and (j.tries or 0) < M.RETRIES then
          -- connection trouble (timeout, reset): ask again shortly; the helper keeps its work, so nothing is lost
          j.tries = (j.tries or 0) + 1
          j.nextAt = clock + 1
          table.insert(queue, j)
          nextPing = clock -- and check that the helper is still there
        else
          finishJob(j, data, err)
        end
      end
    else
      -- the next job that is due
      local idx
      for i, job in ipairs(queue) do if job.nextAt <= clock and (job.key == '__info' or st.state == 'ready') then idx = i break end end
      if not idx then
        -- helper off: jobs other than the ping fail at once (callers fall back to the game's own data)
        for i = #queue, 1, -1 do
          local job = queue[i]
          if job.key ~= '__info' and st.state == 'off' then table.remove(queue, i) finishJob(job, nil, 'BusQuest helper not running') end
        end
        break
      end
      local job = table.remove(queue, idx)
      local ok, err = startReq(job)
      if not ok then
        if job.key == '__info' then finishJob(job, nil, err or 'not running')
        else st.state = 'off' finishJob(job, nil, err or 'BusQuest helper not running') end
        break
      end
    end
  end
end

function M.onUpdate(dtReal) local ok, err = pcall(M.update, dtReal) if not ok and log then log('E', 'busQuest.helper', tostring(err)) end end

function M._reset() closeReq() queue, byKey, clock, nextPing = {}, {}, 0, 0 st = { state = 'unknown', features = {} } end

return M
