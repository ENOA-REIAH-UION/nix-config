-- ============================================================
-- Flash
-- ============================================================

vim.pack.add({
    { src = "https://github.com/folke/flash.nvim" },
})

local flash = require("flash")

flash.setup({
    modes = {
        char = {
            enabled = true,
            jump_labels = true,
        },
    },
})

vim.keymap.set({ "n", "x", "o" }, "s", flash.jump, {
    desc = "Flash",
})

vim.keymap.set({ "n", "x", "o" }, "S", flash.treesitter, {
    desc = "Flash Treesitter",
})

vim.keymap.set("o", "r", flash.remote, {
    desc = "Remote Flash",
})

vim.keymap.set({ "x", "o" }, "R", flash.treesitter_search, {
    desc = "Treesitter Search",
})

vim.keymap.set("c", "<C-s>", flash.toggle, {
    desc = "Toggle Flash Search",
})

-- ============================================================
-- Fidget
-- ============================================================

vim.pack.add({
    { src = "https://github.com/j-hui/fidget.nvim" },
})

require("fidget").setup({
    notification = {
        override_vim_notify = true,
    },
})
