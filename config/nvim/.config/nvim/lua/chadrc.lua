---@type ChadrcConfig
local M = {}

M.base46 = {
  theme = "catppuccin",

  hl_override = {
    Pmenu = { bg = "one_bg", fg = "white" },
    PmenuSel = { bg = "pmenu_bg", fg = "white", bold = true },
    PmenuSbar = { bg = "one_bg2" },
    PmenuThumb = { bg = "grey_fg" },
    NormalFloat = { bg = "darker_black", fg = "white" },
    FloatBorder = { fg = "nord_blue", bg = "darker_black" },
    Visual = { bg = "blue", fg = "white" },
    Search = { bg = "nord_blue", fg = "darker_black" },
    IncSearch = { bg = "blue", fg = "white", bold = true },
    TelescopeBorder = { fg = "nord_blue", bg = "darker_black" },
    TelescopePromptBorder = { fg = "blue", bg = "darker_black" },
    TelescopeSelection = { bg = "blue", fg = "white", bold = true },
  },
}

return M
