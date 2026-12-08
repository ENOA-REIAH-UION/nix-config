-- ============================================================
-- Obsidian
-- ============================================================
vim.pack.add({
	{
		src = "https://github.com/epwalsh/obsidian.nvim",
		version = "v3.9.0",
	},
	{
		src = "https://github.com/nvim-lua/plenary.nvim",
	},
})

vim.api.nvim_create_autocmd("FileType", {
	pattern = "markdown",
	callback = function()
		require("obsidian").setup({
			workspaces = {
				{
					name = "personal",
					path = "~/vaults/personal",
				},
				{
					name = "work",
					path = "~/vaults/work",
				},
			},
		})
	end,
})

-- ============================================================
-- Markdown
-- ============================================================
vim.pack.add({
	'https://github.com/nvim-treesitter/nvim-treesitter',
	'https://github.com/nvim-mini/mini.nvim',   -- if you use the mini.nvim suite
	-- 'https://github.com/nvim-mini/mini.icons',        -- if you use standalone mini plugins
	-- 'https://github.com/nvim-tree/nvim-web-devicons', -- if you prefer nvim-web-devicons
	'https://github.com/MeanderingProgrammer/render-markdown.nvim',
})
require('render-markdown').setup({}) -- only mandatory if you want to set custom options

-- ============================================================
-- WordCount
-- ============================================================
vim.pack.add({
	{ src = "https://github.com/ENOA-REIAH-UION/wordcount.nvim" },
})

require("wordcount").setup({
	chapter_glob = "**/*.md",
	exclude = { ".git/**", ".obsidian/**" },
	history_limit = 20,
	dialogue_pairs = {
		{ "“", "”" },
		{ "「", "」" },
		{ "『", "』" },
		{ '"', '"' },
	},
	window = {
		border = "rounded",
		width = 0.78,
		height = 0.78,
	},
})

vim.keymap.set("n", "<leader>ws", "<cmd>WordCount<cr>", { desc = "Word Count" })
vim.keymap.set("n", "<leader>wd", "<cmd>WordCountDashboard<cr>", { desc = "Word Count Dashboard" })
