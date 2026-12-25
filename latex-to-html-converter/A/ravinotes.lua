--[[
ravinotes.lua  --  Ravi's LaTeX notes -> foldable HTML page
Usage (pandoc only, nothing else to install):
  pandoc -f ravinotes.lua notes.tex -s --mathjax -H ravinotes-style.html -o notes.html
(or double-click / drag the .tex onto make-html.bat)

What stays visible : chapters, lettered sections, Q-n, subsection titles,
                     blue statements (Fact, Example, Definition, ...),
                     Goal / Core idea / Upshot, Answer to Q-n, Resolution, To fill,
                     and the FIRST SENTENCE after a heading / of each point & remark.
What folds behind + : the black text.  Write \gist{short phrase} anywhere in a
                     block to choose the visible line yourself.
--]]

-- ------------------------------------------------------------ settings
local BLUE = { theorem="Theorem", proposition="Proposition", corollary="Corollary",
  lemma="Lemma", conjecture="Conjecture", definition="Definition", problem="Problem",
  fact="Fact", example="Example" }
local SPACED = { remark="Remark", exercise="Exercise" }
local LABELLED = { goal="Goal", idea="Core idea", upshot="Upshot" }
local POINTS = { point=true, subpoint=true }
-- one-argument commands that become blocks
local CMDS = { Chapter="rvchapter", chapter="rvchapter", NamedSection="rvnamed", QZero="q0", QOne="q1",
  QTwo="q2", QThree="q3", ReturnLone="ret1", ReturnLtwo="ret2", ReturnLthree="ret3",
  Resolution="rvresolution", Tofill="rvtofill", gist="rvgist" }
local MIN_HIDDEN_WORDS = 14     -- smaller leftovers are just shown
local PHRASE_WORDS = 11         -- words shown on a "+" bar

-- ------------------------------------------------------------ text helpers
local function balanced(s, i, op, cl)          -- s:sub(i,i)==op ; returns index after match
  local depth = 0
  while i <= #s do
    local c = s:sub(i, i)
    if c == "\\" then i = i + 2
    else
      if c == op then depth = depth + 1
      elseif c == cl then depth = depth - 1; if depth == 0 then return i + 1 end end
      i = i + 1
    end
  end
  return nil
end

local function skipws(s, i) while i <= #s and s:sub(i, i):match("%s") do i = i + 1 end; return i end

