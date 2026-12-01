-- FireRed/LeafGreen Kanto ground replacement, loaded on demand.
-- Maps are selected by the SAME metatile fingerprint as kanto_heights.lua.
-- Never changes map cells, collision, heights, warps or the camera.
local Ground = {}
local readFile
local loadedName, loadedImage = nil, nil
local missing = {}
local sourceImages = {}

function Ground.setReader(fn)
  readFile = fn
end

function Ground.get(name, expectedW, expectedH)
  if type(name) ~= "string" or not readFile then return nil end
  if sourceImages[name] then return sourceImages[name] end
  if name == loadedName and loadedImage then return loadedImage end
  if missing[name] then return nil end
  local path = "ground/Maps/" .. name .. ".png"
  local ok, value = pcall(readFile, path)
  if not ok or type(value) ~= "string" then
    missing[name] = true
    return nil
  end
  local good, img = pcall(function()
    local fd = love.filesystem.newFileData(value, name .. ".png")
    local image = love.graphics.newImage(fd)
    image:setFilter("nearest", "nearest")
    return image
  end)
  if not good or not img then missing[name] = true; return nil end
  if img:getWidth() ~= expectedW or img:getHeight() ~= expectedH then
    if img.release then pcall(img.release, img) end
    missing[name] = true
    return nil
  end
  -- Keep only this map resident. Previous textures may be freed once a
  -- warp has finished; never load the entire connected Kanto atlas.
  loadedName, loadedImage = name, img
  sourceImages[name] = img
  return img
end

function Ground.readData(name,w,h,folder)
  if not name or not readFile then return nil end
  local ok,data=pcall(function()
    local raw=readFile("ground/"..(folder or "Maps").."/"..name..".png")
    if type(raw)~="string" then return nil end
    return love.image.newImageData(love.filesystem.newFileData(raw,name..".png"))
  end)
  if not ok or not data then return nil end
  if data:getWidth()~=w or data:getHeight()~=h then data:release(); return nil end
  return data
end


