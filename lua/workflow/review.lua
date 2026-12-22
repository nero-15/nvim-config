-- ==========================================================
-- review: エージェントの差分を「前回見たところから」読み、行への指摘をまとめて返す (R-18)
--   :ReviewNew   前回見た内容 (tree ID) から今までに変わった分だけを開く
--   :ReviewNote  カーソル行・選択範囲に指摘を付ける (差分画面でも、普通のファイルでも)
--   :ReviewSend  溜めた指摘を、その worktree の Claude の入力欄へ入れる (送信は人が Enter)
-- ==========================================================

local project = require("workflow.project")

local M = {}

local NS = vim.api.nvim_create_namespace("workflow_review")

---@class workflow.ReviewNote
---@field path string root からの相対パス
---@field first integer
---@field last integer
---@field code string 付けたときの先頭行の本文 (行がずれても場所が分かるように渡す)
---@field old boolean 変更前の側に付けた指摘
---@field text string
---@field buf integer
---@field mark integer

---@type table<string, workflow.ReviewNote[]> root ごとの未送信の指摘
M.notes = {}
---@type table<string, workflow.ReviewNote[]> root ごとの直前に渡した指摘 (:ReviewSend! で渡し直す)
M.sent = {}

local function info(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "Review" })
end

local function real(path)
  return vim.uv.fs_realpath(path) or path
end

-- ── 前回見たところから ──

---@param root string
---@return string
local function record_path(root)
  return vim.fn.stdpath("state") .. "/review/" .. vim.fn.sha256(real(root)):sub(1, 16) .. ".json"
end

---@param root string
---@return { seen?: string, from?: string }
local function read_record(root)
  local ok, data = pcall(function() return vim.json.decode(table.concat(vim.fn.readfile(record_path(root)), "\n")) end)
  return ok and type(data) == "table" and data or {}
end

---@param root string
---@param seen string
---@param from string
local function save_record(root, seen, from)
  local path = record_path(root)
  local saved = pcall(function()
    vim.fn.mkdir(vim.fs.dirname(path), "p")
    assert(vim.fn.writefile({ vim.json.encode({ seen = seen, from = from }) }, path) == 0)
  end)
  if not saved then
    info("見た位置を保存できませんでした。次回も同じ範囲が出ます", vim.log.levels.WARN)
  end
end

--- 開く差分の範囲を決める。again は直前に開いた範囲をもう一度。from と to が同じなら変更なし
---@param root string
---@param again? boolean
---@return { from: string, to: string, first: boolean }|nil range
---@return string|nil reason 範囲を決められない理由
function M.range(root, again)
  local now = project.tree_id(root)
  if not now then
    return nil, "作業木の内容を特定できません (git リポジトリの外かもしれません)"
  end
  local record = read_record(root)
  local from = again and record.from or record.seen
  -- 記録した tree は参照されないため git gc で消えうる。消えていたら初回と同じ扱いにする
  local first = not (type(from) == "string" and from:match("^%x+$")
    and project.git({ "cat-file", "-e", from .. "^{tree}" }, root))
  if first then
    local base = project.git({ "merge-base", project.default_branch(root), "HEAD" }, root)
    local tree = project.git({ "rev-parse", "--verify", (base and base[1] or "HEAD") .. "^{tree}" }, root)
    if not tree or not tree[1] then
      return nil, "比較の起点が見つかりません (まだコミットが無い可能性があります)"
    end
    from = tree[1]
  end
  return { from = from, to = now, first = first }
end

--- 前回見た内容からの差分を開き、開けたら今の内容を「見た」として記録する
---@param again? boolean 直前の範囲を開き直す (:ReviewNew!)
function M.open(again)
  local root = project.root()
  local range, reason = M.range(root, again)
  if not range then
    return info(reason or "")
  end
  if range.from == range.to then
    -- 初回はここを起点として残す。残さないと、この後に既定ブランチへ commit された変更を見逃す
    if range.first then save_record(root, range.to, range.from) end
    return info(range.first and "既定ブランチからの変更はありません。次回は、ここから先の変更が出ます"
      or "前回見たときから変わっていません")
  end
  local ok, err = pcall(require("workflow.worktree").codediff, root, range.from .. " " .. range.to, function(session)
    -- この範囲の画面が本当に開いたときだけ進める。進めすぎると未読の変更を見逃す
    if session.original_revision ~= range.from or session.modified_revision ~= range.to then return end
    save_record(root, range.to, range.from)
    if range.first then
      info("初回なので既定ブランチからの差分です。次回からは、ここから先の変更だけが出ます")
    end
  end)
  if not ok then
    info("差分を開けませんでした: " .. tostring(err), vim.log.levels.ERROR)
  end
end

-- ── 指摘 ──

