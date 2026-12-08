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
	progress = {
		suppress_on_insert = false,
		ignore_empty_message = false,

		display = {
			done_ttl = 3,
			progress_ttl = math.huge,
			done_icon = "✔",
			progress_icon = { "dots" },
		},
	},

	notification = {
		override_vim_notify = true,

		window = {
			winblend = 0,
			border = "none",
			max_width = 0,
			max_height = 0,
			x_padding = 0,
			y_padding = 0,
			align = "bottom",
			h_align = "right",
			relative = "editor",
		},
		configs = {
			default = vim.tbl_extend("force",
				require("fidget.notification").default_config,
				{
					name = false,
					icon = false,
				}
			),
		},
	},
})