-- replace \cmd{arg} by f(arg)
local function replace_cmd(s, name, f)
  local out, pos = {}, 1
  while true do
    local a, b = s:find("\\" .. name, pos, true)
    if not a then break end
    local nxt = s:sub(b + 1, b + 1)
    if nxt:match("%a") or (a > 1 and s:sub(a - 1, a - 1) == "\\") then
      out[#out + 1] = s:sub(pos, b); pos = b + 1
    else
      local j = skipws(s, b + 1)
      if s:sub(j, j) == "{" then
        local e = balanced(s, j, "{", "}")
        out[#out + 1] = s:sub(pos, a - 1)
        out[#out + 1] = f(s:sub(j + 1, e - 2))
        pos = e
      else
        out[#out + 1] = s:sub(pos, b); pos = b + 1
      end
    end
  end
  out[#out + 1] = s:sub(pos)
  return table.concat(out)
end

-- \begin{env}[opt]  ->  \begin{env}\begin{rvtitle}opt\end{rvtitle}
local function lift_optional(s, env)
  local pat = "\\begin{" .. env .. "}"
  local out, pos = {}, 1
  while true do
    local a, b = s:find(pat, pos, true)
    if not a then break end
    out[#out + 1] = s:sub(pos, b)
    local j = skipws(s, b + 1)
    if s:sub(j, j) == "[" then
      local e = balanced(s, j, "[", "]")
      out[#out + 1] = "\\begin{rvtitle}" .. s:sub(j + 1, e - 2) .. "\\end{rvtitle}"
      pos = e
    else pos = b + 1 end
  end
  out[#out + 1] = s:sub(pos)
  return table.concat(out)
end

-- keep the notation macros of the preamble, drop the layout ones
local function notation_macros(pre)
  local keep = {}
  local skipnames = {}
  for k in pairs(CMDS) do skipnames[k] = true end
  for _, kw in ipairs({ "\\newcommand", "\\renewcommand", "\\DeclareMathOperator" }) do
    local pos = 1
    while true do
      local a, b = pre:find(kw, pos, true)
      if not a then break end
      local j = b + 1
      local star = ""
      if pre:sub(j, j) == "*" then star = "*"; j = j + 1 end
      j = skipws(pre, j)
      local name, e
      if pre:sub(j, j) == "{" then
        e = balanced(pre, j, "{", "}"); name = pre:sub(j + 1, e - 2)
      else
        name = pre:match("^\\%a+", j); e = j + #name
      end
      local k = skipws(pre, e)
      local args = ""
      while pre:sub(k, k) == "[" do
        local e2 = balanced(pre, k, "[", "]"); args = args .. pre:sub(k, e2 - 1); k = skipws(pre, e2)
      end
      if pre:sub(k, k) ~= "{" then pos = b + 1 goto continue end
      do
        local e3 = balanced(pre, k, "{", "}")
        local body = pre:sub(k + 1, e3 - 2)
        local bare = name:gsub("^\\", "")
        pos = e3
        if kw == "\\renewcommand" then goto continue end
        if skipnames[bare] then goto continue end
        if body:find("\\usefont") or body:find("\\par") or body:find("\\refstepcounter")
           or body:find("\\color") then
          if bare == "Sha" then keep[#keep + 1] = "\\newcommand{\\Sha}{\\text{Ш}}" end
          goto continue
        end
        body = body:gsub("\\xspace", "")
        if kw == "\\DeclareMathOperator" then
          keep[#keep + 1] = "\\DeclareMathOperator" .. star .. "{" .. name .. "}{" .. body .. "}"
        else
          keep[#keep + 1] = "\\newcommand{" .. name .. "}" .. args .. "{" .. body .. "}"
        end
      end
      ::continue::
    end
  end
  return table.concat(keep, "\n")
end

-- pull in \input{..} / \include{..} / \subfile{..} files (book with chapter files)
local function strip_comment_lines(t) return (("\n" .. t):gsub("\n[ \t]*%%[^\n]*", "\n"):sub(2)) end
local function inline_files(text, depth)
  depth = depth or 0
  text = strip_comment_lines(text)
  if depth > 8 then return text end
  for _, cmd in ipairs({ "input", "include", "subfile" }) do
    text = replace_cmd(text, cmd, function(name)
      name = name:gsub("^%s+", ""):gsub("%s+$", "")
      local f = io.open(name, "r") or io.open(name .. ".tex", "r")
      if not f then
        io.stderr:write("ravinotes: could not find file '" .. name .. "' (kept as is)\n")
        return "\\" .. cmd .. "{" .. name .. "}"
      end
      local t = f:read("a"); f:close()
      -- a chapter file written with the subfiles package: keep only its body
      local _, e = t:find("\\begin{document}", 1, true)
      if e then t = t:sub(e + 1):gsub("\\end{document}.*$", "") end
      return "\n" .. inline_files(t, depth + 1) .. "\n"
    end)
  end
  return text
end

local BOOKNUM = false   -- book/report class: sections are numbered 2.1, 2.2, ...
local function preprocess(src)
  src = inline_files(src)
  local dc = src:match("\\documentclass%s*%b[]%s*{(%w+)}") or src:match("\\documentclass%s*{(%w+)}")
  BOOKNUM = (dc == "book" or dc == "report" or dc == "memoir" or dc == "scrbook" or dc == "scrreprt")
  local a, b = src:find("\\begin{document}", 1, true)
  local pre, body = "", src
  if a then pre = src:sub(1, a - 1); body = src:sub(b + 1) end
  body = body:gsub("\\end{document}.*$", ""):gsub("\\frontmatter", ""):gsub("\\mainmatter", ""):gsub("\\backmatter", ""):gsub("\\appendix", "")
  -- comment lines must go first (they may contain commands)
  body = body:gsub("\n%%[^\n]*", "\n")
  local title = pre:match("\\title%s*(%b{})")
  local author = pre:match("\\author%s*(%b{})")
  local date = pre:match("\\date%s*(%b{})")
  for name, cls in pairs(CMDS) do
    body = replace_cmd(body, name, function(arg)
      return "\n\n\\begin{" .. cls .. "}" .. arg .. "\\end{" .. cls .. "}\n\n" end)
  end
  body = body:gsub("\\Cref{", "\\cref{"):gsub("\\Cpageref{", "\\cpageref{")
  body = replace_cmd(body, "bibitem", function(k)
    return "\n\n\\begin{rvbibitem}" .. k .. "\\end{rvbibitem}\n" end)
  local envs = {}
  for k in pairs(BLUE) do envs[#envs + 1] = k end
  for k in pairs(SPACED) do envs[#envs + 1] = k end
  for k in pairs(LABELLED) do envs[#envs + 1] = k end
  for _, e in ipairs(envs) do body = lift_optional(body, e) end
  body = body:gsub("\\maketitle", ""):gsub("\\tableofcontents", "")
  local head = notation_macros(pre)
  local meta = ""
  if title then meta = meta .. "\\title" .. title .. "\n" end
  if author then meta = meta .. "\\author" .. author .. "\n" end
  if date then meta = meta .. "\\date" .. date .. "\n" end
  return "\\documentclass{article}\n" .. head .. "\n" .. meta ..
         "\\begin{document}\n" .. body .. "\n\\end{document}\n"
end

-- ------------------------------------------------------------ AST helpers
local function cls(b) return b.t == "Div" and b.classes[1] or nil end
local function words(x) local n = 0; for _ in pandoc.utils.stringify(x):gmatch("%S+") do n = n + 1 end; return n end

local function heavy(blocks)    -- does it contain display math, lists, tables?
  local h = false
  pandoc.Blocks(blocks):walk({
    Math = function(m) if m.mathtype == "DisplayMath" then h = true end end,
    BulletList = function() h = true end, OrderedList = function() h = true end,
    Table = function() h = true end })
  return h
end

local function take_title(div)  -- pull an rvtitle Div out of an env
  local c = div.content
  for i, b in ipairs(c) do
    if cls(b) == "rvtitle" then
      table.remove(c, i)
      local inl = pandoc.Inlines({})
      for _, bb in ipairs(b.content) do if bb.content then inl:extend(bb.content) end end
      return inl
    end
  end
  return nil
end

local function inlines_of(div)
  local inl = pandoc.Inlines({})
  for _, b in ipairs(div.content) do
    if b.t == "Para" or b.t == "Plain" then
      if #inl > 0 then inl:insert(pandoc.Space()) end
      inl:extend(b.content)
    end
  end
  return inl
end

local function prepend_head(blocks, head)   -- put inline head at start of first paragraph
  blocks = pandoc.Blocks(blocks)
  if #blocks > 0 and (blocks[1].t == "Para" or blocks[1].t == "Plain") then
    local c = blocks[1].content
    local i = 1
    while c[i] and (c[i].t == "Span" and c[i].attributes.label or c[i].t == "SoftBreak") do i = i + 1 end
    for k = #head, 1, -1 do c:insert(i, head[k]) end
    c:insert(i + #head, pandoc.Space())
  else
    blocks:insert(1, pandoc.Para(head))
  end
  return blocks
end

local function find_label(blocks)
  local id
  pandoc.Blocks(blocks):walk({ Span = function(s) if s.attributes.label and not id then id = s.identifier end end })
  return id
end

-- ------------------------------------------------------------ sentence split
local ABBR = { ["e.g."]=1, ["i.e."]=1, ["cf."]=1, ["resp."]=1, ["etc."]=1, ["vs."]=1,
  ["Prop."]=1, ["Thm."]=1, ["Fig."]=1, ["p."]=1, ["pp."]=1, ["Ch."]=1, ["Sec."]=1,
  ["no."]=1, ["Eq."]=1, ["approx."]=1, ["Def."]=1, ["Ex."]=1, ["Cor."]=1, ["Lem."]=1 }

local function sentence_end(s)
  if not s:match("[%.%?!][%)\"']?$") then return false end
  local core = s:gsub("^[%(%[\"']+", "")
  if ABBR[core] then return false end
  if core:match("^%u%.$") or core:match("%.%-") or core:match("%u%.%u%.$") then return false end
  return true
end

local function starts_upper(x)
  if not x then return false end
  if x.t == "Str" then return x.text:match("^[%(%[\"']*%u") ~= nil end
  if x.t == "Emph" or x.t == "Strong" or x.t == "Span" then return starts_upper(x.content[1]) end
  return false
end

-- split inlines after their first sentence; returns first, rest
local function split_first(inl, from)
  from = from or 1
  local n = #inl
  local function nextword(k)
    local j = k + 1
    while j <= n and (inl[j].t == "Space" or inl[j].t == "SoftBreak" or inl[j].t == "LineBreak") do j = j + 1 end
    return j
  end
  local wc = 0
  for k = from, n do
    local x = inl[k]
    local cut = false
    if x.t == "Str" then
      wc = wc + 1
      if wc >= 3 and sentence_end(x.text) then
        local j = nextword(k)
        if j > n or starts_upper(inl[j]) or inl[j].t == "Math" then cut = true end
      end
    elseif x.t == "Math" and x.mathtype == "DisplayMath" and wc >= 3 then
      local j = nextword(k)
      if j <= n and starts_upper(inl[j]) then cut = true end
    end
    if cut then
      local first, rest = pandoc.Inlines({}), pandoc.Inlines({})
      for i = 1, k do first:insert(inl[i]) end
      local j = nextword(k)
      for i = j, n do rest:insert(inl[i]) end
      return first, rest
    end
  end
  return inl, pandoc.Inlines({})
end

-- ------------------------------------------------------------ folds
local function phrase(blocks)
  local b = blocks[1]
  if not b then return pandoc.Inlines({ pandoc.Str("Details") }) end
  if b.t == "Div" and (b.classes[1] == "proof" or b.classes[1] == "solution") then
    return pandoc.Inlines({ pandoc.Str(b.classes[1] == "proof" and "Proof" or "Solution") })
  end
  local inl
  if b.t == "Para" or b.t == "Plain" then inl = b.content
  elseif b.t == "Div" then inl = inlines_of(b)
  elseif b.t == "BulletList" or b.t == "OrderedList" then
    local first = b.content[1] and b.content[1][1]
    inl = first and first.content or nil
  end
  if not inl or #inl == 0 then return pandoc.Inlines({ pandoc.Str("Details") }) end
  local out, wc, cut = pandoc.Inlines({}), 0, false
  for _, x in ipairs(inl) do
    if x.t == "Math" and x.mathtype == "DisplayMath" then cut = true break end
    if x.t == "Span" and x.attributes.label then goto skip end
    if x.t == "Str" then wc = wc + 1 end
    if wc > PHRASE_WORDS then cut = true break end
    out:insert(x)
    if x.t == "Str" and sentence_end(x.text) and wc >= 4 then break end
    ::skip::
  end
  while #out > 0 and (out[#out].t == "Space" or out[#out].t == "SoftBreak") do out:remove(#out) end
  if #out == 0 then return pandoc.Inlines({ pandoc.Str("Details") }) end
  if cut then out:insert(pandoc.Str("…")) end
  return out
end

local function fold(out, blocks, summary, force)
  blocks = pandoc.Blocks(blocks)
  if #blocks == 0 then return end
  if not force and words(blocks) < MIN_HIDDEN_WORDS and not heavy(blocks) then
    out:extend(blocks); return
  end
  summary = summary or phrase(blocks)
  out:insert(pandoc.RawBlock("html", '<details class="fold"><summary>'))
  out:insert(pandoc.Plain(summary))
  out:insert(pandoc.RawBlock("html", "</summary>"))
  out:extend(blocks)
  out:insert(pandoc.RawBlock("html", "</details>"))
end

-- visible gist + hidden rest, for a list of blocks
local function gist_split(blocks, from)
  blocks = pandoc.Blocks(blocks)
  for i, b in ipairs(blocks) do                       -- explicit \gist{...}
    if cls(b) == "rvgist" then
      table.remove(blocks, i)
      return pandoc.Blocks({ pandoc.Para(inlines_of(b)) }), blocks
    end
  end
  if #blocks > 0 and blocks[1].t == "Para" then
    local first, rest = split_first(blocks[1].content, from)
    local hidden = pandoc.Blocks({})
    if #rest > 0 then hidden:insert(pandoc.Para(rest)) end
    for i = 2, #blocks do hidden:insert(blocks[i]) end
    return pandoc.Blocks({ pandoc.Para(first) }), hidden
  end
  return pandoc.Blocks({}), blocks
end

-- ------------------------------------------------------------ main transform
function Reader(input, opts)
  local src = preprocess(tostring(input))
  local doc = pandoc.read(src, "latex", opts)
  local blocks = doc.blocks

  -- numbering ---------------------------------------------------------
  local ch, ns, sec, ssec, sss = 0, 0, 0, 0, 0
  local function thesec() return tostring(sec) end
  local function thessec() return sec .. "." .. ssec end
  local function thesss() return sec .. "." .. ssec .. "." .. sss end
  local labels = {}      -- id -> {text, anchor}
  local toc = {}
  local bib = {}
  local nbib = 0
  local flat = pandoc.Blocks({})

  local function strong(t) return pandoc.Strong({ pandoc.Str(t) }) end
  local function spaced(s)       -- "Core idea" -> Str Space Str
    local r = pandoc.Inlines({})
    for w in s:gmatch("%S+") do if #r > 0 then r:insert(pandoc.Space()) end; r:insert(pandoc.Str(w)) end
    return r
  end

  for _, b in ipairs(blocks) do
    local c = cls(b)
    if c == "rvchapter" then
      ch = ch + 1; ns, sec, ssec, sss = 0, 0, 0, 0
      local t = inlines_of(b)
      local id = "ch" .. ch
      toc[#toc + 1] = { level = 0, id = id, text = t, num = "Chapter " .. ch }
      flat:insert(pandoc.Div({ pandoc.Para({ pandoc.Span({ pandoc.Str("Chapter " .. ch) }, { class = "chapnum" }) }),
                               pandoc.Header(1, t, { id = id }) }, { class = "chapter" }))
    elseif c == "rvnamed" then
      ns = ns + 1
      local L = string.char(64 + ns)
      local id = "ch" .. ch .. "-" .. L
      local t = inlines_of(b)
      toc[#toc + 1] = { level = 1, id = id, text = t, num = L .. "." }
      local h = pandoc.Inlines({ pandoc.Str(L .. ".") , pandoc.Space() }); h:extend(t)
      flat:insert(pandoc.Header(2, h, { id = id, class = "named" }))
    elseif c == "q0" or c == "q1" or c == "q2" or c == "q3" then
      local num
      if c == "q0" then sec, ssec = 0, 0; num = "0"
      elseif c == "q1" then sec = sec + 1; ssec, sss = 0, 0; num = thesec()
      elseif c == "q2" then ssec = ssec + 1; sss = 0; num = thessec()
      else sss = sss + 1; num = thesss() end
      local id = "ch" .. ch .. "-q" .. num
      local t = inlines_of(b)
      local inl = pandoc.Inlines({ strong("Q-" .. num .. "."), pandoc.Space() }); inl:extend(t)
      flat:insert(pandoc.Div({ pandoc.Para(inl) }, { id = id, class = "q " .. c }))
    elseif c == "ret1" or c == "ret2" or c == "ret3" then
      local num = (c == "ret1") and thesec() or (c == "ret2") and thessec() or thesss()
      local back = (c == "ret2") and thesec() or (c == "ret3") and thessec() or nil
      local inl = pandoc.Inlines({ pandoc.Str("↪"), pandoc.Space(), strong("Answer to Q-" .. num .. "."), pandoc.Space() })
      inl:extend(inlines_of(b))
      if back then inl:extend({ pandoc.Space(), pandoc.Emph({ pandoc.Str("Return"), pandoc.Space(), pandoc.Str("to"), pandoc.Space(),
        pandoc.Link({ pandoc.Str("Q-" .. back) }, "#ch" .. ch .. "-q" .. back) }), pandoc.Str(".") }) end
      flat:insert(pandoc.Div({ pandoc.Para(inl) }, { class = "ret" }))
    elseif c == "rvresolution" then
      local inl = pandoc.Inlines({ strong("Resolution of Q-0."), pandoc.Space() }); inl:extend(inlines_of(b))
      flat:insert(pandoc.Div({ pandoc.Para(inl) }, { class = "ret resolution" }))
    elseif c == "rvtofill" then
      local inl = pandoc.Inlines({ strong("To fill."), pandoc.Space(), pandoc.Emph(inlines_of(b)) })
      flat:insert(pandoc.Div({ pandoc.Para(inl) }, { class = "tofill" }))
    elseif b.t == "Header" and b.classes:includes("unnumbered") then
      b.level = 2; b.classes:insert("named")
      if b.identifier == "" then b.identifier = "u-" .. pandoc.utils.stringify(b.content):gsub("%W", "") end
      toc[#toc + 1] = { level = 1, id = b.identifier, text = b.content, num = "" }
      flat:insert(b)
    elseif b.t == "Header" then
      if b.level == 1 then sec = sec + 1; ssec, sss = 0, 0; b.content:insert(1, pandoc.Str((BOOKNUM and ch > 0 and (ch .. ".") or "") .. thesec() .. ".")); b.content:insert(2, pandoc.Space())
      elseif b.level == 2 then ssec = ssec + 1; sss = 0
        b.content:insert(1, pandoc.Span({ pandoc.Str(thessec() .. ".") }, { class = "secnum" })); b.content:insert(2, pandoc.Space())
        if b.identifier ~= "" then labels[b.identifier] = { "§" .. thessec(), b.identifier } end
        b.identifier = (b.identifier ~= "" and b.identifier) or ("ch" .. ch .. "-s" .. thessec())
      else sss = sss + 1
        b.content:insert(1, pandoc.Str(thesss() .. ".")); b.content:insert(2, pandoc.Space()) end
      b.level = 3; b.classes:insert("sub")
      flat:insert(b)
    elseif c and (BLUE[c] or SPACED[c]) then
      sss = sss + 1
      local name = BLUE[c] or SPACED[c]
      local t = take_title(b)
      local num = thesss()
      local head = pandoc.Inlines({ pandoc.Str(name), pandoc.Space(), pandoc.Str(num) })
      if t then head:insert(pandoc.Space()); head:insert(pandoc.Str("(")); head:extend(t); head:insert(pandoc.Str(")")) end
      head:insert(pandoc.Str("."))
      local id = find_label(b.content)
      if id then labels[id] = { name .. " " .. num, id } end
      b.content = prepend_head(b.content, { pandoc.Span({ pandoc.Strong(head) }, { class = "thead" }) })
      b.classes:insert(BLUE[c] and "blue" or "plain")
      flat:insert(b)
    elseif c and LABELLED[c] then
      local t = take_title(b)
      local head = spaced(LABELLED[c])
      if t then head:extend(t) end
      head:insert(pandoc.Str("."))
      b.content = prepend_head(b.content, { pandoc.Span({ pandoc.Strong(head) }, { class = "lhead" }) })
      flat:insert(b)
    elseif c and POINTS[c] then
      local num
      if c == "point" then ssec = ssec + 1; sss = 0; num = thessec() else sss = sss + 1; num = thesss() end
      local id = find_label(b.content)
      if id then labels[id] = { "§" .. num, id } end
      b.content = prepend_head(b.content, { pandoc.Span({ pandoc.Strong({ pandoc.Str(num) }) }, { class = "pnum" }) })
      flat:insert(b)
    elseif c == "thebibliography" then
      local nb = pandoc.Blocks({})
      for _, x in ipairs(b.content) do
        if nbib == 0 and x.t == "Para" and pandoc.utils.stringify(x):match("^%s*%w*%s*$") then
          -- the {9} width argument of thebibliography: skip
        elseif cls(x) == "rvbibitem" then
          nbib = nbib + 1
          local key = pandoc.utils.stringify(x)
          bib[key] = nbib
          nb:insert(pandoc.RawBlock("html", '<p class="bibitem" id="bib-' .. key .. '"><span class="bibnum">[' .. nbib .. ']</span> '))
        elseif x.t == "Para" and nb[#nb] and nb[#nb].t == "RawBlock" then
          nb:insert(pandoc.Plain(x.content)); nb:insert(pandoc.RawBlock("html", "</p>"))
        else
          nb:insert(x)
        end
      end
      flat:insert(pandoc.Header(2, { pandoc.Str("References") }, { id = "references", class = "named" }))
      toc[#toc + 1] = { level = 1, id = "references", text = pandoc.Inlines({ pandoc.Str("References") }), num = "" }
      flat:insert(pandoc.Div(nb, { class = "bibliography" }))
    else
      flat:insert(b)
    end
  end

  -- cross references and citations --------------------------------------
  flat = flat:walk({
    Link = function(l)
      local r = l.attributes.reference
      if r and labels[r] then l.content = { pandoc.Str(labels[r][1]) }; l.target = "#" .. labels[r][2] end
      return l
    end,
    Cite = function(ci)
      local parts = pandoc.Inlines({ pandoc.Str("[") })
      for i, c in ipairs(ci.citations) do
        if i > 1 then parts:insert(pandoc.Str(", ")) end
        local n = bib[c.id]
        parts:insert(pandoc.Link({ pandoc.Str(n and tostring(n) or c.id) }, "#bib-" .. c.id))
      end
      parts:insert(pandoc.Str("]"))
      return parts
    end,
    Math = function(m)
      m.text = m.text:gsub("\\ensuremath", ""):gsub("\\rule%s*{0pt}%s*%b{}", "")
      return m end,
  })

  -- folding ---------------------------------------------------------------
  local out = pandoc.Blocks({})
  local mode, kind, prefix = "show", nil, pandoc.Blocks({})
  local run = pandoc.Blocks({})

  local function flush()
    if mode == "gist" then
      local vis, hid = gist_split(run)
      out:extend(vis)
      fold(out, hid)
    elseif mode == "hide" then
      local all = pandoc.Blocks({}); all:extend(prefix); all:extend(run)
      fold(out, all, kind == "example" and pandoc.Inlines({ pandoc.Str("Details") }) or nil)
    else
      out:extend(run)
    end
    run = pandoc.Blocks({}); prefix = pandoc.Blocks({})
  end

  local HEADISH = { chapter=true, q=true }
  for _, b in ipairs(flat) do
    local c = cls(b)
    if b.t == "Header" and b.classes:includes("unnumbered") then
      flush(); out:insert(b); mode, kind = "show", nil
    elseif b.t == "Header" or (c and HEADISH[c]) then
      flush(); out:insert(b); mode, kind = "gist", nil
    elseif c and (BLUE[c] or LABELLED[c] or c == "ret" or c == "tofill" or c == "bibliography") then
      flush(); out:insert(b); mode, kind = "hide", c
    elseif c and (POINTS[c] or SPACED[c]) then
      flush()
      -- visible: number/name + first sentence; hidden: the rest + what follows
      local content = b.content
      local skip = 1
      if content[1] and content[1].t == "Para" then
        local cc = content[1].content
        while cc[skip] and (cc[skip].t == "Span" or cc[skip].t == "Space" or cc[skip].t == "SoftBreak") do skip = skip + 1 end
      end
      local vis, hid = gist_split(content, skip)
      if cls(content[1] or {}) == nil and #vis == 0 then vis = content; hid = pandoc.Blocks({}) end
      b.content = vis
      out:insert(b)
      mode, kind, prefix = "hide", c, hid
    elseif c == "proof" or c == "solution" then
      local keepmode, keepkind = mode, kind
      flush()
      fold(out, { b }, nil, true)
      mode, kind = "hide", keepkind
    else
      run:insert(b)
    end
  end
  flush()

  -- sidebar ------------------------------------------------------------------
  local function html(inl)
    local s = pandoc.write(pandoc.Pandoc({ pandoc.Plain(inl) }), "html", { html_math_method = "mathjax" })
    return (s:gsub("\\ensuremath", ""))
  end
  local nav = { '<nav id="toc"><div class="toc-title">Contents</div><ul>' }
  for _, e in ipairs(toc) do
    nav[#nav + 1] = string.format('<li class="l%d"><a href="#%s"><span class="tnum">%s</span> %s</a></li>',
      e.level, e.id, e.num, html(e.text))
  end
  nav[#nav + 1] = "</ul></nav>"
  out:insert(1, pandoc.RawBlock("html", table.concat(nav, "\n")))
  out:insert(2, pandoc.RawBlock("html", '<main id="notes">'))
  out:insert(pandoc.RawBlock("html", "</main>"))

  doc.blocks = out
  return doc
end
