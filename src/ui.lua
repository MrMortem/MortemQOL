-- The calculator panel, joker and card badges, the Select button, and the config tab.
local M = {}

local PANEL_WIDTH = 4.2
-- Moves shorter than this are slips while clicking, not drags.
local MIN_DRAG = 0.15
local panel = nil
local was_dragging = false
-- Where the panel sits when it isn't being dragged.
local rest_x, rest_y = nil, nil
local badge_signature = nil
local badged = {}
local reason_shown = nil

-- Text the panel's nodes read every frame.
local text = { hand = "", score = "", range = "", percent = "", selection = "", gain = "", status = "", money = "", warning = "" }

local function line(key, scale, colour)
  return {
    n = G.UIT.R,
    config = { align = "cm", minh = 0.05 + scale },
    nodes = { { n = G.UIT.T, config = { ref_table = text, ref_value = key, scale = scale, colour = colour, shadow = true } } },
  }
end

local function panel_definition(reasons, mode)
  local status_config = { align = "cm", minh = 0.28 }
  if reasons then
    status_config.tooltip = { title = "Approximate", text = reasons }
  end
  local rows = {}
  local function add(row) rows[#rows + 1] = row end
  if mode == "money" then add(line("money", 0.45, G.C.MONEY)) end
  add(line("hand", 0.35, G.C.UI.TEXT_LIGHT))
  add(line("score", mode == "money" and 0.35 or 0.5, G.C.GOLD))
  add(line("range", 0.3, G.C.UI.TEXT_LIGHT))
  -- The panel has to stay clear of the hand, and Money mode has the blind warning instead.
  if mode ~= "money" then add(line("percent", 0.3, G.C.UI.TEXT_LIGHT)) end
  add(line("selection", 0.3, G.C.UI.TEXT_LIGHT))
  add(line("gain", 0.3, G.C.GREEN))
  if mode == "money" then add(line("warning", 0.3, G.C.RED)) end
  add({
    n = G.UIT.R,
    config = status_config,
    nodes = { { n = G.UIT.T, config = { ref_table = text, ref_value = "status", scale = 0.3, colour = G.C.ORANGE, shadow = true } } },
  })
  add({
    n = G.UIT.R,
    config = { align = "cm", padding = 0.05 },
    nodes = {
      {
        n = G.UIT.C,
        config = { align = "cm", button = "mqol_select", colour = G.C.RED, r = 0.1, padding = 0.08, minw = 1.4, hover = true, shadow = true },
        nodes = { { n = G.UIT.T, config = { text = "Select", scale = 0.35, colour = G.C.UI.TEXT_LIGHT, shadow = true } } },
      },
    },
  })
  return {
    n = G.UIT.ROOT,
    config = { align = "cm", colour = G.C.BLACK, r = 0.1, padding = 0.08, emboss = 0.05, minw = PANEL_WIDTH },
    nodes = {
      { n = G.UIT.C, config = { align = "cm", minw = PANEL_WIDTH }, nodes = rows },
    },
  }
end

local function default_position()
  -- The empty space under the consumable slots.
  local area = G.consumeables and G.consumeables.T or { x = 15, y = 0.5, h = 3 }
  return area.x, area.y + area.h + 0.3
end

local function destroy_panel()
  if panel then panel:remove() end
  panel = nil
  reason_shown = nil
  was_dragging = false
end

local function create_panel(reasons, mode)
  destroy_panel()
  local config = MQOL.mod.config
  local x, y = default_position()
  rest_x, rest_y = config.panel_x or x, config.panel_y or y
  -- The game draws plain boxes under the deck, which then takes their clicks. Popups go on top.
  panel = UIBox({
    definition = panel_definition(reasons, mode),
    config = { align = "cm", offset = { x = 0, y = 0 }, instance_type = "POPUP" },
  })
  panel:hard_set_T(rest_x, rest_y, panel.T.w, panel.T.h)
  panel.states.drag.can = true
  panel.states.collide.can = true
end

local function clear_badges()
  for card, box in pairs(badged) do
    box:remove()
    if card.children then card.children.mqol_badge = nil end
  end
  badged = {}
  badge_signature = nil
end

local function add_badge(card, number, colour)
  local box = UIBox({
    definition = {
      n = G.UIT.ROOT,
      config = { align = "cm", colour = colour, r = 0.1, padding = 0.04, minw = 0.3 },
      nodes = { { n = G.UIT.T, config = { text = tostring(number), scale = 0.35, colour = G.C.UI.TEXT_LIGHT, shadow = true } } },
    },
    config = { align = "tm", major = card, bond = "Weak", offset = { x = 0, y = 0.05 }, parent = card },
  })
  box.states.collide.can = false
  card.children.mqol_badge = box
  badged[card] = box
end

local function by_id(cards, id)
  for _, card in ipairs(cards) do
    if card.sort_id == id then return card end
  end
  return nil
end

local function refresh_badges(result, mode)
  local jokers = MQOL.panel_text.show_joker_badges(result, mode) and result.joker_order or nil
  local cards = result and result.card_order_matters and result.best and result.best.play or nil
  local signature = table.concat(jokers or {}, ",") .. "|" .. table.concat(cards or {}, ",")
  if signature == badge_signature then return end
  clear_badges()
  badge_signature = signature
  for position, id in ipairs(jokers or {}) do
    local card = by_id(G.jokers.cards, id)
    if card then add_badge(card, position, G.C.BLUE) end
  end
  for position, id in ipairs(cards or {}) do
    local card = by_id(G.hand.cards, id)
    if card then add_badge(card, position, G.C.PURPLE) end
  end
end

local function set_text(state, mode)
  local mismatches = MQOL.verify and MQOL.verify.counts().mismatch or 0
  local lines = MQOL.panel_text.build(state, mode, mismatches)
  for key, value in pairs(lines) do text[key] = value end
end

local function reasons_for(result)
  local tags = result and result.approximate
  if not tags or #tags == 0 then return nil end
  local out = {}
  for i, tag in ipairs(tags) do out[i] = MQOL.format.reason(tag) end
  return out
end

local function remember_position()
  local dragging = panel.states.drag.is
  if was_dragging and not dragging then
    local moved = math.max(math.abs(panel.T.x - rest_x), math.abs(panel.T.y - rest_y))
    if moved < MIN_DRAG then
      panel:hard_set_T(rest_x, rest_y, panel.T.w, panel.T.h)
    else
      rest_x, rest_y = panel.T.x, panel.T.y
      MQOL.mod.config.panel_x = rest_x
      MQOL.mod.config.panel_y = rest_y
      if SMODS.save_mod_config then SMODS.save_mod_config(MQOL.mod) end
    end
  end
  was_dragging = dragging
end

function M.refresh()
  local state = MQOL.live.state()
  local enabled = MQOL.settings.assist()
  local mode = MQOL.settings.mode()
  local selecting = G.STAGE == G.STAGES.RUN and G.STATE == G.STATES.SELECTING_HAND
  -- The deck view and pause menu open without leaving SELECTING_HAND.
  if not enabled or not selecting or G.OVERLAY_MENU or state.status == "idle" then
    destroy_panel()
    clear_badges()
    return
  end
  local reasons = reasons_for(state.result)
  local reason_key = mode .. "|" .. (reasons and table.concat(reasons, "|") or "")
  if not panel or reason_key ~= reason_shown then
    create_panel(reasons, mode)
    reason_shown = reason_key
  end
  set_text(state, mode)
  refresh_badges(state.result, mode)
  remember_position()
end

function M.init(mod)
  MQOL.mod = mod
  G.FUNCS.mqol_select = function()
    MQOL.live.select_best()
  end
end

return M
