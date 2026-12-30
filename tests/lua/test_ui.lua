-- Usage: luajit tests/lua/test_ui.lua
-- Stubs the game's UI with the behavior ui.lua relies on.
local boxes, config, saves, state

local function setup(saved)
  boxes, saves = {}, 0
  config = saved or {}
  state = { status = "calculating" }
  G = {
    STAGES = { RUN = 1, MAIN_MENU = 2 },
    STAGE = 1,
    STATES = { SELECTING_HAND = 1 },
    STATE = 1,
    UIT = { ROOT = 1, C = 2, R = 3, T = 4, O = 5 },
    C = { UI = {} },
    FUNCS = {},
    consumeables = { T = { x = 15, y = 0, w = 4, h = 2.6 } },
    jokers = { cards = { { sort_id = 1, children = {} } } },
    hand = { cards = {} },
  }
  UIBox = function(args)
    local box = { T = { x = 0, y = 0, w = 4.2, h = 3.5 }, states = { drag = {}, collide = {} }, config = args.config }
    function box:remove() self.REMOVED = true end
    function box:hard_set_T(x, y, w, h) self.T = { x = x, y = y, w = w, h = h } end
    boxes[#boxes + 1] = box
    return box
  end
  SMODS = { save_mod_config = function() saves = saves + 1 end }
  MQOL = {
    settings = { assist = function() return true end, mode = function() return "score" end },
    live = { state = function() return state end },
    format = { reason = function(tag) return tag end },
    panel_text = {
      build = function() return {} end,
      show_joker_badges = function(result) return result ~= nil end,
    },
  }
  local ui = dofile("src/ui.lua")
  ui.init({ config = config })
  return ui
end

local function live_boxes()
  local n = 0
  for _, box in ipairs(boxes) do
    if not box.REMOVED then n = n + 1 end
  end
  return n
end

local function drag(ui, dx, dy)
  local panel = boxes[#boxes]
  panel.states.drag.is = true
  ui.refresh()
  panel.T.x, panel.T.y = panel.T.x + dx, panel.T.y + dy
  ui.refresh()
  panel.states.drag.is = false
  ui.refresh()
  return panel
end

local tests = {}

function tests.panel_draws_above_the_deck()
  -- The game draws plain boxes before card areas, and popups after them.
  local ui = setup()
  ui.refresh()
  assert(boxes[1].config.instance_type == "POPUP")
end

function tests.overlay_hides_panel_and_badges_until_it_closes()
  local ui = setup()
  state.result = { joker_order = { 1 } }
  ui.refresh()
  assert(live_boxes() == 2, "expected a panel and a badge")
  G.OVERLAY_MENU = {}
  ui.refresh()
  assert(live_boxes() == 0, "still showing over the overlay")
  G.OVERLAY_MENU = nil
  ui.refresh()
  assert(live_boxes() == 2, "should come back")
end

function tests.a_real_drag_is_saved()
  local ui = setup()
  ui.refresh()
  drag(ui, -3, 2)
  assert(math.abs(config.panel_x - 12) < 1e-9 and saves == 1)
end

function tests.slips_while_clicking_never_move_the_panel()
  local ui = setup({ panel_x = 10, panel_y = 4 })
  ui.refresh()
  for _ = 1, 20 do drag(ui, 0.02, 0.1) end
  assert(boxes[1].T.x == 10 and boxes[1].T.y == 4, "panel drifted to " .. boxes[1].T.y)
  assert(config.panel_y == 4 and saves == 0, "slip was saved")
end

function tests.a_panel_replaced_mid_drag_saves_nothing()
  local ui = setup()
  ui.refresh()
  boxes[1].states.drag.is = true
  ui.refresh()
  state.result = { approximate = { "lobby" } }
  ui.refresh()
  assert(#boxes == 2 and saves == 0 and config.panel_x == nil)
end

function tests.a_position_over_the_deck_is_respected()
  local ui = setup({ panel_x = 15, panel_y = 7.5 })
  ui.refresh()
  assert(boxes[1].T.x == 15 and boxes[1].T.y == 7.5)
end

local failed, names = 0, {}
for name in pairs(tests) do names[#names + 1] = name end
table.sort(names)
for _, name in ipairs(names) do
  local ok, err = pcall(tests[name])
  if not ok then failed = failed + 1; print("FAIL " .. name .. ": " .. tostring(err)) end
end
assert(failed == 0, failed .. " failed")
print("test_ui: ok (" .. #names .. ")")
