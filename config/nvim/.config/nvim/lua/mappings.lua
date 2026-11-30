require "nvchad.mappings"

local map = vim.keymap.set

map("n", ";", ":", { desc = "CMD enter command mode" })
map("i", "jk", "<ESC>")

-- Obsidian notes
map("n", "<leader>oo", "<cmd>Obsidian quick_switch<cr>", { desc = "Obsidian: open note" })
map("n", "<leader>os", "<cmd>Obsidian search<cr>", { desc = "Obsidian: search text" })
map("n", "<leader>on", "<cmd>Obsidian new<cr>", { desc = "Obsidian: new note" })
map("n", "<leader>od", "<cmd>Obsidian today<cr>", { desc = "Obsidian: daily note" })
map("n", "<leader>ob", "<cmd>Obsidian backlinks<cr>", { desc = "Obsidian: backlinks" })
map("n", "<leader>ot", "<cmd>Obsidian tags<cr>", { desc = "Obsidian: tags" })
map("n", "<leader>oc", "<cmd>Obsidian toggle_checkbox<cr>", { desc = "Obsidian: toggle checkbox" })