-- Visual-only Kanto world background. Coordinates are in FireRed 16px
-- metatiles and come from the original connected-world map registration.
-- Blank-gap art is transparent everywhere that an original map exists.
local worldPositions = {
  ["CeladonCity"] = { name = "CeladonCity", x = 180, y = 120, w = 60, h = 40 },
  ["CeruleanCity"] = { name = "CeruleanCity", x = 264, y = 40, w = 48, h = 40 },
  ["CinnabarIsland"] = { name = "CinnabarIsland", x = 60, y = 380, w = 24, h = 20 },
  ["FuchsiaCity"] = { name = "FuchsiaCity", x = 192, y = 300, w = 48, h = 40 },
  ["IndigoPlateau_Exterior"] = { name = "IndigoPlateau_Exterior", x = 0, y = 10, w = 24, h = 20 },
  ["LavenderTown"] = { name = "LavenderTown", x = 384, y = 130, w = 24, h = 20 },
  ["PalletTown"] = { name = "PalletTown", x = 60, y = 260, w = 24, h = 20 },
  ["PewterCity"] = { name = "PewterCity", x = 48, y = 60, w = 48, h = 40 },
  ["Route1"] = { name = "Route1", x = 60, y = 220, w = 24, h = 40 },
  ["Route10"] = { name = "Route10", x = 384, y = 50, w = 24, h = 80 },
  ["Route11"] = { name = "Route11", x = 312, y = 210, w = 72, h = 20 },
  ["Route12"] = { name = "Route12", x = 384, y = 150, w = 24, h = 120 },
  ["Route13"] = { name = "Route13", x = 336, y = 270, w = 72, h = 20 },
  ["Route14"] = { name = "Route14", x = 312, y = 270, w = 24, h = 60 },
  ["Route15"] = { name = "Route15", x = 240, y = 310, w = 72, h = 20 },
  ["Route16"] = { name = "Route16", x = 132, y = 130, w = 48, h = 20 },
  ["Route17"] = { name = "Route17", x = 132, y = 150, w = 24, h = 160 },
  ["Route18"] = { name = "Route18", x = 132, y = 310, w = 60, h = 20 },
  ["Route19"] = { name = "Route19", x = 204, y = 340, w = 24, h = 60 },
  ["Route2"] = { name = "Route2", x = 60, y = 100, w = 24, h = 80 },
  ["Route20"] = { name = "Route20", x = 84, y = 380, w = 120, h = 20 },
  ["Route21_North"] = { name = "Route21_North", x = 60, y = 280, w = 24, h = 50 },
  ["Route21_South"] = { name = "Route21_South", x = 60, y = 330, w = 24, h = 50 },
  ["Route22"] = { name = "Route22", x = 0, y = 190, w = 48, h = 24 },
  ["Route23"] = { name = "Route23", x = 0, y = 30, w = 24, h = 160 },
  ["Route24"] = { name = "Route24", x = 276, y = 0, w = 24, h = 40 },
  ["Route25"] = { name = "Route25", x = 300, y = 0, w = 72, h = 20 },
  ["Route3"] = { name = "Route3", x = 96, y = 70, w = 84, h = 20 },
  ["Route4"] = { name = "Route4", x = 156, y = 50, w = 108, h = 20 },
  ["Route5"] = { name = "Route5", x = 264, y = 80, w = 48, h = 40 },
  ["Route6"] = { name = "Route6", x = 276, y = 160, w = 24, h = 40 },
  ["Route7"] = { name = "Route7", x = 240, y = 130, w = 24, h = 20 },
  ["Route8"] = { name = "Route8", x = 312, y = 130, w = 72, h = 20 },
  ["Route9"] = { name = "Route9", x = 312, y = 50, w = 72, h = 20 },
  ["SaffronCity"] = { name = "SaffronCity", x = 254, y = 113, w = 66, h = 55 },
  ["SaffronCity_Connection"] = { name = "SaffronCity_Connection", x = 264, y = 120, w = 48, h = 40 },
  ["VermilionCity"] = { name = "VermilionCity", x = 264, y = 200, w = 48, h = 40 },
  ["ViridianCity"] = { name = "ViridianCity", x = 48, y = 180, w = 48, h = 40 },
}

-- Connected-map art window.  The old resolver bound only the current map;
-- tiles of its neighbours (already present in the 3D mesh) therefore fell
-- outside that PNG and silently showed the ROM graphics instead.
-- Compose the nearby authentic map PNGs into ONE 2048px GPU canvas.  This
-- avoids allocating a 6528x6400 GPU atlas or adding texture samplers to the
-- already crowded terrain shader.  The source files are not modified.
local TILE_PX, WINDOW, GUARD, STEP = 16, 2048, 640, 256
local windowCanvas, windowX, windowY = nil, nil, nil
local windowFailed = false

-- The map rectangles are the authoritative placement table for the
-- transparent filler, too.  No inferred scenery may be drawn over them.
function Ground.positions()
  return worldPositions
end

