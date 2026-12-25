-- vimdojo: learn vim inside real nvim. Started by ./vimdojo, not directly.
-- Left pane: your buffer. Right pane: the goal. Top: the lesson and your key count.
local api = vim.api
local dir = os.getenv('DOJO_DIR') or '.'
local mode = os.getenv('DOJO_MODE') or 'lessons'
local statedir = (os.getenv('XDG_STATE_HOME') or (os.getenv('HOME') .. '/.local/state'))
local logfile = statedir .. '/vimdojo.log'
local ns = api.nvim_create_namespace('dojo')
math.randomseed(os.time())

local function tc(s) return api.nvim_replace_termcodes(s, true, false, true) end
local function par(keys) return #tc(keys) end -- one byte per key for the keys we use

local function same(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do
    if a[i]:gsub('%s+$', '') ~= b[i]:gsub('%s+$', '') then return false end
  end
  return true
end

-- is the task finished, with the buffer holding lines and the cursor at c ({row, 0-based col})?
local function solved(t, lines, c)
  if t.target then return c[1] == t.target[1] and c[2] == t.target[2] end
  return same(lines, t.goal)
end

-- lessons.txt: "= id | Title", tip lines, key: value fields, then "--- start" / "--- goal" blocks.
local function load_lessons()
  local L, cur, sec = {}, nil, nil
  for line in io.lines(dir .. '/lessons.txt') do
    local id, title = line:match('^= (%S+) | (.+)$')
    if id then
      cur, sec = { kind = 'lesson', id = id, title = title, tip = {}, start = {} }, nil
      L[#L + 1] = cur
    elseif cur then
      local s = line:match('^%-%-%- (%a+)$')
      local k, v = line:match('^(%a+): (.*)$')
      if s then
        sec = s
        cur[s] = cur[s] or {}
      elseif sec then
        table.insert(cur[sec], line)
      elseif k == 'target' or k == 'cursor' then
        local r, c = v:match('(%d+) (%d+)')
        cur[k] = { tonumber(r), tonumber(c) - 1 }
      elseif k == 'keys' or k == 'setup' then
        cur[k] = v
      elseif line ~= '' then
        table.insert(cur.tip, line)
      end
    end
  end
  for _, l in ipairs(L) do
    for _, s in ipairs({ l.start, l.goal or {} }) do
      while s[#s] == '' do s[#s] = nil end
    end
    l.par = par(l.keys)
  end
  return L
end
local LESSONS = load_lessons()

---------------------------------------------------------------- drills
local SNIPPETS = {
  {
    'def load_config(path):',
    '    with open(path) as f:',
    '        data = json.load(f)',
    '    if "name" not in data:',
    '        raise ValueError("missing name")',
    '    return data',
  },
  {
    'class Player:',
    '    def __init__(self, name, speed):',
    '        self.name = name',
    '        self.speed = speed',
    '        self.score = 0',
    '',
    '    def move(self, dx, dy):',
    '        self.x += dx * self.speed',
  },
  {
    'for user in users:',
    '    if user.active and user.age > 18:',
    '        send_email(user.email, "welcome")',
    '    else:',
    '        skipped.append(user)',
    'print("sent", len(users) - len(skipped))',
  },
  {
    'import os',
    'import sys',
    '',
    'def main():',
    '    args = sys.argv[1:]',
    '    target = os.path.join("build", args[0])',
    '    print("writing to", target)',
    '    return 0',
  },
  {
    'const total = items.reduce((sum, item) => sum + item.price, 0);',
    'const tax = total * 0.08;',
    'console.log("total:", total + tax);',
    'if (total > 100) {',
    '  applyDiscount(cart, "SAVE10");',
    '}',
  },
  {
    'async function fetchUser(id) {',
    '  const res = await fetch(`/api/users/${id}`);',
    '  if (!res.ok) {',
    '    throw new Error("not found");',
    '  }',
    '  return res.json();',
    '}',
  },
}
local NAMES = { 'amount', 'value', 'count', 'result', 'entry', 'item_id', 'record' }
local TAGS = { '# checked', '# TODO', '// fixme' }
local JUNK = { 'print("debug")', 'breakpoint()', '# old code', 'x = 0  # temp' }

local function pick(t) return t[math.random(#t)] end
local function copy(t) return { unpack(t) } end
local function indent(s) return s:match('^%s*') end
-- keys to go from line 1 down to line k
local function down(k)
  if k == 1 then return '' end
  return k == 2 and 'j' or (k - 1) .. 'j'
end
-- keys to go from column 0 to col with f{char} ;;;
local function across(line, col)
  if col == 0 then return '' end
  local c, n = line:sub(col + 1, col + 1), 0
  for i = 2, col do
    if line:sub(i, i) == c then n = n + 1 end
  end
  return 'f' .. (c == '<' and '<lt>' or c) .. (';'):rep(n)
end
local function nonblank(lines)
  local r = {}
  for i, l in ipairs(lines) do
    if l:find('%S') then r[#r + 1] = i end
  end
  return r
end
-- a random word (3+ chars, starts at a word boundary): line index, 0-based col, word
local function word(lines)
  local all = {}
  for i, l in ipairs(lines) do
    for s, w in l:gmatch('()([%a_][%w_]*)') do
      if #w >= 3 and not l:sub(s - 1, s - 1):match('[%w_]') then all[#all + 1] = { i, s - 1, w } end
    end
  end
  local p = pick(all)
  return p[1], p[2], p[3]
end
local function upto(l, col) return l:sub(1, col) end
local function from(l, col) return l:sub(col + 1) end

-- each make(lines) edits a copy of a snippet and returns instruction, start, goal, keys
-- needs = the lesson id that unlocks it. target drills return a {row, col} instead of goal.
local DRILLS = {
  { id = 'jump', needs = 'find', make = function(s)
    local k, c, w = word(s)
    return ('Land on "%s", line %d.'):format(w, k), s, { k, c }, down(k) .. across(s[k], c)
  end },
  { id = 'x', needs = 'x', make = function(s)
    local k, c, w = word(s)
    c = c + math.random(#w - 1)
    local st = copy(s)
    st[k] = upto(s[k], c + 1) .. from(s[k], c)
    return ('Line %d has a doubled letter. Delete it with x.'):format(k), st, s, down(k) .. across(st[k], c) .. 'x'
  end },
  { id = 'r', needs = 'replace', make = function(s)
    local k, c, w = word(s)
    c = c + math.random(#w - 1)
    local orig = s[k]:sub(c + 1, c + 1)
    if not orig:match('%a') then return end
    local bad = orig == 'q' and 'z' or 'q'
    local st = copy(s)
    st[k] = upto(s[k], c) .. bad .. from(s[k], c + 1)
    return ('Line %d has a typo (%s). Fix it with r.'):format(k, bad), st, s, down(k) .. across(st[k], c) .. 'r' .. orig
  end },
  { id = 'A', needs = 'IA', make = function(s)
    local k, t = pick(nonblank(s)), pick(TAGS)
    local g = copy(s)
    g[k] = s[k] .. '  ' .. t
    return ('Append "  %s" to line %d.'):format(t, k), s, g, down(k) .. 'A  ' .. t .. '<Esc>'
  end },
  { id = 'o', needs = 'o', make = function(s)
    local k = pick(nonblank(s))
    local g = copy(s)
    table.insert(g, k + 1, indent(s[k]) .. 'log(x)')
    return ('Open a new line below line %d with log(x).'):format(k), s, g, down(k) .. 'olog(x)<Esc>'
  end },
  { id = 'dd', needs = 'dd', make = function(s)
    local k = math.random(2, #s)
    local st = copy(s)
    table.insert(st, k, indent(s[k - 1]) .. pick(JUNK))
    return ('Delete line %d.'):format(k), st, s, down(k) .. 'dd'
  end },
  { id = 'dw', needs = 'dw', make = function(s)
    local k, c, w = word(s)
    local g = copy(s)
    g[k] = upto(s[k], c) .. from(s[k], c + #w):gsub('^%s+', '')
    return ('Delete the word "%s" on line %d.'):format(w, k), s, g, down(k) .. across(s[k], c) .. 'dw'
  end },
  { id = 'cw', needs = 'cw', make = function(s)
    local k, c, w = word(s)
    local n = pick(NAMES)
    if n == w then return end
    local g = copy(s)
    g[k] = upto(s[k], c) .. n .. from(s[k], c + #w)
    return ('Rename "%s" to "%s" on line %d.'):format(w, n, k), s, g, down(k) .. across(s[k], c) .. 'cw' .. n .. '<Esc>'
  end },
  { id = 'di(', needs = 'textobj', make = function(s)
    local cands = {}
    for i, l in ipairs(s) do
      local a, b = l:find('%b()')
      if a and b > a + 1 then cands[#cands + 1] = { i, a, b } end
    end
    if #cands == 0 then return end
    local k, a, b = unpack(pick(cands))
    local g = copy(s)
    g[k] = upto(s[k], a) .. from(s[k], b - 1)
    return ('Empty the first (...) on line %d.'):format(k), s, g, down(k) .. across(s[k], a - 1) .. 'di('
  end },
  { id = 'ci"', needs = 'textobj', make = function(s)
    local cands = {}
    for i, l in ipairs(s) do
      if l:find('"[^"]*"') then cands[#cands + 1] = i end
    end
    if #cands == 0 then return end
    local k, n = pick(cands), pick(NAMES)
    local g = copy(s)
    g[k] = s[k]:gsub('"[^"]*"', '"' .. n .. '"', 1)
    return ('Change the first string on line %d to "%s".'):format(k, n), s, g, down(k) .. 'ci"' .. n .. '<Esc>'
  end },
  { id = 'yyp', needs = 'yank', make = function(s)
    local k = pick(nonblank(s))
    local g = copy(s)
    table.insert(g, k, s[k])
    return ('Duplicate line %d.'):format(k), s, g, down(k) .. 'yyp'
  end },
  { id = 'ddp', needs = 'swap', make = function(s)
    local k = math.random(#s - 1)
    if s[k] == s[k + 1] then return end
    local st = copy(s)
    st[k], st[k + 1] = s[k + 1], s[k]
    return ('Lines %d and %d are in the wrong order. Swap them.'):format(k, k + 1), st, s, down(k) .. 'ddp'
  end },
  { id = '>>', needs = 'visual', make = function(s)
    local k = pick(nonblank(s))
    local g = copy(s)
    g[k] = '    ' .. s[k]
    return ('Indent line %d one level (>>).'):format(k), s, g, down(k) .. '>>'
  end },
  { id = 'gU', needs = 'case', make = function(s)
    local k, c, w = word(s)
    local g = copy(s)
    g[k] = upto(s[k], c) .. w:upper() .. from(s[k], c + #w)
    return ('Make "%s" on line %d UPPERCASE.'):format(w, k), s, g, down(k) .. across(s[k], c) .. 'gUiw'
  end },
  { id = 'J', needs = 'join', make = function(s)
    local cands = {}
    for i, l in ipairs(s) do
      local ind = #indent(l)
      for p in l:gmatch('() ') do
        if p - 1 > ind and l:sub(p - 1, p - 1) ~= ' ' and l:sub(p + 1, p + 1):match('[%w_"]') then
          cands[#cands + 1] = { i, p }
        end
      end
    end
    local k, p = unpack(pick(cands))
    local st = copy(s)
    st[k] = s[k]:sub(1, p - 1)
    table.insert(st, k + 1, indent(s[k]) .. '    ' .. s[k]:sub(p + 1))
    return ('Line %d was split in two. Join it back.'):format(k), st, s, down(k) .. 'J'
  end },
}

local function make_drill(d)
  for _ = 1, 50 do
    local ok, instr, start, goal, keys = pcall(d.make, copy(pick(SNIPPETS)))
    if ok and instr then
      local t = { kind = 'drill', id = d.id, title = d.id, tip = { instr }, start = start, keys = keys, par = par(keys) }
      if type(goal[1]) == 'number' then t.target = goal else t.goal = goal end
      -- not a drill if there is nothing to do, like a jump to where the cursor starts
      if not solved(t, start, { 1, 0 }) then return t end
    end
  end
end

---------------------------------------------------------------- progress log
-- one line per finished task: time kind id keys=N par=N secs=N hint=0|1
local function progress(path)
  local passed, best, ratios = {}, {}, {}
  local f = io.open(path or logfile)
  if not f then return passed, best, ratios end
  for l in f:lines() do
    local kind, id, k, p = l:match('^%S+ (%a+) (%S+) keys=(%d+) par=(%d+)')
    if kind == 'lesson' then
      passed[id] = true
      best[id] = math.min(best[id] or 1e9, tonumber(k))
    elseif kind == 'drill' and tonumber(p) > 0 then -- v0.1.2 and older could log par=0
      ratios[id] = ratios[id] or {}
      table.insert(ratios[id], tonumber(k) / tonumber(p))
    end
  end
  f:close()
  return passed, best, ratios
end

-- drills you are slow at come up more often
local function weight(r)
  if not r then return 3 end
  local sum, n = 0, 0
  for i = math.max(1, #r - 4), #r do
    sum, n = sum + r[i], n + 1
  end
  local avg = sum / n
  return math.max(0.5, math.min(6, avg * avg))
end

---------------------------------------------------------------- test mode
local function set_options()
  local o = vim.o
  o.shiftwidth, o.expandtab, o.autoindent = 4, true, true
  o.mouse, o.showcmd, o.ruler, o.laststatus = '', true, true, 0
  o.diffopt = 'internal,filler,context:9999'
  o.shortmess = o.shortmess .. 'I'
  -- not every terminal has 24-bit color (macOS Terminal); without it the cterm colors below apply
  if (vim.env.COLORTERM or ''):match('truecolor') or vim.env.COLORTERM == '24bit' then o.termguicolors = true end
end

local function run_test(t)
  local b = api.nvim_create_buf(false, true)
  api.nvim_set_current_buf(b)
  api.nvim_buf_set_lines(b, 0, -1, false, t.start)
  api.nvim_win_set_cursor(0, t.cursor and { t.cursor[1], t.cursor[2] } or { 1, 0 })
  if t.setup then api.nvim_feedkeys(tc(t.setup), 'xt', false) end
  local early = solved(t, api.nvim_buf_get_lines(b, 0, -1, false), api.nvim_win_get_cursor(0))
  api.nvim_feedkeys(tc(t.keys), 'xt', false)
  local lines, c = api.nvim_buf_get_lines(b, 0, -1, false), api.nvim_win_get_cursor(0)
  api.nvim_buf_delete(b, { force = true })
  if early then return 'already solved at the start' end
  if solved(t, lines, c) then return end
  if t.target then return ('cursor ended at %d %d'):format(c[1], c[2] + 1) end
  return 'got:\n    ' .. table.concat(lines, '\n    ')
end

-- a log that holds a par=0 line, as v0.1.2 and older could write, must not break the drill picker or stats
local function test_old_log()
  local tmp = vim.fn.tempname()
  vim.fn.mkdir(tmp, 'p')
  local log = tmp .. '/vimdojo.log'
  vim.fn.writefile({
    '2026-01-01T00:00:00 drill jump keys=0 par=0 secs=0 hint=0',
    '2026-01-01T00:00:00 drill x keys=0 par=0 secs=0 hint=0',
    '2026-01-01T00:00:00 drill x keys=6 par=3 secs=1 hint=0',
  }, log)
  local _, _, ratios = progress(log)
  local jump, x = weight(ratios.jump), weight(ratios.x)
  if jump ~= 3 or x ~= 4 then return ('drill weights: jump %s, x %s'):format(jump, x) end
  local out = vim.fn.system({ 'env', 'XDG_STATE_HOME=' .. tmp, 'sh', dir .. '/vimdojo', 'stats' })
  if out ~= ('%-14s %4d done  %5.2fx par\n'):format('drill x', 1, 2) then return 'stats printed:\n' .. out end
end

-- play the real game in an 80x24 terminal, the way someone new to vim would
local function test_play()
  local tmp = vim.fn.tempname()
  vim.fn.mkdir(tmp, 'p')
  vim.o.columns, vim.o.lines = 100, 40
  local job, buf, steps
  local function screen()
    return table.concat(api.nvim_buf_get_lines(buf, -25, -1, false), '\n')
  end
  local function run(...)
    buf = api.nvim_create_buf(false, true)
    api.nvim_open_win(buf, true, { relative = 'editor', width = 80, height = 24, row = 0, col = 0 })
    job = vim.fn.termopen({ 'env', 'XDG_STATE_HOME=' .. tmp, 'TERM=xterm-256color', 'sh', dir .. '/vimdojo', ... })
  end
  -- send keys, then wait until every text shows; the game must never stop at an error or a prompt
  local function play(keys, ...)
    vim.fn.chansend(job, keys)
    local want = { ... }
    local missing
    vim.wait(5000, function()
      missing = nil
      for _, w in ipairs(want) do
        if not screen():find(w, 1, true) then missing = w end
      end
      return not missing
    end, 20)
    local bad = screen():match('Press ENTER') or screen():match('dojo%.lua:%d+')
    if missing or bad then
      error(('step %d: %s\n%s'):format(steps, missing and 'no "' .. missing .. '"' or 'shows ' .. bad, screen()), 0)
    end
    steps = steps + 1
  end
  local function quit()
    vim.fn.chansend(job, ':q\r')
    if vim.fn.jobwait({ job }, 5000)[1] ~= 0 then error('step ' .. steps .. ': :q did not quit\n' .. screen(), 0) end
  end
  local ok, err = pcall(function()
    steps = 1
    run()
    play('', 'Lesson 1 of', 'YOUR BUFFER', 'Made a mistake? :R')
    play('\27[C', 'Arrows are off')
    play('i', 'only moves the cursor')
    play('dw', 'only moves the cursor')
    if screen():find('E21') then error('raw E21 message\n' .. screen(), 0) end
    play(':R\r', 'nothing yet')
    play('l', 'Done!')
    play(':D\r', 'Drills start after lesson 17')
    play('\r', 'Lesson 2 of') -- still in the lessons
    play(':L 10\r', 'Lesson 10 of', 'Made a mistake? press u')
    play(':H\r', 'Answer: llibig Space Esc')
    play(':R\ri', 'MODE: INSERT', 'Made a mistake? Press Esc, then u')
    play('\127', '(Backspace)')
    play('\27:R\r', 'nothing yet', 'Made a mistake? press u')
    play('llibig \27', 'Done! 8 keys. That is par.')
    vim.fn.chansend(job, 'q:') -- a slip for :q
    vim.wait(300)
    play('', 'Done! 8 keys')
    quit()
    run('drill')
    play('', 'Lesson 2 of', 'Drills start after lesson 17')
    quit()
    local log = {}
    for i = 1, #LESSONS - 1 do log[i] = ('2026-01-01T00:00:00 lesson %s keys=1 par=1 secs=0 hint=0'):format(LESSONS[i].id) end
    vim.fn.writefile(log, tmp .. '/vimdojo.log')
    run()
    play('', ('Lesson %d of'):format(#LESSONS))
    play('J', 'Done!')
    play('\r', 'Drill: ', 'All lessons done')
    play(':L 34\r', 'Lesson 34 of')
    play('wgUiw', 'U = uppercase', 'w (the word)', 'Done!') -- not U = undo line, w = next word
    play(':L 18\r', 'Lesson 18 of')
    play('Ggg0', 'g = first line', '0 = line')
    play(':L 27\r', 'Lesson 27 of')
    play('do', 'MODE: NORMAL', 'Keys used: 2') -- diff mode would copy the goal
    if vim.fn.has('nvim-0.10') == 1 then -- keys that arrive together all count
      play(':L 8\r', 'Lesson 8 of')
      play('lllxx', 'Done! 5 keys')
    end
    quit()
  end)
  vim.fn.jobstop(job)
  return not ok and err or nil
end

local function test()
  set_options()
  local fails, n = 0, 0
  local function report(name, err)
    n = n + 1
    if err then
      fails = fails + 1
      io.stdout:write(('FAIL %s  %s\n'):format(name, err))
    end
  end
  local function check(name, t)
    local err = run_test(t)
    report(name, err and ('keys=%s  %s'):format(t.keys, err))
  end
  for i, l in ipairs(LESSONS) do check(('lesson %d %s'):format(i, l.id), l) end
  for _, d in ipairs(DRILLS) do
    for _ = 1, 40 do check('drill ' .. d.id, make_drill(d)) end
    -- some kinds rarely come out already solved, so look at many more without replaying them
    local early = 0
    for _ = 1, 3000 do
      local t = make_drill(d)
      if solved(t, t.start, { 1, 0 }) then early = early + 1 end
    end
    report('drill ' .. d.id, early > 0 and early .. ' of 3000 already solved at the start')
  end
  report('old log', test_old_log())
  report('play', test_play())
  io.stdout:write(('\n%d/%d passed (%d lessons, %d kinds of drill)\n'):format(n - fails, n, #LESSONS, #DRILLS))
  vim.cmd(fails > 0 and 'cquit' or 'qa!')
end

---------------------------------------------------------------- the dojo
-- what each key you press means, shown live under the lesson
local MEANS = {
  h = 'left', j = 'down', k = 'up', l = 'right', w = 'next word', b = 'back a word', e = 'end of word',
  W = 'next WORD', B = 'back a WORD', ['0'] = 'line start', ['^'] = 'first letter', ['$'] = 'line end',
  G = 'last line', g = '(g + next key)', x = 'delete letter', r = 'replace with next key', i = 'start typing (before cursor)',
  a = 'start typing (after cursor)', I = 'type at line start', A = 'type at line end', o = 'new line below', O = 'new line above',
  u = 'undo', ['\18'] = 'redo', d = 'delete... what?', c = 'change... what?', y = 'copy... what?',
  p = 'paste after', P = 'paste before', v = 'select', V = 'select lines', ['>'] = 'indent', ['<'] = 'unindent',
  J = 'join lines', ['.'] = 'repeat last change', ['/'] = 'search', n = 'next match', N = 'previous match',
  f = 'find letter...', t = 'till letter...', F = 'find back...', T = 'till back...', [';'] = 'find again',
  [','] = 'find again backwards', ['~'] = 'flip case', U = 'undo line', s = 'replace letter, type',
  S = 'replace line, type', C = 'change to line end', D = 'delete to line end', ['*'] = 'search this word',
  ['%'] = 'matching bracket', ['\27'] = 'Esc: back to NORMAL', ['\r'] = 'Enter',
}
-- after g the next key means something else
local AFTER_G = { g = 'first line', U = 'uppercase... what?', u = 'lowercase... what?', ['~'] = 'flip case... what?' }
-- the second result is true when k only completes the key before it, so it says nothing about the next one
local function meaning(k, m, prev)
  local key = ({ ['\27'] = 'Esc', ['\128kb'] = 'Backspace', ['\r'] = 'Enter', [' '] = 'Space', ['\18'] = 'Ctrl-r' })[k]
    or (k:byte() and k:byte() < 32 and '^' .. string.char(k:byte() + 64)) or (k:find('^\128') and '<key>') or k
  if m:sub(1, 1) == 'i' or m:sub(1, 1) == 'R' or (m:sub(1, 1) == 'c' and k ~= '\27') then
    return k == '\27' and 'Esc (back to NORMAL)' or key == 'Space' and '(space)'
      or key == 'Backspace' and '(Backspace)' or ('"' .. key .. '"'), true
  end
  if prev:match('^[fFtTr]$') and m:sub(1, 2) ~= 'no' or prev:match('^[fFtT]$') then
    return key .. ' (that letter)', true
  end
  if prev == 'g' then return key .. (AFTER_G[k] and ' = ' .. AFTER_G[k] or ''), not k:match('^[Uu~]$') end
  if m:sub(1, 2) == 'no' or prev:match('^[dcy]$') then
    if prev == 'i' or prev == 'a' then return key .. (k == 'w' and ' (the word)' or ''), true end
    if k == prev then return key .. ' (the whole line)' end
    if k == 'i' then return 'i (inside...)' end
    if k == 'a' then return 'a (around...)' end
  end
  if k:match('^%d$') and (k ~= '0' or prev:match('^%d$')) then return key .. ' (count: do it ' .. k .. ' times)' end
  return key .. (MEANS[k] and (' = ' .. MEANS[k]) or '')
end

local W, B = {}, {}
local S = { keys = 0 }

local function put(b, lines)
  vim.bo[b].modifiable = true
  api.nvim_buf_set_lines(b, 0, -1, false, lines)
  vim.bo[b].modifiable = false
end

-- say it at the bottom, after any redraw a new task causes; over about 50 letters stops the game at a prompt
local function say(msg, hl)
  vim.schedule(function() api.nvim_echo({ { msg, hl or 'WarningMsg' } }, false, {}) end)
end

-- keys as a person would say them: ihi<Esc> -> ihi Esc
local function pretty(keys)
  return (keys:gsub(' <Esc>', ' Space Esc '):gsub('<Esc>', ' Esc '):gsub('<CR>', ' Enter '):gsub('<lt>', '<'):gsub('%s+$', ''))
end

local MODES = {
  n = 'NORMAL    keys are commands (they move and edit)',
  i = 'INSERT    keys type text. Press Esc when you are done typing',
  v = 'VISUAL    selecting. Press an action (d, y, >) or Esc to cancel',
  o = 'WAITING   that key needs a target: w (word), $ (to line end), the same key again (line)',
  c = 'COMMAND   typing a : command. Enter runs it, Esc cancels',
  R = 'REPLACE   typing over text. Esc to stop',
}
local function mode_line()
  local m = api.nvim_get_mode().mode
  local key = m:sub(1, 2) == 'no' and 'o' or (m:match('^[vV\22]') and 'v') or m:sub(1, 1)
  return 'MODE: ' .. (MODES[key] or m)
end

-- rows the panel needs once long lines wrap
local function tip_rows(lines)
  if api.nvim_win_text_height then return api.nvim_win_text_height(W.tip, {}).all end
  local n, width = 0, api.nvim_win_get_width(W.tip) - 10 -- nvim 0.9: guess high, lines break at words
  for _, l in ipairs(lines) do n = n + math.max(1, math.ceil(vim.fn.strdisplaywidth(l) / width)) end
  return n
end

local function render()
  local t = S.task
  local head = t.kind == 'lesson' and ('Lesson %d of %d:  %s'):format(S.li, #LESSONS, t.title)
    or ('Drill: %s'):format(t.title)
  local lines = { head, '' }
  for _, l in ipairs(t.tip) do lines[#lines + 1] = l end
  lines[#lines + 1] = ''
  lines[#lines + 1] = mode_line()
  lines[#lines + 1] = 'You typed: ' .. (#S.said > 0 and table.concat(S.said, '  |  ') or '(nothing yet)')
  local status = #lines + 1
  if S.done then
    lines[status] = S.result
  else
    if S.keys >= 2 * t.par + 2 then S.hinted = true end -- stuck: just show the answer
    -- u only helps where the text can change, and while typing it is just a letter, like :q and :R
    local typing = api.nvim_get_mode().mode:match('^[iR]')
    local undo = typing and 'Press Esc, then u' or 'press u'
    lines[status] = S.hinted and ('Answer: %s      (%s:R and Enter to start over)'):format(pretty(t.keys), t.target and '' or undo .. ' to undo, or ')
      or ('Keys used: %d (par: %d)   Made a mistake? %s%s'):format(S.keys, t.par, t.target and ':R then Enter' or undo,
        typing and '' or '   Quit: :q then Enter')
  end
  lines[#lines + 1] = 'More: :H answer   :R start over   :S skip   :L list lessons   :D drills'
  put(B.tip, lines)
  api.nvim_buf_add_highlight(B.tip, ns, 'Title', 0, 0, -1)
  api.nvim_buf_add_highlight(B.tip, ns, 'DojoMode', #lines - 4, 0, -1)
  api.nvim_buf_add_highlight(B.tip, ns, S.done and 'DojoDone' or S.hinted and 'WarningMsg' or 'Normal', status - 1, 0, -1)
  api.nvim_buf_add_highlight(B.tip, ns, 'Comment', #lines - 1, 0, -1)
  S.rows = math.max(S.rows, tip_rows(lines)) -- only grows during a task, so your buffer does not jump around
  api.nvim_win_set_height(W.tip, S.rows)
end

local function load_task(t)
  S.task, S.done, S.hinted, S.counting, S.said, S.rows = t, false, false, false, {}, 0
  vim.cmd('diffoff!')
  local b = B.work
  vim.bo[b].modifiable = true
  local ul = vim.o.undolevels
  vim.o.undolevels = -1 -- the reset is not undoable
  api.nvim_buf_set_lines(b, 0, -1, false, t.start)
  vim.o.undolevels = ul
  vim.bo[b].modified = false
  api.nvim_buf_clear_namespace(b, ns, 0, -1)
  api.nvim_set_current_win(W.work)
  vim.cmd('stopinsert')
  api.nvim_win_set_cursor(W.work, t.cursor and { t.cursor[1], t.cursor[2] } or { 1, 0 })
  if t.target then
    vim.wo[W.goal].number = false
    put(B.goal, { 'Put the cursor on the', 'orange character.' })
    api.nvim_buf_set_extmark(b, ns, t.target[1] - 1, t.target[2],
      { end_col = t.target[2] + 1, hl_group = 'DojoTarget', priority = 200 })
    vim.bo[b].modifiable = false
  else
    vim.wo[W.goal].number = true
    put(B.goal, t.goal)
    for _, w in ipairs({ W.work, W.goal }) do
      api.nvim_win_call(w, function() vim.cmd('diffthis') end)
      vim.wo[w].foldenable = false
    end
  end
  if t.setup then api.nvim_feedkeys(tc(t.setup), 'xt', false) end
  S.keys, S.t0, S.counting = 0, vim.loop.hrtime(), true
  render()
end

local function finish()
  local t = S.task
  S.done = true
  local secs = math.floor((vim.loop.hrtime() - S.t0) / 1e9)
  vim.fn.mkdir(statedir, 'p')
  local f = io.open(logfile, 'a')
  f:write(('%s %s %s keys=%d par=%d secs=%d hint=%d\n'):format(os.date('%Y-%m-%dT%H:%M:%S'), t.kind, t.id,
    S.keys, t.par, secs, S.hinted and 1 or 0))
  f:close()
  local verdict = S.keys < t.par and 'Under par!' or S.keys == t.par and 'That is par.'
    or ('It can be done in %d: %s'):format(t.par, pretty(t.keys))
  S.result = ('Done! %d key%s. %s      Press Enter for the next one.'):format(S.keys, S.keys == 1 and '' or 's', verdict)
  render()
end

local function check()
  local t = S.task
  if S.done or not t then return end
  if not t.target then vim.cmd('diffupdate') end
  if solved(t, api.nvim_buf_get_lines(B.work, 0, -1, false), api.nvim_win_get_cursor(W.work)) then finish() end
end

local function goto_lesson(i)
  S.mode, S.li = 'lessons', i
  load_task(LESSONS[i])
end

local function new_drill()
  local passed, _, ratios = progress()
  local pool, total = {}, 0
  for _, d in ipairs(DRILLS) do
    if passed[d.needs] and (not S.filter or d.id == S.filter) then
      local w = weight(ratios[d.id])
      pool[#pool + 1], total = { d, w }, total + w
    end
  end
  if #pool == 0 then
    local first
    for i, l in ipairs(LESSONS) do
      for _, d in ipairs(DRILLS) do
        if d.needs == l.id and (not S.filter or d.id == S.filter) then first = first or i end
      end
    end
    say(first and ('%s start after lesson %d.'):format(S.filter and S.filter .. ' drills' or 'Drills', first) or 'There is no drill with that name.')
    S.filter = nil
    return
  end
  S.mode = 'drill'
  local r = math.random() * total
  for _, p in ipairs(pool) do
    r = r - p[2]
    if r <= 0 then return load_task(make_drill(p[1])) end
  end
  load_task(make_drill(pool[#pool][1]))
end

local function next_task()
  if S.mode == 'drill' then return new_drill() end
  if S.li < #LESSONS then return goto_lesson(S.li + 1) end
  new_drill()
  if S.mode == 'drill' then say('All lessons done. Drills from here on.', 'DojoDone') end
end

local function list()
  local passed, best = progress()
  local chunks = {}
  for i, l in ipairs(LESSONS) do
    local mark = best[l.id] and best[l.id] <= l.par and 'par ' or passed[l.id] and 'done' or '    '
    chunks[#chunks + 1] = { ('%2d  %s  %-8s %s\n'):format(i, mark, l.id, l.title), passed[l.id] and 'DojoDone' or 'Normal' }
  end
  chunks[#chunks + 1] = { ':L <number> opens a lesson.  Drills: :D, or :D <name> for one kind.' }
  api.nvim_echo(chunks, false, {})
end

local function start()
  set_options()
  api.nvim_set_hl(0, 'DojoTarget', { bg = '#ff8800', fg = '#000000', ctermbg = 208, ctermfg = 16, bold = true })
  api.nvim_set_hl(0, 'DojoMode', { fg = '#5fafff', ctermfg = 75, bold = true })
  api.nvim_set_hl(0, 'DojoDone', { fg = '#5fd75f', ctermfg = 77, bold = true })

  local blank = api.nvim_get_current_buf()
  B.work = api.nvim_create_buf(false, false)
  api.nvim_buf_set_name(B.work, 'dojo://work')
  vim.bo[B.work].buftype, vim.bo[B.work].swapfile = 'acwrite', false
  W.work = api.nvim_get_current_win()
  api.nvim_win_set_buf(W.work, B.work)
  api.nvim_buf_delete(blank, { force = true })
  for _, n in ipairs({ 'tip', 'goal' }) do
    B[n] = api.nvim_create_buf(false, true)
  end
  vim.cmd('topleft split')
  W.tip = api.nvim_get_current_win()
  api.nvim_win_set_buf(W.tip, B.tip)
  api.nvim_set_current_win(W.work)
  vim.cmd('rightbelow vsplit')
  W.goal = api.nvim_get_current_win()
  api.nvim_win_set_buf(W.goal, B.goal)
  api.nvim_set_current_win(W.work)

  vim.wo[W.work].number, vim.wo[W.work].relativenumber, vim.wo[W.work].cursorline = true, true, true
  vim.wo[W.work].winbar = '%#Title# YOUR BUFFER  %#Comment#(numbers = lines away)'
  vim.wo[W.goal].number, vim.wo[W.goal].winbar = true, '%#Title# GOAL'
  vim.wo[W.tip].wrap, vim.wo[W.tip].linebreak, vim.wo[W.tip].winfixheight = true, true, true
  vim.wo[W.tip].statusline = '%#WinSeparator#%{repeat("─", winwidth(0))}'

  -- count every key typed in your buffer, except : commands.
  -- nvim also reports the keys some commands replay (x runs dl, . reruns your change). From 0.10 on it
  -- says which keys were typed. 0.9 does not, so there ignore keys after one of those until nvim is idle.
  local REPLAYS = { x = 1, X = 1, D = 1, C = 1, s = 1, S = 1, Y = 1, ['.'] = 1, ['&'] = 1 }
  local mute, prev = false, ''
  vim.on_key(function(k, typed)
    if typed == '' then return end
    if not S.counting or S.done or mute or api.nvim_get_current_win() ~= W.work then return end
    local m = api.nvim_get_mode().mode
    if (m:sub(1, 1) == 'c' and vim.fn.getcmdtype() == ':') or (k == ':' and m == 'n') then return end
    if not typed and m == 'n' and (REPLAYS[k] or prev == '@') then
      mute = true
      vim.schedule(function() mute = false end)
    end
    local said, completes = meaning(k, m, prev)
    S.said[#S.said + 1] = said
    if #S.said > 8 then table.remove(S.said, 1) end
    prev = completes and '' or k
    S.keys = S.keys + 1
    vim.schedule(render)
    vim.schedule(function() -- by now the key has run
      if not vim.v.errmsg:match('^E21:') then return end
      vim.v.errmsg = ''
      say('This lesson only moves the cursor.')
    end)
  end, ns)

  local au = api.nvim_create_autocmd
  au('ModeChanged', { callback = function() if S.task then vim.schedule(render) end end })
  au({ 'TextChanged', 'InsertLeave', 'CursorMoved' }, { buffer = B.work, callback = check })
  au('BufWriteCmd', { buffer = B.work, callback = function()
    vim.bo[B.work].modified = false
    check()
  end })
  au('QuitPre', { callback = function()
    S.quitting = true
    vim.bo[B.work].modified = false
    vim.cmd('qa!')
  end })
  au('WinEnter', { callback = function()
    if S.quitting or api.nvim_get_current_win() == W.work then return end
    vim.schedule(function()
      -- q: (a slip for :q) opens the list of past commands: close it, without the QuitPre above
      if vim.fn.getcmdwintype() ~= '' then
        vim.cmd('noautocmd quit')
      elseif api.nvim_win_is_valid(W.work) then
        api.nvim_set_current_win(W.work)
      end
    end)
  end })
  pcall(vim.keymap.del, 'n', 'Y') -- plain vim Y (yank line), as the lessons teach
  for _, k in ipairs({ '<Up>', '<Down>', '<Left>', '<Right>' }) do
    vim.keymap.set({ 'n', 'i', 'v' }, k, function()
      say(api.nvim_get_mode().mode == 'i' and 'Arrows are off. Press Esc, then use h j k l.' or 'Arrows are off. Use h j k l.')
    end)
  end
  -- the panes are in diff mode, where do copies the goal into your buffer and dp tries the reverse
  for _, k in ipairs({ 'o', 'p' }) do vim.keymap.set('o', k, '<Esc>', { buffer = B.work }) end
  vim.keymap.set('n', '<CR>', function() return S.done and '<Cmd>S<CR>' or '<CR>' end, { expr = true })

  local cmd = api.nvim_create_user_command
  cmd('S', next_task, {})
  cmd('R', function() load_task(S.task) end, {})
  cmd('H', function() S.hinted = true; render() end, {})
  cmd('L', function(o)
    local i = tonumber(o.args)
    if i and LESSONS[i] then goto_lesson(i) else list() end
  end, { nargs = '?' })
  cmd('D', function(o)
    S.filter = o.args ~= '' and o.args or nil
    new_drill()
  end, { nargs = '?' })

  local passed = progress()
  for i, l in ipairs(LESSONS) do
    if not passed[l.id] then
      goto_lesson(i)
      if mode == 'drill' then new_drill() end -- stays on the lesson if nothing is unlocked
      return
    end
  end
  S.li = #LESSONS
  new_drill()
end

if mode == 'test' then
  dojo_test = test -- the launcher calls this
else
  api.nvim_create_autocmd('VimEnter', { once = true, callback = start })
end
