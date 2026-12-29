require "Namespace"

MaelstromMusic.Fs = {}

-- Reads a text file of the given mod and returns its content, or nil when it is missing or unreadable.
function MaelstromMusic.Fs.readFileFrom(modId, relativePath)
    local ok, reader = pcall(getModFileReader, modId, relativePath, false)
    if not ok or not reader then
        return nil
    end
    local lines = {}
    local ok2 = pcall(function()
        local line = reader:readLine()
        while line ~= nil do
            table.insert(lines, line)
            line = reader:readLine()
        end
        reader:close()
    end)
    if not ok2 then
        pcall(function() reader:close() end)
        return nil
    end
    return table.concat(lines, "\n")
end

-- Lists the file names inside a mod directory, or an empty table when it cannot be listed.
function MaelstromMusic.Fs.listFilesFrom(modId, relativePath)
    local ok, result = pcall(listFilesInModDirectory, modId, relativePath)
    if not ok or not result then
        return {}
    end
    local files = {}
    for i = 0, result:size() - 1 do
        table.insert(files, result:get(i))
    end
    return files
end

-- Lists a directory of this mod, see listFilesFrom.
function MaelstromMusic.Fs.listFiles(relativePath)
    return MaelstromMusic.Fs.listFilesFrom(MaelstromMusic.MOD_ID, relativePath)
end
