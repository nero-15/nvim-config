-- R-18 / R-19: 前回見たところからの差分・指摘の受け渡し・worktree の衝突予報。一時リポジトリと固定済みの codediff を使う。
-- nvim --clean --headless -l scripts/review-regression.lua
vim.env.CODEDIFF_WATCHER_NO_AUTO_INSTALL = "1" -- 検証中にネットワークから取得しない
local root = vim.fs.dirname(vim.fs.dirname(vim.fn.fnamemodify(arg[0], ":p")))
local temp = vim.fn.tempname()
vim.fn.mkdir(temp, "p")
temp = vim.uv.fs_realpath(temp)
vim.env.XDG_STATE_HOME = temp .. "/state"
local codediff = vim.fn.stdpath("data") .. "/lazy/codediff.nvim"
vim.opt.rtp:prepend(root)
local has_codediff = vim.uv.fs_stat(codediff) ~= nil
if has_codediff then
  vim.opt.rtp:prepend(codediff)
  vim.cmd("runtime plugin/codediff.lua")
end

local notes = {}
vim.notify = function(message) notes[#notes + 1] = tostring(message) end
local function eq(actual, expected, message)
  assert(vim.deep_equal(actual, expected), (message or "") .. " " .. vim.inspect({ actual = actual, expected = expected }))
end
local function write(path, lines)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  vim.fn.writefile(lines, path)
end
local function git(cwd, ...)
  local r = vim.system({ "git", "-c", "user.name=review", "-c", "user.email=review@example.invalid", ... },
    { cwd = cwd, text = true }):wait()
  assert(r.code == 0, table.concat({ ... }, " ") .. ": " .. (r.stderr or ""))
  return vim.trim(r.stdout or "")
end

local ok, err = xpcall(function()
  local review, agents = require("workflow.review"), require("workflow.agents")
  agents.os_notify = function() end
  local repo = temp .. "/repo"
  write(repo .. "/a.txt", { "1", "2", "3", "4", "5" })
  write(repo .. "/b.txt", { "b" })
  git(repo, "init", "-q", "-b", "main")
  git(repo, "add", "-A")
  git(repo, "commit", "-qm", "first")
  local function changed(range) return git(repo, "diff", "--name-only", range.from, range.to) end

  -- ── 前回見たところから ──
  vim.cmd.cd(repo)
  local range, reason = review.range(repo)
  eq(reason, nil)
  eq(range.from, range.to, "nothing to review yet")
  -- 変更が無いときに押しても起点が残り、その後に既定ブランチへ commit された変更を見逃さない
  local fresh = temp .. "/fresh"
  write(fresh .. "/a.txt", { "1" })
  git(fresh, "init", "-q", "-b", "main")
  git(fresh, "add", "-A")
  git(fresh, "commit", "-qm", "first")
  vim.cmd.cd(fresh)
  review.open()
  write(fresh .. "/a.txt", { "2" })
  git(fresh, "commit", "-qam", "committed to the default branch")
  range = review.range(fresh)
  eq(git(fresh, "diff", "--name-only", range.from, range.to), "a.txt", "a commit on the default branch is still unread")
  -- 差分画面が開かなかったら「見た」ことにしない
  local worktree = require("workflow.worktree")
  local codediff_open = worktree.codediff
  worktree.codediff = function() end
  review.open()
  eq(review.range(fresh), range, "a view that never opened must not count as seen")
  worktree.codediff = function(_, _, on_open) on_open({ original_revision = "other", modified_revision = range.to }) end
  review.open()
  eq(review.range(fresh), range, "another diff must not count as this one")
  worktree.codediff = codediff_open
  vim.fn.delete(vim.fn.stdpath("state") .. "/review", "rf")
  vim.cmd.cd(repo)
  write(repo .. "/a.txt", { "1", "two", "3", "4", "5" })
  write(repo .. "/untracked.txt", { "new" })
  range = review.range(repo)
  eq(range.first, true)
  eq(changed(range), "a.txt\nuntracked.txt", "the first review covers everything since the default branch")

  if has_codediff then
    -- 差分画面が指定のファイルを左右に出すまで待つ (codediff は非同期で自分のタブを作る)
    local lifecycle = require("codediff.ui.lifecycle")
    local function wait_diff(file)
      local before, after
      local ready = vim.wait(15000, function()
        before, after = lifecycle.get_buffers(vim.api.nvim_get_current_tabpage())
        for _, buf in ipairs({ before or -1, after or -1 }) do -- 読み込みが済むまでは仮のバッファ
          if not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_buf_get_name(buf):find(file, 1, true) then return false end
        end
        return true
      end, 20)
      assert(ready, "codediff did not show " .. file .. "\n" .. table.concat(notes, "\n"))
      return before, after
    end
    vim.cmd.cd(temp)
    vim.cmd("tabnew " .. vim.fn.fnameescape(repo .. "/a.txt"))
    vim.cmd.tcd(vim.fn.fnameescape(repo))
    local tabs = vim.fn.tabpagenr("$")
    review.open()
    wait_diff("a.txt")
    eq(vim.fn.tabpagenr("$"), tabs + 1, "the review adds exactly one tab")
    eq(vim.fn.getcwd(), repo, "the review tab works on the same worktree")
    range = review.range(repo)
    eq(range.from, range.to, "an opened review counts as seen")
    git(repo, "add", "-A")
    git(repo, "commit", "-qm", "agent commit")
    range = review.range(repo)
    eq(range.from, range.to, "committing the same content is not a new change")
    write(repo .. "/b.txt", { "b", "fixed" })
    range = review.range(repo)
    eq(range.first, false)
    eq(changed(range), "b.txt", "only what changed after the last look")
    eq(changed(review.range(repo, true)), "a.txt\nb.txt\nuntracked.txt", "! reopens the previous starting point")

    -- 差分画面の右側 = 変更後、左側 = 変更前
    review.open()
    local before, after = wait_diff("b.txt")
    eq(review.locate(after), { root = repo, path = "b.txt", old = false })
    eq(review.locate(before), { root = repo, path = "b.txt", old = true })
    -- 記録した tree が gc で消えていたら、初回と同じ範囲に戻る
    local record = vim.fn.glob(vim.fn.stdpath("state") .. "/review/*.json")
    write(record, { vim.json.encode({ seen = string.rep("a", 40) }) })
    eq(review.range(repo).first, true)
    write(record, { "{broken" })
    eq(review.range(repo).first, true)
    vim.cmd("silent! tabonly!")
  end
  eq((review.range(temp)), nil, "outside git nothing is opened")

  -- ── 指摘 → その worktree の Claude ──
  local tree = repo .. "/.claude/worktrees/fix-a"
  git(repo, "worktree", "add", "-q", tree, "-b", "fix-a")
  local function claude(slot, cwd)
    local file = temp .. "/received-" .. slot
    vim.cmd("tabnew")
    local job = vim.fn.jobstart({ "sh", "-c", 'stty raw -echo; echo ready; exec cat > "$1"', "sh", file }, { term = true })
    local buf = vim.api.nvim_get_current_buf()
    vim.b[buf].claude_slot = slot
    agents.signal(slot, "SessionStart", vim.base64.encode(vim.json.encode({ cwd = cwd })))
    assert(vim.wait(5000, function() return vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] == "ready" end, 10))
    return function() return vim.uv.fs_stat(file) and table.concat(vim.fn.readfile(file, "b"), "\n") or "" end, job
  end
  local main_text, main_job = claude("main", repo)

  vim.cmd("tabnew " .. vim.fn.fnameescape(tree .. "/a.txt"))
  local buf = vim.api.nvim_get_current_buf()
  review.note(2, 2, "名前を直す")
  review.note(3, 4, "ここは\r不要\27[201~")
  eq(#review.notes[tree], 2)
  eq(#vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, {}), 2, "comments are visible on the lines")
  eq(vim.bo[buf].modified, false, "comments never touch the file")
  notes = {}
  review.send()
  assert(notes[1]:find("動いている Claude がありません", 1, true), notes[1])
  eq(#review.notes[tree], 2, "undelivered comments are kept")
  local tree_text, tree_job = claude("1", tree)
  vim.cmd("tabnew " .. vim.fn.fnameescape(tree .. "/a.txt"))
  review.send()
  assert(vim.wait(5000, function() return tree_text():sub(-6) == "\27[201~" end, 10), "comments were not inserted")
  local text = tree_text()
  for _, part in ipairs({ "1. a.txt:2\n   > two\n   名前を直す", "2. a.txt:3-4\n   > 3\n   ここは" }) do
    assert(text:find(part, 1, true), "missing " .. part .. " in " .. text)
  end
  eq(select(2, text:gsub("\27", "")), 2, "a comment cannot end the paste early")
  assert(not text:find("\r", 1, true), "the prompt must not be submitted")
  eq(main_text(), "", "the Claude of another worktree receives nothing")
  eq(review.notes[tree], nil)
  review.send(true)
  assert(vim.wait(5000, function() return select(2, tree_text():gsub("名前を直す", "")) == 2 end, 10), "! sends the last comments again")
  eq(#vim.api.nvim_buf_get_extmarks(buf, -1, 0, -1, {}), 0, "delivered comments disappear")
  vim.fn.jobstop(main_job)
  vim.fn.jobstop(tree_job)

  -- worktree 一覧の差分レビューも、空のタブを残さず、その worktree を対象にする
  if has_codediff then
    vim.cmd("silent! tabonly!")
    vim.cmd("silent! stopinsert")
    vim.cmd("enew!")
    vim.cmd.tcd(vim.fn.fnameescape(repo))
    write(tree .. "/a.txt", { "changed in the worktree" })
    require("workflow.worktree").diff(tree)
    assert(vim.wait(15000, function() return vim.fn.getcwd() == tree end, 20), "the diff tab did not move to the worktree")
    eq(vim.fn.tabpagenr("$"), 2, "no blank tab is left behind")
    vim.cmd("silent! tabonly!")
  end

  -- ── 衝突予報 ──
  local other = repo .. "/.claude/worktrees/fix-b"
  git(repo, "worktree", "add", "-q", other, "-b", "fix-b")
  git(repo, "checkout", "-q", "--", ".")
  local function scan(paths)
    local found
    require("workflow.conflicts").scan(paths, function(result) found = result end)
    assert(vim.wait(10000, function() return found ~= nil end, 10), "scan did not finish")
    return found
  end
  local all = { repo, tree, other, temp .. "/missing" }
  write(tree .. "/a.txt", { "1", "from a", "3", "4", "5" })
  write(other .. "/b.txt", { "from b" })
  eq(scan(all), {}, "different files do not conflict")
  write(other .. "/a.txt", { "1", "from b", "3", "4", "5" })
  local before = { git(tree, "status", "--porcelain"), git(other, "status", "--porcelain"), git(repo, "status", "--porcelain") }
  local found = scan(all)
  eq(found[tree], { { path = other, files = { "a.txt" } } }, "uncommitted edits to the same line conflict")
  eq(found[other], { { path = tree, files = { "a.txt" } } })
  eq(found[repo], nil)
  eq({ git(tree, "status", "--porcelain"), git(other, "status", "--porcelain"), git(repo, "status", "--porcelain") }, before,
    "forecasting must not change any worktree")
  eq(scan({ temp }), {}, "outside git there is nothing to forecast")
end, debug.traceback)

vim.cmd("silent! cd /")
vim.fn.delete(temp, "rf")
if not ok then
  io.stderr:write(tostring(err) .. "\n")
  vim.cmd("cq!")
end
io.write("review: range since last look, comments to the right Claude, conflict forecast passed\n")
vim.cmd("qa!")
