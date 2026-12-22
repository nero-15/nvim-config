-- V-2: 引数の Lua ファイルをすべて構文検査する (実行はしない)。1 件でも読めなければ exit 1
local failed = #arg == 0
if failed then io.stderr:write("lua-syntax: 対象のファイルがありません\n") end
for _, file in ipairs(arg) do
  local chunk, err = loadfile(file)
  if not chunk then
    failed = true
    io.stderr:write(err .. "\n")
  end
end
os.exit(failed and 1 or 0)
