local ui = {}

function ui.fill(ctx, x, y, w, h, bg)
  ctx.fill(x, y, w, h, bg or colors.lightGray)
end

function ui.label(ctx, x, y, text, fg, bg)
  ctx.text(x, y, tostring(text or ""), fg or colors.black, bg)
end

function ui.button(ctx, x, y, w, h, text, active)
  local bg = active and colors.lightBlue or colors.gray
  ctx.fill(x, y, w, h, bg)
  local tx = x + math.floor((w - #text) / 2)
  local ty = y + math.floor(h / 2)
  ctx.text(tx, ty, text, colors.black, bg)
end

function ui.hit(px, py, x, y, w, h)
  return px >= x and px < (x + w) and py >= y and py < (y + h)
end

return ui
