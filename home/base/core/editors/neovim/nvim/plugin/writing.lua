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
		vim.opt_local.conceallevel = 2 -- https://github.com/epwalsh/obsidian.nvim/issues/286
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
	'https://github.com/nvim-mini/mini.nvim', -- if you use the mini.nvim suite
	-- 'https://github.com/nvim-mini/mini.icons',        -- if you use standalone mini plugins
	-- 'https://github.com/nvim-tree/nvim-web-devicons', -- if you prefer nvim-web-devicons
	'https://github.com/MeanderingProgrammer/render-markdown.nvim',
})
require('render-markdown').setup({}) -- only mandatory if you want to set custom options

-- ============================================================
-- WordCount
-- ============================================================

local function chinese_count_words(opts)
	local lines

	if opts.range == 0 then
		lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
	else
		local start = vim.fn.getpos("'<")
		local finish = vim.fn.getpos("'>")
		local mode = vim.fn.visualmode()

		local start_row, start_col = start[2] - 1, start[3] - 1
		local end_row, end_col = finish[2] - 1, finish[3]

		if mode == "v" then
			lines = vim.api.nvim_buf_get_text(0, start_row, start_col, end_row, end_col, {})
		elseif mode == "\22" then
			lines = vim.api.nvim_buf_get_text(0, start_row, start_col, end_row + 1, end_col, {})
		else
			lines = vim.api.nvim_buf_get_lines(0, start_row, end_row + 1, false)
		end
	end

	local text = table.concat(lines, "\n")
	local chinese = text:gsub("[%z\1-\127]", "")
	local chinese_count = vim.fn.strchars(chinese)
	local english_count = 0

	for _ in text:gmatch("[%a]+") do
		english_count = english_count + 1
	end

	vim.notify(string.format(
		"英文单词：%d | 中文：%d | 总计：%d",
		english_count,
		chinese_count,
		chinese_count + english_count
	))
end

vim.api.nvim_create_user_command("WordCount", chinese_count_words, {
	range = true,
	desc = "Word Count",
})

vim.keymap.set({ "n", "x" }, "<leader>ws", "<Cmd>WordCount<CR>", { desc = "Word Count", })

