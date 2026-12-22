-- ==========================================================
-- worktree: エージェントの worktree を行き来してレビューする (R-05, R-07)
--   <CR>   新しいタブで開く (:tcd でタブごとに作業ディレクトリを切り替え)
--   <C-d>  既定ブランチとの差分を codediff でレビュー
--   <C-a>  その worktree で Claude を起動
-- ==========================================================

local project = require("workflow.project")

local M = {}

--- `git worktree list --porcelain` を解析する
---@param root string
---@return table[]
function M.list(root)
  local lines = project.git({ "worktree", "list", "--porcelain" }, root)
  if not lines then
    return {}
  end
  local items, current = {}, nil
  for _, line in ipairs(vim.list_extend(lines, { "" })) do
    local key, value = line:match("^(%S+)%s?(.*)$")
    if key == "worktree" then
      current = { path = value }
    elseif current and key == "branch" then
      current.branch = value:gsub("^refs/heads/", "")
    elseif current and key == "HEAD" then
      current.head = value:sub(1, 7)
    elseif current and (key == "locked" or key == "prunable" or key == "detached") then
      current[key] = true
    elseif line == "" and current then
      table.insert(items, current)
      current = nil
    end
  end
  return items
end

---@param path string
---@return string
local function summary(path)
  local status = project.git({ "status", "--short" }, path) or {}
  local log = project.git({ "log", "--oneline", "-8" }, path) or {}
  local lines = { "## 変更中のファイル (" .. #status .. ")" }
  vim.list_extend(lines, #status > 0 and status or { "(なし)" })
  vim.list_extend(lines, { "", "## 直近のコミット" })
  vim.list_extend(lines, log)
  return table.concat(lines, "\n")
end

---@param path string
local function open_tab(path)
  vim.cmd.tabnew()
  vim.cmd.tcd(vim.fn.fnameescape(path))
end

--- 新しいタブで開く (:Worktrees と :ClaudeSessions から使う)
---@param path string
function M.open(path)
  open_tab(path)
  vim.cmd.edit(vim.fn.fnameescape(path))
end

--- root の差分を codediff で開く。codediff が自分でタブを作るので、先に空のタブを開かない。
--- 開いたタブの cwd を root に合わせ、検証や Claude の対象もその worktree になるようにする
---@param root string
---@param revisions string
---@param on_open? fun(session: table) 画面が実際に開いたあとに呼ぶ (失敗は非同期の通知だけで、例外にならない)
function M.codediff(root, revisions, on_open)
  vim.api.nvim_create_autocmd("User", {
    group = vim.api.nvim_create_augroup("WorkflowCodeDiff", { clear = true }),
    pattern = "CodeDiffOpen",
    callback = function(event)
      local tab = event.data and event.data.tabpage or vim.api.nvim_get_current_tabpage()
      local session = require("codediff.ui.lifecycle").get_session(tab)
      if not session or not session.git_root or vim.uv.fs_realpath(session.git_root) ~= vim.uv.fs_realpath(root) then
        return -- 別に開いた差分
      end
      if tab == vim.api.nvim_get_current_tabpage() then vim.cmd.tcd(vim.fn.fnameescape(root)) end
      if on_open then on_open(session) end
      return true
    end,
  })
  vim.cmd("CodeDiff --repo " .. vim.fn.fnameescape(root) .. " " .. revisions)
end

--- 既定ブランチとの差分をレビューする
---@param path string
function M.diff(path)
  M.codediff(path, project.default_branch(path) .. "...")
end

local actions = {
  worktree_open = function(picker, item)
    picker:close()
    M.open(item.path)
  end,
  worktree_diff = function(picker, item)
    picker:close()
    M.diff(item.path)
  end,
  worktree_claude = function(picker, item)
    picker:close()
    open_tab(item.path)
    require("workflow.claude").new()
  end,
}

function M.pick()
  local root = project.root()
  local worktrees = M.list(root)
  if #worktrees == 0 then
    vim.notify("worktree がありません (git リポジトリの外かもしれません)", vim.log.levels.WARN)
    return
  end
  local items = vim.tbl_map(function(wt)
    local agent = project.agent_name(wt.path)
    return {
      text = table.concat({ project.label(wt.path), wt.branch or "", wt.path }, " "),
      path = wt.path,
      label = project.label(wt.path),
      branch = wt.branch or ("detached@" .. (wt.head or "?")),
      agent = agent ~= nil,
      locked = wt.locked,
      preview = { text = summary(wt.path), ft = "markdown" },
    }
  end, worktrees)

  local picker = Snacks.picker.pick({
    title = "Worktrees  <CR> 開く / <C-d> 差分レビュー / <C-a> Claude",
    items = items,
    preview = "preview",
    format = function(item)
      return {
        { item.agent and "󰚩 " or " ", item.agent and "Special" or "Directory" },
        { item.label, "Normal" },
        { "  " .. item.branch, "Comment" },
        { item.locked and "  (locked)" or "", "WarningMsg" },
        { item.conflicts and ("  ⚠ 衝突: " .. item.conflicts) or "", "DiagnosticWarn" },
      }
    end,
    confirm = actions.worktree_open,
    actions = actions,
    win = {
      input = {
        keys = {
          ["<C-d>"] = { "worktree_diff", mode = { "n", "i" } },
          ["<C-a>"] = { "worktree_claude", mode = { "n", "i" } },
        },
      },
    },
  })

  -- 一覧はすぐ出し、並走する worktree 同士の衝突予報は後から書き足す (R-19)
  if #worktrees < 2 then return end
  require("workflow.conflicts").scan(vim.tbl_map(function(wt) return wt.path end, worktrees), function(found)
    if not picker or picker.closed or vim.tbl_isempty(found) then return end
    for _, item in ipairs(items) do
      local hits = found[item.path]
      if hits then
        item.conflicts = table.concat(vim.tbl_map(function(hit) return project.label(hit.path) end, hits), ", ")
        local lines = { "## ⚠ このまま統合すると衝突するファイル" }
        for _, hit in ipairs(hits) do
          for _, file in ipairs(hit.files) do lines[#lines + 1] = "- `" .. file .. "` ← " .. project.label(hit.path) end
        end
        item.preview = { text = table.concat(lines, "\n") .. "\n\n" .. item.preview.text, ft = "markdown" }
      end
    end
    picker:find({ refresh = true })
  end)
end

return M
