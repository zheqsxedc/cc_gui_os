local DIRS = {
  [keys.up] = { 0, -1 },
  [keys.down] = { 0, 1 },
  [keys.left] = { -1, 0 },
  [keys.right] = { 1, 0 },
}

return {
  id = "snake",
  name = "Snake",
  icon = "G",
  minW = 28,
  minH = 12,
  defaultW = 36,
  defaultH = 16,

  init = function()
    return {
      body = { { x = 6, y = 6 }, { x = 5, y = 6 }, { x = 4, y = 6 } },
      dir = { 1, 0 },
      food = { x = 10, y = 8 },
      score = 0,
      alive = true,
      timer = os.startTimer(0.2),
    }
  end,

  draw = function(ctx)
    local st = ctx.state
    local w = ctx.w - 2
    local h = ctx.h - 3

    ctx.clear(colors.black)
    ctx.text(2, 1, "Snake score=" .. tostring(st.score), colors.white, colors.black)
    ctx.fill(2, 2, w, h, colors.gray)

    ctx.fill(st.food.x + 1, st.food.y + 1, 1, 1, colors.red)
    for i = 1, #st.body do
      local p = st.body[i]
      ctx.fill(p.x + 1, p.y + 1, 1, 1, i == 1 and colors.lime or colors.green)
    end

    if not st.alive then
      ctx.text(2, ctx.h, "Game Over. Press R", colors.red, colors.black)
    else
      ctx.text(2, ctx.h, "Arrow keys to move", colors.white, colors.black)
    end
  end,

  event = function(ctx, ev)
    local st = ctx.state
    local w = ctx.w - 2
    local h = ctx.h - 3

    local function spawnFood()
      st.food = { x = math.random(1, math.max(1, w)), y = math.random(1, math.max(1, h)) }
    end

    if ev.type == "key" then
      if ev.p1 == keys.r and not st.alive then
        st.body = { { x = 6, y = 6 }, { x = 5, y = 6 }, { x = 4, y = 6 } }
        st.dir = { 1, 0 }
        st.score = 0
        st.alive = true
        spawnFood()
      elseif DIRS[ev.p1] then
        st.dir = { DIRS[ev.p1][1], DIRS[ev.p1][2] }
      end
    elseif ev.type == "timer" and ev.p1 == st.timer then
      st.timer = os.startTimer(0.2)
      if not st.alive then return end

      local head = st.body[1]
      local nx = head.x + st.dir[1]
      local ny = head.y + st.dir[2]

      if nx < 1 or ny < 1 or nx > w or ny > h then
        st.alive = false
        return
      end

      for i = 1, #st.body do
        if st.body[i].x == nx and st.body[i].y == ny then
          st.alive = false
          return
        end
      end

      table.insert(st.body, 1, { x = nx, y = ny })
      if nx == st.food.x and ny == st.food.y then
        st.score = st.score + 1
        spawnFood()
      else
        table.remove(st.body)
      end
    end
  end,
}