--- バッファがどの worktree のどのファイルか
---@param buf integer
---@return { root: string, path: string, old: boolean }|nil
function M.locate(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if vim.startswith(name, "codediff://") then
    local ok, virtual = pcall(require, "codediff.core.virtual_file")
    if not ok then return nil end
    local root, _, path = virtual.parse_url(name)
    if not root then return nil end
    local shown, _, modified = pcall(function()
      return require("codediff.ui.lifecycle").get_buffers(vim.api.nvim_get_current_tabpage())
    end)
    return { root = real(root), path = path, old = not (shown and modified == buf) }
  end
  if name == "" or vim.bo[buf].buftype ~= "" then return nil end
  local file = real(name)
  local root = vim.fs.root(file, ".git")
  if not root then return nil end
  return { root = real(root), path = file:sub(#real(root) + 2), old = false }
end

---@param first integer
---@param last integer
---@param text? string 省略すると入力を求める
function M.note(first, last, text)
  local buf = vim.api.nvim_get_current_buf()
  local place = M.locate(buf)
  if not place then
    return info("このバッファには指摘を付けられません (git 管理下のファイルか差分画面で使います)", vim.log.levels.WARN)
  end
  local function add(input)
    if not input or vim.trim(input) == "" or not vim.api.nvim_buf_is_valid(buf) then return end
    local code = vim.api.nvim_buf_get_lines(buf, first - 1, first, false)[1] or ""
    local mark = vim.api.nvim_buf_set_extmark(buf, NS, first - 1, 0, {
      virt_text = { { " 󰍩 " .. vim.trim(input), "DiagnosticVirtualTextInfo" } },
      sign_text = "󰍩", sign_hl_group = "DiagnosticInfo",
    })
    local notes = M.notes[place.root] or {}
    M.notes[place.root] = notes
    notes[#notes + 1] = {
      path = place.path, old = place.old, first = first, last = last,
      code = vim.trim(code), text = vim.trim(input), buf = buf, mark = mark,
    }
    info("指摘 " .. #notes .. " 件 (<leader>gC で Claude へ)")
  end
  if text and text ~= "" then return add(text) end
  vim.ui.input({ prompt = "指摘 " .. place.path .. ":" .. first .. " " }, add)
end

---@param notes workflow.ReviewNote[]
---@return string
function M.format(notes)
  local lines = { "差分を読んで付けた指摘です。それぞれ直すか、直さない理由を答えてください。", "" }
  for index, note in ipairs(notes) do
    local range = note.first == note.last and tostring(note.first) or (note.first .. "-" .. note.last)
    lines[#lines + 1] = string.format("%d. %s:%s%s", index, note.path, range, note.old and " (変更前の行)" or "")
    if note.code ~= "" then lines[#lines + 1] = "   > " .. note.code end
    lines[#lines + 1] = "   " .. note.text
  end
  return table.concat(lines, "\n")
end

--- セッションが作業している worktree の root
---@param session workflow.AgentSession
---@return string|nil
local function session_root(session)
  local at = session.cwd and vim.fs.root(session.cwd, ".git")
  return at and real(at) or nil
end

--- 今見ている worktree。Claude の画面では、そのセッションの worktree
---@return string
local function current_root()
  local agents, buf = require("workflow.agents"), vim.api.nvim_get_current_buf()
  for _, session in pairs(agents.sessions) do
    if agents.buf(session.slot) == buf then return session_root(session) or real(project.root()) end
  end
  local place = M.locate(buf)
  return place and place.root or real(project.root())
end

--- 送り先の候補: その worktree で動いている Claude だけ (別の worktree の Claude へ誤送しない)
---@param root string
---@return workflow.AgentSession[]
function M.targets(root)
  local agents = require("workflow.agents")
  return vim.tbl_filter(function(session)
    return session_root(session) == root and agents.buf(session.slot) ~= nil
  end, agents.list())
end

--- 溜めた指摘を Claude の入力欄へ入れる。渡せなかったら指摘は残す
---@param again? boolean 直前に渡した指摘も合わせて渡し直す (:ReviewSend!)。質問の画面などで受け取られなかったとき用
function M.send(again)
  local root = current_root()
  local notes = vim.list_extend(vim.list_slice(again and M.sent[root] or {}), M.notes[root] or {})
  if #notes == 0 then
    return info("未送信の指摘はありません: " .. project.label(root))
  end
  local function deliver(session)
    if not session or not require("workflow.claude").insert(M.format(notes), session.slot) then return end
    for _, note in ipairs(notes) do
      if vim.api.nvim_buf_is_valid(note.buf) then pcall(vim.api.nvim_buf_del_extmark, note.buf, NS, note.mark) end
    end
    M.notes[root], M.sent[root] = nil, notes
  end
  local targets = M.targets(root)
  if #targets == 0 then
    return info(project.label(root) .. " で動いている Claude がありません。指摘 " .. #notes .. " 件は残しています",
      vim.log.levels.WARN)
  elseif #targets == 1 then
    return deliver(targets[1])
  end
  vim.ui.select(targets, {
    prompt = "どの Claude へ渡しますか",
    format_item = function(session) return require("workflow.agents").label(session) end,
  }, deliver)
end

return M