function Ground.windowFor(name, localX, localY, expectedW, expectedH)
  if name=="SaffronCity" then return Ground.get(name, expectedW, expectedH), {0,0,expectedW,expectedH} end
  local pos = worldPositions[name]
  if not pos or not readFile or type(localX) ~= "number" or type(localY) ~= "number" then
    return Ground.get(name, expectedW, expectedH), { 0, 0, expectedW, expectedH }
  end
  local globalX = localX + pos.x * TILE_PX
  local globalY = localY + pos.y * TILE_PX
  if windowCanvas and windowX and globalX >= windowX + GUARD
      and globalX <= windowX + WINDOW - GUARD
      and globalY >= windowY + GUARD and globalY <= windowY + WINDOW - GUARD then
    return windowCanvas, { windowX - pos.x * TILE_PX,
      windowY - pos.y * TILE_PX, WINDOW, WINDOW }
  end
  if windowFailed then
    return Ground.get(name, expectedW, expectedH), { 0, 0, expectedW, expectedH }
  end
  -- Snap to 256px increments. The window changes only as the player
  -- approaches its safe central rectangle, never on each camera rotation.
  local sx = math.max(0, math.min(408 * TILE_PX - WINDOW,
    math.floor((globalX - WINDOW / 2) / STEP + 0.5) * STEP))
  local sy = math.max(0, math.min(400 * TILE_PX - WINDOW,
    math.floor((globalY - WINDOW / 2) / STEP + 0.5) * STEP))
  if windowCanvas and sx == windowX and sy == windowY then
    return windowCanvas, { sx - pos.x * TILE_PX, sy - pos.y * TILE_PX, WINDOW, WINDOW }
  end
  local ok, result = pcall(function()
    local canvas = windowCanvas or love.graphics.newCanvas(WINDOW, WINDOW)
    canvas:setFilter("nearest", "nearest")
    love.graphics.push("all")
    -- Always restore the old graphics state even when a texture is missing.
    -- Retain temporary source Images until the canvas pass has flushed: on
    -- some mobile GPUs an immediate release can break a batched draw.
    local temporaryImages = {}
    local drawOK, drawErr = pcall(function()
      love.graphics.setCanvas(canvas)
      love.graphics.origin()
      love.graphics.setShader()
      love.graphics.setColor(1, 1, 1, 1)
      love.graphics.clear(0, 0, 0, 0)
      for mapName, region in pairs(worldPositions) do
        local x, y = region.x * TILE_PX, region.y * TILE_PX
        local w, h = region.w * TILE_PX, region.h * TILE_PX
        if mapName~="SaffronCity" and x < sx + WINDOW and x + w > sx and y < sy + WINDOW and y + h > sy then
          local image = Ground.get(mapName, w, h)
          if image then love.graphics.draw(image, x - sx, y - sy) end
        end
      end
    end)
    love.graphics.pop() -- flushes the canvas's pending draw batch
    for _, image in ipairs(temporaryImages) do
      if image.release then pcall(image.release, image) end
    end
    if not drawOK then error(drawErr) end
    return canvas
  end)
  if not ok or not result then
    -- Do not break the working game when a device cannot allocate a canvas.
    windowFailed = true
    Ground.windowError = tostring(result)
    return Ground.get(name, expectedW, expectedH), { 0, 0, expectedW, expectedH }
  end
  local old = windowCanvas
  windowCanvas, windowX, windowY = result, sx, sy
  if old and old ~= result and old.release then pcall(old.release, old) end
  return windowCanvas, { sx - pos.x * TILE_PX,
    sy - pos.y * TILE_PX, WINDOW, WINDOW }
end

local worldFiller, worldHeights, worldFillerFailed = nil, nil, false

function Ground.fillerFor(name)
  local pos = worldPositions[name]
  if not pos or not readFile or worldFillerFailed then return nil, nil, nil end
  if not worldFiller then
    local ok, img, heights = pcall(function()
      local imageBytes = readFile("ground/world_filler.png")
      local heightsBytes = readFile("ground/world_heights.png")
      assert(type(imageBytes) == "string" and type(heightsBytes) == "string")
      local image = love.graphics.newImage(love.filesystem.newFileData(imageBytes, "world_filler.png"))
      image:setFilter("nearest", "nearest")
      local data = love.image.newImageData(love.filesystem.newFileData(heightsBytes, "world_heights.png"))
      assert(image:getWidth() == 816 and image:getHeight() == 800)
      assert(data:getWidth() == 408 and data:getHeight() == 400)
      return image, data
    end)
    if not ok then
      worldFillerFailed = true
      return nil, nil, nil
    end
    worldFiller, worldHeights = img, heights
  end
  return worldFiller, pos, worldHeights
end

return Ground
