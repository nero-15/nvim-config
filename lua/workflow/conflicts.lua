-- ==========================================================
-- conflicts: 並走する worktree 同士の衝突を、統合する前に知る (R-19)
--   未コミットの変更も含めた内容 (tree ID) どうしを git merge-tree で仮に合わせる。
--   作業木・index・ブランチは変えない。文字の衝突だけを見る (意味の食い違いは分からない)。
-- ==========================================================

local project = require("workflow.project")

local M = {}

local LIMIT = 4 -- 同時に動かす git の数

--- jobs を LIMIT 本ずつ流し、すべて終わったら done を呼ぶ
---@param jobs { cmd: string[], cwd: string, on: fun(result: vim.SystemCompleted) }[]
---@param done fun()
local function run_all(jobs, done)
  local next_job, active = 1, 0
  local function step()
    while active < LIMIT and next_job <= #jobs do
      local job = jobs[next_job]
      next_job, active = next_job + 1, active + 1
      local ok = pcall(vim.system, job.cmd, { cwd = job.cwd, text = true }, vim.schedule_wrap(function(result)
        active = active - 1
        job.on(result)
        step()
      end))
      if not ok then active = active - 1 end
    end
    if active == 0 and next_job > #jobs then
      next_job = math.huge
      done()
    end
  end
  step()
end

--- 衝突する組を調べて callback へ渡す。git merge-tree が使えなければ空のまま返す
---@param paths string[] 同じリポジトリの worktree
---@param callback fun(found: table<string, { path: string, files: string[] }[]>)
function M.scan(paths, callback)
  local found, states = {}, {}
  local first = {}
  for _, path in ipairs(paths) do
    if vim.fn.isdirectory(path) == 1 then
      local state = { path = path }
      states[#states + 1] = state
      first[#first + 1] = { cmd = { "sh", project.TREE_ID, path }, cwd = path, on = function(r)
        state.tree = r.code == 0 and vim.trim(r.stdout) or nil
      end }
      first[#first + 1] = { cmd = { "git", "rev-parse", "--verify", "HEAD" }, cwd = path, on = function(r)
        state.head = r.code == 0 and vim.trim(r.stdout) or nil
      end }
    end
  end
  run_all(first, function()
    local pairs_to_merge = {}
    for i, a in ipairs(states) do
      for j = i + 1, #states do
        local b = states[j]
        if a.tree and b.tree and a.head and b.head and a.tree ~= b.tree then
          pairs_to_merge[#pairs_to_merge + 1] = { cmd = { "sh", "-c",
            'base=$(git merge-base "$1" "$2") || exit 2; '
              .. 'exec git merge-tree --write-tree --name-only --no-messages --merge-base="$base" "$3" "$4"',
            "sh", a.head, b.head, a.tree, b.tree }, cwd = a.path, on = function(r)
            if r.code ~= 1 then return end -- 0 = 衝突なし / それ以外 = 調べられなかった
            local files = vim.split(vim.trim(r.stdout or ""), "\n", { trimempty = true })
            table.remove(files, 1) -- 1 行目は合わせた tree の ID
            for _, side in ipairs({ { a, b }, { b, a } }) do
              local own = found[side[1].path] or {}
              found[side[1].path] = own
              own[#own + 1] = { path = side[2].path, files = files }
            end
          end }
        end
      end
    end
    run_all(pairs_to_merge, function() callback(found) end)
  end)
end

return M
