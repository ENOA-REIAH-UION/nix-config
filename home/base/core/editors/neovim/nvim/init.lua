-- init.lua

IS_NIX_ON_DROID = vim.fn.isdirectory(vim.fn.expand("~/.config/nix-on-droid")) == 1

require("options")
require("keymaps")
require("lsp")

vim.api.nvim_create_user_command("PackClean", function()
	local inactive = vim.iter(vim.pack.get())
			:filter(function(plugin)
				return not plugin.active
			end)
			:map(function(plugin)
				return plugin.spec.name
			end)
			:totable()

	if #inactive == 0 then
		vim.notify("没有需要清理的插件", vim.log.levels.INFO)
		return
	end

	vim.pack.del(inactive)

	vim.notify(
		("已清理 %d 个插件：%s"):format(#inactive, table.concat(inactive, ", ")),
		vim.log.levels.INFO
	)
end, {
	desc = "Remove all inactive vim.pack plugins",
})
